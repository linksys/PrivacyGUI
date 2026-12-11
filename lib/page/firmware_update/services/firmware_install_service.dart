import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/core/usp/services/sse_operation_awaiter.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_ota_install_progress.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_install_result.dart';
import 'package:privacy_gui/page/firmware_update/helpers/firmware_operation_watch.dart';
import 'package:privacy_gui/page/firmware_update/services/usp_firmware_update_service.dart';

/// Dispatches one OTA install and returns the `commandKey` that names it.
typedef OtaInstallDispatcher = Future<String> Function(
    {required int otaInstance});

/// Dispatches the install of an image already uploaded to [targetInstance].
typedef LocalInstallDispatcher = Future<void> Function(
    {required int targetInstance});

/// Where the update has got to, once per poll.
typedef FirmwareOtaInstallProgressSink = void Function(
    FirmwareOtaInstallProgress progress);

final firmwareInstallServiceProvider = Provider<FirmwareInstallService>((ref) {
  // Typed rather than inferred. `destructive_operation_roster_test.dart` traces each
  // destructive command to an `OperationGuard` seam by class name, and this is the
  // hop from the notifier's two install seams to the service that sends `Download()`.
  final UspFirmwareUpdateService firmware =
      ref.read(uspFirmwareUpdateServiceProvider);
  return FirmwareInstallService(
    dispatchOtaInstall: firmware.requestOtaInstall,
    dispatchLocalInstall: firmware.triggerLocalDownload,
    readAutoUpdate: firmware.fetchAutoUpdate,
    awaiter: ref.read(sseOperationAwaiterProvider),
    lock: ref.read(uspMutationLockProvider),
  );
});

/// Asks the router to install a firmware, and watches it happen — **both ways in,
/// one module** (#1996).
///
/// Two dispatch adapters share one pre-dispatch read ([_readBeforeDispatch]: the
/// busy refusal and both baselines), one dispatch under the lock ([_dispatch]), one
/// verdict type and one attribution rule
/// ([FirmwareUpdateErrorCode.isAttributable]):
///
/// * [installOta] — the router fetches the image itself. Watched by [_watch], below.
/// * [installLocal] — an image the user uploaded. Watched by a refusal window over
///   `fwup_error_code` alone, because what `fwup_state` does during a local install
///   has not been measured; until it is, that adapter keeps the window the notifier
///   used to run, and cannot inherit the OTA startup grace.
///
/// [observe] watches an update this app did not start, and [failureNamedSince] is
/// `verify()`'s post-reboot backstop, on the same rule.
///
/// The OTA dispatch is [FirmwareRouterOtaCheckService]'s with `AutoActivate` flipped —
/// same `Download`, same virtual `ota` instance, same absent URL. Everything after
/// it is different, because of one property of this flow: **there is no completion
/// signal.** `Download(ota,"true")` is `fwupd -m 2`, which checks, downloads,
/// flashes and then reboots, so the successful end of an install is the router
/// disappearing. Nothing arrives to say it worked.
///
/// That shapes all three of the decisions here:
///
/// * **State is polled, never subscribed.** `fwup_state` lives under
///   `Device.X_LINKSYS_Sysevent.`, and a `ValueChange` subscription on that subtree
///   was measured delivering **zero** notifications while the value went 0→1→0 —
///   these are sysevents behind a dm-reflector, and notification there is itself
///   sampled. So the app samples, and the app owns the clock.
/// * **The disconnect is an expected outcome, not an error.** Once `fwup_state` has
///   reached 3 or 4 a failing read means the reboot has started, and the caller is
///   told [FirmwareInstallVerdict.flashing] rather than being handed a
///   `NetworkError` about an unreachable router (REQ-A6). Before that point the
///   same exception is a real one and is rethrown, because nothing has been
///   observed that would explain it.
/// * **The loop has a termination condition and a ceiling**, both required: a
///   poller with neither outlives the page that started it and keeps reading
///   against a router that is rebooting.
///
/// `OperationComplete` is still used, for the one thing it can say. It arrives in
/// ~49 ms — long before anything has happened — so it cannot report a result; but
/// `cmd_failure` travels on that channel and no other, and on an install a refusal
/// nobody notices reads as a flash in progress for the full ceiling.
///
/// **It is handed functions, not the service they come off.** Unlike the check, the
/// point is not to hide the install verbs — this class is the install. What the
/// fields exclude is everything else on [UspFirmwareUpdateService], and one
/// member in particular: this flow reads `autoupdate_flags` on every single poll
/// (it arrives in the same `Get`), and `setAutoUpdatePolicy` would let a reading
/// loop turn into a writing one. It settles constitution Article VI §6.2 as a side
/// effect.
class FirmwareInstallService {
  final OtaInstallDispatcher _dispatchOtaInstall;
  final LocalInstallDispatcher _dispatchLocalInstall;
  final FirmwareAutoUpdateReader _readAutoUpdate;
  final SseOperationAwaiter? _awaiter;
  final UspMutationLock _lock;
  final Duration _checkingPollInterval;
  final Duration _busyPollInterval;
  final Duration _startupGrace;
  final Duration _ceiling;
  final Duration _localRefusalWindow;
  final Duration _localPollInterval;

