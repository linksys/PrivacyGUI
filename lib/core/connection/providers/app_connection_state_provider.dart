import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/services/recovery_probe_service.dart';
import 'package:privacy_gui/core/connection/models/probe_result.dart';
import 'package:privacy_gui/core/mode/app_mode_profile.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/models/sse_connection_state.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/framework/mode/recovery_plan.dart';
import 'package:privacy_gui/framework/mode/session_end.dart';
import 'package:privacy_gui/providers/auth/auth_provider.dart';

/// The recovery probe, wired to this mode's answers.
///
/// Since #1323 this resolves nothing itself. The old body read the bridge, the
/// auth coordinator and the fingerprint store and handed all three to the
/// service — which is what forced the `bridge!`: the provider is not autoDispose,
/// so it was built once while a session existed and re-read after one ended,
/// where `uspBridgeClientProvider` is legitimately null. The strategies resolve
/// what they need, when they need it, through the forwarded [Ref].
final recoveryProbeServiceProvider = Provider<RecoveryProbeService>((ref) {
  final profile = ref.watch(appModeProfileProvider);
  return RecoveryProbeService(
    ref: ref,
    transport: profile.transport,
    credential: profile.credential,
  );
});

final appConnectionStateProvider =
    NotifierProvider<AppConnectionStateNotifier, AppConnectionState>(
  AppConnectionStateNotifier.new,
);

class AppConnectionStateNotifier extends Notifier<AppConnectionState> {
  // Trigger recovery after 2 failures (~3-5s) instead of waiting for all 5
  // retries to exhaust (~6 min with 504 timeouts on each attempt).
  static const _reconnectFailureThreshold = 2;

  Timer? _probeTimer;
  Timer? _cooldownTimer;
  bool _sseSuspended = false;
  RecoveryContext? _recoveryContext;
  RecoveryPlan? _recoveryPlan;
  ProbeResult? _lastProbeResult;
  int _consecutiveFailures = 0;

  /// The client [UspClient.onDeviceOffline] was attached to, so dispose can
  /// detach it.
  UspClient? _deviceOfflineSource;

  /// The session exit this notifier has *decided on* and is waiting for the page
  /// layer to carry out. See [takePendingSessionExit].
  EndCause? _pendingSessionExit;

  /// Number of consecutive `unreachable` probe results in the current waiting
  /// session. Resets when probe recovers or the notifier leaves the waiting
  /// state. Surfaced for UIs that want to switch from "please wait" to
  /// "please confirm WiFi" copy after sustained unreachability.
  int get consecutiveFailures => _consecutiveFailures;

  /// Most recent [ProbeResult] from the recovery probe loop, or `null` if
  /// no probe has run since the last reset.
  ProbeResult? get lastProbeResult => _lastProbeResult;

  /// The current recovery context, or `null` if not in recovery.
  RecoveryContext? get recoveryContext => _recoveryContext;

