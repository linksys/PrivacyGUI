import 'dart:async';

import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/core/usp/models/operate_result.dart';
import 'dart:ui';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:uuid/uuid.dart';

import 'sse_event_router.dart';
import 'sse_manager.dart';
import 'usp_client.dart';

export 'package:privacy_gui/core/usp/models/operate_result.dart';

/// Manages async USP Operate commands with SSE-based result delivery.
///
/// Unlike the Invalidation Signal pattern used by dashboard providers,
/// OperationComplete events carry the actual result data — there is no
/// "re-fetch" step. The SSE notification IS the data.
///
/// This is necessary because BUG-006 means Operate results are NOT written
/// back to the TR-181 data model. Polling GET returns empty.
///
/// Supports concurrent operations via unique subscription IDs.
class SseOperationAwaiter {
  final SseManager _manager;
  final UspClient _usp;
  static const _uuid = Uuid();

  /// Diagnostics whose `OperationComplete` has not arrived yet, by `commandKey`.
  ///
  /// The whole of #1578's state. Guardian publishes a diagnostic's push signal **at
  /// most once and never retries it**, so a signal lost to a reconnect is
  /// unrecoverable from the stream — but the result is stored, and
  /// `GET /usp/results?commandKey=` reads it back. This map is what says which keys
  /// are worth asking about.
  final Map<String, Completer<OperateResult>> _pending = {};

  /// Removes the connected listener when this awaiter is torn down.
  VoidCallback? _removeConnectedListener;

  /// Removes the intentional-disconnect listener when this awaiter is torn down.
  VoidCallback? _removeDisconnectListener;

  /// Mints each Operate's `commandKey`. A UUID v4, so every execution's key is
  /// unique, which is all the store's attribution rests on (see [_reconcile]).
  /// A test passes its own to know the key the router would echo.
  final String Function() _newCommandKey;

  /// Whether this transport keeps the results of the Operates it carries:
  /// Guardian's proxy does (`results?commandKey=`), the on-router bridge does
  /// not. Read from `BridgeConfig.remoteReads` by `sseOperationAwaiterProvider`,
  /// a property of the transport rather than of the mode. Without a store
  /// there is nothing to read at a timeout or a reconnect, and nothing to wait
  /// out an outage for.
  final bool _hasStore;

  SseOperationAwaiter(this._manager, this._usp,
      {required bool hasStore, String Function()? newCommandKey})
      : _hasStore = hasStore,
        _newCommandKey = newCommandKey ?? _uuid.v4 {
    // Reconcile on reconnect, which is the case the read exists for: Guardian closes
    // every stream at ~10 minutes, so a diagnostic straddling that boundary loses its
    // push with nothing to notice it.
    //
    // **On the edge, not on an interval.** The spec prohibits polling these reads —
    // the server already polls DynamoDB on our behalf every ~10 s, and a second layer
    // multiplies the read volume the design budgets for. A reconnect is a discrete
    // event, and `sse_operation_awaiter_reconcile_test.dart` asserts the call count
    // rather than trusting this paragraph.
    //
    // The connected edge rather than the stream opening (#2049 item 7): see
    // `SseManager.addConnectedListener`.
    _removeConnectedListener = _manager.addConnectedListener(() {
      _sessionEnded = false;
      // Taken before the reads start, so a diagnostic that begins waiting while
      // they run waits for the next reconnect, whose reads include it.
      final round = _reconcileAfterReconnect;
      _reconcileAfterReconnect = null;
      // Fire-and-forget: this runs from a stream callback nobody awaits, so an
      // escaping error would surface as an unhandled async error.
      final reads = _reconcileAllPending().catchError((Object e) {
        logger.w('[USP][SSE][Operate]: Reconcile after reopen failed: $e');
      }).whenComplete(() => round?.complete());
      _reconnectReads = reads;
      unawaited(reads.whenComplete(() {
        if (identical(_reconnectReads, reads)) _reconnectReads = null;
      }));
    });
    _removeDisconnectListener =
        _manager.addIntentionalDisconnectListener(_onSessionEnded);
  }

  /// Set when the session's subscriptions end (logout, bridge mode, a LAN IP
  /// change), and cleared by the next connected edge. While it is set no
  /// reconnect is coming for this session, so a timeout is not waited out.
  bool _sessionEnded = false;