  /// Gap between reads while `fwup_state` is 1 (or has not moved yet).
  ///
  /// One second because the checking phase is measured at 1–2 s. A slower poll
  /// misses it entirely on a healthy router, and a phase the app never sees is a
  /// phase whose spinner never appears.
  static const Duration defaultCheckingPollInterval = Duration(seconds: 1);

  /// Gap between reads while `fwup_state` is 3 or 4.
  ///
  /// Two seconds because these phases last minutes, and each read is bridge
  /// traffic to a router that is downloading an image and writing NAND.
  static const Duration defaultBusyPollInterval = Duration(seconds: 2);

  /// How long the value the router *already had* is allowed to mean "not started
  /// yet".
  ///
  /// `fwupd` is spawned in the background, so the first read after a dispatch
  /// routinely still holds whatever the last run left behind; concluding from it
  /// would answer with the previous update's outcome. The other end of the
  /// compromise is the same one the check makes: the checking phase can finish
  /// between two polls, so after this window the value stands on its own.
  ///
  /// **The window covers every unchanged value, not just 0**, and that is the
  /// difference between this working and appearing to. `fwup_state` is a persistent
  /// sysevent scalar — it is not cleared per run, so a router interrupted mid-update
  /// sits at 3 or 4 indefinitely, and gating only 0 meant the first poll of *every*
  /// install on such a router concluded from the previous run's value about a second
  /// in, while `fwupd` went on underneath the card it had already drawn.
  ///
  /// **And the baseline it compares against has to predate the dispatch**, which is
  /// the other half and was missing until 2026-09-16. Taken from the watch's own
  /// first read it does not: the dispatch returned in 34 ms and `fwupd` had already
  /// moved to 1, so the baseline captured this run's own value and the window then
  /// suppressed the whole 6.5 s `checking` phase for being "unchanged". [installOta]
  /// therefore reads `fwup_state` before it dispatches and hands the value in.
  ///
  /// Fifteen seconds is the check's own 10 s deadline plus room for a slow OTA
  /// server. `linksys.fwup.lastsuccess_checktime` is the anchor that would replace
  /// this with an actual answer; it exists in the sysevent store and is not exposed
  /// in the data model (contract request 6 on #1547).
  static const Duration defaultStartupGrace = Duration(seconds: 15);

  /// The upper bound on watching one update.
  ///
  /// Twenty minutes covers an OTA image over a slow uplink plus the flash. Hitting
  /// it is not a failure by itself — a router still busy at the ceiling is handed
  /// over as [FirmwareInstallVerdict.flashing] — the bound exists so the loop
  /// cannot run forever.
  static const Duration defaultCeiling = Duration(minutes: 20);

  /// How long [installLocal] watches for the router refusing the image.
  ///
  /// The same 60 s the manual page always showed "Installing firmware" for — the
  /// router takes about that long to write an image before it reboots. Spent
  /// watching `fwup_error_code` rather than waiting blind (#1572): a refused image
  /// produces that code within seconds and nothing else at all — no reboot, no bank
  /// change, measured: not one log line.
  static const Duration defaultLocalRefusalWindow = Duration(seconds: 60);

  /// Gap between reads inside [defaultLocalRefusalWindow].
  static const Duration defaultLocalPollInterval = Duration(seconds: 2);

