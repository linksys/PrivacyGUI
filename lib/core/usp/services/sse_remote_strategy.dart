import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/core/usp/models/sse_subscription_record.dart';

import 'sse_operation_strategy.dart';
import 'usp_bridge_client.dart';

/// Remote SSE strategy for Guardian proxy.
///
/// Characteristics:
/// - Guardian does NOT allow duplicate subscription IDs (causes conflict)
/// - Must unregister every id before registering any (all at once, then all at
///   once — see [registerSubscriptions])
/// - Re-registers existing subscriptions only when the stream reopens after a
///   recovery wait; a routine reopen leaves them alone, and the first connect
///   is the orchestrator's (see [onSseStreamOpened])
/// - Heartbeat watchdog at 35 s: Guardian heartbeats every 20 s (#1577)
/// - No auth check (temporaryAccessToken cannot refresh)
/// - Uses 'remote-' prefix for subscription IDs to avoid collision with Local
class RemoteSseStrategy implements SseOperationStrategy {
  final UspBridgeClient _bridge;

  /// Prefix for remote subscription IDs to avoid collision with Local mode.
  static const _idPrefix = 'remote-';

  /// Delay between the unregister batch and the register batch, to let
  /// Guardian settle the removals before the same ids are added back.
  static const _unregisterDelay = Duration(milliseconds: 100);

  /// Whether a reconnect re-registration walk is currently running.
  ///
  /// The sibling path, the core set's registration, joins one in flight
  /// through the registry instead (#1887) — see [onSseStreamOpened] for why
  /// this walk needs its own guard.
  bool _reRegistrationInProgress = false;

  /// Whether a stream open is a reopen after a recovery wait, the one whose
  /// subscriptions may be gone (#2049 item 4).
  ///
  /// Set by the unintentional disconnect, which only the recovery wait reports
  /// (`SseManager.disconnectKeepingSubscriptions`). Every open re-registers
  /// while it is set, and the first walk that registers every record clears
  /// it; so does a logout. A router that rebooted has dropped the
  /// subscriptions, and this is what restores the dashboard after a reboot.
  ///
  /// Not a stream that delivers, which is what cleared it first (#2063 review
  /// W1): Guardian's `connected` event and heartbeats are its own, so they
  /// arrive whether or not the router took the re-registration.
  bool _restoreOnNextOpen = false;

  /// How many recovery waits this session has had. A walk that started before
  /// the latest one cannot end the restore that one asks for.
  int _recoveryWaits = 0;

  RemoteSseStrategy(this._bridge);

  String _toRemoteId(String id) => '$_idPrefix$id';
  bool _isRemoteId(String id) => id.startsWith(_idPrefix);

  @override
  HeartbeatConfig get heartbeatConfig => HeartbeatConfig.remote;

  /// Registers [subscriptions] in two batches: every unregister at once, then
  /// every register at once.
  ///
  /// Batched because Guardian answers each of these in 1–5 s. Measured on QA,
  /// 2026-10-02, with the seven core subscriptions: one after another
  /// (unregister, 100 ms, register, 50 ms) took **32.1 s**; seven unregisters in
  /// parallel 3.1–5.7 s and seven registers in parallel **2.9 s**, every request
  /// 200, no 503, and the parallel-registered subscriptions delivered notifies
  /// at the same rate as the serial ones. The serial walk was the larger half of
  /// the minute an RA agent waited behind the "setting up live updates" dialog.
  ///
  /// The 503 the first-connect ordering guards against belongs to the on-router
  /// bridge's single-threaded backend, which [LocalSseStrategy] still talks to
  /// one request at a time. Guardian is not that backend.
  ///
  /// The unregister batch is still mandatory, and still comes **first and
  /// whole**: Guardian rejects a duplicate id, so no register may go out while
  /// its own id's unregister is still in flight. An unregister that fails is
  /// ignored — the id is usually simply absent — and a register that fails costs
  /// only its own subscription. Records come back in the order asked for, so
  /// the registry reads the same whichever answer arrived first.
  @override
  Future<List<SseSubscriptionRecord>> registerSubscriptions(
    List<SubscriptionDef> subscriptions,
  ) async {
    logger.d('[SSE]: Registering ${subscriptions.length} subscriptions '
        '(${subscriptions.map((s) => s.subscriptionId).join(', ')})');

    await Future.wait([
      for (final sub in subscriptions) _unregisterIgnoringAbsence(sub),
    ]);
    await Future.delayed(_unregisterDelay);

    final registered = await Future.wait([
      for (final sub in subscriptions) _register(sub),
    ]);
    final records = registered.whereType<SseSubscriptionRecord>().toList();

    logger.d(
        '[SSE]: Registered ${records.length}/${subscriptions.length} subscriptions');
    return records;
  }