  /// Read-and-clear the session exit this notifier has decided on, if any.
  ///
  /// **This is how `lib/core/` stops ending the user's session itself.** All three
  /// of this file's exits — the manual one, a router that came back
  /// factory-reset, a router that came back with a different serial — used to
  /// finish with a bare `ref.read(authProvider.notifier).logout()`, which put the
  /// decision to sign a person out, the RA-teardown-by-cause that
  /// `SessionStrategy.end` owns, and the navigation that follows from it, inside a
  /// provider under `lib/core/`. Now each one sets the state and the cause and
  /// stops; `endSessionIfCoreReportedOne` in
  /// `lib/components/session/session_exit_sink.dart` is the single consumer and the
  /// only place that calls `logout()`. Pinned by
  /// `session_teardown_call_sites_test.dart`.
  ///
  /// **Not the four-variant `RecoveryOutcome` #1323 sketched**, because three of
  /// those variants already exist. "Recovered" and "still waiting" are
  /// [AppConnectionState.authenticated] and
  /// [AppConnectionState.waitingForRecovery] — values this notifier's own state
  /// already publishes to the same listener that would read the sealed type. Only
  /// "must end the session" carried information nothing else did, and its whole
  /// payload is the [EndCause] `AuthNotifier.logout` takes. A sealed hierarchy
  /// with one live variant would have been ceremony around this field, and the
  /// other three would have been a second spelling of the state — two sources for
  /// one fact, which is the defect the epic spent nine phases removing.
  ///
  /// **One-shot, and that is correctness rather than tidiness.**
  /// [AppConnectionState.loggedOut] is reachable two ways: this notifier deciding
  /// the session is over, and [build]'s `authProvider` listener observing that it
  /// already *is* over — a logout someone else initiated. Only the first sets the
  /// field, so a consumer keying off the state transition alone would call
  /// `logout()` a second time on the path where auth had just finished one.
  ///
  /// **Three clear sites, and the read is only one of them.** Clearing on read
  /// says nothing about a cause that is never read: it is also cleared in
  /// [enterWaiting] and in the signed-out arm of [build]'s `authProvider`
  /// listener, so a cause the consumer missed cannot be replayed onto an
  /// unrelated later logout or carried across a re-login into the next session.
  /// What keeps a missed report merely late rather than lost is on the consumer
  /// side: `listenForCoreSessionExit` reads once on wiring, before it starts
  /// listening.
  ///
  /// The *other* arm of that listener — the one that promotes a `loggedOut` state
  /// back to `authenticated` — deliberately does neither: a pending cause makes it
  /// return untouched. The state it keys on is the intermediate one this design
  /// introduced, so an arm meant to un-stick a re-login is also the arm that can
  /// quietly un-decide a live report; clearing there would only have guarded against a
  /// stale cause surviving a re-login, which the signed-out arm already prevents on the
  /// way past. Recorded with its mutants in §12 of
  /// `doc/mode_strategy/mode_strategy_guide.md`.
  EndCause? takePendingSessionExit() {
    final cause = _pendingSessionExit;
    _pendingSessionExit = null;
    return cause;
  }

  @override
  AppConnectionState build() {
    final sseManager = ref.read(sseManagerProvider);
    sseManager?.onReconnectFailed = _onSseReconnectFailed;

    // Listened, not read once: a Remote Assistance build has no client until
    // the session activates, and this notifier can be built before that.
    ref.listen<UspClient?>(uspClientProvider, (_, client) {
      _detachDeviceOffline();
      client?.onDeviceOffline = _onDeviceOffline;
      _deviceOfflineSource = client;
    }, fireImmediately: true);

    ref.listen(sseConnectionStateProvider, (_, next) {
      final sseState = next.valueOrNull;
      _sseSuspended = sseState == SseConnectionState.suspended;
    });

    ref.listen(authProvider, (_, next) {
      if (next.isLoading) return;
      final isLoggedIn = next.value?.isLoggedIn ?? false;
      if (!isLoggedIn) {
        _probeTimer?.cancel();
        _probeTimer = null;
        _cooldownTimer?.cancel();
        _cooldownTimer = null;
        // Before the state assignment, and for the opposite reason the exits
        // below set it before theirs. The session is *already* over here — auth
        // ended it — so whatever this notifier had decided is moot, and a
        // consumer that took a cause on this transition would ask for a second
        // teardown of a session nobody holds. Clearing here is also the half that
        // stops a stale cause outliving its session: a report made with no
        // consumer mounted is consumed by the next one to appear (see
        // `listenForCoreSessionExit`), but if auth signs out first there is no
        // longer anything to consume, and carrying it forward would replay
        // `EndCause.sessionLost` onto an unrelated later logout.
        _pendingSessionExit = null;
        state = AppConnectionState.loggedOut;
      } else if (state == AppConnectionState.loggedOut) {
        // A live report outranks this promotion, and this is the one arm where
        // the two can meet. `loggedOut` plus auth still holding a session is the
        // intermediate state: the core has decided the session is over and is
        // waiting for the page layer to carry it out. The next non-loading
        // emission from auth is then not necessarily a re-login — a password-hint
        // refresh is one — so promoting here would consume the report on auth's
        // behalf and leave the person signed in to a session the core had given
        // up on, with nothing left to re-report it. Returning leaves both halves
        // intact for the next consumer to mount; see `takePendingSessionExit`.
        //
        // A *genuine* re-login cannot reach here with a cause pending, because
        // the logout that preceded it ran the arm above, which clears the field
        // unconditionally. That is why this needs no "was logged in" tracking.
        if (_pendingSessionExit != null) return;

        // Re-login within the same session (no page reload). The app uses a
        // single app-lifetime ProviderContainer, so build() — which seeds the
        // initial `authenticated` — does not re-run on re-login, and this
        // provider is never invalidated. Without restoring `authenticated`
        // here the state stays stuck at `loggedOut`, and every dashboard
        // polling notifier (traffic analysis, system monitor) that gates its
        // timer on `== authenticated` silently stops — the Network Health and
        // Traffic Monitor surfaces show no data until a full page reload.
        //
        // Only transition out of `loggedOut`; never override
        // `waitingForRecovery`, which owns its own exit path via _runProbe().
        state = AppConnectionState.authenticated;
      }
    });

    ref.onDispose(() {
      _probeTimer?.cancel();
      _cooldownTimer?.cancel();
      sseManager?.onReconnectFailed = null;
      _detachDeviceOffline();
    });

    return AppConnectionState.authenticated;
  }