  /// The session's subscriptions have ended (#2049).
  ///
  /// Under Remote Assistance the manager, and with it this awaiter, outlives the
  /// session, so [dispose] does not run here and this is what ends its state:
  /// - a diagnostic waiting through an outage for the next reconnect reports
  ///   its timeout, since no reconnect is coming;
  /// - the held shared pair is forgotten, because the registry has just
  ///   forgotten it too, and so the next session registers it again.
  void _onSessionEnded() {
    _sessionEnded = true;
    _sharedCleanups.clear();
    _sharedRefCount = 0;
    final round = _reconcileAfterReconnect;
    _reconcileAfterReconnect = null;
    round?.complete();
  }

  /// Completes once the next reconnect's reconcile has run, or when this awaiter
  /// is disposed. Created on demand by [_nextReconcileAfterReconnect].
  Completer<void>? _reconcileAfterReconnect;

  /// The reconnect's reads while they run, else null. A timeout whose own read
  /// came back empty-handed while these were running waits for them (#2063
  /// W2): they read for the same key, and can succeed where it failed.
  Future<void>? _reconnectReads;

  /// What a diagnostic whose timeout came during an outage waits on (#2049
  /// item 7): the reads the next reconnect makes, which include it.
  Future<void> _nextReconcileAfterReconnect() =>
      (_reconcileAfterReconnect ??= Completer<void>()).future;

  /// Reads Guardian's stored result for every outstanding diagnostic.
  ///
  /// Sequential rather than `Future.wait`: there is rarely more than one, and a burst
  /// of concurrent reads against the proxy is the shape the no-polling rule exists to
  /// keep down.
  Future<void> _reconcileAllPending() async {
    if (_pending.isEmpty) return;
    logger.d('[USP][SSE][Operate]: Stream reopened with ${_pending.length} '
        'diagnostic(s) outstanding — reconciling');
    for (final key in [..._pending.keys]) {
      await _reconcile(key);
    }
  }

  /// Completes the pending operation for [commandKey] from Guardian's store, if a row
  /// is there. Returns whether it did.
  ///
  /// **Attribution is the `commandKey` and nothing else.** #1575's verification item 2
  /// is closed without an environment: the key is a UUID v4 minted for each Operate
  /// (here since #2049, by usp-client before that), so it is unique *per execution*
  /// by construction and any row carrying it belongs to this run. The spec's other
  /// admissible route — record what already exists for the key before firing, accept
  /// only what is new — is therefore unnecessary, and implementing it would add a read
  /// on the happy path to disambiguate something that cannot collide.
  ///
  /// **Timestamps are not compared, deliberately.** `originTs` is the cloud broker's
  /// receive time; subtracting a local clock from it fails silently in both
  /// directions.
  ///
  /// An empty array is a definitive "not there yet" — no retry loop. And a
  /// not-yet-arrived push is not a lost one: the backend retries its own read-back
  /// three times with a doubling delay, so a healthy push can trail the write by
  /// several seconds. Reading empty here simply leaves the operation pending for the
  /// stream or the timeout to resolve.
  Future<bool> _reconcile(String commandKey) async {
    final completer = _pending[commandKey];
    if (completer == null || completer.isCompleted) return false;
    // The local transport: no store, so the operation is left to its stream
    // and its timeout — the correct behaviour and not a degraded one. A lost
    // local push is a different problem with no store behind it.
    if (!_hasStore) return false;

    final List<Object?> rows;
    try {
      rows = await _manager.bridge.results(commandKey);
    } catch (e) {
      // The store could not be reached: an outage, or a Guardian error.
      logger.d('[USP][SSE][Operate]: No stored result for $commandKey: $e');
      return false;
    }

    for (final row in rows) {
      final result = _parseStoredResult(row, commandKey);
      if (result == null) continue;
      if (completer.isCompleted) return false;
      logger.i('[USP][SSE][Operate]: Recovered ${result.commandName} from '
          'Guardian\'s store (commandKey=$commandKey)');
      completer.complete(result);
      return true;
    }
    return false;
  }