  /// One unregister, ignoring any failure: the id is usually just absent.
  ///
  /// An `async` body with a `try`, not a `.then(onError:)` on the call, so a
  /// synchronous throw from the bridge is caught too — the batch must not fail
  /// on one id's absence.
  Future<void> _unregisterIgnoringAbsence(SubscriptionDef sub) async {
    try {
      await _bridge.unsubscribe(
          subscriptionId: _toRemoteId(sub.subscriptionId));
    } catch (_) {
      // Ignore — subscription may not exist
    }
  }

  /// One register, or null if Guardian refused it.
  Future<SseSubscriptionRecord?> _register(SubscriptionDef sub) async {
    final remoteId = _toRemoteId(sub.subscriptionId);
    try {
      await _bridge.subscribe(
        subscriptionId: remoteId,
        path: sub.referenceList,
        notifType: _notifTypeToInt(sub.notifType),
      );
      // Record uses original ID (transparent to Registry/Manager)
      return SseSubscriptionRecord(
        subscriptionId: sub.subscriptionId,
        notifType: sub.notifType,
        referenceList: sub.referenceList,
        createdAt: DateTime.now(),
      );
    } catch (e) {
      logger.w('[SSE]: Failed to register ${sub.subscriptionId} '
          '(as $remoteId): $e');
      return null;
    }
  }

  /// A 401 here is thrown and swallowed below. The callers are the last
  /// holder's release of one id and `SseManager.dispose`'s `unregisterAll()`,
  /// and both ignore the failure. Logout itself does not reach this: its
  /// `disconnect()` forgets every subscription, so a release that arrives later
  /// sends nothing (#1887).
  ///
  /// What the 401 means is `SessionAuthGate`'s (#1666), with no opt-out of its
  /// own. A release that arrives after `session.end()` has spent the credential
  /// runs in a session `logout()` has already ended. A Remote Assistance
  /// re-activation's dispose runs on the old bridge, whose ticket the new
  /// session has superseded. The gate ignores both, which is what the
  /// `teardown:` flag used to do (721939aa8). A release in a live session
  /// reports its 401 like any other request.
  @override
  Future<void> unregisterSubscriptions(List<String> subscriptionIds) async {
    for (final id in subscriptionIds) {
      final remoteId = _toRemoteId(id);
      try {
        await _bridge.unsubscribe(subscriptionId: remoteId);
        logger.d('[SSE]: Unregistered $id (as $remoteId)');
      } catch (e) {
        logger.w('[SSE]: Failed to unregister $id: $e');
      }
    }
  }

  @override
  Future<void> onSseStreamOpened(
      List<SseSubscriptionRecord> existingRecords) async {
    // Only after a recovery wait (#2049 item 4). Guardian keeps a session's
    // subscriptions on the router across a reopen, and the reopened stream
    // delivers them with nothing registered again (measured on QA). This used
    // to run on every reopen, on the assumption that a reopened stream carries
    // none (#1497 acceptance 7b), which nobody had measured. Guardian closes
    // the stream every ~10 minutes, and each walk unregistered every id first:
    // a Ping started in that window, with the OperationComplete pair absent,
    // never got a result.
    //
    // A recovery wait is different. It follows a reboot or a dropped link, and
    // a rebooted router has lost the subscriptions. The flag is cleared only by
    // a walk that registered every record: the first reopen after recovery can
    // come with the router still booting, and then a later reopen is the one
    // that has to restore.
    if (!_restoreOnNextOpen) {
      logger.d('[SSE]: stream opened — subscriptions kept on Guardian, '
          'nothing to re-register');
      return;
    }

    // Stream-open rather than the `connected` edge, which is where #1497 first
    // put it. `connected` is inferred from traffic, and Guardian then sent no
    // heartbeats, so a stream with no subscriptions never reached it. Guardian
    // heartbeats every 20 s now (#1577); stream-open stays the edge because it
    // is the earlier one. The contract's doc comment has the full chain.
    if (existingRecords.isEmpty) {
      logger
          .d('[SSE]: stream opened — no existing subscriptions to re-register');
      _restoreOnNextOpen = false;
      return;
    }

    // One walk at a time. Not defensive padding: the walk takes roughly a second
    // for six subscriptions (100ms after each unsubscribe, 50ms between records),
    // `SseManager` invokes it fire-and-forget, and a stream that flaps inside that
    // window starts a second walk over the same records. The two then interleave
    // on one subscription ID — walk B subscribes it, walk A's loop reaches it and
    // unsubscribes — and the loser is absent for the rest of the session with only
    // a swallowed `logger.w` to show for it. `registerSubscriptions` guards each
    // record against throwing; nothing guarded the walk against itself.
    if (_reRegistrationInProgress) {
      logger.d('[SSE]: stream opened — re-registration already in progress, '
          'skipping');
      return;
    }
    _reRegistrationInProgress = true;
    final recoveryWaitsBefore = _recoveryWaits;

    logger.d('[SSE]: stream opened — re-registering '
        '${existingRecords.length} subscriptions');

    try {
      // Through `registerSubscriptions`, not `subscribe` directly: Guardian
      // rejects a duplicate subscription ID, so the unregister → delay → register
      // dance is mandatory here in a way it is not for the local bridge. That also
      // makes the call idempotent, which is what makes it safe to run alongside an
      // orchestrator that may have re-registered already.
      //
      // The returned records are discarded on purpose — the IDs are unchanged, so
      // the registry's existing records still describe what is now on Guardian.
      final restored = await registerSubscriptions(existingRecords
          .map((record) => SubscriptionDef(
                subscriptionId: record.subscriptionId,
                notifType: record.notifType,
                referenceList: record.referenceList,
              ))
          .toList());
      if (restored.length < existingRecords.length) {
        logger.w('[SSE]: restored ${restored.length}/${existingRecords.length} '
            'subscriptions — the next reopen tries again');
      } else if (_recoveryWaits == recoveryWaitsBefore) {
        _restoreOnNextOpen = false;
      }
    } finally {
      _reRegistrationInProgress = false;
    }
  }