  FirmwareInstallService({
    required OtaInstallDispatcher dispatchOtaInstall,
    required LocalInstallDispatcher dispatchLocalInstall,
    required FirmwareAutoUpdateReader readAutoUpdate,
    required SseOperationAwaiter? awaiter,
    required UspMutationLock lock,
    Duration checkingPollInterval = defaultCheckingPollInterval,
    Duration busyPollInterval = defaultBusyPollInterval,
    Duration startupGrace = defaultStartupGrace,
    Duration ceiling = defaultCeiling,
    Duration localRefusalWindow = defaultLocalRefusalWindow,
    Duration localPollInterval = defaultLocalPollInterval,
  })  : _dispatchOtaInstall = dispatchOtaInstall,
        _dispatchLocalInstall = dispatchLocalInstall,
        _readAutoUpdate = readAutoUpdate,
        _awaiter = awaiter,
        _lock = lock,
        _checkingPollInterval = checkingPollInterval,
        _busyPollInterval = busyPollInterval,
        _startupGrace = startupGrace,
        _ceiling = ceiling,
        _localRefusalWindow = localRefusalWindow,
        _localPollInterval = localPollInterval;

  /// The TR-181 subtree whose `OperationComplete` events belong to this install.
  static const String _referencePath = 'Device.DeviceInfo.FirmwareImage.';

  /// Start an install on [otaInstance] and watch it until it stops being watchable.
  ///
  /// [onProgress] is called once per poll, monotonically within a phase. Returning
  /// [FirmwareInstallVerdict.flashing] means the router is committed and the
  /// caller should wait for it to come back; **it does not mean the update
  /// succeeded** — `verify()` after the reboot is what says that.
  ///
  /// [onDispatching] is called once the router has been read and found free, just
  /// before anything is sent — the caller's cue to move its phase. It is not called
  /// for [FirmwareInstallVerdict.alreadyRunning], so a refused install never shows a
  /// card for an install that did not start.
  ///
  /// [isCancelled] is asked once per poll — at the top, *before* the wait rather
  /// than after it, so a page that goes away during a two-second sleep costs one
  /// more `Get` and no more — and is how "the user left the page" terminates the
  /// loop. Throws for a refusal, and for a read failure that happens before the
  /// router was ever seen to be busy.
  Future<FirmwareInstallResult> installOta({
    required int otaInstance,
    void Function()? onDispatching,
    FirmwareOtaInstallProgressSink? onProgress,
    bool Function()? isCancelled,
  }) async {
    final before = await _readBeforeDispatch();
    final refused = _refuseIfBusy(before, isCancelled);
    if (refused != null) return refused;
    onDispatching?.call();

    // Before the dispatch, not after: the refusal is measured ~49 ms in and this
    // is the only channel it appears on.
    final watch = await openOperationCompleteWatch(_awaiter,
        referencePath: _referencePath);
    try {
      final String commandKey = await _dispatch(
        () => _dispatchOtaInstall(otaInstance: otaInstance),
      );

      // Raced, not awaited. A refusal usually never comes, so this future is
      // allowed to stay pending for the life of the install and is dropped on
      // release.
      OperateResult? refusal;
      final refusalWatch = watch
          ?.firstWhere((r) => r.commandKey == commandKey && r.isFailure)
          .then((r) => refusal = r);
      if (refusalWatch != null) unawaited(refusalWatch);

      return await _watch(
        refusal: () => refusal,
        dispatched: true,
        otaInstance: otaInstance,
        stateBeforeDispatch: before?.rawState,
        codeBeforeDispatch: before?.errorCode,
        // A state of 0 right after the dispatch means `fwupd` has not started
        // yet, so the first reading cannot be an answer.
        graceFor: _startupGrace,
        // And for the same reason the first read waits: reading before the
        // router can have acted spends a round trip to learn nothing.
        delayBeforeFirstRead: true,
        onProgress: onProgress,
        isCancelled: isCancelled,
      );
    } finally {
      await watch?.release();
    }
  }