  /// One `results` row as an [OperateResult], or null if it is not one.
  ///
  /// **Two shapes are accepted, and that is a hedge with a reason.** The spec says the
  /// endpoint returns one row per execution and nothing more precise about the row, and
  /// no environment has served one yet (#1575's verification list). The two candidates
  /// are the notification envelope — `{msgId, originTs, notificationType, body: {…}}`,
  /// which is what `history` uses — and the bare notify payload. Tolerating both costs
  /// four lines and means whichever QA serves, this works; guessing one and being
  /// wrong means a reconcile that silently never matches, which is indistinguishable
  /// from "the result was not stored".
  ///
  /// The key is re-checked here even though the query already filtered on it: the
  /// query is the server's promise and this is the client's own attribution, which is
  /// the half the spec makes the client's job.
  OperateResult? _parseStoredResult(Object? row, String commandKey) {
    if (row is! Map<String, dynamic>) return null;
    final body = row['body'];
    final payload = body is Map<String, dynamic> ? body : row;
    if (payload['oper_complete'] is! Map<String, dynamic>) return null;

    final result = _parseOperateResult(
      SseNotification(
        subscriptionId: '',
        type: 'OperationComplete',
        payload: payload,
      ),
    );
    if (result == null) return null;
    return result.commandKey == commandKey ? result : null;
  }

  /// Marks an operation outstanding from here, so a stream reopen can reconcile
  /// it (#1578). A null or empty key is an operate that returned none, which has
  /// nothing to reconcile by.
  void _track(String? commandKey, Completer<OperateResult> completer) {
    if (commandKey != null && commandKey.isNotEmpty) {
      _pending[commandKey] = completer;
    }
  }

  /// The other half of [_track], from both execute paths' `finally`: once the
  /// caller has its answer — a result, a timeout or an error — nothing awaits
  /// the operation, and a reconcile on the next reopen would be a read for no one.
  void _untrack(String? commandKey) {
    if (commandKey != null) _pending.remove(commandKey);
  }

  /// Last chance before a timeout is reported: read the stored result.
  ///
  /// The other half of #1578, and the cheaper half to get wrong — a timeout is what a
  /// caller sees when the push was lost, so reporting one without asking the store is
  /// throwing away the only copy that exists. One read, on one edge, and only when the
  /// stream has already failed to deliver.
  ///
  /// **A timeout during an outage is not an answer (#2049 item 7).** If the read
  /// finds nothing and the stream is down, the diagnostic stays tracked and waits
  /// for the next reconnect, whose reads include it, then answers. The UI is
  /// behind the connection-lost dialog for that wait anyway. The session's end
  /// ends the wait ([_onSessionEnded]), and no wait starts after it until a
  /// stream connects again.
  Future<OperateResult> _timeoutOrStoredResult(
    String? commandKey,
    String operateCommand,
    Duration timeout,
  ) async {
    final completer =
        commandKey == null || commandKey.isEmpty ? null : _pending[commandKey];
    if (completer != null) {
      await _reconcile(commandKey!);
      // Checked whatever the read returned: a push can land while the read is in
      // flight, and then `_reconcile` finds the completer already done and says
      // false. The completer holding a result is the answer either way — a
      // timeout here would throw away a result already in hand.
      if (completer.isCompleted) return completer.future;

      final reconnectReads = _reconnectReads;
      if (reconnectReads != null) {
        await reconnectReads;
        if (completer.isCompleted) return completer.future;
      }

      if (!_manager.isConnected && _hasStore && !_sessionEnded) {
        logger.i('[USP][SSE][Operate]: $operateCommand timed out with the '
            'stream down — waiting for the reconnect to read the store '
            '(commandKey=$commandKey)');
        await _nextReconcileAfterReconnect();
        if (completer.isCompleted) return completer.future;
      }
    }
    throw TimeoutError(
      detail: 'OperationComplete not received within ${timeout.inSeconds}s '
          'for $operateCommand',
    );
  }

  /// Stops reconciling, and drops any operation still outstanding.
  ///
  /// Wired to `sseOperationAwaiterProvider`'s `onDispose`. Not strictly necessary —
  /// the awaiter is rebuilt only when its manager is, and a disposed manager's
  /// listener list goes with it — but an awaiter that outlived its registration would
  /// reconcile against a stream it no longer belongs to, and that is cheaper to
  /// prevent than to diagnose.
  ///
  /// Pending completers are **dropped, not errored**, the same contract
  /// `OperationCompleteWatch.release()` states: every one of them is already being
  /// awaited under a `.timeout`, so erroring them here would turn an ordinary teardown
  /// race into an unhandled async error.
  ///
  /// A diagnostic waiting through an outage for the next reconnect is released
  /// here and reports its timeout: that wait is the one future here not raced
  /// against a `.timeout`, so nothing else would end it.
  void dispose() {
    _removeConnectedListener?.call();
    _removeConnectedListener = null;
    _removeDisconnectListener?.call();
    _removeDisconnectListener = null;
    _pending.clear();
    _reconcileAfterReconnect?.complete();
    _reconcileAfterReconnect = null;
  }

