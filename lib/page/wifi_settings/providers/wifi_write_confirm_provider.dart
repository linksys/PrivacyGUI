import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/data/router_session_provider.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_settings_service.dart';

/// How long a WiFi write's answer is waited for before the save stops waiting
/// and reads the router back instead.
///
/// Every WiFi write reloads all the radios on FL-WRT 2.0, so the answer often
/// has nowhere to arrive. Thirty seconds covers the ~25 s reload a write was
/// answered after on the bench (2.0.2, the value `pnpWifiAnswerWindowProvider`
/// was set from). Ending the wait early is safe: an unanswered write is read
/// back before it is reported either way.
final wifiAnswerWindowProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 30),
);

/// How many reads, [wifiReadBackIntervalProvider] apart, a Wi-Fi page makes
/// once the router is back from a write before it gives up: the probe passing
/// says the router answers, not that its radios have settled, and right after
/// the reload a Wi-Fi GET comes back with no rows (#1499 bench).
const wifiReadBackAfterRecoveryAttempts = 5;

/// Drops the throttler's completed-GET cache before a read-back attempt.
///
/// The cache keeps an answer for 5 s and the attempts are 3 s apart, and a
/// mid-reload read answers *successfully* with an empty table — so without
/// this, every other attempt replays the previous empty answer instead of
/// asking the router again (#1212 second review). Writes already drop it
/// (`UspClient._invalidatingReads`); a read-back that is retried because the
/// router's data has not settled needs the same.
void dropWifiReadBackCache(Ref ref) =>
    ref.read(routerSessionProvider).dropReadCache();

/// How often the router is read back while a write's outcome is unknown.
final wifiReadBackIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 3),
);

/// How long after the write the router is read back before the save gives up —
/// once the write's own request has ended.
///
/// Counted from the write. Sixty seconds covers the two longest single waits
/// measured: #1460's DFS SET answered at 35.4 s over Remote Assistance, and on
/// 2.0.2 a renamed network went on the air 40 s after its write.
///
/// Not a ruling while the request is still in flight. FW 2.0.2 changes the
/// values when the reload ends and answers the SET at the same moment, so a
/// read-back before that answer reads the old values however long it waits —
/// bench 2026-10-07: a Quick Setup rename's SET returned at 60.04 s, every
/// read-back before it reached the router and read the old name, and a
/// deadline of 60 s from the write failed a save that landed. So the deadline
/// waits for the request too, up to [wifiSaveHardLimitProvider].
final wifiSaveDeadlineProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 60),
);

/// The longest a save waits for a write whose request has not ended.
///
/// A WASM request can hang well past any reload — PnP measured one at 288 s —
/// so waiting for the request alone could hold the page indefinitely. Two
/// minutes is twice the slowest answer measured on this page (60.04 s).
final wifiSaveHardLimitProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 120),
);

/// Sends [plan] under the mutation lock and settles its outcome; returns the
/// plan's [WifiWritePlan.count] once the write is confirmed.
///
/// The plan reads itself back ([WifiWritePlan.hasLanded]), so what it wrote
/// never reaches this provider (#2191).
///
/// Passing `readBackAfter` at all — `Duration.zero` included — makes the
/// read-back the only proof: the router's answer no longer ends the save. The
/// duration is how long after the write the first read waits. Left null, an
/// answer confirms the write as before. See [wifiWriteConfirmProvider].
typedef WifiWriteConfirm = Future<WifiConfirmResult> Function(
  WifiWritePlan plan, {
  bool allowRouterAway,
  Duration? readBackAfter,
});

/// How a WiFi write settled.
sealed class WifiConfirmResult {
  const WifiConfirmResult();
}

/// The router answered the write, or read back what it was given.
final class WifiConfirmed extends WifiConfirmResult {
  /// The plan's [WifiWritePlan.count].
  final int count;
  const WifiConfirmed(this.count);
}

/// Every read-back by the deadline failed to reach the router.
///
/// Only returned to a caller that passed `allowRouterAway: true`. A WiFi Settings
/// rename takes the browser off the network it is on, and the browser cannot
/// rejoin a network it does not know — the user has to, which takes longer than
/// any deadline (bench 2026-10-07: the router had applied a Quick Setup rename,
/// the user was back on the new password, and the save had already reported
/// failure at 60 s). Over Remote Assistance the agent's path never breaks, but
/// the router still has to rejoin the cloud after the reload before it can be
/// read. The caller waits for the router instead and asks [plan] whether it
/// landed ([WifiWritePlan.hasLanded]) once the router is reachable.
final class WifiRouterAway extends WifiConfirmResult {
  /// The write that is waiting for the router.
  final WifiWritePlan plan;
  const WifiRouterAway(this.plan);
}

