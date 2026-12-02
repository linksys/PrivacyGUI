import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/mode/operation_guard.dart';
import 'package:privacy_gui/core/usp/providers/bridge_request_throttler_provider.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/framework/mode/disruption_class.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_failure.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_ota_check_result.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_ota_install_progress.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_install_result.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_update_phase.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_update_state.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_auto_update_data_provider.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_banks_data_provider.dart';
import 'package:privacy_gui/page/firmware_update/services/firmware_file_picker_service.dart';
import 'package:privacy_gui/page/firmware_update/services/firmware_local_upload_service.dart';
import 'package:privacy_gui/page/firmware_update/services/firmware_router_ota_check_service.dart';
import 'package:privacy_gui/page/firmware_update/services/firmware_install_service.dart';
import 'package:privacy_gui/page/firmware_update/services/firmware_validation_service.dart';
import 'package:privacy_gui/page/firmware_update/services/usp_firmware_update_service.dart';

/// What [FirmwareUpdateNotifier._verify] compares a flash against: the version the
/// image should carry, and the bank it should have booted from.
typedef _VerifyTarget = ({String version, int instance});

/// How a run's reboot wait ended.
enum _RebootWait {
  /// The router came back on this session: verify it.
  cameBack,

  /// It did not, or not on this session: the deadline ran out, the user bailed
  /// out, or the probe ended the session. The recovery framework owns the page.
  notBack,

  /// The mode declined recovery for the reboot, so nothing was waited for.
  notEntered,
}

final firmwareUpdateNotifierProvider =
    AutoDisposeNotifierProvider<FirmwareUpdateNotifier, FirmwareUpdateState>(
  FirmwareUpdateNotifier.new,
);

/// State-machine notifier driving the manual firmware update flow.
///
/// Phases (PR-1 wires the skeleton; later PRs fill in upload / trigger /
/// reboot detect):
///
/// idle → picking → validating → uploading → triggering → installing
///                                                      ↓
///                                              rebooting → verifying → done
///                                                      ↘ failed
class FirmwareUpdateNotifier extends AutoDisposeNotifier<FirmwareUpdateState> {
  FirmwareFilePickerService get _picker =>
      ref.read(firmwareFilePickerServiceProvider);
  FirmwareValidationService get _validator =>
      ref.read(firmwareValidationServiceProvider);
  FirmwareLocalUploadService get _uploader =>
      ref.read(firmwareLocalUploadServiceProvider);
  FirmwareRouterOtaCheckService get _otaChecker =>
      ref.read(firmwareRouterOtaCheckServiceProvider);
  FirmwareInstallService get _installer =>
      ref.read(firmwareInstallServiceProvider);

  /// Holds the picked image bytes off-state. Kept off [FirmwareUpdateState]
  /// because a 70 MB Uint8List does not belong in an equatable comparison
  /// and would dominate any state-diff cost.
  Uint8List? _pickedBytes;

  Uint8List? get pickedBytes => _pickedBytes;

  bool _cancelRequested = false;

  /// Whether an observe watch is already polling.
  ///
  /// One watch at a time, and this is the only entry point that needs saying so.
  /// [_observeRunningOtaInstall] is called on page open **and** by the read-failure
  /// card's retry, so a router that is slow to answer gets a second twenty-minute
  /// poll loop per tap — all of them publishing into one `otaProgress`, and each of
  /// them resetting the `_cancelRequested` flag the others terminate on, so a
  /// `cancel()` in between is undone rather than obeyed.
  bool _observing = false;

  /// The reboot waits in flight, so disposal can end every one of them.
  ///
  /// A wait listens for the shared connection state to leave `waitingForRecovery`,
  /// and a disposed notifier's listeners are closed under it — so without this the
  /// run would sit on a future nothing will ever complete. A set, not one field:
  /// the take-over and a dispatched install can both reach the wait (see
  /// [_dispatching]), and a single field kept only the last of them (#2029 review).
  final _rebootWaits = <Completer<AppConnectionState>>{};

  /// Whether an install this page dispatched is still being watched.
  ///
  /// The two watches overlap by design — the OTA page opens with `loadBanks` and
  /// `_observeRunningOtaInstall` in flight together, and the observe loop keeps
  /// polling for its whole window — so the observe watch can land a verdict about a
  /// router that *this* app has since told to flash. This is how the arm that would
  /// otherwise undo it knows. See [_applyInstallOutcome]'s `idle` case.
  bool _dispatching = false;

  /// Set once, on dispose.
  ///
  /// **Not a crash guard**, despite what this comment used to say. Assigning to a
  /// disposed `Notifier` was measured to be silently tolerated on riverpod 2.6.1 —
  /// both when the whole container goes and when autoDispose collects the provider
  /// under a live one — so the `StateError` the guards were credited with
  /// preventing does not happen. What they prevent is *work*: this notifier's poll
  /// loop can outlive the page by up to twenty minutes, and publishing readings
  /// into a state nobody reads is pointless rather than dangerous. Worth keeping,
  /// and worth not being described as load-bearing safety — the riverpod 3 upgrade
  /// (#1512) is where that distinction gets re-measured.
  bool _disposed = false;

  @override
  FirmwareUpdateState build() {
    ref.onDispose(() {
      _pickedBytes = null;
      // The OTA poll loop's termination condition, from the page's side: it can
      // run for twenty minutes and nothing else would stop it when the page that
      // started it goes away. The upload loop reads the same flag and gains the
      // same property — it could already outlive this notifier, and the first
      // progress callback after disposal is a `StateError`.
      _disposed = true;
      _cancelRequested = true;
      for (final settled in _rebootWaits) {
        if (!settled.isCompleted) {
          settled.complete(AppConnectionState.waitingForRecovery);
        }
      }
    });
    return const FirmwareUpdateState();
  }

  /// Sets state and logs the phase transition.
  void _setState(FirmwareUpdateState newState) {
    final oldPhase = state.phase;
    final newPhase = newState.phase;
    if (oldPhase != newPhase) {
      logger.i('[FirmwareUpdate] phase: $oldPhase → $newPhase');
    }
    state = newState;
  }

  /// Read the router's firmware banks into state.
  ///
  /// Three fields, and the third is not a bank: the same read carries the virtual
  /// `ota` row, so an offer the router is already making becomes this page's opening
  /// verdict without anybody pressing Check. See [_offerAlreadyOnTheRouter] for what
  /// it will and will not overwrite. Inert on the manual page, which reads no
  /// verdict.
  ///
  /// A failure here is [FirmwareUpdateState.stateReadError] and **not** `_fail`.
  /// It used to be `_fail`, which both pages render as "Update failed" with a
  /// `firmware-retry` button wired to `cancel()` — so a router that was merely
  /// unreachable reported a failed update on a page where nothing had been
  /// attempted, and offered a retry that reset the flow instead of re-reading.
  /// Rethrown either way: both call sites handle this and rely on the state
  /// carrying the detail.
  ///
  /// [refresh] is what the read-error card's retry passes, and it is not optional
  /// politeness: once the L1 provider is in `AsyncError`, `ref.read(.future)`
  /// rethrows the *cached* error without going near the router, so a retry that
  /// did not ask for a refetch would redraw the same failure forever. The default
  /// stays `false` because the page-open call wants the cache when there is one.
  ///
  /// **`catch`, not `on ServiceError`.** The bridge does not only fail with one:
  /// a codegen parse of an unexpected payload throws a `TypeError`. A timeout
  /// used to arrive bare too, until #1831 made the lock, the awaiter and the
  /// throttler raise `TimeoutError`. Neither reached the old arm, so neither set
  /// `stateReadError` — and the page's card needs both that field and an
  /// unreadable banks provider, so the result was a firmware page with no card,
  /// no error and nothing to retry.
  Future<void> loadBanks({bool refresh = false}) async {
    try {
      // Read from L1 provider (Single Source of Truth)
      final banksData = refresh
          ? await ref.read(firmwareBanksDataProvider.notifier).refresh()
          : await ref.read(firmwareBanksDataProvider.future);
      _setState(state.copyWith(
        activeBank: banksData.activeBank,
        targetBank: banksData.availableBank,
        otaCheck: _offerAlreadyOnTheRouter(banksData),
        clearStateReadError: true,
      ));
    } catch (e) {
      logger.e('[FirmwareUpdate] loadBanks failed', error: e);
      _setState(state.copyWith(stateReadError: e.toString()));
      rethrow;
    }
  }

