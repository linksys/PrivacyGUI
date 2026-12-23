import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:privacy_gui/constants/build_config.dart';
import 'package:privacy_gui/core/data/live_updates_state.dart';
import 'package:privacy_gui/core/utils/logger.dart';

import 'sse_operation_strategy.dart';
import 'usp_bridge_client.dart';

/// Manages a single SSE connection to the usp-bridge `/api/v1/notifications`
/// endpoint.
///
/// Responsibilities:
/// - Owns the SSE stream lifecycle (connect / disconnect)
/// - Exponential backoff reconnection (1s → 60s cap)
/// - Heartbeat watchdog (timeout from [HeartbeatConfig]: 45s local, 35s remote)
/// - Delegates auth retry to [UspBridgeClient]'s existing 401 handling
///
/// Does NOT manage subscriptions or event routing — those are handled by
/// [SseSubscriptionRegistry] and [SseEventRouter] respectively.
class SseConnectionManager {
  final UspBridgeClient _bridge;
  final HeartbeatConfig _heartbeatConfig;

  SseConnectionManager(
    this._bridge, {
    HeartbeatConfig? heartbeatConfig,
    Duration? initialBackoff,
    Duration? maxBackoff,
    int? maxRetries,
  })  : _heartbeatConfig = heartbeatConfig ?? HeartbeatConfig.local,
        _initialBackoff = initialBackoff ?? _defaultInitialBackoff,
        _maxBackoff = maxBackoff ?? _defaultMaxBackoff,
        _maxRetries = maxRetries ?? _defaultMaxRetries {
    assert(!_initialBackoff.isNegative, 'initialBackoff must not be negative');
    assert(!_maxBackoff.isNegative, 'maxBackoff must not be negative');
    assert(_maxRetries >= 0, 'maxRetries must not be negative');
  }

  // ══════════════════════════════════════════════════════════════════════════
  // Configuration
  // ══════════════════════════════════════════════════════════════════════════
  static const Duration _defaultInitialBackoff = Duration(seconds: 1);
  static const Duration _defaultMaxBackoff = Duration(seconds: 60);
  static const int _defaultMaxRetries = 5;
  final Duration _initialBackoff;
  final Duration _maxBackoff;
  final int _maxRetries;

  // ══════════════════════════════════════════════════════════════════════════
  // State
  // ══════════════════════════════════════════════════════════════════════════

  final ValueNotifier<LiveUpdatesState> connectionState =
      ValueNotifier(LiveUpdatesState.disconnected);

  StreamSubscription<SseEvent>? _sseSubscription;
  Timer? _heartbeatWatchdog;
  Timer? _reconnectTimer;
  Completer<void>? _connectInProgress;
  int _reconnectAttempt = 0;
  bool _disposed = false;
  bool _intentionalDisconnect = false;

  /// Number of consecutive failed reconnect attempts since the last successful
  /// connection. Resets to 0 on successful connect or intentional disconnect.
  int get reconnectAttempt => _reconnectAttempt;

  /// Why the last attempt failed, or [LiveUpdatesDisconnectCause.none] (#1577).
  ///
  /// Read by the SSE banner at render time rather than published on its own stream:
  /// it only ever changes at the same moment [connectionState] does, and that value
  /// *is* published, so the rebuild the banner needs has already happened.
  LiveUpdatesDisconnectCause get lastDisconnectCause => _lastDisconnectCause;
  LiveUpdatesDisconnectCause _lastDisconnectCause =
      LiveUpdatesDisconnectCause.none;

  /// Records that the router is offline, from an answer this stream did not
  /// get (#2049 item 5): a request answered Guardian's `400 USP Device
  /// offline`. Guardian keeps this stream's heartbeats going while the router
  /// is gone, so the stream itself would only fail at its scheduled close.
  /// Like a 400 here, it holds through a disconnect and clears on the next
  /// traffic, so the banner and the chip say "Router offline" for the wait.
  void recordDeviceOffline() {
    _lastDisconnectCause = LiveUpdatesDisconnectCause.deviceOffline;
  }

  /// Guards [_handleStreamEnd] against double-fire when both _onError and
  /// _onDone trigger for the same stream failure. Reset in [connect].
  bool _streamEndHandled = false;

  // ══════════════════════════════════════════════════════════════════════════
  // Callbacks (wired by SseManager)
  // ══════════════════════════════════════════════════════════════════════════

  /// Called for every SSE event (heartbeat, notification, connected, etc.).
  void Function(SseEvent event)? onEvent;