  /// Stop, close SSE (keeping its subscriptions) and start probing — unless this mode has nothing to
  /// recover from.
  ///
  /// Returns whether the app is now (or already was) waiting. `false` means the
  /// disruption does not interrupt *this* mode's path to the router, so there is
  /// no waiting state, no probe loop, and callers must not show a waiting
  /// surface: `showRecoveryDialog` would otherwise open a spinner that nothing
  /// ever pops, because the state it waits for a transition *into* is the state
  /// the app is already in.
  ///
  /// The one case that measures this way today is Remote Assistance plus
  /// `operationalWifiChange` — see `RemoteProximityStrategy.planFor`. Locally
  /// every trigger returns true, which is why this is a widened return type
  /// rather than a behaviour change.
  bool enterWaiting({required RecoveryContext context}) {
    if (state == AppConnectionState.waitingForRecovery) return true;

    final plan =
        ref.read(appModeProfileProvider).proximity.planFor(context.trigger);
    if (!plan.needsRecovery) {
      logger.i('[Connection] ${context.trigger} does not interrupt this '
          'mode\'s path to the router — not entering recovery');
      return false;
    }

    logger.i('[Connection] Entering waitingForRecovery '
        '(trigger: ${context.trigger}, cooldown: ${context.cooldown}, '
        'healthOnly: ${context.healthOnly}, plan: $plan)');

    _recoveryContext = context;
    _recoveryPlan = plan;
    _consecutiveFailures = 0;
    _lastProbeResult = null;
    // Cleared alongside the rest of the per-wait bookkeeping. A pending exit that
    // nobody consumed belongs to a wait that is over; carrying it into this one
    // would let a stale cause be taken on the next transition to `loggedOut`.
    _pendingSessionExit = null;
    state = AppConnectionState.waitingForRecovery;

    // Close SSE immediately, but keep the subscription records: this wait
    // expects the same session back, and the `connect()` on recovery restores
    // only what the registry still holds. `disconnect()` forgets them, which
    // after a reboot left the dashboard subscribed to nothing.
    ref.read(sseManagerProvider)?.disconnectKeepingSubscriptions();

    // Start probe loop after cooldown
    if (context.cooldown == Duration.zero) {
      _startProbeLoop();
    } else {
      _cooldownTimer = Timer(context.cooldown, _startProbeLoop);
    }

    return true;
  }

  void _onSseReconnectFailed(int attempt) {
    if (attempt >= _reconnectFailureThreshold &&
        state == AppConnectionState.authenticated) {
      logger.i('[Connection] SSE reconnect failed $attempt times '
          '— auto-entering recovery');
      enterWaiting(context: RecoveryContext.natural);
    }
  }