  /// The offer the router is **already** making, as the page's opening verdict —
  /// or null to leave the verdict alone.
  ///
  /// The OTA page used to open in `notChecked` however much the router had to say,
  /// so a user who arrived from the dashboard banner met a page with a Check button
  /// and no offer, and had to ask a question that had already been answered. The
  /// banner is built from this same `ota` row.
  ///
  /// Not a claim of our own: `Available` on the virtual `ota` row is the router's
  /// record of its last completed check, by the auto-update daemon or by this app,
  /// and `Available=false` is reported both for "checked, nothing new" and for
  /// "never checked" — so the false case seeds nothing and `notChecked` stands.
  ///
  /// The predicate is [FirmwareBanksData.hasOtaOffer], the one the OTA card and the
  /// dashboard banner read, so the page, the card and the banner cannot disagree.
  /// `Available` alone is not enough: right after an install reboots, the row still
  /// names the build that just went in, and the page offered it again (#1989).
  ///
  /// **Only `notChecked` is replaced**, and null is how `copyWith` is told to leave
  /// the rest. A check that ran in this session is a later answer than the row, and
  /// [loadBanks] is called again by the read-error card's retry — so overwriting
  /// would resurrect the offer a `noUpdateFound` had just ruled out.
  ///
  /// Deliberately **not** gated on `autoupdate_flags`, which is where this parts
  /// company with `firmwareUpdateOfferedVersionProvider`. That gate is there because
  /// the dashboard banner is unsolicited — announcing an update to someone who
  /// turned checking off answers a question they withdrew. This page *is* the
  /// question, and a user who turned auto-update off and then walked to it is asking.
  FirmwareOtaCheckResult? _offerAlreadyOnTheRouter(
      FirmwareBanksData banksData) {
    // `checkFailed` is seedable for the same reason `notChecked` is: a check that
    // failed has said nothing about the firmware on the router, so an offer the router
    // is *still* making is newer information than our failure. Before this it was
    // excluded by being "not notChecked", which left the page unable to ever show a
    // standing offer again — no verdict line, no install action — until another check
    // succeeded. The install path makes the same choice for the same reason: leaving a
    // true, re-tappable offer up beats replacing it with our own denial.
    final verdict = state.otaCheck.verdict;
    if (verdict != FirmwareOtaCheckVerdict.notChecked &&
        verdict != FirmwareOtaCheckVerdict.checkFailed) {
      return null;
    }
    if (!banksData.hasOtaOffer) return null;
    final version = banksData.otaOfferedVersion ?? '';
    logger.i('[FirmwareUpdate] the router is already offering '
        '${version.isEmpty ? 'an unnamed image' : version} — showing it '
        'rather than waiting to be asked to check');
    return FirmwareOtaCheckResult.updateAvailable(version: version);
  }

  /// Ask the router whether a newer firmware exists.
  ///
  /// **This app used to be a client of the Linksys cloud OTA API, and no longer
  /// is. That is a change of client, not the removal of a cloud.** The OTA server
  /// is still what a new image comes from — `fwupd` on the router resolves and
  /// fetches it, which is why `Download()` on the virtual `ota` instance needs no
  /// URL (see [UspFirmwareUpdateService.requestOtaCheck]). What went away is the app
  /// asking that server *itself*: doing so meant assembling a MAC, a model number
  /// and a hardware revision from three other providers to ask a server about a
  /// router it could not see, while the router already knew. So the question goes to
  /// the router — see [FirmwareRouterOtaCheckService] — and the router's firmware
  /// goes to the cloud.
  ///
  /// #1550 parked the direct path rather than deleting it and left when it went as a
  /// separate decision; that decision was made on 2026-09-16, so
  /// `firmware_ota_check_service.dart`, its `FirmwareOtaInfo` and the cloud-URL
  /// install are gone. There is one path from here, not a selected one.
  ///
  /// Returns [FirmwareOtaCheckVerdict.notChecked] — never an error — when the
  /// router has no `ota` row. That is REQ-A1: OEM and rebadged builds never ship
  /// the row, so it is a permanent property of the device rather than a fault, and
  /// it is logged at warning, not error. The caller reads
  /// `FirmwareBanksData.otaInstance` for the same fact to decide whether to offer
  /// the button at all; this arm exists for the race where the row disappears
  /// between the two reads.
  ///
  /// Rethrows [ServiceError] so the view can say the check failed. It must not be
  /// swallowed into `noUpdateFound`: "we could not ask" and "we asked and there is
  /// nothing" are the same sentence to a user and only one of them is true.
  Future<FirmwareOtaCheckResult> checkForUpdate() async {
    // Refused while an update is in flight, and the reason is the phase this method
    // sets. `checkingOta` is a phase with no install card, so a check started during
    // a flash took the "do not power off" card off the screen — and `Download()` at
    // a router writing NAND is a second update dispatched at a busy one. The OTA
    // page's own button is dead in these phases; this is the same refusal at the
    // layer that owns the phase, so it holds for any caller.
    if (state.isUpdating) {
      logger.w('[FirmwareUpdate] not checking for firmware — an update is '
          'already in progress (${state.phase})');
      return const FirmwareOtaCheckResult.notChecked();
    }
    final otaInstance =
        (await ref.read(firmwareBanksDataProvider.future)).otaInstance;
    if (otaInstance == null) {
      logger.w('[FirmwareUpdate] no ota instance — this router cannot be asked '
          'for firmware updates');
      return const FirmwareOtaCheckResult.notChecked();
    }

    _setState(state.copyWith(
      phase: FirmwareUpdatePhase.checkingOta,
      otaCheck: const FirmwareOtaCheckResult.notChecked(),
      clearFailure: true,
    ));

    try {
      final result = await _otaChecker.check(otaInstance: otaInstance.instance);
      final routerFailed =
          result.verdict == FirmwareOtaCheckVerdict.checkFailed;
      // A check the router itself said failed (#1572). It goes into `failure` rather
      // than only into the verdict, because that is where `localizeFirmwareFailure`
      // reads and the reason is the router's own vocabulary — not a `ServiceError`
      // about the transport, which is what the `catch` below handles. The verdict is
      // still published so the card knows to draw no line: a failed check has said
      // nothing about the firmware on the router.
      _setState(state.copyWith(
        phase: FirmwareUpdatePhase.idle,
        otaCheck: result,
        // `clearFailure` is checked first by `copyWith`, so the two are exclusive
        // rather than combined: a router-reported failure sets one, every other
        // verdict clears whatever the last check left.
        // `?? unknown` rather than `!`. The result's constructor asserts a non-null
        // failure code, but asserts are stripped in release — so on a release build a
        // `checkFailed` carrying null would crash here instead of showing anything.
        // `routerUnspecified` is the honest stand-in: the router said the check failed
        // and this build cannot name why, which is exactly what that arm means.
        failure: routerFailed
            ? FirmwareFailure.routerReported(
                result.errorCode ?? FirmwareUpdateErrorCode.routerUnspecified)
            : null,
        clearFailure: !routerFailed,
      ));
      // The check writes `Available`/`Version` on the router, so the L1 cache the
      // dashboard banner and the mascot read from is now stale. Refreshed after
      // the state is published, and guarded: a failed re-read is a stale banner,
      // not a failed check, and turning it into one would report an error for a
      // check the user just watched succeed.
      try {
        await ref.read(firmwareBanksDataProvider.notifier).refresh();
      } on ServiceError catch (e) {
        logger.w('[FirmwareUpdate] post-check banks refresh failed', error: e);
      }
      // And the auto-update reading, which the OTA card's history line is built from
      // (#1572). `firmwareAutoUpdateDataProvider` is **not** autoDispose and is built
      // once by the dashboard orchestrator, so without this the line shows a boot-time
      // snapshot for the whole session: a router that had not checked at boot keeps
      // saying "not checked yet" however many checks run, and a code standing at boot
      // keeps saying the last check did not finish — on top of a check the user just
      // watched succeed. A check moves both values, so this is what makes the line
      // describe the router rather than the launch.
      //
      // **`invalidate`, not `refresh`.** Nothing here wants the value, only for the
      // stale one to go; and `refresh()` publishes an `AsyncError` and rethrows, so a
      // re-read that failed would turn a check the user watched succeed into an error
      // — and on a provider with no live listener it escapes as an uncaught async
      // error rather than reaching the `catch` above. Invalidation is lazy: whoever
      // watches next re-reads, which on this page is the very next frame.
      ref.invalidate(firmwareAutoUpdateDataProvider);
      return result;
    } on ServiceError catch (e) {
      logger.e('[FirmwareUpdate] OTA check failed', error: e);
      _setState(state.copyWith(phase: FirmwareUpdatePhase.idle));
      rethrow;
    } finally {
      // Belt to the `on ServiceError` braces above, and the only thing standing
      // between an unforeseen throw and a button that spins for the rest of the
      // session. `checkingOta` is what makes `AppButton.isLoading` true, and the
      // ticket's own words are that the checking state is driven by this call's
      // lifecycle — so it must not outlive the call, whatever ends it. A no-op on
      // both paths that get here normally: each has already set `idle`.
      if (state.phase == FirmwareUpdatePhase.checkingOta) {
        logger.w('[FirmwareUpdate] OTA check left the phase set — restoring '
            'idle');
        _setState(state.copyWith(phase: FirmwareUpdatePhase.idle));
      }
    }
  }