  /// The one read before a dispatch, for both adapters (#1996), or null when it
  /// failed.
  ///
  /// It answers three questions and they share it on purpose: whether the router is
  /// already updating ([_refuseIfBusy]), what `fwup_state` the startup grace treats
  /// as "not this run's yet", and what `fwup_error_code` a later code has to differ
  /// from to be this run's ([FirmwareUpdateErrorCode.isAttributable]). The notifier
  /// used to take its own copy for the first and the last, so the OTA path read the
  /// router twice and the two baselines could disagree.
  ///
  /// **Before the dispatch, and measured the hard way.** On 2026-09-16 the dispatch
  /// returned in **34 ms** and `fwupd` had already moved `fwup_state` to 1, so a
  /// baseline taken from the watch's own first read captured this run's value as
  /// "the value before the dispatch" and the grace then suppressed the whole 6.5 s
  /// `checking` phase as unchanged.
  ///
  /// **From the service, not from `firmwareAutoUpdateDataProvider`.** That L1
  /// survives navigation, which is what makes it tempting, but it is only
  /// invalidated after a check — so it can hold a "not busy" from before an install
  /// started, which is precisely the reading that would let a second one through.
  ///
  /// **Best-effort.** A failed read allows the dispatch: the firmware serialises
  /// `fwupd` itself with a `pidof` check, so a second dispatch is untidy rather than
  /// dangerous, and blocking a real update over one diagnostic hiccup trades a real
  /// cost for a cosmetic one. With no reading there is no baseline either — the grace
  /// falls back to its first poll and no code is attributed by having moved.
  Future<FirmwareAutoUpdateUIModel?> _readBeforeDispatch() async {
    try {
      return await _readAutoUpdate();
    } catch (e) {
      logger.w('[FirmwareUpdate] could not read the router state before '
          'dispatching the install — allowing it, with no baseline ($e)');
      return null;
    }
  }

  /// [FirmwareInstallVerdict.alreadyRunning] for a router [before] says is busy,
  /// [FirmwareInstallVerdict.abandoned] for a caller that went away during the read,
  /// or null to dispatch.
  FirmwareInstallResult? _refuseIfBusy(
    FirmwareAutoUpdateUIModel? before,
    bool Function()? isCancelled,
  ) {
    if (before != null && before.isBusy) {
      logger.w('[FirmwareUpdate] refusing the install: the router is already '
          '${before.status.name} (fwup_state=${before.rawState})');
      return FirmwareInstallResult(
        verdict: FirmwareInstallVerdict.alreadyRunning,
        rawState: before.rawState,
      );
    }
    // The read is the first await, so the page may have gone during it.
    if (isCancelled?.call() ?? false) {
      return const FirmwareInstallResult(
          verdict: FirmwareInstallVerdict.abandoned);
    }
    return null;
  }

  /// [send] under the mutation lock — the one place either adapter takes it.
  ///
  /// The lock, and only around the dispatch. The watches after it are `Get`s, which
  /// nothing in this codebase locks — and holding the lock across a loop that may
  /// run for twenty minutes would block every other mutation in the app and sit
  /// under the lock's own 30 s timeout. That timeout is raised as a `TimeoutError`
  /// (#1831), a `ServiceError`, so a dispatch it gives up on leaves here as one and
  /// reaches the failure card through the caller's `on ServiceError` arm — on both
  /// paths, from this one site (#1996).
  Future<T> _dispatch<T>(Future<T> Function() send) => _lock.withLock(send);

  /// Install the image already uploaded to [targetInstance], and watch for the
  /// router refusing it.
  ///
  /// The second adapter (#1996). Same read before the dispatch as [installOta] —
  /// the busy refusal and the baseline — and the same dispatch under the lock. The
  /// watch is different: [_localRefusalWindow] of `fwup_error_code` alone, which is
  /// the window the manual page used to run through the notifier. What `fwup_state`
  /// does during a local install has not been measured, so this adapter does not
  /// read it; if it turns out to move, this is the place to share [_watch] instead.
  ///
  /// Ends [FirmwareInstallVerdict.failed] for a code the router wrote for this
  /// image, [FirmwareInstallVerdict.flashing] when the window runs out with nothing
  /// to say — the caller's cue to wait for the reboot —
  /// [FirmwareInstallVerdict.alreadyRunning] for a busy router, and
  /// [FirmwareInstallVerdict.abandoned] when [isCancelled] says so.
  ///
  /// [onDispatching] and [onDispatched] bracket the dispatch, so the caller's
  /// "preparing" and "installing" phases sit where they always did.
  Future<FirmwareInstallResult> installLocal({
    required int targetInstance,
    void Function()? onDispatching,
    void Function()? onDispatched,
    bool Function()? isCancelled,
  }) async {
    final before = await _readBeforeDispatch();
    final refused = _refuseIfBusy(before, isCancelled);
    if (refused != null) return refused;
    onDispatching?.call();

    await _dispatch(
        () => _dispatchLocalInstall(targetInstance: targetInstance));
    onDispatched?.call();

    final codeBeforeDispatch = before?.errorCode;
    FirmwareInstallResult ending(FirmwareInstallVerdict verdict,
            [FirmwareUpdateErrorCode? errorCode]) =>
        FirmwareInstallResult(
          verdict: verdict,
          errorCode: errorCode,
          codeBeforeDispatch: codeBeforeDispatch,
        );

    final giveUpAt = DateTime.now().add(_localRefusalWindow);
    while (DateTime.now().isBefore(giveUpAt)) {
      final remaining = giveUpAt.difference(DateTime.now());
      await Future<void>.delayed(
          _localPollInterval < remaining ? _localPollInterval : remaining);
      if (isCancelled?.call() ?? false) {
        return ending(FirmwareInstallVerdict.abandoned);
      }
      final named = await failureNamedSince(codeBeforeDispatch);
      if (named != null) return ending(FirmwareInstallVerdict.failed, named);
    }
    return ending(FirmwareInstallVerdict.flashing);
  }