  /// A request was answered that the router itself is offline (#2049): wait
  /// for it, as when the notification stream gives up. The stream would only
  /// notice at its scheduled close, up to 10 minutes later, because the proxy
  /// keeps sending heartbeats while the router is gone.
  void _onDeviceOffline() {
    if (state != AppConnectionState.authenticated) return;
    logger.i('[Connection] The proxy says the router is offline '
        '— entering recovery');
    // Before the wait closes the stream, so the banner and the chip read the
    // cause as "Router offline" rather than a dropped connection.
    ref.read(sseManagerProvider)?.recordDeviceOffline();
    enterWaiting(context: RecoveryContext.natural);
  }

  /// Takes [_onDeviceOffline] off the client it was attached to, unless
  /// something else has replaced it there since.
  void _detachDeviceOffline() {
    final source = _deviceOfflineSource;
    if (source != null && source.onDeviceOffline == _onDeviceOffline) {
      source.onDeviceOffline = null;
    }
    _deviceOfflineSource = null;
  }

  void reportConnectivityFailure() {
    if (state != AppConnectionState.authenticated) return;
    if (!_sseSuspended) return;

    logger.i('[Connection] Natural trigger: SSE suspended + polling failure');
    enterWaiting(context: RecoveryContext.natural);
  }

  /// Give up on recovery: stop probing and report that the session is over.
  ///
  /// Does not sign the user out — it reports, via [takePendingSessionExit], and
  /// the page layer acts. The `logout()` that used to be this method's last line
  /// is the one `lib/core/` is no longer allowed to make.
  ///
  /// [EndCause.userRequested] rather than the [EndCause.sessionLost] that bare
  /// `logout()` defaulted to. Not a behaviour change: the only caller is
  /// `ReturnToLoginAction`, which only `LocalSurface.sessionExitAction()` returns,
  /// and `LocalSessionStrategy.end` is an empty body that ignores the cause. What
  /// it buys is that the one exit here a person actually asked for now says so, so
  /// if this ever does become reachable from a Remote surface it releases the
  /// Guardian session instead of leaving it open — which retires the asymmetry
  /// `EndSessionAction` used to cite for calling `logout(cause:)` directly. Its
  /// comment records what is left of that reason.
  void exitToLogout() {
    _probeTimer?.cancel();
    _probeTimer = null;
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    _recoveryContext = null;
    _recoveryPlan = null;
    _consecutiveFailures = 0;
    _lastProbeResult = null;
    // Before the state assignment, not after. Riverpod notifies listeners
    // synchronously from `state =`, so the consumer runs inside that line and has
    // to find the cause already there — the same ordering the two probe exits
    // below rely on.
    _pendingSessionExit = EndCause.userRequested;
    state = AppConnectionState.loggedOut;
    logger.i('[Connection] Manual exit to loggedOut (userRequested)');
  }

  /// Force an immediate probe attempt regardless of the periodic timer.
  /// Used by recovery dialogs that surface a manual "Retry now" affordance —
  /// e.g. when the user's device may have switched to a different WiFi during
  /// router reboot and they have just reconnected.
  Future<void> retryNow() async {
    if (state != AppConnectionState.waitingForRecovery) return;
    logger.i('[Connection] retryNow() — manual probe trigger');
    await _runProbe();
  }

  /// Ends the cooldown now and starts the probe loop, for a caller that knows
  /// better than a fixed cooldown when the router is worth probing.
  ///
  /// A Wi-Fi save enters recovery when it starts, so there is one waiting state
  /// and one dialog for the whole save — but FW 2.0.2 keeps answering for the
  /// first ~38 s of the reload, so probing then would "recover" before anything
  /// had restarted. The save holds the probe off with a long cooldown and calls
  /// this once its own write has settled. Recovery then ends through the probe
  /// loop as for every other trigger. A no-op when not waiting.
  void startProbingNow() {
    if (state != AppConnectionState.waitingForRecovery) return;
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    _startProbeLoop();
  }

