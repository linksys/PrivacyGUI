import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:privacy_gui/core/usp/models/core_subscription_state.dart';
import 'package:privacy_gui/core/usp/models/sse_connection_state.dart';
import 'package:privacy_gui/core/utils/logger.dart';

import 'sse_connection_manager.dart';
import 'sse_event_router.dart';
import 'sse_operation_strategy.dart';
import 'sse_subscription_registry.dart';
import 'sse_unload_handler.dart';
import 'usp_bridge_client.dart';
import 'usp_client.dart';

/// Facade that composes [SseConnectionManager], [SseSubscriptionRegistry],
/// and [SseEventRouter] into a single entry point.
///
/// This is the primary class that Riverpod providers interact with.
///
/// Usage:
/// ```dart
/// final manager = SseManager(usp: usp, bridge: bridge, strategy: strategy);
/// await manager.connect();
///
/// // Hold a subscription and hear it
/// final cleanup = await manager.subscribe(
///   subscriptionId: 'wifi-ssid-valuechange',
///   notifType: 'ValueChange',
///   referenceList: 'Device.WiFi.SSID.',
///   onNotification: (notification) { ... },
/// );
///
/// // Later: cleanup removes the handler and releases the hold; the router
/// // unregisters the id once its last holder has released it
/// await cleanup();
///
/// // Shutdown
/// await manager.dispose();
/// ```
class SseManager {
  final UspClient _usp;
  final UspBridgeClient _bridge;
  final SseOperationStrategy _strategy;
  final SseConnectionManager connection;
  final SseSubscriptionRegistry registry;
  final SseEventRouter router;
  final SseUnloadHandler _unloadHandler = SseUnloadHandler();

  List<SubscriptionDef> _coreSubscriptions = [];

  /// The core set's holder in the registry: one for the whole set, however
  /// often the orchestrator registers it, so registering it again holds
  /// nothing twice and a second registration in flight joins the first.
  final Object _coreHolder = Object();

  /// See [CoreSubscriptionState]. Set by [registerCoreSubscriptions] and put
  /// back to pending by [disconnect], so a later session cannot inherit it.
  final ValueNotifier<CoreSubscriptionState> coreSubscriptions =
      ValueNotifier(const CoreSubscriptionsPending());

  /// Delegate for proactive auth check on heartbeat. Set by provider layer
  /// to wire [UspAuthCoordinator.ensureAuth].
  Future<void> Function()? onHeartbeatAuth;

  /// The transport this manager talks over.
  ///
  /// Exposed for [SseOperationAwaiter]'s reconcile read (#1578), and exposed rather
  /// than passed to the awaiter separately on purpose: the awaiter already takes this
  /// manager, so a second constructor argument would be a second source for the same
  /// object and two sources can disagree. Nothing else should reach through here —
  /// the manager owns the stream, the registry and the router precisely so callers do
  /// not hand-roll their own.
  UspBridgeClient get bridge => _bridge;

  /// Extra listeners for the connected edge (#1578, #2049 item 7).
  ///
  /// The edge itself is already claimed by [_onSseConnected], which is where the
  /// local strategy puts its subscriptions back. So this is a *list* rather than
  /// a settable callback: two consumers must both get the edge, and a
  /// `set onConnected` would let the second silently replace the first.
  final List<void Function()> _connectedListeners = [];

  /// Registers [listener] for every subsequent connected edge, the first event
  /// on a stream that opened. Returns its remover.
  ///
  /// The connected edge, not the stream-open one: a stream counts as open as
  /// soon as it is listened to, before the HTTP response arrives. During an
  /// outage every reconnect attempt opens one, so a reconcile run there failed
  /// with `Failed to fetch` each time and none ran once the network was back.
  /// Fires after the registry's own connected work.
  VoidCallback addConnectedListener(void Function() listener) {
    _connectedListeners.add(listener);
    return () => _connectedListeners.remove(listener);
  }

  final List<void Function()> _intentionalDisconnectListeners = [];