  /// The failure the router has named since [before], or null.
  ///
  /// `sawRun: false` — nothing here reads `fwup_state` — so only a code that
  /// **moved** since the pre-dispatch reading counts, and a [before] of null counts
  /// nothing. See [FirmwareUpdateErrorCode.isAttributable].
  ///
  /// The local window polls it, and `verify()` asks it once after the reboot: a
  /// flash that failed after the router restarted is caught there, a refusal the
  /// router announced before any reboot is caught by the window. A read that fails
  /// names nothing — neither caller can claim anything from it.
  Future<FirmwareUpdateErrorCode?> failureNamedSince(
      FirmwareUpdateErrorCode? before) async {
    final FirmwareUpdateErrorCode code;
    try {
      code = (await _readAutoUpdate()).errorCode;
    } catch (e) {
      logger.d('[FirmwareUpdate] could not read fwup_error_code ($e)');
      return null;
    }
    if (!code.isAttributable(sawRun: false, before: before)) return null;
    logger.w('[FirmwareUpdate] the router named the install failure '
        '(${code.name}), which it did not report before the dispatch');
    return code;
  }

  /// Watch an update this app did not start (REQ-A6).
  ///
  /// Auto-update can begin a flash on its own, and the OTA page can be opened in
  /// the middle of one, so the progress the page shows must not depend on having
  /// dispatched it. Three things differ from [installOta]:
  ///
  /// * **nothing is dispatched** — starting a second install on a router already
  ///   flashing is the failure this entry point exists to prevent;
  /// * **no subscription is opened** — there is no `commandKey` to match a refusal
  ///   against, so the channel could say nothing, and opening one would leave a
  ///   subscription on the router for the length of a flash to no purpose;
  /// * **no grace, and the first read is immediate** — the grace covers a dispatch
  ///   the router has not acted on, which cannot apply here; and the page has
  ///   nothing to draw until a reading lands.
  Future<FirmwareInstallResult> observe({
    FirmwareOtaInstallProgressSink? onProgress,
    bool Function()? isCancelled,
  }) =>
      _watch(
        refusal: () => null,
        dispatched: false,
        otaInstance: null,
        graceFor: Duration.zero,
        delayBeforeFirstRead: false,
        onProgress: onProgress,
        isCancelled: isCancelled,
      );