  /// Starts the cooldown over, from now, for a caller that learns when the
  /// router goes down only after it has entered recovery.
  ///
  /// A whole-network reboot or reset (#1777) enters recovery once the command
  /// is accepted, with a cooldown that is only a ceiling: the controller acts
  /// on its agents first and goes down last, so the countdown cannot start at
  /// the reply. When the network status says the controller is going down,
  /// this replaces the ceiling with the usual countdown. A no-op when not
  /// waiting, or once the probe loop has started.
  void restartCooldown(Duration cooldown) {
    if (state != AppConnectionState.waitingForRecovery) return;
    if (!(_cooldownTimer?.isActive ?? false)) return;
    _cooldownTimer!.cancel();
    _cooldownTimer = Timer(cooldown, _startProbeLoop);
  }

  /// Leaves recovery with the session intact, for a caller that learns the
  /// router is not going down after all.
  ///
  /// A whole-network reboot or reset (#1777) enters recovery once the command
  /// is accepted, before the controller's turn. When the network status then
  /// reads `Failed`, or is still running at the caller's limit, the controller
  /// has not gone down, and probing would end the wait the wrong way: a factory
  /// reset's recovery reads a router that answers as one that was reset, and
  /// ends the session. This ends it as a recovered one does instead — back to
  /// `authenticated`, with the event stream reconnected. A no-op when not
  /// waiting.
  void leaveWaiting() {
    if (state != AppConnectionState.waitingForRecovery) return;
    _probeTimer?.cancel();
    _probeTimer = null;
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    _recoveryContext = null;
    _recoveryPlan = null;
    _consecutiveFailures = 0;
    _lastProbeResult = null;
    state = AppConnectionState.authenticated;
    logger.i('[Connection] Left waiting — the router did not go down');
    ref.read(sseManagerProvider)?.connect();
  }

  void _startProbeLoop() {
    _probeTimer?.cancel();
    _runProbe();
    // Cadence comes from the plan, not from a constant here: locally it is the
    // same 10 seconds this line used to hard-code; remotely the probe crosses a
    // cloud proxy and polls at the same 30 seconds the Guardian session poll
    // already uses. See `RemoteProximityStrategy`.
    final interval =
        _recoveryPlan?.probeInterval ?? const Duration(seconds: 10);
    _probeTimer = Timer.periodic(interval, (_) => _runProbe());
  }

  Future<void> _runProbe() async {
    if (state != AppConnectionState.waitingForRecovery) {
      _probeTimer?.cancel();
      return;
    }

    final probeService = ref.read(recoveryProbeServiceProvider);
    final result = await probeService.probe(
      healthOnly: _recoveryContext?.healthOnly ?? false,
    );
    _lastProbeResult = result;

    switch (result) {
      case ProbeResult.unreachable:
        _consecutiveFailures++;
        break;
      case ProbeResult.recovered:
        _consecutiveFailures = 0;
        _probeTimer?.cancel();
        _probeTimer = null;
        final trigger = _recoveryContext?.trigger;
        _recoveryContext = null;
        _recoveryPlan = null;
        if (trigger == RecoveryTrigger.operationalFactoryReset) {
          logger.i('[Connection] Recovered (factoryReset) — session is over');
          // [EndCause.sessionLost], which is what the bare `logout()` here
          // defaulted to, and it is the right reading rather than the
          // conservative one: a router that came back factory-reset has already
          // discarded whatever authorised this session, so asking Guardian to
          // close it politely would be a call against a device that no longer
          // recognises the token.
          _pendingSessionExit = EndCause.sessionLost;
          state = AppConnectionState.loggedOut;
        } else {
          state = AppConnectionState.authenticated;
          logger.i('[Connection] Recovered — reconnecting SSE');
          ref.read(sseManagerProvider)?.connect();
        }
        break;
      case ProbeResult.serialMismatch:
        _recoveryContext = null;
        _recoveryPlan = null;
        _probeTimer?.cancel();
        _probeTimer = null;
        logger.w('[Connection] Serial mismatch — session is over');
        // Same cause and the same reason as the factory-reset arm above: the
        // device that answered is not the one this session was opened against.
        _pendingSessionExit = EndCause.sessionLost;
        state = AppConnectionState.loggedOut;
        break;
    }
  }
}