/// [WifiWriteConfirm] for the WiFi Settings and WiFi Advanced pages.
///
/// A provider rather than a service: it composes a service's write with the
/// lock and that service's read-back, and services do not call each other
/// (constitution §6.2). The shape is PnP's #1655 save, which bench-verified on
/// 2.0.2; PnP keeps its own copy because it ends on a reconnect step instead.
///
/// - A **confirmed** write returns at once.
/// - An **unanswered** write — the reply lost to the reload, or the lock's
///   [wifiAnswerWindowProvider] running out — is read back every
///   [wifiReadBackIntervalProvider] until [WifiWritePlan.hasLanded] says the
///   router carries what the save changes — known before the write, so a
///   reply that never comes still leaves something to check. Then it is
///   confirmed. A plan that cannot be read back ([WifiWritePlan.canReadBack])
///   cannot be checked, so a lost reply then ends as an [UnexpectedError],
///   never as a success. This is the fix for #1460, where
///   a 35.4 s SET had succeeded and the app reported a failure at 30 s.
/// - A failed read-back is "not yet": the radios can drop a request while they
///   settle.
/// - Not applied by [wifiSaveDeadlineProvider] is an [UnexpectedError], so the
///   page reports a failure instead of a success it could not confirm.
/// - A refusal from the write itself propagates unchanged.
///
/// The lock is released when its window ends even if the request is still in
/// flight, as it is for any hung call, so a read-back can take it.
///
/// **With `readBackAfter`, an answer is not a confirmation** (#1692). The WiFi
/// Advanced tab sends steering, MLO and DFS in one Set with `allowPartial`, so
/// one part can be refused while the Set is accepted; and the MLO setter
/// answers before its Wi-Fi restart (it only schedules the restart, and the
/// bench answered in 166 ms), so a read taken on the answer could read the
/// router before it restarts.
/// The write is read back even when answered, the first read waits until
/// `readBackAfter` has passed since the write, and the deadline counts from
/// there. A refusal still propagates at once.
final wifiWriteConfirmProvider = Provider<WifiWriteConfirm>((ref) {
  return (plan, {allowRouterAway = false, readBackAfter}) async {
    if (!plan.hasChanges) return WifiConfirmed(plan.count);
    // `clock`, not `Stopwatch()`: fakeAsync moves the former only, and the
    // shipped 30 s / 60 s are what the tests have to be able to run.
    final sinceWrite = clock.stopwatch()..start();
    final window = ref.read(wifiAnswerWindowProvider);

    // The request is held past the window, not dropped: whether it is still
    // in flight decides whether an old value read back is "not yet" or "no".
    // The lock is released at the window either way, as for any hung call.
    WifiWriteOutcome? answer;
    Object? sendError;
    final request = Completer<void>();
    var outcome = WifiWriteOutcome.unanswered;
    try {
      outcome = await ref.read(mutationGateProvider).withLock(
        () {
          final sent = plan.send();
          // Observed, not awaited: the lock awaits `sent`, and this records
          // how it ended for after the window, without a second error path.
          unawaited(sent.then<void>((o) {
            answer = o;
          }, onError: (Object e) {
            sendError = e;
          }).whenComplete(request.complete));
          return sent;
        },
        timeout: window,
      );
      // The window running out is the lock's `TimeoutError` (#1831); no Wi-Fi
      // send raises one of its own, so this arm is "no answer", not a fault.
    } on TimeoutError {
      logger.i('[USP][WiFi]: write not answered within ${window.inSeconds}s '
          '— reading the router back');
    }
    final answerIsEnough = readBackAfter == null;
    if (outcome == WifiWriteOutcome.confirmed &&
        (answerIsEnough || !plan.canReadBack)) {
      return WifiConfirmed(plan.count);
    }

    // Nothing this save changed can be read back — a password-only change is
    // the case. Reading back would compare only values that were already
    // there, so it would "confirm" a write that never arrived
    // (CLOUD_GUARDIANS#215). Unconfirmed is reported as a failure.
    if (!plan.canReadBack) {
      logger.w('[USP][WiFi]: write unanswered and nothing it changed can be '
          'read back — reporting it unconfirmed');
      throw const UnexpectedError();
    }

    final interval = ref.read(wifiReadBackIntervalProvider);
    final floor = readBackAfter ?? Duration.zero;
    final deadline = floor + ref.read(wifiSaveDeadlineProvider);
    final hardLimit = ref.read(wifiSaveHardLimitProvider);
    final wait = floor - sinceWrite.elapsed;
    if (wait > Duration.zero) {
      logger.i('[USP][WiFi]: reading the router back in ${wait.inSeconds}s, '
          'when the Wi-Fi restart should be over');
      await Future<void>.delayed(wait);
    }
    // When the request ended, if it has: a ruling waits one interval past it,
    // so the first read after the answer gets its say.
    Duration? endedAt;
    // Whether any read-back got an answer. One that did and read the wrong
    // values is the router saying no; none at all is the router being away.
    var reachedRouter = false;
    while (true) {
      if (request.isCompleted) {
        endedAt ??= sinceWrite.elapsed;
        // A late answer is as good as an early one: the router said yes.
        if (answerIsEnough && answer == WifiWriteOutcome.confirmed) {
          logger.i('[USP][WiFi]: write answered after '
              '${sinceWrite.elapsed.inSeconds}s');
          return WifiConfirmed(plan.count);
        }
        // A late refusal is still a refusal.
        if (sendError != null) throw sendError!;
      }
      try {
        final applied = await plan.hasLanded();
        reachedRouter = true;
        if (applied) {
          logger.i('[USP][WiFi]: write read back as applied after '
              '${sinceWrite.elapsed.inSeconds}s');
          return WifiConfirmed(plan.count);
        }
      } on ServiceError catch (e) {
        logger.d('[USP][WiFi]: could not read the WiFi back yet: $e');
      }
      final next = sinceWrite.elapsed + interval;
      final ended = endedAt;
      final settled = ended != null
          ? next > deadline && next > ended + interval
          : next > hardLimit;
      if (settled) {
        if (allowRouterAway && !reachedRouter) {
          logger.i('[USP][WiFi]: router still away after '
              '${sinceWrite.elapsed.inSeconds}s — handing over to recovery');
          return WifiRouterAway(plan);
        }
        logger.w('[USP][WiFi]: write not read back as applied after '
            '${sinceWrite.elapsed.inSeconds}s '
            '(request ${ended == null ? 'still in flight' : 'ended'})');
        throw const UnexpectedError();
      }
      await Future<void>.delayed(interval);
    }
  };
});