  /// Open the OS file picker, then run client-side validation. Updates state
  /// to [FirmwareUpdatePhase.validating] then back to a populated
  /// [FirmwareUpdatePhase.idle] on success (caller drives the next phase via
  /// [_triggerInstall]). Returns false if the user cancelled the dialog.
  Future<bool> pickAndValidateFile() async {
    _setState(state.copyWith(
      phase: FirmwareUpdatePhase.picking,
      clearFailure: true,
    ));
    final picked = await _picker.pickFirmwareImage();
    if (picked == null) {
      _setState(state.copyWith(phase: FirmwareUpdatePhase.idle));
      return false;
    }
    _setState(state.copyWith(phase: FirmwareUpdatePhase.validating));
    try {
      final result = await _validator.validate(
        filename: picked.name,
        bytes: picked.bytes,
      );
      _pickedBytes = picked.bytes;
      _setState(state.copyWith(
        phase: FirmwareUpdatePhase.idle,
        selectedFileName: result.filename,
        selectedFileSize: result.size,
        selectedFileMd5: result.md5,
        clearFailure: true,
      ));
      return true;
    } on FirmwareValidationFailure catch (e) {
      logger.w('[FirmwareUpdate] validation failed', error: e);
      // Mapped by `kind`, not by `message`. `message` is the log line — it is
      // English, and it is the field that made twenty-five locales read English
      // when it was copied straight into the state.
      _fail(switch (e.kind) {
        FirmwareValidationFailureKind.empty =>
          const FirmwareFailure.fileEmpty(),
        FirmwareValidationFailureKind.tooSmall =>
          FirmwareFailure.fileTooSmall(sizeBytes: picked.bytes.length),
        FirmwareValidationFailureKind.tooLarge =>
          FirmwareFailure.fileTooLarge(sizeBytes: picked.bytes.length),
        FirmwareValidationFailureKind.unsupportedExtension =>
          const FirmwareFailure.fileTypeUnsupported(),
      });
      return false;
    }
  }

  /// Abandon the flow and go back to the landing state.
  ///
  /// This is what `firmware-retry` — the Try Again on the failure card — calls, so
  /// "back to the landing state" has to mean a page that can start again.
  ///
  /// **The banks survive, and everything else does not.** They are not part of the
  /// flow being abandoned: they are a reading of the router, and both install paths
  /// need `targetBank` to dispatch anything (`_onConfirmOtaInstall` refuses without
  /// it, before its dialog). Wiping them dead-ended the retry this method exists to
  /// offer — "No target bank available" on the second tap, with no way to get the
  /// reading back short of leaving the page, because nothing re-reads on `cancel`.
  ///
  /// The check verdict deliberately does *not* survive: it is stale the moment an
  /// install has been attempted, and leaving it up would re-offer the image whose
  /// install just failed.
  void cancel() {
    _cancelRequested = true;
    _pickedBytes = null;
    _setState(FirmwareUpdateState(
      activeBank: state.activeBank,
      targetBank: state.targetBank,
    ));
  }

  // ─── The runs (#1997) ─────────────────────────────────────────────────────
  //
  // One call per way into an install, each running to a final phase. The pages used
  // to sequence the steps below themselves — in four places in three files — and
  // each step said "stop" in its own way: a throw, a `false`, a `true`, a verdict, a
  // connection state read by the caller. A refusal that did not stop the caller was
  // the shape of three separate bugs (#1572). So the order of the steps, every stop
  // condition, the reboot wait, what `_verify()` compares against, and the baseline
  // it compares with now live here, once. The steps are private (candidate 9), so
  // no page can sequence them again; they are tested through the runs.
  //
  // What the pages keep: the confirm dialog, the target-bank check before it, the
  // snack bars, and the recovery dialog — which they put up when the phase becomes
  // `rebooting`.

  /// The manual page's install: upload → dispatch → refusal window → reboot wait →
  /// verify.
  ///
  /// Verifies against the target bank as it stood when the run began — the page
  /// checked it before its confirm dialog — because the upload went into that slot.
  ///
  /// Returns the install's verdict (`abandoned` if it never reached the dispatch).
  /// Throws only what the page has to say outside the card: the operation guard's
  /// refusal ([UnauthorizedError], which leaves the phase alone on purpose) and a
  /// [ServiceError] from the upload or the dispatch, which the card already shows.
  /// A cancelled upload and a failed verify return normally; both are in state.
  Future<FirmwareInstallResult> runManualInstall({
    required String commandKey,
  }) =>
      _guarded('manual install', () => _manualInstall(commandKey));

  Future<FirmwareInstallResult> _manualInstall(String commandKey) async {
    const nothing =
        FirmwareInstallResult(verdict: FirmwareInstallVerdict.abandoned);
    final target = state.targetBank;
    if (target == null) {
      logger.w('[FirmwareUpdate] no target bank — not installing');
      return nothing;
    }
    try {
      await _runUpload(commandKey: commandKey);
    } on OperationCancelledError {
      // `_runUpload` has already reset the state through `cancel()`.
      return nothing;
    }
    // `_runUpload` fails the phase without throwing when no image was picked; the
    // page used to walk on into the dispatch regardless.
    if (_disposed || state.phase == FirmwareUpdatePhase.failed) return nothing;

    final result = await _triggerInstall(targetInstance: target.instance);
    if (!result.isFlashing) return result;
    await _rebootThenVerify(
      target: (version: target.version, instance: target.instance),
      codeBeforeDispatch: result.codeBeforeDispatch,
    );
    return result;
  }