  /// Sends [operateCommand] **once**, under a `commandKey` minted here, and
  /// waits for its OperationComplete — the push, or the stored result — for
  /// [timeout].
  ///
  /// **The key is the app's, and it exists before the request goes out**
  /// (#2049 item 1, usp-client 0.17.0). The operation is tracked under it and
  /// the push is matched by it from the start. When the response is lost, the
  /// router has still run the command, and its result is still read back by
  /// that key. There is no match by command name any more: it was the stopgap
  /// for the window before the response named the key, and two diagnostics of
  /// one command could take each other's result in it.
  ///
  /// **One send, never a resend.** TR-369 has an agent deduplicate nothing by
  /// command key, so a second Operate runs the diagnostic again. The 15 s
  /// resend this replaces did exactly that under Remote Assistance, where a
  /// slow response is not a lost request. The stall it was for, the on-router
  /// bridge answering the first Operate after a page entry late, looks like
  /// FWDEV#214, which feed_uspapi#41 fixed.
  ///
  /// **A request that got no answer is not a failed diagnostic.** A `fetch`
  /// that failed (`isUnansweredTransportFailure`) may have reached the router,
  /// so the wait goes on — unless nothing could bring its result: no store,
  /// and the stream down. Any other failure is the answer — a refusal, an
  /// offline device — and ends it.
  Future<OperateResult> _operateAndAwait(
    String operateCommand,
    Map<String, String> args,
    Duration timeout,
  ) async {
    final commandKey = _newCommandKey();
    final completer = Completer<OperateResult>();
    // Registered before the request, so a push that beats the response is
    // matched.
    final removeHandler = _manager.addWildcardHandler((notification) {
      if (notification.type != 'OperationComplete' || completer.isCompleted) {
        return;
      }
      final result = _parseOperateResult(notification);
      if (result != null && result.commandKey == commandKey) {
        logger.d('[USP][SSE][Operate]: Matched $operateCommand '
            '(commandKey=$commandKey)');
        completer.complete(result);
      }
    });
    _track(commandKey, completer);
    logger.d('[USP][SSE][Operate]: Starting $operateCommand '
        '(commandKey=$commandKey)');

    try {
      _usp
          .operate(operateCommand, args: args, commandKey: commandKey)
          .then<void>((_) {}, onError: (Object e) {
        if (completer.isCompleted) return;
        if (isUnansweredTransportFailure(e.toString())) {
          // Without a store and with the stream down, nothing could deliver
          // the result even if the Operate ran, and the router is most likely
          // unreachable: that is the answer, not a timeout later (#2063 W4).
          if (_hasStore || _manager.isConnected) {
            logger.w('[USP][SSE][Operate]: $operateCommand got no answer '
                '($e) — it may have run, so its result is still awaited');
            return;
          }
        }
        completer.completeError(e);
      });

      // Await SSE OperationComplete, or read the stored result before reporting a
      // timeout — Guardian never re-publishes a push it has already sent once.
      final result = await completer.future.timeout(
        timeout,
        onTimeout: () =>
            _timeoutOrStoredResult(commandKey, operateCommand, timeout),
      );
      logger.d(
          '[USP][SSE][Operate]: Completed $operateCommand: ${result.status}');
      return result;
    } finally {
      removeHandler();
      _untrack(commandKey);
    }
  }

