import 'package:privacy_gui/core/usp/models/sse_subscription_record.dart';

/// Configuration for auth failure handling on 401 responses.
class AuthBehavior {
  /// Whether to attempt reauth and retry on 401.
  final bool shouldRetryOnFailure;

  const AuthBehavior._({required this.shouldRetryOnFailure});

  /// Local mode: attempt WASM reauth and retry once.
  static const local = AuthBehavior._(shouldRetryOnFailure: true);

  /// Remote mode: no retry (temporaryAccessToken cannot refresh).
  static const remote = AuthBehavior._(shouldRetryOnFailure: false);
}

/// Configuration for SSE heartbeat monitoring.
///
/// Every mode runs the watchdog. Both backends heartbeat on a fixed schedule
/// whether or not anything is subscribed, so a stream that stays silent for
/// longer than [timeout] is dead, and `SseConnectionManager` closes it and
/// reopens it through its normal reconnect path.
class HeartbeatConfig {
  /// How long the stream may go without an event before it is declared dead:
  /// the backend's heartbeat interval plus a 15-second grace.
  final Duration timeout;

  /// Whether each heartbeat also triggers the proactive token refresh.
  final bool authCheckEnabled;

  const HeartbeatConfig({
    required this.timeout,
    required this.authCheckEnabled,
  });

  static const local = HeartbeatConfig(
    timeout: Duration(seconds: 45), // 30s bridge interval + 15s grace
    authCheckEnabled: true,
  );

  /// Guardian's RA stream: a `heartbeat` every 20 s, plus the same 15-second
  /// grace as [local] (#1577).
  ///
  /// Guardian confirmed the 20 s on 2026-10-30 (CLOUD_GUARDIANS#205). QA and
  /// prod both set it (`L2_GUARDIAN_SSE_HEARTBEAT`), and the service refuses to
  /// start with an interval that is zero, negative or not shorter than its
  /// 10-minute stream timeout, so no running instance can be without one. The
  /// schedule is per pod rather than per connection, so the first `heartbeat`
  /// can come up to 20 s after connect, which still fits inside 35 s.
  ///
  /// Until then this watchdog was off. The 20 s was only in the spec, and QA
  /// had been seen sending it once, for 40 s. Against a stream that never
  /// heartbeats, a 35-second watchdog would declare it dead every 35 seconds.
  ///
  /// `authCheckEnabled` is false: the heartbeat auth check refreshes a WASM
  /// session token, and a Guardian `temporaryAccessToken` cannot be refreshed.
  static const remote = HeartbeatConfig(
    timeout: Duration(seconds: 35),
    authCheckEnabled: false,
  );
}

/// Subscription definition for registration.
class SubscriptionDef {
  final String subscriptionId;
  final String notifType;
  final String referenceList;

  const SubscriptionDef({
    required this.subscriptionId,
    required this.notifType,
    required this.referenceList,
  });
}

/// Strategy interface for SSE operations.
///
/// Abstracts the differences between local (usp-bridge) and remote (Guardian)
/// SSE subscription management.
abstract class SseOperationStrategy {
  /// Configuration for heartbeat monitoring.
  HeartbeatConfig get heartbeatConfig;

  /// Registers subscriptions on the backend.
  ///
  /// Local: Direct register (bridge is idempotent).
  /// Remote: Unregister first → delay → register (to avoid ID conflicts).
  Future<List<SseSubscriptionRecord>> registerSubscriptions(
    List<SubscriptionDef> subscriptions,
  );

  /// Unregisters subscriptions from the backend.
  Future<void> unregisterSubscriptions(List<String> subscriptionIds);

  /// Called when the SSE **stream is opened**, before any event has arrived.
  ///
  /// Local: no-op. The bridge sends a heartbeat every 30s whether or not
  /// anything is subscribed, so a reopened local stream always produces an event
  /// and always reaches [SseConnectionState.connected] — which is where local
  /// does its resubscribe, in [onSseConnected].
  ///
  /// Remote: re-register the existing subscriptions, but only when the stream
  /// reopens after a recovery wait (#2049 item 4). Guardian keeps a session's
  /// subscriptions on the router across a routine reopen (measured on QA), so
  /// only a reboot or a dropped link can have lost them, and this is the
  /// earliest edge that can put them back. Every reopen walks again until one
  /// walk registered every record (#2063 review W1).
  ///
  /// Why not [onSseConnected]: `connected` is inferred from traffic.
  /// `SseConnectionManager._onEvent` promotes the state on the first non-`_debug`
  /// event. When #1497 first hung the re-registration off that edge, Guardian
  /// sent no heartbeats. So a reopened stream with no subscriptions produced no
  /// events, never reached `connected`, and the hook never ran. After Guardian's
  /// ~10-minute close the dashboard silently stopped updating for the rest of
  /// the session.
  ///
  /// Guardian now heartbeats every 20 s (#1577), so the edge does arrive, but
  /// only seconds after the open, while the walk started here is still
  /// unregistering and registering. A second walk from there would only
  /// unregister and re-register subscriptions this one has just put back.
  Future<void> onSseStreamOpened(List<SseSubscriptionRecord> existingRecords);

  /// Called when SSE connection is established — that is, when the first real
  /// event has arrived and the state became [SseConnectionState.connected].
  ///
  /// Local: Auto resubscribe existing subscriptions (idempotent). Reachable on
  /// every reconnect, because heartbeats arrive regardless of subscriptions.
  ///
  /// Remote: **no-op, deliberately**. [onSseStreamOpened] has already started
  /// putting the subscriptions back by the time any event can arrive, so
  /// re-registering them here would unsubscribe and re-subscribe ids that are
  /// about to deliver, or already are.
  ///
  /// Both are no-ops on the first connect, where there is nothing registered yet
  /// and the orchestrator is registering.
  Future<void> onSseConnected(List<SseSubscriptionRecord> existingRecords);

  /// Called when SSE disconnects (intentional or not).
  ///
  /// Local: No-op (bridge handles cleanup).
  /// Remote: on an intentional disconnect, removes the session's subscriptions
  /// from Guardian and completes when they have answered (bounded), because
  /// `logout()` ends the session, and revokes the token, right after (#2049).
  /// An unintentional one is the recovery wait, after which the next reopen
  /// re-registers.
  Future<void> onSseDisconnected({required bool intentional});

  /// Disposes resources.
  void dispose();
}