  /// The OTA page's install, and PnP's firmware stage: dispatch → watch → reboot
  /// wait → verify.
  ///
  /// Verifies against what the page knows when the watch reports the flash — the
  /// spare bank from the banks read and the version the check named — read then
  /// rather than when the run began, because both are readings other things
  /// refresh during a watch that lasts minutes. The router picks the slot, so the
  /// only one it can boot from is the one that was not active.
  ///
  /// [rebootDeadline] bounds the wait for the router to come back; null waits as
  /// long as recovery takes, which on the pages is the recovery dialog's to end.
  /// [verifyAfterReboot] is false for PnP only: setup shows the Wi-Fi credentials
  /// whatever the router does (REQ-B3) and discards this notifier's outcome with
  /// `cancel()`, so a verify there would be seconds of reads for an answer nobody
  /// reads — decided in #1997, and the reason PnP never ran one.
  ///
  /// Returns the watch's verdict, and throws as [runManualInstall] does.
  Future<FirmwareInstallResult> runOtaInstall({
    required int otaInstance,
    Duration? rebootDeadline,
    bool verifyAfterReboot = true,
  }) =>
      _guarded('OTA install', () async {
        final result = await _triggerRouterOtaInstall(otaInstance: otaInstance);
        if (!result.isFlashing) return result;
        await _rebootThenVerify(
          target: _otaVerifyTarget(),
          codeBeforeDispatch: result.codeBeforeDispatch,
          deadline: rebootDeadline,
          verifyAfterReboot: verifyAfterReboot,
        );
        return result;
      });

  /// The OTA page's opening watch, taken through to the end: an update already
  /// running — auto-update starts flashes on its own (REQ-A6) — gets the same reboot
  /// wait and the same verification as one started from the button, rather than a
  /// card that says "installing" forever.
  ///
  /// No baseline: nothing was dispatched from here, so no code can be this page's by
  /// having moved. Rethrows a failed read, which is already in
  /// [FirmwareUpdateState.stateReadError] — this run's failure phase: nothing was
  /// attempted from here, so there is no update to report as failed.
  Future<FirmwareInstallResult> followRunningOtaInstall() =>
      _guarded('take-over of a running install', () async {
        final result = await _observeRunningOtaInstall();
        if (!result.isFlashing) return result;
        await _rebootThenVerify(
            target: _otaVerifyTarget(), codeBeforeDispatch: null);
        return result;
      });

  /// One guard per run, as constitution §13.4.3 asks — instead of one per step
  /// (#1997, architecture review candidate 9).
  ///
  /// A run's phases are spinners and progress screens with no button, and they are
  /// `isUpdating`, which `_firmwareExitGuard` in `route_usp_dashboard.dart`
  /// **silently** vetoes the back arrow on. So an error that escapes a step would
  /// leave the user on a page they cannot leave and that says nothing — which is
  /// what the manual dispatch did, on anything but a `ServiceError`. Whatever is
  /// thrown, the run ends on a phase the user can leave:
  ///
  /// * a [ServiceError] is already on the card — the step that met it failed the
  ///   phase, or, for the mode's refusal, never moved it (#1496) — and is rethrown
  ///   for the page's snack bar;
  /// * anything else is a bug of ours, not the router's answer: logged with its
  ///   stack, wrapped as [UnexpectedError], landed on the same failure phase, and
  ///   rethrown as that.
  ///
  /// Nothing after the flash reaches it: [_verify] puts every outcome on the card
  /// and throws nothing, because by then the install has started and a "could not
  /// start" snack bar would be wrong.
  Future<FirmwareInstallResult> _guarded(
    String run,
    Future<FirmwareInstallResult> Function() body,
  ) async {
    try {
      return await body();
    } on ServiceError catch (e) {
      _landOnAPhaseTheUserCanLeave(e);
      rethrow;
    } catch (e, stack) {
      logger.e('[FirmwareUpdate] the $run failed outside the services',
          error: e, stackTrace: stack);
      final error = UnexpectedError(originalError: e);
      _landOnAPhaseTheUserCanLeave(error);
      Error.throwWithStackTrace(error, stack);
    }
  }

  /// The failure phase, unless the user can already leave the one they are on —
  /// `failed` from the step that threw, the read error a take-over lands on, or
  /// the untouched `idle` of a refusal.
  ///
  /// Nor while an install dispatched from here is running: the phase is that
  /// install's, and a take-over failing beside it must not land it on `failed`
  /// (#2029 review). The dispatch's own failure arrives after its `finally` has
  /// cleared [_dispatching], so its run still lands here.
  void _landOnAPhaseTheUserCanLeave(ServiceError error) {
    if (_disposed || _dispatching || !state.isUpdating) return;
    _fail(FirmwareFailure.serviceError(error));
  }

  /// What an OTA flash is verified against — or null when no spare bank is known,
  /// which only the take-over can reach.
  _VerifyTarget? _otaVerifyTarget() {
    final target = state.targetBank;
    if (target == null) return null;
    // The version the check named, which may be empty — the router publishes
    // `Available=true` with no `Version`, and an update nobody here started has no
    // check behind it at all. `_verify()` treats a version mismatch as a warning and
    // the bank flip as the verdict, so an empty one costs nothing.
    return (version: state.otaCheck.version, instance: target.instance);
  }

  /// The reboot wait and then [_verify], for a flash that has committed.
  ///
  /// [verifyAfterReboot] false stops after the wait, leaving the phase at
  /// `rebooting` for the caller to clear. A recovery the mode declines ends on
  /// `idle`, with no wait and no verify.
  Future<void> _rebootThenVerify({
    required _VerifyTarget? target,
    required FirmwareUpdateErrorCode? codeBeforeDispatch,
    Duration? deadline,
    bool verifyAfterReboot = true,
  }) async {
    // A page torn down while the watch's last read was in flight. The pages used to
    // stop on `!context.mounted` here, and it matters more than tidiness: recovery
    // is app-wide — it parks SSE and starts the probe loop — so entering it for a
    // page that is gone would put the whole app into a reboot wait nobody watches,
    // and `ref` is no longer readable anyway.
    if (_disposed) return;
    final wait = await _awaitReboot(deadline: deadline);
    if (_disposed) return;
    if (wait == _RebootWait.notEntered) {
      // The mode says the reboot does not interrupt its path, so the state never
      // left `authenticated` and nobody saw the router go: a bank read now could
      // call a flash that is still writing "booted the old image". `rebooting` was
      // not set either — it puts the recovery dialog up, and that dialog pops only
      // on a transition into `authenticated` that would never come — so the page
      // goes back to `idle`, which the user can leave. Both modes recover from a
      // firmware upgrade today, so this is a belt (#2029 review).
      cancel();
      return;
    }
    // A user who bailed out, or a serial that did not match: the recovery framework
    // and the route redirect own the page from here. A deadline that ran out leaves
    // the connection waiting on purpose — the probe loop is still what will notice
    // the router return, and claiming a session here would be claiming one nobody
    // has seen.
    if (wait != _RebootWait.cameBack || !verifyAfterReboot) return;

    if (target == null) {
      // Nothing told this page which slot the image went into, so there is no bank
      // flip to check. Back to idle rather than claiming an outcome — and it must go
      // somewhere, because `rebooting` is `isUpdating` and `_firmwareExitGuard`
      // would leave the back arrow vetoed.
      logger.w('[FirmwareUpdate] the router rebooted after an update this page '
          'did not start, and no target bank is known — nothing to verify');
      cancel();
      return;
    }
    await _verify(
      expectedVersion: target.version,
      expectedActiveInstance: target.instance,
      codeBeforeDispatch: codeBeforeDispatch,
    );
  }