  /// Execute an async Operate command and await result via SSE.
  ///
  /// The same path whether or not the stream is up. Subscribing is a REST
  /// call and needs no stream, and under Remote Assistance the stored result
  /// is read without one, so a diagnostic fired in a reconnect window still
  /// gets its result (#2049 item 2). There used to be a second path for a
  /// stream that was down: it fired the Operate with no subscription, then
  /// polled `<command>.DiagnosticsState` with Get. No command this is used
  /// for has that parameter on FL-WRT 2.0 (`Device.IP.Diagnostics.IPPing.` is
  /// `7026 Path is invalid`), so it could only ever time out.
  ///
  /// [operateCommand] — full USP Operate path (e.g., "Device.IP.Diagnostics.IPPing()").
  /// [referencePath] — TR-181 reference for subscription (same as operateCommand).
  /// [args] — Operate input arguments (e.g., {'Host': '8.8.8.8'}).
  /// [timeout] — max wait time for result.
  Future<OperateResult> execute({
    required String operateCommand,
    required String referencePath,
    Map<String, String> args = const {},
    Duration timeout = const Duration(seconds: 60),
  }) =>
      _sseBasedExecute(operateCommand, referencePath, args, timeout);

  /// Fire-and-forget: execute operate without waiting for result.
  Future<void> executeNoWait({
    required String operateCommand,
    Map<String, String> args = const {},
  }) async {
    await _usp.operate(operateCommand, args: args);
  }

  // ══════════════════════════════════════════════════════════════════════════
  // Shared Subscription Session (for batch operations like diagnostics)
  // ══════════════════════════════════════════════════════════════════════════

  final List<Future<void> Function()> _sharedCleanups = [];
  int _sharedRefCount = 0;

  /// In-flight [tearDownSharedSessionNow], if any. [startSharedSession] awaits
  /// it so a fresh subscribe never races the still-pending unsubscribe for the
  /// same TR-181 path — the firmware/bridge has been observed to drop the new
  /// subscription silently when the two overlap, which manifests as "no
  /// OperationComplete event received" on the second run.
  Future<void>? _pendingTeardown;

  /// Whether the shared pair is registered: held for the session once the
  /// first diagnostics page registered it, whether or not a page holds it now.
  bool get hasSharedSubscription => _sharedCleanups.isNotEmpty;

  /// Start (or join) a shared subscription session for batch Operate commands.
  ///
  /// Ref-counted: each call must be paired with [endSharedSession]. The pair is
  /// registered on the session's first acquire and then **held for the rest of
  /// the session** (#2049), not torn down when the last holder releases: the
  /// next page reuses it with no round trip, and the session's end forgets it
  /// ([_onSessionEnded]). Tearing it down when a page closed was the "tear down
  /// then re-subscribe the same path" churn the firmware mishandles (the next
  /// OperationComplete was never delivered), and under Remote Assistance it
  /// put a round trip to Guardian per path in front of the next page's first
  /// Ping. Its ids are fixed, so a page load replaces it rather than adding one.
  ///
  /// Pass [referencePaths] for multi-path subscriptions (e.g.
  /// `['Device.IP.Diagnostics.', 'Device.DNS.Diagnostics.']`). Each path is
  /// subscribed as its own bridge subscription so firmware delivers
  /// OperationComplete events for that subtree.
  ///
  /// [referencePath] is retained for backward compatibility — equivalent to
  /// passing a single-element [referencePaths] list.
  Future<void> startSharedSession({
    String? referencePath,
    List<String>? referencePaths,
  }) async {
    final paths = referencePaths ??
        (referencePath != null ? <String>[referencePath] : const <String>[]);
    if (paths.isEmpty) {
      throw ArgumentError(
          'startSharedSession requires referencePath or referencePaths');
    }

    if (_sharedRefCount > 0) {
      _sharedRefCount++;
      logger.d(
          '[USP][SSE][Operate]: Shared session ref++ (count=$_sharedRefCount)');
      return;
    }

    // Held from an earlier page: reuse it. No HTTP, no firmware churn.
    if (_sharedCleanups.isNotEmpty) {
      _sharedRefCount = 1;
      logger.d('[USP][SSE][Operate]: Reusing the held shared session '
          '(${_sharedCleanups.length} subscriptions)');
      return;
    }

    // If a teardown is still running, wait for its DELETEs to finish before
    // issuing fresh subscribe POSTs for the same paths — firmware drops the new
    // subscription if it sees an overlapping delete for the same reference path.
    final teardown = _pendingTeardown;
    if (teardown != null) {
      logger.d('[USP][SSE][Operate]: Waiting for previous teardown to finish');
      try {
        await teardown;
      } catch (_) {
        // Teardown errors are already logged; we still want a fresh start.
      }
    }

    logger.d('[USP][SSE][Operate]: Starting shared session '
        '(paths=${paths.length})');

    final cleanups = <Future<void> Function()>[];
    try {
      for (var i = 0; i < paths.length; i++) {
        // A fixed id, the way the core subscriptions have one (#2049 item 9).
        // Nothing survives a page load to release this pair, so an id minted
        // per load left the previous load's pair on the router, and the
        // router sent every result once per pair. Under Remote Assistance a
        // registration unregisters its id first, so a fixed id replaces the
        // old pair instead.
        final cleanup = await _manager.hold(
          subscriptionId: 'operate-shared-$i',
          notifType: 'OperationComplete',
          referenceList: paths[i],
        );
        cleanups.add(cleanup);
      }
    } catch (e) {
      // Roll back any successful subscriptions if a later one fails.
      for (final c in cleanups) {
        try {
          await c();
        } catch (cleanupErr) {
          logger.w('[USP][SSE][Operate]: Rollback cleanup failed: $cleanupErr');
        }
      }
      rethrow;
    }

    _sharedCleanups.addAll(cleanups);
    _sharedRefCount = 1;
    logger.d('[USP][SSE][Operate]: Shared session started '
        '(${_sharedCleanups.length} subscriptions)');
  }