  /// Registers [listener] for every [disconnect]: the end of the session's
  /// subscriptions, not the recovery wait's [disconnectKeepingSubscriptions].
  /// Returns its remover.
  ///
  /// For state that lives as long as the session's subscriptions but sits
  /// outside the registry (#2049). Under Remote Assistance the manager outlives
  /// the session, so a consumer cannot rely on being disposed with it. Fires
  /// after the registry has forgotten the subscriptions, so a listener that
  /// releases a hold sends nothing.
  VoidCallback addIntentionalDisconnectListener(void Function() listener) {
    _intentionalDisconnectListeners.add(listener);
    return () => _intentionalDisconnectListeners.remove(listener);
  }

  /// Delegate called on each reconnect failure with the attempt number.
  /// Set by provider layer to enable early recovery detection.
  set onReconnectFailed(void Function(int attempt)? callback) {
    connection.onReconnectFailed = callback;
  }

  SseManager({
    required UspClient usp,
    required UspBridgeClient bridge,
    required SseOperationStrategy strategy,
  })  : _usp = usp,
        _bridge = bridge,
        _strategy = strategy,
        connection = SseConnectionManager(
          bridge,
          heartbeatConfig: strategy.heartbeatConfig,
        ),
        registry = SseSubscriptionRegistry(strategy),
        router = SseEventRouter() {
    // Wire connection events to router
    connection.onEvent = router.routeEvent;

    // Wire heartbeat → proactive auth check (fire-and-forget)
    // Only if enabled by strategy (disabled in Remote mode)
    if (strategy.heartbeatConfig.authCheckEnabled) {
      router.onHeartbeat = () {
        final authCheck = onHeartbeatAuth;
        if (authCheck != null) {
          authCheck().catchError((e) {
            logger.w('[USP][SSE]: Heartbeat auth check error: $e');
          });
        }
      };
    }

    // On stream open: delegate to registry which uses strategy. Fires before any
    // event has arrived, which is the only point at which the remote strategy can
    // put its subscriptions back — see SseConnectionManager.onStreamOpened.
    connection.onStreamOpened = () {
      logger.d('[USP][SSE]: Stream opened');
      _onSseStreamOpened();
    };

    // On connect: delegate to registry which uses strategy
    connection.onConnected = () {
      logger.d('[USP][SSE]: Connected');
      _onSseConnected();
    };

    // On disconnect: delegate to registry which uses strategy
    connection.onDisconnected = () {
      logger.d('[USP][SSE]: Disconnected');
    };

    // Inject SSE delegate so codegen subscribe() routes through SSE
    _usp.onSseSubscribe = _handleSseSubscribe;

    // Force SSE reconnect after full re-login to ensure the new session's
    // subscription routing is active (prevents silent notification failure).
    // Skip in Remote mode where token cannot refresh.
    if (strategy.heartbeatConfig.authCheckEnabled) {
      _usp.onTokenRefreshed = () {
        logger.d('[USP][SSE]: Token refreshed (full re-login) '
            '— forcing SSE reconnect');
        connection.disconnect().then((_) => connection.connect());
      };
    }

    // Register browser unload handler to abort SSE on page refresh/close.
    // abortSse() is synchronous — critical because `beforeunload` does NOT
    // wait for async operations. disconnect() is best-effort async cleanup.
    _unloadHandler.onUnload = () {
      logger.d('[USP][SSE]: Page unload — aborting SSE');
      _bridge.abortSse();
      connection.disconnect();
    };
    _unloadHandler.register();
  }