  /// Enter recovery for the reboot and wait for the router to come back.
  ///
  /// [_RebootWait.cameBack] when it came back on this session (`authenticated`).
  /// Ends on any state other than `waitingForRecovery`: the probe can also end the
  /// session — a serial mismatch means a different router — and there is nothing
  /// to wait for after that.
  Future<_RebootWait> _awaitReboot({Duration? deadline}) async {
    // `enterWaiting` can decline — the proximity strategy decides whether a trigger
    // needs recovery on this surface — and then the state never leaves
    // `authenticated`, so a listener would wait out the whole deadline for a reboot
    // nobody is watching.
    if (!_enterRecoveryWaiting()) {
      logger.i('[FirmwareUpdate] recovery was not entered for the firmware '
          'reboot (${ref.read(appConnectionStateProvider).name})');
      return _RebootWait.notEntered;
    }

    final settled = Completer<AppConnectionState>();
    _rebootWaits.add(settled);
    final sub =
        ref.listen<AppConnectionState>(appConnectionStateProvider, (_, next) {
      if (next != AppConnectionState.waitingForRecovery &&
          !settled.isCompleted) {
        settled.complete(next);
      }
    });
    try {
      // The deadline is an answer, not a failure: whether the router came back in
      // time. So it is a value, and nothing is thrown for it (#1831).
      final next = deadline == null
          ? await settled.future
          : await settled.future.timeout(deadline,
              onTimeout: () => AppConnectionState.waitingForRecovery);
      if (next == AppConnectionState.waitingForRecovery) {
        if (!_disposed) {
          logger.w('[FirmwareUpdate] the router did not come back within '
              '${deadline?.inSeconds}s of the firmware reboot');
        }
        return _RebootWait.notBack;
      }
      logger.i('[FirmwareUpdate] the router came back after the firmware '
          'update (${next.name})');
      return next == AppConnectionState.authenticated
          ? _RebootWait.cameBack
          : _RebootWait.notBack;
    } finally {
      sub.close();
      _rebootWaits.remove(settled);
    }
  }

  /// Pushes the previously-picked firmware image to the router via
  /// chunkedPush. Sets uploading phase, drives the progress fields, and
  /// returns once all chunks are accepted. Does NOT trigger the flash —
  /// caller drives [_triggerInstall] next so the confirm dialog can sit
  /// between the two stages.
  ///
  /// `transportLoss` — **manual firmware update is a local-only feature**, and
  /// the class doc is worth reading before touching this: the upload is not
  /// broken under Remote Assistance, it is simply not offered there. The router-side
  /// OTA is the remote answer for the same need, and [_triggerRouterOtaInstall] below
  /// is allowed in every mode.
  ///
  /// Refused before the state moves, so the view never shows an upload screen for
  /// an upload that will not happen — and refused by throwing, because
  /// [runManualInstall] would otherwise fall straight through to
  /// [_triggerInstall] and then to a recovery wait for a reboot nobody asked for.
  ///
  /// This is the seam #1496's own analysis could not have used: one line later,
  /// the OTA path and this one converge on the same `_enterRecoveryWaiting()` and
  /// the same recovery dialog, so nothing downstream can tell them apart.
  Future<void> _runUpload({required String commandKey}) async {
    ref.read(operationGuardProvider).enforce(DisruptionClass.transportLoss,
        operation: 'local firmware upload');
    final bytes = _pickedBytes;
    final md5 = state.selectedFileMd5;
    if (bytes == null || md5 == null) {
      _fail(const FirmwareFailure.noImageSelected());
      return;
    }
    _cancelRequested = false;
    final total = _uploader.totalFragmentsFor(bytes.length);
    _setState(state.copyWith(
      phase: FirmwareUpdatePhase.uploading,
      uploadedChunks: 0,
      totalChunks: total,
      clearFailure: true,
    ));
    try {
      await _uploader.uploadFile(
        bytes: bytes,
        md5: md5,
        commandKey: commandKey,
        isCancelled: () => _cancelRequested,
        onProgress: (sent, t) {
          state = state.copyWith(
            phase: FirmwareUpdatePhase.uploading,
            uploadedChunks: sent,
            totalChunks: t,
          );
        },
      );
    } on OperationCancelledError {
      // Ahead of the ServiceError arm, which would report it as a failure.
      logger.i('[FirmwareUpdate] upload cancelled by user');
      cancel();
      rethrow;
    } on ServiceError catch (e) {
      logger.e('[FirmwareUpdate] upload failed', error: e);
      _fail(FirmwareFailure.serviceError(e));
      rethrow;
    }
  }

  /// Tells the router to install an image it already holds.
  ///
  /// `transientRestart`, and this is not a loophole in the block above: pushing
  /// the bytes is what needs the router's own host, installing them only restarts
  /// the box. Classifying this by the flow it belongs to rather than by what it
  /// costs is exactly the mistake `DisruptionClass` exists to prevent — and in
  /// Remote Assistance it is unreachable regardless, because [runManualInstall]
  /// stops as soon as [_runUpload] throws.
  ///
  /// The install module's local adapter does the work (#1996): one read before the
  /// dispatch (the busy refusal and the baseline), the dispatch under the lock, and
  /// the 60 s window in which the router may refuse the image — the window the view
  /// used to run as a separate step.
  ///
  /// Returns the module's verdict, and **only `flashing` has a reboot behind it** —
  /// the window ran out with nothing said. The busy refusal, a refusal the router
  /// named and a page that went away are all already in state.
  ///
  /// A return value rather than a throw, and rather than nothing: the OTA path
  /// already hands its caller a verdict and the view gates the reboot wait on
  /// `result.isFlashing`, which is why the same refusal there is harmless. This one
  /// returned `void`, so the only caller could not tell a refusal from a dispatch and
  /// carried on into a 60 s poll, the recovery dialog and `_verify()` — ending in a
  /// fabricated `bootedOldImage` that also **overwrote** the correct
  /// `updateAlreadyRunning`. A throw would be wrong for the same reason it is wrong
  /// on the check: being told "one is already running" is an answer, not an error.
  Future<FirmwareInstallResult> _triggerInstall({
    required int targetInstance,
  }) async {
    ref.read(operationGuardProvider).enforce(DisruptionClass.transientRestart,
        operation: 'local firmware install');
    // Read before the first await, for the yield hazard [_triggerRouterOtaInstall]
    // documents: a page torn down during the module's first read must not make this
    // `ref.read` throw. The module asks [_cancelRequested] after that read instead.
    final installer = _installer;
    try {
      final result = await installer.installLocal(
        targetInstance: targetInstance,
        onDispatching: () =>
            _setState(state.copyWith(phase: FirmwareUpdatePhase.triggering)),
        onDispatched: () =>
            _setState(state.copyWith(phase: FirmwareUpdatePhase.installing)),
        isCancelled: () => _cancelRequested,
      );
      _applyInstallOutcome(result, dispatched: true);
      return result;
    } on ServiceError catch (e) {
      logger.e('[FirmwareUpdate] triggerInstall failed', error: e);
      _fail(FirmwareFailure.serviceError(e));
      rethrow;
    }
  }