  /// Decrement the shared session ref-count. At zero the pair stays
  /// registered for the session (see [startSharedSession]).
  Future<void> endSharedSession() async {
    if (_sharedRefCount == 0) return;

    _sharedRefCount--;
    logger.d('[USP][SSE][Operate]: Shared session ref-- '
        '(count=$_sharedRefCount${_sharedRefCount == 0 ? ', pair held' : ''})');
  }

  /// Unregisters the held pair right now. Tests only: in production the pair
  /// lives until the session ends, and the registry drops it then.
  @visibleForTesting
  Future<void> tearDownSharedSessionNow() async {
    if (_sharedCleanups.isEmpty) return;
    await _runTeardown();
  }

  Future<void> _runTeardown() async {
    logger.d('[USP][SSE][Operate]: Tearing down shared session '
        '(${_sharedCleanups.length} subscriptions)');
    final cleanups = List<Future<void> Function()>.from(_sharedCleanups);
    _sharedCleanups.clear();

    // Expose this teardown so a concurrent re-acquire can await it before
    // re-subscribing the same paths.
    final completer = Completer<void>();
    _pendingTeardown = completer.future;
    try {
      for (final c in cleanups) {
        try {
          await c();
        } catch (e) {
          logger.w('[USP][SSE][Operate]: Shared session cleanup failed: $e');
        }
      }
    } finally {
      _pendingTeardown = null;
      completer.complete();
    }
  }

  /// Execute operate using shared subscription (no per-call subscription overhead).
  Future<OperateResult> executeInSession({
    required String operateCommand,
    Map<String, String> args = const {},
    Duration timeout = const Duration(seconds: 60),
  }) async {
    if (_sharedRefCount == 0) {
      throw StateError(
          'No shared session active. Call startSharedSession first.');
    }

    return _operateAndAwait(operateCommand, args, timeout);
  }

  // ══════════════════════════════════════════════════════════════════════════
  // SSE-Based Execution (preferred)
  // ══════════════════════════════════════════════════════════════════════════

  Future<OperateResult> _sseBasedExecute(
    String operateCommand,
    String referencePath,
    Map<String, String> args,
    Duration timeout,
  ) async {
    // If a shared session is active, use it instead
    if (_sharedRefCount > 0) {
      return executeInSession(
        operateCommand: operateCommand,
        args: args,
        timeout: timeout,
      );
    }

    final opId = _uuid.v4().substring(0, 8);
    final subscriptionId = _operateSubId(operateCommand, opId);

    // Register the subscription (OBUSPA + bridge) so the CPE sends events.
    final cleanupSubscription = await _manager.hold(
      subscriptionId: subscriptionId,
      notifType: 'OperationComplete',
      referenceList: referencePath,
    );
    try {
      return await _operateAndAwait(operateCommand, args, timeout);
    } finally {
      try {
        await cleanupSubscription();
      } catch (e) {
        logger.w('[USP][SSE][Operate]: Cleanup failed for $subscriptionId: $e');
      }
    }
  }

  /// Generate a subscription ID for an operate command.
  static String _operateSubId(String command, String opId) {
    // "Device.IP.Diagnostics.IPPing()" → "ipping-op-f7a93db5"
    final name = command.split('.').last.replaceAll('()', '').toLowerCase();
    return '$name-op-$opId';
  }