  /// Called each time the stream is successfully **opened**, before any event has
  /// arrived — so before [connectionState] has become
  /// [LiveUpdatesState.connected], and on every reconnect as well as the first
  /// connect.
  ///
  /// Distinct from [onConnected] on purpose. This class infers `connected` from
  /// *traffic*, which means "the stream is open" and "the stream is delivering"
  /// are two different facts. Whether the second follows from the first is a
  /// property of the backend. Today both backends heartbeat regardless of
  /// subscriptions: the local bridge every 30s, Guardian every 20s (#1577).
  /// Guardian once did not, though. A listener that puts something *on* the
  /// stream, such as the remote re-registration, runs here so that it never
  /// waits on traffic it exists to create.
  VoidCallback? onStreamOpened;

  /// Called when connection transitions to [LiveUpdatesState.connected].
  /// Used by [SseManager] to trigger [SseSubscriptionRegistry.resubscribeAll].
  VoidCallback? onConnected;

  /// Called when connection transitions away from [LiveUpdatesState.connected].
  VoidCallback? onDisconnected;

  /// Called on each reconnect failure with the current attempt number.
  /// Used by app-level recovery to detect sustained disconnection earlier
  /// than waiting for [LiveUpdatesState.suspended].
  void Function(int attempt)? onReconnectFailed;

  // ══════════════════════════════════════════════════════════════════════════
  // Connect / Disconnect
  // ══════════════════════════════════════════════════════════════════════════

  /// Opens the SSE connection. Safe to call multiple times — if a connect
  /// is already in progress, subsequent calls await the existing attempt.
  Future<void> connect() async {
    if (_disposed) return;

    // E2E mock build: the USP bridge is mocked at the browser JS boundary and
    // the real SSE stream cannot establish. Treat the connection as online and
    // skip stream setup entirely, so the connecting/reconnecting/suspended
    // banner never renders and downstream UI reads "online". (P0-1)
    if (BuildConfig.e2eMock) {
      connectionState.value = LiveUpdatesState.connected;
      return;
    }

    // Lock: if connect is already in progress, await it and return.
    if (_connectInProgress != null) {
      logger.d('[SSE]: connect() already in progress — awaiting');
      await _connectInProgress!.future;
      return;
    }

    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _connectInProgress = Completer<void>();
    try {
      await _cancelExistingStream();
      _intentionalDisconnect = false;
      _streamEndHandled = false;
      connectionState.value = LiveUpdatesState.connecting;

      logger.d('[SSE]: Connecting...');

      final stream = _bridge.notifications();
      _sseSubscription = stream.listen(
        _onEvent,
        onError: _onError,
        onDone: _onDone,
      );
      _connectInProgress!.complete();

      // After the completer, so a listener that awaits `connect()` transitively
      // cannot deadlock on it, and after `listen` so anything it puts on the
      // stream is actually received.
      onStreamOpened?.call();
    } catch (e) {
      logger.w('[SSE]: Failed to open stream: $e');
      if (!_connectInProgress!.isCompleted) {
        _connectInProgress!.completeError(e);
      }
      _scheduleReconnect();
    } finally {
      _connectInProgress = null;
    }
  }

  /// Intentionally disconnects and stops reconnection attempts.
  Future<void> disconnect() async {
    _intentionalDisconnect = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _cancelExistingStream();
    _heartbeatWatchdog?.cancel();
    _heartbeatWatchdog = null;
    _reconnectAttempt = 0;

    if (connectionState.value == LiveUpdatesState.connected) {
      onDisconnected?.call();
    }
    connectionState.value = LiveUpdatesState.disconnected;
    logger.d('[SSE]: Disconnected (intentional)');
  }

  /// Attempts to reconnect from [LiveUpdatesState.suspended] or
  /// non-intentional [LiveUpdatesState.disconnected].
  ///
  /// Returns `true` if a reconnect attempt was started.
  Future<bool> tryReconnect() async {
    if (_disposed || _intentionalDisconnect) return false;
    final state = connectionState.value;
    if (state == LiveUpdatesState.connected ||
        state == LiveUpdatesState.connecting ||
        state == LiveUpdatesState.reconnecting) {
      return false;
    }
    logger.d('[SSE]: Manual reconnect requested (was: ${state.name})');
    _reconnectAttempt = 0;
    await connect();
    return true;
  }

  /// Releases all resources. Call on app shutdown / logout.
  void dispose() {
    _disposed = true;
    _intentionalDisconnect = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _sseSubscription?.cancel();
    _sseSubscription = null;
    _heartbeatWatchdog?.cancel();
    _heartbeatWatchdog = null;
    connectionState.dispose();
  }

  // ══════════════════════════════════════════════════════════════════════════
  // Event Handling
  // ══════════════════════════════════════════════════════════════════════════