  /// Tells the router to fetch and install a newer firmware over its own uplink.
  ///
  /// **The only OTA install.** Until 2026-09-16 a `triggerOtaInstall` sat here too,
  /// taking a `firmwareUrl` that only the cloud OTA API could supply; #1550
  /// replaced the cloud check with the router's own and left that method parked
  /// with no caller, and it is now deleted along with the rest of the cloud path —
  /// there will be no cloud-supplied-URL install. This asks the router the same way
  /// the check does — `FirmwareImage.{ota}.Download()` with no URL — with
  /// `AutoActivate` flipped, which on this firmware selects `fwupd -m 2`: check,
  /// download, flash, reboot.
  ///
  /// Returns the watch's verdict; **`flashing` is not success.** It means the
  /// router is committed and has stopped answering, which is what a reboot looks
  /// like from here. [runOtaInstall] drives the rest — the reboot wait, then
  /// [_verify] — exactly as [runManualInstall] does for the manual path; the page
  /// puts the recovery dialog up off the phase.
  ///
  /// `transientRestart`, allowed on every surface, and it is the half of the
  /// firmware pair that is easy to get wrong. An OTA is the *more* alarming of the
  /// two to watch — the router downloads, flashes and reboots — and it is also the
  /// one that works remotely, because the router fetches over its own uplink and
  /// nothing on the agent's path is destroyed. Together with [_runUpload], which is
  /// refused there, the two are the whole argument for naming consequences instead
  /// of operations.
  Future<FirmwareInstallResult> _triggerRouterOtaInstall({
    required int otaInstance,
  }) async {
    ref.read(operationGuardProvider).enforce(DisruptionClass.transientRestart,
        operation: 'router OTA firmware install');
    // **Read before the first await.** The module's read before the dispatch is the
    // first place this method yields, and a page torn down during it would make a
    // later `ref.read` throw `StateError: Tried to read a provider from a
    // ProviderContainer that was already disposed` — a bookkeeping error standing in
    // front of whatever the caller was going to hear, which is the defect `a failure
    // after the page is gone does not throw` exists to catch. Disposal sets
    // [_cancelRequested], which the module asks after that read.
    final installer = _installer;
    _cancelRequested = false;
    try {
      final result = await installer.installOta(
        otaInstance: otaInstance,
        // Only once the router has been read and found free: a busy router is
        // refused by the module before the phase moves, because the manual page may
        // have started an install this notifier cannot see (#1996).
        onDispatching: () {
          _dispatching = true;
          _setState(state.copyWith(
            // Not `installing`: mode 2 checks before it downloads, and the router
            // can take a few seconds to start. `triggering` is the phase whose card
            // says "preparing", and the first busy reading moves it on.
            phase: FirmwareUpdatePhase.triggering,
            clearFailure: true,
            clearOtaProgress: true,
          ));
        },
        // `isRunning`, not `isInstalling`: this dispatch is what started the
        // router's check, so its own `fwup_state=1` is progress on something the
        // user asked for. See [FirmwareOtaInstallProgress.isInstalling].
        onProgress: (progress) =>
            _publishOtaProgress(progress, dispatched: true),
        isCancelled: () => _cancelRequested,
      );
      _applyInstallOutcome(result, dispatched: true);
      return result;
    } on ServiceError catch (e) {
      logger.e('[FirmwareUpdate] router OTA install failed', error: e);
      _fail(FirmwareFailure.serviceError(e));
      rethrow;
    } finally {
      // A throw that is not a `ServiceError` leaves `triggering` set here; the
      // run's guard is what lands it on a phase the user can leave (§13.4.3).
      _dispatching = false;
    }
  }

  /// Watch an update this app did not start (REQ-A6).
  ///
  /// Auto-update can begin a flash on its own, so the OTA page can be opened in
  /// the middle of one and has to show it rather than offering to start a second.
  /// Nothing is dispatched here — see [FirmwareInstallService.observe].
  ///
  /// A read failure lands in [FirmwareUpdateState.stateReadError] rather than
  /// failing a phase, for the same reason as [loadBanks]: nothing was attempted,
  /// so there is no update to report as failed.
  ///
  /// Returns [FirmwareInstallVerdict.abandoned] without polling when a watch is
  /// already running — see [_observing]. `abandoned` because that is already the
  /// verdict meaning "this call is not the one that will answer", and
  /// [_applyInstallOutcome] deliberately writes nothing for it.
  Future<FirmwareInstallResult> _observeRunningOtaInstall() async {
    if (_observing) {
      logger.d('[FirmwareUpdate] already watching the router firmware state — '
          'not starting a second poll loop');
      return const FirmwareInstallResult(
          verdict: FirmwareInstallVerdict.abandoned);
    }
    _observing = true;
    _cancelRequested = false;
    try {
      final result = await _installer.observe(
        // `isInstalling`, not `isRunning`: nothing was dispatched from here, so a
        // reading of `fwup_state=1` is the auto-update daemon's own scheduled check
        // and not an update in progress. See
        // [FirmwareOtaInstallProgress.isInstalling] for what promoting it costs.
        onProgress: (progress) =>
            _publishOtaProgress(progress, dispatched: false),
        isCancelled: () => _cancelRequested,
      );
      _applyInstallOutcome(result, dispatched: false);
      return result;
    } catch (e) {
      // `catch`, not `on ServiceError` — same argument as [loadBanks]: the two
      // reads share one field and one card, and a throw that is not a
      // `ServiceError` leaves the page exactly as unreadable.
      logger.w('[FirmwareUpdate] could not read the router firmware state',
          error: e);
      if (!_disposed) {
        // And gives back a phase its own readings promoted (an unrecognised
        // `fwup_state`, REQ-A7): `installing` with no watch behind it is a page
        // the exit guard will not let the user leave. Not while an install
        // dispatched from here runs: that `installing` is the install's, as in
        // [_publishOtaProgress] (#2029 review).
        _setState(state.copyWith(
          stateReadError: e.toString(),
          phase: !_dispatching && state.phase == FirmwareUpdatePhase.installing
              ? FirmwareUpdatePhase.idle
              : null,
        ));
      }
      rethrow;
    } finally {
      _observing = false;
    }
  }

  /// One `fwup_state` reading, published for the progress card to draw.
  ///
  /// The phase moves to `installing` off a reading rather than off a timer: the
  /// card must not claim the router is writing an image while it is still deciding
  /// whether there is one.
  ///
  /// [dispatched] — same word, same meaning as [_applyInstallOutcome]'s: this
  /// reading belongs to an install started from this page. It decides which of the
  /// reading's two predicates promotes the phase, and that follows from the entry
  /// point rather than being a tuning knob —
  /// [FirmwareOtaInstallProgress.isInstalling] carries the argument. Both are false
  /// for `idle` and `failed`, so those always leave the phase where it was and
  /// [_applyInstallOutcome] decides it.
  void _publishOtaProgress(
    FirmwareOtaInstallProgress progress, {
    required bool dispatched,
  }) {
    if (_disposed) return;
    // Drawn, never judged. What a reading licenses the verdict to claim is the
    // watch's decision (#1995): this notifier used to keep its own copy of the
    // sightings here, and decide from it what `idle` and `failed` had meant.
    //
    // The two watches run concurrently and write one `otaProgress`, so the loser of
    // that race has to be named. It is the observe one: an install dispatched from
    // here has a percentage and a phase the user is watching, and the observe watch
    // is a second sampler of the same router — one reading behind, and needing only
    // to be idle for a moment to blank the download percentage off the card and
    // leave the generic "updating firmware" copy in its place. The verdict half of
    // this is [_applyInstallOutcome]'s `idle` arm.
    if (!dispatched && _dispatching) return;
    final promote = dispatched ? progress.isRunning : progress.isInstalling;
    _setState(state.copyWith(
      otaProgress: progress,
      phase: promote ? FirmwareUpdatePhase.installing : null,
    ));
  }