  @override
  Future<void> onSseConnected(
      List<SseSubscriptionRecord> existingRecords) async {
    // No re-registration here. `onSseStreamOpened` has already started putting
    // the subscriptions back by the time any event arrives (Guardian's
    // `connected` event or its first heartbeat), so re-registering here would
    // unsubscribe and re-subscribe ids that are about to deliver, or already
    // are, opening a blackout window for no gain.
    //
    // Nor does this edge end a restore after a recovery wait any more: what
    // arrives first is Guardian's own `connected` event, which says nothing
    // about the router (#2063 review W1). A complete walk ends it instead.
  }

  @override
  Future<void> onSseDisconnected({required bool intentional}) async {
    if (intentional) {
      _restoreOnNextOpen = false;
      logger.d('[SSE]: onDisconnected (intentional) — removing this '
          'session\'s subscriptions from Guardian');
      await _removeSessionSubscriptions().timeout(_cleanupTimeout,
          onTimeout: () {
        logger.w('[SSE]: Subscription cleanup still running after '
            '${_cleanupTimeout.inSeconds}s — not waiting for it');
      });
    } else {
      _restoreOnNextOpen = true;
      _recoveryWaits++;
      logger.d('[SSE]: onDisconnected (unintentional) — '
          'records kept, re-registered when the stream reopens');
    }
  }

  /// How long an intentional disconnect waits for its cleanup, which is how
  /// long a logout can take before it ends the session.
  ///
  /// Ten seconds because the cleanup is two rounds of Guardian requests, and
  /// Guardian answers each in 1–5 s: seven unregisters in parallel took
  /// 3.1–5.7 s on QA (2026-10-02), after the list call. A shorter bound cuts
  /// the cleanup short, and what is left goes out after `session.end()` has
  /// revoked the token, which is the defect this wait exists to fix.
  static const _cleanupTimeout = Duration(seconds: 10);

  /// Unregisters every `remote-` id Guardian lists for this session, all at
  /// once, and completes when each has answered. Best effort: a failure is
  /// logged and ends nothing.
  ///
  /// **Awaited, and it has to finish before the session ends (#2049 item 3).**
  /// It used to be fire-and-forget, so `logout()` went on to end the Guardian
  /// session, the token was revoked, and these requests came back 401 with
  /// nothing removed. Every session left its whole set on the router, and with
  /// two RA sets beside the local UI's own, the router's agent stopped
  /// answering. `logout()` disconnects SSE before it ends the session for that
  /// reason.
  ///
  /// Listed rather than taken from the registry, so a previous page load's ids
  /// go too. When the credential is already gone (an expired or replaced
  /// session), a 401 is the expected answer. `SessionAuthGate` ignores it,
  /// because `logout()` has marked the session ended first (#1666); without
  /// that it once looped, 770 teardowns in four minutes (7734c2e4d).
  Future<void> _removeSessionSubscriptions() async {
    try {
      final ids = await _bridge.listSubscriptions();
      await Future.wait([
        for (final id in ids)
          if (_isRemoteId(id))
            _bridge.unsubscribe(subscriptionId: id).then<void>((_) {},
                onError: (Object e) {
              logger.w('[SSE]: Cleanup could not unregister $id: $e');
            }),
      ]);
    } catch (e) {
      logger.w('[SSE]: Cleanup could not list subscriptions: $e');
    }
  }

  @override
  void dispose() {
    // No resources to dispose
  }

  int _notifTypeToInt(String notifType) {
    const mapping = {
      'ValueChange': 1,
      'ObjectCreation': 2,
      'ObjectDeletion': 3,
      'OperationComplete': 4,
      'Event': 5,
    };
    return mapping[notifType] ?? 1;
  }
}