  /// Holds a subscription and hears it, in one call: [onNotification] gets each
  /// notification of [notifType] on [referenceList] or under it
  /// ([SseNotification.isFor]).
  ///
  /// Heard by type and path, not by [subscriptionId], which is not a key to
  /// hear by (see [SseNotification.subscriptionId]). So an `OperationComplete`
  /// subscription hears nothing here: that notification carries no path
  /// ([SseNotification.path]). Use [hold] and match it yourself, as
  /// `SseOperationAwaiter` does by `command_key`.
  ///
  /// Returns the cleanup: it removes the handler and releases the hold
  /// ([hold]).
  Future<Future<void> Function()> subscribe({
    required String subscriptionId,
    required String notifType,
    required String referenceList,
    required SseNotificationHandler onNotification,
  }) async {
    final release = await hold(
      subscriptionId: subscriptionId,
      notifType: notifType,
      referenceList: referenceList,
    );
    final removeHandler = _addHandlerFor(
      notifType: notifType,
      referenceList: referenceList,
      onNotification: onNotification,
    );
    return () async {
      removeHandler();
      await release();
    };
  }

  /// Holds a subscription on the router, so it sends the notifications, without
  /// hearing them: for a caller that matches them itself, as the operation
  /// awaiter matches `OperationComplete` by `command_key`.
  ///
  /// Other holders of [subscriptionId] may share it; the router keeps it until
  /// the last one has released it ([SseSubscriptionRegistry]). Returns the
  /// release, which counts once however often it is called, and does nothing
  /// once the session has ended.
  Future<Future<void> Function()> hold({
    required String subscriptionId,
    required String notifType,
    required String referenceList,
  }) async {
    final holder = Object();
    await registry.hold([
      SubscriptionDef(
        subscriptionId: subscriptionId,
        notifType: notifType,
        referenceList: referenceList,
      ),
    ], holder: holder);
    return () => registry.release(subscriptionId, holder: holder);
  }

  VoidCallback _addHandlerFor({
    required String notifType,
    required String referenceList,
    required SseNotificationHandler onNotification,
  }) =>
      router.addWildcardHandler((notification) {
        if (notification.isFor(
          notifType: notifType,
          referenceList: referenceList,
        )) {
          onNotification(notification);
        }
      });

  /// Adds a handler that receives ALL notifications regardless of
  /// subscription_id. Useful for invalidation signals.
  ///
  /// Returns a [VoidCallback] that removes the handler.
  VoidCallback addWildcardHandler(SseNotificationHandler handler) {
    return router.addWildcardHandler(handler);
  }

  /// SSE delegate implementation injected into [UspClient]: the same hold and
  /// the same hearing as [subscribe], in the shape the delegate returns.
  Future<({void Function() removeHandler, Future<void> Function() unregister})>
      _handleSseSubscribe({
    required String subscriptionId,
    required String notifType,
    required String referenceList,
    required void Function() onNotification,
  }) async {
    final release = await hold(
      subscriptionId: subscriptionId,
      notifType: notifType,
      referenceList: referenceList,
    );
    final removeHandler = _addHandlerFor(
      notifType: notifType,
      referenceList: referenceList,
      onNotification: (_) => onNotification(),
    );
    return (removeHandler: removeHandler, unregister: release);
  }

  /// Sets the core subscriptions to register.
  ///
  /// Called by orchestrator. In Local mode, subscriptions may be auto-registered
  /// on SSE connect. In Remote mode, orchestrator explicitly calls
  /// [registerCoreSubscriptions].
  void setCoreSubscriptions(List<(String, String, String)> subscriptions) {
    _coreSubscriptions = subscriptions
        .map((s) => SubscriptionDef(
              subscriptionId: s.$1,
              notifType: s.$2,
              referenceList: s.$3,
            ))
        .toList();
  }

  /// Called when the SSE stream opens, before any event has arrived. Strategy
  /// decides behavior:
  /// - Local: no-op (the bridge heartbeats, so `connected` will arrive by itself)
  /// - Remote: re-register existing records after a recovery wait, when a
  ///   rebooted router may have lost them, and this is the earliest edge to
  ///   restore them. A routine reopen keeps them (#2049 item 4)
  Future<void> _onSseStreamOpened() async {
    await registry.onSseStreamOpened();
  }