  /// The poll loop both entry points share.
  ///
  /// [dispatched] is which entry point this is, and it decides what the verdict
  /// may claim: only an install this app started can end in an answer
  /// ([FirmwareInstallVerdict.noUpdateFound]) or a stall of ours
  /// ([FirmwareInstallVerdict.timedOut]), and only one this watch saw running
  /// can be reported as failed. The verdict is final either way — the caller maps
  /// it and does not look at the readings again (#1995).
  Future<FirmwareInstallResult> _watch({
    required OperateResult? Function() refusal,
    required bool dispatched,
    required int? otaInstance,
    required Duration graceFor,
    required bool delayBeforeFirstRead,
    String? stateBeforeDispatch,
    FirmwareUpdateErrorCode? codeBeforeDispatch,
    FirmwareOtaInstallProgressSink? onProgress,
    bool Function()? isCancelled,
  }) async {
    final startedAt = DateTime.now();
    final giveUpAt = startedAt.add(_ceiling);
    final graceEndsAt = startedAt.add(graceFor);

    var sawChecking = false;
    var sawBusy = false;
    var isFirstRead = true;
    var interval = _checkingPollInterval;
    FirmwareOtaInstallProgress? last;

    /// The value `fwup_state` already held before this run could have moved it.
    ///
    /// How a reading is told from an answer. See [defaultStartupGrace] — the
    /// parameter is persistent, so until it *changes* it is still describing the
    /// previous run. Inert on the observe path, where [graceFor] is zero, so the
    /// window is shut before the first read lands.
    ///
    /// Seeded from [stateBeforeDispatch] when the caller has it, and that is the
    /// whole correctness of it: the fallback below captures the *first poll after
    /// the dispatch*, which on a router that starts checking in 34 ms is already
    /// this run's own value. Suppressing that is how a real phase went missing.
    String? stateOnArrival = stateBeforeDispatch;

    FirmwareInstallResult ending(FirmwareInstallVerdict verdict) =>
        FirmwareInstallResult(
          verdict: verdict,
          rawState: last?.rawState ?? '',
          lastProgress: last,
          codeBeforeDispatch: codeBeforeDispatch,
        );

    /// The router's reason, if it named one this run is entitled to own.
    ///
    /// Two conditions, and they are the same pair the check uses. **The run must have
    /// been seen doing something** — a code read on a router this watch never
    /// observed working may be weeks old, and the definition says it survives until
    /// the next operation or the next reboot. **Or the code must have moved** since
    /// the pre-dispatch reading, which only this run could have done.
    ///
    /// **The observe path asks for more**, because nothing was dispatched there:
    /// there is no pre-dispatch baseline, and a check is not evidence of an update —
    /// the auto-update daemon reaches `fwup_state=1` on its own schedule. So the run
    /// must also have been seen in a phase only an update reaches: downloading,
    /// flashing, or the reboot this reading itself reports. This used to be a second
    /// gate in the notifier, over its own copy of the sightings; it is here now so
    /// the verdict is final (#1995).
    FirmwareUpdateErrorCode? attributableFailure(
        FirmwareAutoUpdateUIModel reading) {
      final code = reading.errorCode;
      if (!code.isFailure) return null;
      final sawWork = sawBusy || sawChecking;
      final sawRun = dispatched
          ? sawWork
          : sawWork &&
              (sawBusy || reading.status == FirmwareAutoUpdateStatus.rebooting);
      // The shared rule (#1996). The observe path has no baseline, so `before` is
      // null there and the sighting is all it has.
      if (code.isAttributable(sawRun: sawRun, before: codeBeforeDispatch)) {
        return code;
      }
      logger.i(
          '[FirmwareUpdate] the router reports ${code.name}, but this watch '
          'never saw it working and the code has not moved — not attributing it '
          'to this update');
      return null;
    }

    /// [FirmwareInstallVerdict.failed] for [code], keeping the same evidence.
    FirmwareInstallResult failedWith(FirmwareUpdateErrorCode code) =>
        FirmwareInstallResult(
          verdict: FirmwareInstallVerdict.failed,
          rawState: last?.rawState ?? '',
          lastProgress: last,
          errorCode: code,
          codeBeforeDispatch: codeBeforeDispatch,
        );

    while (DateTime.now().isBefore(giveUpAt)) {
      if (isCancelled?.call() ?? false) {
        logger
            .d('[FirmwareUpdate] stopped watching the OTA install on request');
        return ending(FirmwareInstallVerdict.abandoned);
      }

      if (delayBeforeFirstRead || !isFirstRead) {
        // Clamped to the ceiling rather than slept blind. The busy interval is
        // two seconds against a twenty-minute bound so it makes no practical
        // difference here — but a loop that can sleep past its own deadline has a
        // real upper bound of `ceiling + interval`, and the next caller to shorten
        // one of the two is the one who finds out.
        final remaining = giveUpAt.difference(DateTime.now());
        if (remaining <= Duration.zero) break;
        await Future<void>.delayed(interval < remaining ? interval : remaining);
      }
      isFirstRead = false;

      _throwIfRefused(refusal(), otaInstance);

      final FirmwareAutoUpdateUIModel reading;
      try {
        reading = await _readAutoUpdate();
      } on ServiceError catch (e) {
        // The update's own reboot, or a router that is genuinely unreachable —
        // and the difference is what we have already seen it doing. Only a router
        // observed downloading or flashing gets the benefit of the doubt.
        if (!sawBusy) rethrow;
        logger.i('[FirmwareUpdate] lost the router while it was flashing — '
            'treating it as the reboot (${e.runtimeType})');
        return ending(FirmwareInstallVerdict.flashing);
      }

      stateOnArrival ??= reading.rawState;

      // Nothing this reading says is about this run yet, so nothing is concluded
      // from it and nothing is published. See [defaultStartupGrace]: `fwup_state`
      // is persistent, so a value that has not moved since the dispatch is still
      // the previous update's, and the previous update's 5 read as this one's
      // failure about a second in. Publishing it would be the same mistake one
      // layer up — a stale 3 promotes the phase to `installing` and draws a
      // download that has not started, at whatever percentage the interrupted run
      // stopped at.
      //
      // `last == null` is what makes this "still" rather than "again": it holds
      // only until the first reading is published, so the *first change* ends the
      // window whatever the clock says. Comparing against the arrival value alone
      // would re-gate a genuine 3→0, and waiting out the full grace would delay a
      // router that answered in 200ms.
      if (last == null &&
          reading.rawState == stateOnArrival &&
          DateTime.now().isBefore(graceEndsAt)) {
        // Recorded even though the reading is not this run's, because of what the
        // flag licenses: only "a disconnect or an idle from here is the reboot".
        // Every use of it keeps the user waiting instead of claiming an outcome,
        // which is the right bias when an install is dispatched onto a router
        // already at 3 or 4 — auto-update beating us to it by a second, or the
        // page opened mid-flash before `observe` had read anything. Getting this
        // wrong the other way tells the user their update failed while the router
        // is writing NAND (REQ-A6).
        //
        // `sawChecking` is deliberately not recorded here, and the asymmetry is
        // the point: that one licenses concluding `idle` *inside* the grace, so a
        // stale 1 would let the next 0 report "no update found" before `fwupd` had
        // started — the original bug with an extra step.
        if (reading.status == FirmwareAutoUpdateStatus.downloading ||
            reading.status == FirmwareAutoUpdateStatus.installing) {
          sawBusy = true;
        }
        logger.d('[FirmwareUpdate] fwup_state is still ${reading.rawState} — '
            'the value it had before the dispatch, so waiting rather than '
            'reporting it');
        continue;
      }

      last = last == null
          ? FirmwareOtaInstallProgress.from(reading)
          : last.advancedTo(reading);
      onProgress?.call(last);

      switch (reading.status) {
        // The router has written the image and is going to reboot. `flashing` is
        // exactly that verdict, so this arm ends the watch on the same path the
        // dropped connection and the post-flash `0` already ended on: wait for the
        // router, then let `verify()` say whether it came back on the new build.
        //
        // Until 2026-09-16 this arm read `failed` and returned
        // `FirmwareInstallVerdict.failed` — see
        // [FirmwareAutoUpdateStatus.rebooting]. It reported every successful
        // install as a failure, and the user saw it on the one run that ever
        // reached this state.
        case FirmwareAutoUpdateStatus.rebooting:
          // **Judged before `sawBusy` is set, and that ordering is the whole guard.**
          // `attributableFailure` closes over `sawBusy`, so setting it first would let
          // this reading authorise itself: a page opened on a router parked at
          // `fwup_state=5` — a persistent value, so a killed `fwupd` leaves one — with
          // any standing code would report a failed update from its very first read,
          // on a page where nothing was attempted. Nothing downstream would catch it:
          // this verdict is final (#1995). The `idle` arm below never had the
          // problem: it does not set the flag.
          final failure = attributableFailure(reading);
          sawBusy = true;
          // The one place #211's own state table and our measurement agree exactly:
          // `state=5` with a failure code is a failure, and with no code it is the
          // reboot. A signature or flash failure cannot be followed by a successful
          // boot into the new image, so a code attributable to this run outranks the
          // state. With no code the arm is unchanged, which is the measured success
          // path.
          if (failure != null) {
            logger.w('[FirmwareUpdate] the router reports the update failed '
                '(${failure.name}) at fwup_state=${reading.rawState}');
            return failedWith(failure);
          }
          logger
              .i('[FirmwareUpdate] the router is rebooting into the new image '
                  '(fwup_state=${reading.rawState})');
          return ending(FirmwareInstallVerdict.flashing);

        case FirmwareAutoUpdateStatus.checking:
          sawChecking = true;
          interval = _checkingPollInterval;

        case FirmwareAutoUpdateStatus.downloading:
        case FirmwareAutoUpdateStatus.installing:
          sawBusy = true;
          interval = _busyPollInterval;

        // Never treated as idle and never thrown on: a firmware that grows a
        // sixth `fwup_state` must keep the progress UI running rather than
        // report that nothing is happening (REQ-A7). It polls on the slower
        // cadence because an unknown state is more likely to be a long phase
        // than a fast one.
        case FirmwareAutoUpdateStatus.unknown:
          interval = _busyPollInterval;

        case FirmwareAutoUpdateStatus.idle:
          // The reason first, when there is one this run owns. A failed run rests at
          // `state=0` with `fwup_progress` left at 100 — measured — which is exactly
          // what a reboot looks like from here, and until the error code existed the
          // two were indistinguishable and only the safer claim could be made. Now
          // the router can say which it was, and saying so beats making the user
          // wait out a reboot that is not coming.
          final failure = attributableFailure(reading);
          if (failure != null) {
            logger.w('[FirmwareUpdate] the router reports the update failed '
                '(${failure.name})');
            return failedWith(failure);
          }
          // Busy first: a state that has dropped back to 0 after a flash began is
          // reported as the reboot rather than as an install that evaporated.
          //
          // This is **not** because 0 can only mean the reboot — measured
          // 2026-09-16, a failure lands on 0 too, with `fwup_progress` left at 100
          // (see [FirmwareAutoUpdateStatus]). It is because the two are
          // indistinguishable here and only one of them is safe to claim: telling
          // a user their update failed while the router is writing NAND is the
          // worse mistake, and `verify()` separates them a minute later by
          // comparing versions. So this arm buys time rather than an answer, and
          // `FirmwareFailure.bootedOldImage` is where a real flash failure is
          // finally reported.
          if (sawBusy) return ending(FirmwareInstallVerdict.flashing);
          // Mode 2 checks before it downloads, so an accepted dispatch can end
          // here: the router's own check disagreed with the version we offered.
          // That is an answer only when this watch saw the check — and only on the
          // install path, because on the observe path nobody here asked a question
          // for it to answer.
          if (sawChecking && dispatched) {
            return ending(FirmwareInstallVerdict.noUpdateFound);
          }
          // The other idle, and the reason the two are separate verdicts (#1995):
          // the grace ran out with `fwup_state` never moving, so nothing happened
          // and nothing was found. On the observe path a check seen and finished is
          // the auto-update daemon's own, and ends the same way.
          if (sawChecking || !DateTime.now().isBefore(graceEndsAt)) {
            if (dispatched) {
              logger.w('[FirmwareUpdate] the install was dispatched and the '
                  'router was never seen working — concluding nothing');
            }
            return ending(FirmwareInstallVerdict.idle);
          }
        // Otherwise still inside the grace — keep looking.
      }
    }

    // The ceiling. A router still busy is handed to the reboot wait; one that
    // never got past checking has concluded nothing, and saying "no update found"
    // for it is the substitution this feature exists to avoid.
    //
    // A stall is a claim about an update of ours, so only the install path can
    // make it. On the observe path the same window is a router this page never saw
    // updating, and the answer is that it is not (#1995) — the notifier used to
    // discard the `timedOut` this returned there, every time.
    logger.w('[FirmwareUpdate] stopped watching the OTA install after '
        '${_ceiling.inMinutes}min (fwup_state=${last?.rawState ?? 'unread'})');
    return ending(sawBusy
        ? FirmwareInstallVerdict.flashing
        : dispatched
            ? FirmwareInstallVerdict.timedOut
            : FirmwareInstallVerdict.idle);
  }

  void _throwIfRefused(OperateResult? refusal, int? otaInstance) {
    if (refusal == null) return;
    throw UspCompleteFailureError(
      summary: 'The router refused the firmware install on instance '
          '$otaInstance (${refusal.errorCode}'
          '${refusal.errorMessage != null ? ': ${refusal.errorMessage}' : ''})',
      failures: const [],
    );
  }
}