  /// What each of the watch's six endings means for the page.
  ///
  /// **A mapping, not a second judgement** (#1995). Whether an idle router was an
  /// answer, and whether a failure was this update's, are decided by the watch from
  /// what it saw — see [FirmwareInstallVerdict]. This notifier used to re-derive
  /// both from its own copy of the readings, and the two copies could disagree.
  ///
  /// [dispatched] decides one thing only: whether the observe watch is the one to
  /// stand down. Both reads the OTA page opens with run concurrently, so an observe
  /// loop can land a verdict about a router *this* app has since told to flash —
  /// see the `idle` arm.
  void _applyInstallOutcome(
    FirmwareInstallResult result, {
    required bool dispatched,
  }) {
    if (_disposed) return;
    switch (result.verdict) {
      case FirmwareInstallVerdict.flashing:
        // Not `rebooting`. That phase belongs to `_enterRecoveryWaiting()`, which
        // also parks the SSE channel and starts the probe loop — the run calls it
        // next, and setting the phase here would show the reboot copy without any
        // of the machinery behind it.
        _setState(state.copyWith(phase: FirmwareUpdatePhase.installing));

      case FirmwareInstallVerdict.noUpdateFound:
        // Mode 2's own check, seen by the watch, disagreed with the version we
        // offered. An answer, so the card says it.
        _setState(state.copyWith(
          phase: FirmwareUpdatePhase.idle,
          otaCheck: const FirmwareOtaCheckResult.noUpdateFound(),
          clearOtaProgress: true,
        ));

      case FirmwareInstallVerdict.idle:
        // An observe loop that was polling a non-idle `fwup_state` can reach `idle`
        // *while a dispatched install is running* — and unguarded this arm would
        // then reset the phase, clear the progress and re-offer "Update Now" on top
        // of a router that is flashing.
        if (!dispatched && _dispatching) {
          // Nothing is written: the phase and `otaProgress` belong to the dispatched
          // install, and clearing them would drop the download percentage off the
          // card in the middle of the flash.
          logger.i(
              '[FirmwareUpdate] the observe watch read an idle router while '
              'an install dispatched from here is still running — leaving the '
              'install to report itself');
          return;
        }
        // Nothing was concluded, so the verdict on the card stays. On the install
        // path that keeps the offer up when the router never started — on
        // `2.0.1.26091319` every Update Now ended here, and the page used to answer
        // it with "No new firmware was found" about a router still offering the
        // update. The offer is both true and re-tappable.
        //
        // **And the phase goes back**, which is the part that is not tidiness.
        // [_publishOtaProgress] promotes `installing` off an `unknown` reading on
        // purpose (REQ-A7), and `installing` is `isUpdating`, which
        // `_firmwareExitGuard` in `route_usp_dashboard.dart` **silently** vetoes the
        // back arrow on. A watch that saw an unrecognised value and then concluded
        // nothing would otherwise leave the user on a page with no card, no error,
        // and a back arrow that does nothing at all.
        //
        // **Only a phase this watch set.** On the install path that is all of them.
        // On the observe path it is `installing` alone: the loop runs for as long as
        // the router reads busy or unknown, so a check the user pressed under it —
        // whose own 1 → 0 this watch then reads as idle — or a reboot wait a run
        // entered meanwhile is not this watch's to end.
        _setState(state.copyWith(
          phase: dispatched || state.phase == FirmwareUpdatePhase.installing
              ? FirmwareUpdatePhase.idle
              : null,
          clearOtaProgress: true,
        ));

      case FirmwareInstallVerdict.failed:
        // The router named the reason (#1572), for a run the watch saw.
        //
        // `?? routerUnspecified` rather than `!`: the result's assert is gone in
        // release, and a crash is a worse answer than "the router did not say why".
        _fail(FirmwareFailure.routerReported(
            result.errorCode ?? FirmwareUpdateErrorCode.routerUnspecified));

      case FirmwareInstallVerdict.timedOut:
        // Never `noUpdateFound`. The router stopped reporting; that is not the
        // same as the router having nothing to report, and substituting one for
        // the other is the failure this work package is arranged to prevent.
        // Two reasons, because "the last state was 3" and "there was never a
        // state" are different sentences. The first version of this passed the
        // literal `unread` into the placeholder, which is an English word in
        // twenty-five translated sentences — a placeholder can only carry a token
        // that reads the same in every language, and `5` is one while a word is not.
        _fail(result.rawState.isEmpty
            ? const FirmwareFailure.progressStalledNoReading()
            : FirmwareFailure.progressStalled(fwupState: result.rawState));

      case FirmwareInstallVerdict.alreadyRunning:
        // Nothing was dispatched, and the phase never moved: the module refuses a
        // busy router before it calls back to dispatch.
        _fail(const FirmwareFailure.updateAlreadyRunning());

      case FirmwareInstallVerdict.abandoned:
        // Deliberately nothing. The user cancelled or the page went away, and
        // `cancel()` has already replaced the whole state — writing a verdict over
        // it would put a card back on a page that has been left.
        break;
    }
  }

  /// Hands off recovery to the shared [AppConnectionStateNotifier]:
  /// transitions the connection state to `waitingForRecovery` so the
  /// existing probe loop (health → session restore → fingerprint) runs
  /// and the SSE channel is parked. Called by the runs' reboot wait; the
  /// firmware pages put their recovery dialog up when the phase becomes
  /// `rebooting` (`showFirmwareRecoveryDialogOnReboot`).
  ///
  /// Returns whether recovery was entered, and only then sets `rebooting`: a mode
  /// can decline, and a dialog put up for a recovery nobody entered would wait for
  /// a transition that never comes (#2029 review).
  bool _enterRecoveryWaiting({
    Duration cooldown = const Duration(seconds: 60),
  }) {
    final entered = ref.read(appConnectionStateProvider.notifier).enterWaiting(
          context: RecoveryContext(
            trigger: RecoveryTrigger.operationalFirmwareUpgrade,
            cooldown: cooldown,
          ),
        );
    if (entered) {
      _setState(state.copyWith(phase: FirmwareUpdatePhase.rebooting));
    }
    return entered;
  }