  /// Called when SSE connects — first real event received. Strategy decides
  /// behavior:
  /// - Local: auto resubscribe existing records
  /// - Remote: no-op, and *not* because "the orchestrator controls" it, which is
  ///   what this comment used to say. It is a no-op because this edge is only
  ///   reachable once a subscription is already delivering, so there is nothing
  ///   left to restore; the remote reconnect work is in `_onSseStreamOpened`
  ///   above. Reading the old wording as "remote does nothing on connect" is how
  ///   a competing re-registration gets added back.
  Future<void> _onSseConnected() async {
    await registry.onSseConnected();
    // After the registry, per `addConnectedListener`'s contract. A copy of the
    // list, because a listener that removes itself while being notified would
    // otherwise mutate the list being iterated.
    for (final listener in [..._connectedListeners]) {
      listener();
    }
  }

  /// Registers core subscriptions.
  ///
  /// Called by orchestrator after domain providers are ready.
  /// Strategy handles the actual registration logic. A call while one is in
  /// flight joins it ([_coreHolder]).
  Future<void> registerCoreSubscriptions() async {
    if (_coreSubscriptions.isEmpty) {
      logger.d('[USP][SSE]: No core subscriptions to register');
      return;
    }

    try {
      await registry.hold(_coreSubscriptions, holder: _coreHolder);
      logger.d('[USP][SSE]: Registered ${registry.activeIds.length} '
          'core subscriptions');
    } finally {
      final active = registry.activeIds;
      final registered = _coreSubscriptions
          .where((s) => active.contains(s.subscriptionId))
          .length;
      coreSubscriptions.value = CoreSubscriptionsReady(
        registered: registered,
        failed: _coreSubscriptions.length - registered,
      );
    }
  }

  /// Starts the SSE connection.
  Future<void> connect() => connection.connect();

  /// Disconnects SSE (intentional, stops reconnection) and forgets every
  /// subscription. For paths that end the session's subscriptions: logout,
  /// bridge mode, a LAN IP change. A wait that expects the same session back
  /// uses [disconnectKeepingSubscriptions] instead.
  Future<void> disconnect() async {
    await connection.disconnect();
    await registry.onSseDisconnected(intentional: true);
    coreSubscriptions.value = const CoreSubscriptionsPending();
    for (final listener in [..._intentionalDisconnectListeners]) {
      listener();
    }
  }

  /// Closes the stream and blocks auto-reconnect like [disconnect], but keeps
  /// the subscription records, so the next [connect] puts back everything that
  /// was live — the core set, and what package widgets, the codegen delegate
  /// and the operation awaiter registered on their own, which only this
  /// registry knows about. The restore is the strategy's normal reconnect edge
  /// (remote on stream-open, local on the first heartbeat).
  ///
  /// For the recovery wait (a reboot, a dropped link): calling [disconnect]
  /// there is what left the dashboard frozen after the router came back.
  /// See [SseConnectionManager.recordDeviceOffline].
  void recordDeviceOffline() => connection.recordDeviceOffline();

  Future<void> disconnectKeepingSubscriptions() async {
    await connection.disconnect();
    await registry.onSseDisconnected(intentional: false);
  }

  /// Attempts to reconnect from suspended/disconnected state.
  /// Returns `true` if a reconnect attempt was started.
  Future<bool> tryReconnect() => connection.tryReconnect();

  /// Whether the SSE connection is currently active.
  bool get isConnected =>
      connection.connectionState.value == SseConnectionState.connected;

  /// Clean shutdown: disconnect SSE, unregister all subscriptions, dispose.
  Future<void> dispose() async {
    _unloadHandler.unregister();
    _usp.onSseSubscribe = null;
    _usp.onTokenRefreshed = null;
    router.onHeartbeat = null;
    onHeartbeatAuth = null;
    // Synchronous abort first — critical for hot restart where async may not complete.
    _bridge.abortSse();
    await connection.disconnect();
    await registry.unregisterAll();
    _strategy.dispose();
    router.dispose();
    connection.dispose();
    coreSubscriptions.dispose();
  }
}