  // ══════════════════════════════════════════════════════════════════════════
  // Helpers
  // ══════════════════════════════════════════════════════════════════════════

  /// Parse an SSE notification into an [OperateResult].
  OperateResult? _parseOperateResult(SseNotification notification) {
    final operComplete =
        notification.payload['oper_complete'] as Map<String, dynamic>?;
    if (operComplete == null) return null;

    final outputArgs = (operComplete['output_args'] as Map<String, dynamic>?)
            ?.map((k, v) => MapEntry(k, v.toString())) ??
        {};

    // USP's OperationComplete carries *either* output args or a CommandFailure,
    // never both. Read under both spellings because only one of them has been
    // seen on a bench: the notification's other members arrive snake_cased
    // (`command_name`, `output_args`) so `err_code` is the expected shape, but
    // the bridge hands some payloads through with protobuf's camelCase intact
    // and a refusal read as a success is the one misparse that matters here.
    //
    // Which is why the *presence* of `cmd_failure` is what marks the refusal, and
    // the code inside it is only detail: hedging two spellings still left a third,
    // and a router that named its refusal with a message and no code, reading as
    // success. See [OperateResult.refused].
    final failure = operComplete['cmd_failure'] as Map<String, dynamic>?;
    final errorCode = _nonEmpty(failure?['err_code'] ?? failure?['errCode']);
    final errorMessage = _nonEmpty(failure?['err_msg'] ?? failure?['errMsg']);

    return OperateResult(
      commandName: operComplete['command_name']?.toString() ?? '',
      commandKey: operComplete['command_key']?.toString() ?? '',
      // Three outcomes, and the *absence* of `cmd_failure` is what decides
      // between them — never the absence of `output_args` (#1579).
      //
      // A refusal reads as `Error` rather than as the `Unknown` it used to,
      // because `cmd_failure` carries no `Status` and a caller checking
      // `isError` was being told nothing. `isFailure` is the finer question.
      //
      // Everything else is a **success**, whether or not the router named a
      // status: a diagnostic that completed with no output args at all carries
      // neither key, and one that answered without a `Status` key carries the
      // first but not that member. Both used to fall through to `'Unknown'`,
      // which every `isComplete` caller reads as "not complete" — so a
      // successful no-output diagnostic drew the error icon
      // (`diagnostic_manual_tools_view.dart:375`). `OperateResult
      // .completedWithoutOutput` is what keeps the two successes nameable now
      // that they share a status.
      status: outputArgs['Status'] ??
          outputArgs['status'] ??
          (failure != null ? 'Error' : 'Complete'),
      outputArgs: outputArgs,
      errorCode: errorCode,
      errorMessage: errorMessage,
      refused: failure != null,
    );
  }