  /// Say whether the router came back on the image it was given: done, or failed
  /// with the reason.
  ///
  /// [expectedActiveInstance] is the bank the flash went into — the one that was
  /// not active — and the bank flip is the verdict. [expectedVersion] may be empty
  /// (a manual upload's image is not parsed, and an offer can be unnamed); a
  /// mismatch is logged, never failed. [codeBeforeDispatch] is the install's own
  /// baseline, so a `fwup_error_code` only counts if it moved since the dispatch;
  /// null attributes nothing (the take-over, or a baseline that could not be read).
  ///
  /// **Throws nothing.** Every outcome is on the card: the install has started by
  /// now, and the run's caller must not hear a failed verification as an install
  /// that did not start.
  Future<void> _verify({
    required String expectedVersion,
    required int expectedActiveInstance,
    FirmwareUpdateErrorCode? codeBeforeDispatch,
  }) async {
    _setState(state.copyWith(phase: FirmwareUpdatePhase.verifying));

    try {
      // Post-reboot settle: SSE reconnects and dashboard providers refetch
      logger.d('[FirmwareUpdate] verify: post-reboot settle (3s)...');
      await Future<void>.delayed(const Duration(seconds: 3));

      // Wait for throttler to be idle (SSE reconnect may trigger other requests)
      //
      // **Bounded, and it has to be.** This runs immediately after a firmware
      // reboot — exactly when in-flight bridge requests were cut off mid-flight —
      // and `whenIdle()` is a bare completer with no timeout of its own, so an
      // `_active` count that never returns to 0 would park the whole verify here
      // with the phase already set to `verifying`. Fifteen seconds and then
      // continue rather than fail: the settle is best-effort, the retry below is
      // what actually copes with TR-181 still coming up, and a settle that timed
      // out is not evidence about the flash.
      logger.d('[FirmwareUpdate] verify: waiting for throttler idle...');
      await ref
          .read(bridgeRequestThrottlerProvider)
          .whenIdle()
          .timeout(const Duration(seconds: 15), onTimeout: () {});

      // Fetch banks with retry (also retry if banks empty — TR-181 may not be ready)
      FirmwareBanksData? banksData;
      const maxAttempts = 3;
      for (var attempt = 1; attempt <= maxAttempts; attempt++) {
        try {
          logger.d(
              '[FirmwareUpdate] verify: calling notifier.refresh() (attempt $attempt/$maxAttempts)...');
          banksData =
              await ref.read(firmwareBanksDataProvider.notifier).refresh();
          logger.d('[FirmwareUpdate] verify: got '
              '${banksData.physicalBanks.length} banks');
          // Counted over physical banks: a table holding only the virtual OTA
          // row is TR-181 still coming up, and treating it as "banks read"
          // would fail the update with "expected bank not present".
          if (banksData.physicalBanks.isNotEmpty) break;
          // Empty banks — TR-181 not ready yet, retry
          logger.w('[FirmwareUpdate] verify: empty banks, retrying...');
          if (attempt == maxAttempts) {
            _fail(const FirmwareFailure.banksUnreadableAfterReboot());
            return;
          }
          await Future<void>.delayed(const Duration(seconds: 3));
        } catch (e) {
          logger.w(
              '[FirmwareUpdate] verify: refresh failed (attempt $attempt/$maxAttempts)',
              error: e);
          if (attempt == maxAttempts) rethrow;
          await Future<void>.delayed(const Duration(seconds: 3));
        }
      }
      // Structural, not by argument. The loop's three exits all leave this
      // non-null today — break on a non-empty read, return after `_fail`, rethrow
      // on the last attempt — but a fourth exit added later would have turned the
      // `!` this replaces into a `TypeError` thrown inside `verifying`, i.e. into
      // the trap the `finally` below exists to close.
      if (banksData == null) {
        _fail(const FirmwareFailure.banksUnreadableAfterReboot());
        return;
      }
      // Physical banks only. Every check below is about which slot the router
      // booted from, and the virtual OTA instance is not a slot: it would be
      // counted by the multi-Active consistency check and could be matched as
      // the expected instance if the router renumbers.
      final banks = banksData.physicalBanks;

      logger.d(
          '[FirmwareUpdate] verify: banks=${banks.map((b) => '${b.instancePath}:${b.status}').join(', ')}'
          ', expectedActiveInstance=$expectedActiveInstance, expectedVersion=$expectedVersion');

      // **The router's own reason first, when it named one this install produced.**
      // Everything below infers a failure from the *shape* of the bank table, and all
      // three sentences are about a reboot: "restarted but did not start the new
      // firmware", "image N was not reported after the router restarted". An image the
      // router refused at verification never got as far as a reboot, so those
      // sentences are wrong twice — and the true one is sitting in
      // `fwup_error_code`, where a failed manual upload was measured leaving it and
      // leaving nothing else at all (2026-09-17: code `5`, `fwup_state` 0, banks
      // unchanged, **zero log lines**).
      //
      // Owned only if it moved since [codeBeforeDispatch] — the reading the install
      // itself took — because on the manual path nothing clears it between runs
      // inside a boot. The run passes it; nothing holds it in between (#1997).
      //
      // **Whether an install failed comes from `fwup_error_code`, never from a row's
      // `Status`.** Until `linksys/usp_framework#66`, `sysmngr` reported
      // `InstallationFailed` for the ota row at `fwup_state=5` — the *reboot* — so a
      // verdict read off that word turned every successful install into a failure.
      // What a physical bank's `Status` *can* answer is which image is booted, and
      // the bank-flip check below reads it for exactly that.
      final named = await _installer.failureNamedSince(codeBeforeDispatch);
      if (named != null) {
        _fail(FirmwareFailure.routerReported(named));
        return;
      }

      // Verify: check for inconsistent multi-Active state
      final activeBanks = banks.where((b) => b.isActive).toList();
      if (activeBanks.length > 1) {
        _fail(FirmwareFailure.multipleActiveBanks(count: activeBanks.length));
        return;
      }

      // Find the expected bank
      final match =
          banks.where((b) => b.instance == expectedActiveInstance).firstOrNull;
      if (match == null) {
        _fail(FirmwareFailure.expectedBankMissing(
            instance: expectedActiveInstance));
        return;
      }

      // Verify bank flip: expected instance should now be Active
      if (!match.isActive) {
        _fail(FirmwareFailure.bootedOldImage(
            instance: expectedActiveInstance, status: match.status));
        return;
      }

      // Version match check (secondary, optional for manual update)
      // For manual uploads, expectedVersion may be empty (we don't parse the
      // firmware file's embedded version). Bank flip is the primary check.
      if (expectedVersion.isNotEmpty && match.version != expectedVersion) {
        logger.w('[FirmwareUpdate] verify: version mismatch '
            '(expected=$expectedVersion, got=${match.version}), but bank flip succeeded');
      }
      // Bank flip succeeded — mark as done
      _setState(state.copyWith(
        phase: FirmwareUpdatePhase.done,
        activeBank: match,
      ));
    } catch (e) {
      // `catch`, not the `on ServiceError` this replaces — same argument as
      // [loadBanks] and the running-install observer, and here it was load-bearing:
      // `firmwareBanksDataProvider.refresh()` rethrows whatever it got, so a raw
      // USP error or a bare `TimeoutException` arrived unchanged, missed the arm
      // entirely, and never reached `_fail()`. The call sites' own `catch (_)` then
      // swallowed it on the premise that a failure card had already been
      // published — which for that path was false.
      //
      // **And nothing is rethrown** (#1997): the install has started by now, the
      // card says what happened, and the run's caller must not hear it as a
      // dispatch that failed.
      logger.e('[FirmwareUpdate] verify failed', error: e);
      _fail(e is ServiceError
          ? FirmwareFailure.serviceError(e)
          : const FirmwareFailure.banksUnreadableAfterReboot());
    } finally {
      // `verifying` is `isUpdating`, and `_firmwareExitGuard` in
      // `route_usp_dashboard.dart` returns `!state.isUpdating` — it **silently**
      // vetoes the Navigator pop, so a phase left set traps the user on a page with
      // no card explaining why. Not the run's guard: that one sees throws, and this
      // covers a return.
      //
      // **`failed`, not `idle`.** This runs after the router has flashed and
      // rebooted; an unverified flash must not read as
      // "nothing happened". `banksUnreadableAfterReboot` is the honest sentence for
      // every way out of here — "The router restarted, but its firmware information
      // could not be read."
      //
      // **Unreachable as written, and kept anyway.** The `catch` above is total
      // now, so every throw already lands on `_fail`; what this guards is the next
      // edit — an early `return` added above without a phase, or a narrowing of
      // that catch back to a type, which is exactly how the trap got here. The
      // consequence of being wrong is a page the user cannot leave and cannot read,
      // which is worth one `if` that normally does nothing.
      if (!_disposed && state.phase == FirmwareUpdatePhase.verifying) {
        logger.w('[FirmwareUpdate] verify left the phase set — reporting the '
            'firmware state as unread rather than leaving the page locked');
        _fail(const FirmwareFailure.banksUnreadableAfterReboot());
      }
    }
  }

  /// Move to [FirmwareUpdatePhase.failed] carrying a reason the view can translate.
  ///
  /// Took a `String` until this was localized, and that signature was the defect:
  /// this class has no `BuildContext`, so every sentence the thirteen callers passed
  /// was English in all 26 locales. The type is now the guard — there is no
  /// fourteenth caller that can pass copy.
  ///
  /// **And it logs here, once**, which is what the move to a value would otherwise
  /// have cost. The old English string was at least readable in the console; a
  /// reason carrying a count or a bank status is not, unless something writes it
  /// down. Six of the callers log nothing of their own, so without this line the
  /// only record of "three banks claimed to be active" would be a screenshot.
  void _fail(FirmwareFailure failure) {
    logger.w('[FirmwareUpdate] failed: $failure');
    _setState(state.copyWith(
      phase: FirmwareUpdatePhase.failed,
      failure: failure,
    ));
  }
}