  void _onEvent(SseEvent event) {
    // Skip debug events from UspBridgeClient internal diagnostics FIRST —
    // these are synthetic events emitted before the Fetch returns and must
    // NOT trigger a connected transition or subscription re-registration.
    // Skip synthetic _debug events — they are for development diagnostics only
    if (event.event == '_debug') return;

    // Reset heartbeat watchdog on real events only
    _resetHeartbeatWatchdog();

    // Transition to connected on first real event (heartbeat, notification)
    if (connectionState.value != LiveUpdatesState.connected) {
      connectionState.value = LiveUpdatesState.connected;
      _reconnectAttempt = 0;
      logger.d('[SSE]: Connected (event: ${event.event})');
      // Traffic is arriving, so whatever the last failure was, it is over. Cleared
      // here rather than on connect *attempt*: an attempt that is about to fail the
      // same way would otherwise blank the banner's reason mid-outage.
      _lastDisconnectCause = LiveUpdatesDisconnectCause.none;
      onConnected?.call();
    }

    // Forward to SseEventRouter via callback
    onEvent?.call(event);
  }

  void _onError(Object error) {
    logger.w('[SSE]: Stream error: $error');
    // #1577: record *why*, so the banner can tell "the device is offline" from "the
    // connection dropped". Only a typed `SseStreamException` can answer it — the
    // status used to be interpolated into a string error, which carries the same
    // number and no way to ask.
    _lastDisconnectCause = switch (error) {
      SseStreamException(:final isDeviceOffline) when isDeviceOffline =>
        LiveUpdatesDisconnectCause.deviceOffline,
      _ => LiveUpdatesDisconnectCause.transportFailure,
    };
    _handleStreamEnd();
  }

  void _onDone() {
    logger.d('[SSE]: Stream done (server closed connection)');
    // A clean close carries no status, so it says nothing about the device. Left as
    // whatever the last *error* recorded rather than overwritten with
    // `transportFailure`: Guardian closes every proxied stream at ~10 minutes, so
    // this is the routine path and clearing a real 400 here would lose the one
    // signal the banner has.
    _handleStreamEnd();
  }

  void _handleStreamEnd() {
    // Guard: _onError and _onDone can both fire for the same stream failure
    // (e.g. controller.addError() + controller.close() on 429). Only handle
    // the first call; subsequent calls for the same connection are no-ops.
    if (_streamEndHandled) return;
    _streamEndHandled = true;

    _heartbeatWatchdog?.cancel();
    _heartbeatWatchdog = null;

    if (connectionState.value == LiveUpdatesState.connected) {
      onDisconnected?.call();
    }

    if (!_intentionalDisconnect && !_disposed) {
      _scheduleReconnect();
    } else {
      connectionState.value = LiveUpdatesState.disconnected;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // Heartbeat Watchdog
  // ══════════════════════════════════════════════════════════════════════════

  void _resetHeartbeatWatchdog() {
    _heartbeatWatchdog?.cancel();

    final timeout = _heartbeatConfig.timeout;
    _heartbeatWatchdog = Timer(timeout, () {
      logger.w('[SSE]: Heartbeat timeout (${timeout.inSeconds}s) '
          '— connection may be stale');
      _sseSubscription?.cancel();
      _handleStreamEnd();
    });
  }

  // ══════════════════════════════════════════════════════════════════════════
  // Reconnection with Exponential Backoff
  // ══════════════════════════════════════════════════════════════════════════

  Duration get _nextBackoff {
    final exponent = _reconnectAttempt.clamp(0, 6);
    final delay = _initialBackoff * pow(2, exponent);
    return delay > _maxBackoff ? _maxBackoff : delay;
  }

  void _scheduleReconnect() {
    if (_disposed || _intentionalDisconnect) return;

    // Cancel any existing reconnect timer to prevent timer accumulation.
    _reconnectTimer?.cancel();
    _reconnectTimer = null;

    _reconnectAttempt++;
    onReconnectFailed?.call(_reconnectAttempt);

    // Callback may have triggered disconnect(); bail out if so.
    if (_disposed || _intentionalDisconnect) return;

    if (_reconnectAttempt > _maxRetries) {
      connectionState.value = LiveUpdatesState.suspended;
      logger.w('[SSE]: Max retries ($_maxRetries) reached — suspended. '
          'Call tryReconnect() or wait for lifecycle resume.');
      return;
    }

    connectionState.value = LiveUpdatesState.reconnecting;

    final delay = _nextBackoff;
    logger.d('[SSE]: Reconnecting in ${delay.inSeconds}s '
        '(attempt #$_reconnectAttempt/$_maxRetries)');

    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      if (!_disposed && !_intentionalDisconnect && _connectInProgress == null) {
        connect();
      }
    });
  }

  Future<void> _cancelExistingStream() async {
    await _sseSubscription?.cancel();
    _sseSubscription = null;
  }
}