  static String? _nonEmpty(Object? value) {
    final text = value?.toString();
    return (text == null || text.isEmpty) ? null : text;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // OperationComplete watch (for commands whose result is not in the event)
  // ══════════════════════════════════════════════════════════════════════════

  /// Subscribe `OperationComplete` for [referencePath] and hand the caller the
  /// feed, instead of blocking on one event and calling it the answer.
  ///
  /// [execute] is the right shape for a diagnostic: the notification *is* the
  /// result. It is the wrong shape for a command that reports through the data
  /// model. `FirmwareImage.{ota}.Download()` answers its OperationComplete in
  /// ~49 ms and takes 1–2 s to do the work, so awaiting the event and returning
  /// would report a check as finished before it had looked at anything.
  ///
  /// What the channel is still needed for is refusals — `cmd_failure` arrives
  /// here and nowhere else — so the caller polls for its own answer and races
  /// this to tell "found nothing" from "would not look".
  ///
  /// The caller **must** [OperationCompleteWatch.release] the result; the
  /// subscription is a real one on the agent.
  Future<OperationCompleteWatch> watchOperationComplete({
    required String referencePath,
  }) async {
    if (!_manager.isConnected) {
      // A watch nobody can feed is the honest degradation: the caller loses
      // `cmd_failure` and keeps its own result channel, which is the data model
      // it polls. Unlike [execute], this has no stored result to fall back on:
      // a firmware command reports through the data model, not through a push.
      logger
          .w('[USP][SSE][Operate]: SSE disconnected — OperationComplete watch '
              'on $referencePath will report nothing');
      return OperationCompleteWatch.detached();
    }

    final opId = _uuid.v4().substring(0, 8);
    final subscriptionId = 'watch-op-$opId';
    final cleanupSubscription = await _manager.hold(
      subscriptionId: subscriptionId,
      notifType: 'OperationComplete',
      referenceList: referencePath,
    );

    // **This handler deliberately does not filter on [referencePath], and the
    // asymmetry with `SseManager._handleSseSubscribe` — which does prefix-filter —
    // is a decision, not an oversight (#1533, handed over from #1561).**
    //
    // A prefix filter here has no safe field to test. The local bridge sends
    // `command_name` as a *bare* name (`IPPing()`) and no `obj_path` at all, while
    // the Guardian payload sends `command_name` as a full path. So a
    // `startsWith(referencePath)` test would either fail open on every local event
    // — achieving nothing — or, if written to fail closed, starve this watch of the
    // very events it exists for, and both consumers hold it open for up to an
    // install's 20-minute ceiling.
    //
    // What the missing filter costs is bounded and known: [OperationCompleteWatch]
    // ._seen accumulates every `OperationComplete` in the app for the life of the
    // watch. It cannot cause a wrong verdict, because both consumers match on
    // `commandKey` (`firmware_router_ota_check_service.dart`,
    // `..._install_service.dart`), which no other subtree's event can collide with.
    late final OperationCompleteWatch watch;
    final removeHandler = _manager.addWildcardHandler((notification) {
      if (notification.type != 'OperationComplete') return;
      final result = _parseOperateResult(notification);
      if (result != null) watch.emit(result);
    });
    watch = OperationCompleteWatch.detached(onRelease: () async {
      removeHandler();
      try {
        await cleanupSubscription();
      } catch (e) {
        logger.w('[USP][SSE][Operate]: Watch cleanup failed for '
            '$subscriptionId: $e');
      }
    });
    logger.d('[USP][SSE][Operate]: Watching OperationComplete on '
        '$referencePath ($subscriptionId)');
    return watch;
  }
}

/// A live `OperationComplete` feed for one TR-181 subtree.
///
/// Buffers what it has seen, so a predicate registered *after* an event arrived
/// still matches it. That is not a nicety: the only correlator worth matching on
/// is the `commandKey`, and the key does not exist until the Operate's HTTP
/// response returns — which the event is measured to beat.
class OperationCompleteWatch {
  /// A watch with no subscription behind it.
  ///
  /// Two callers, and they want it for opposite reasons.
  /// [SseOperationAwaiter.watchOperationComplete] returns one when SSE is down,
  /// where "nothing will ever arrive" is the truth; a test uses one plus [emit]
  /// to say exactly what arrives and when.
  OperationCompleteWatch.detached({Future<void> Function()? onRelease})
      : _onRelease = onRelease;

  final Future<void> Function()? _onRelease;
  final List<OperateResult> _seen = [];
  final List<
      ({
        bool Function(OperateResult) test,
        Completer<OperateResult> completer,
      })> _waiters = [];

  /// Feed one parsed notification in. Public because the wildcard handler that
  /// calls it is a closure registered by the awaiter, and because a test is the
  /// other producer.
  void emit(OperateResult result) {
    _seen.add(result);
    _waiters.removeWhere((waiter) {
      if (!waiter.test(result)) return false;
      waiter.completer.complete(result);
      return true;
    });
  }

  /// The first event — already seen or yet to arrive — satisfying [test].
  ///
  /// **Never completes with an error, and may never complete at all.** Both are
  /// deliberate: the caller races this against its own timeout, and a future that
  /// throws when the watch is released would surface as an unhandled async error
  /// on the losing side of every race that went the ordinary way.
  Future<OperateResult> firstWhere(bool Function(OperateResult) test) {
    for (final result in _seen) {
      if (test(result)) return Future.value(result);
    }
    final completer = Completer<OperateResult>();
    _waiters.add((test: test, completer: completer));
    return completer.future;
  }

  /// Tears the watch down. **Pending [firstWhere] futures are dropped, not
  /// completed** — see that method's contract for why erroring them would turn
  /// every ordinary race into an unhandled async error. Awaiting one across a
  /// release is therefore not supported.
  Future<void> release() async {
    _waiters.clear();
    await _onRelease?.call();
  }
}
