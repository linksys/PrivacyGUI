import 'package:equatable/equatable.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_ota_install_progress.dart';

/// How one firmware install ended — either path, the OTA download or a local file
/// (#1996) — or how watching an update this app did not start ended.
///
/// Seven values because the caller does seven different things, and the split is
/// drawn where the *action* differs rather than where the reading does.
///
/// **Each one is the final answer** (#1995). The watch holds the evidence — what
/// it saw the router doing, and the error code before the dispatch — so a caller
/// maps a verdict to what it shows and never re-reads the progress readings to
/// decide what the verdict meant.
enum FirmwareInstallVerdict {
  /// The router is committed and is going to reboot.
  ///
  /// Reached three ways, all of them meaning the same thing to a caller: the read
  /// started failing after `fwup_state` had reached 3 or 4 (the reboot took the
  /// connection with it), the state returned to 0 after having been busy, or the
  /// ceiling elapsed with it still busy. The caller waits for the router to come
  /// back — `enterRecoveryWaiting()` and then `verify()`.
  ///
  /// It is deliberately *not* "the update succeeded". Nothing observable at this
  /// point says the flash worked; `verify()` is what says that, and only for the
  /// master (see the mesh known issues on #1547).
  flashing,

  /// The router ran the install's own check and found nothing to fetch.
  ///
  /// Install path only. It is the boundary case `AutoActivate="true"` creates:
  /// mode 2 checks *before* it downloads, so a dispatch can be accepted and then
  /// find nothing — the version we offered has since been superseded or was never
  /// really there. Only a check the watch **saw** (`fwup_state` reaching 1 after
  /// the dispatch) ends here, so this is the router's answer and the caller may
  /// show it as one.
  noUpdateFound,

  /// The router is not updating, and nothing was concluded from that.
  ///
  /// On the install path: the startup grace ran out with `fwup_state` never
  /// moving. Nothing happened, so nothing was found or denied — on
  /// `2.0.1.26091319` every Update Now ended here (Architecture#194), and showing
  /// it as [noUpdateFound] answered a question the router never took up.
  ///
  /// On the observe path: the update that was running has stopped being visible,
  /// or none was. Also how the observe path ends a failure or a stall it cannot
  /// attribute to a run it saw — nothing was dispatched from there, so there is no
  /// update of ours to report on.
  idle,

  /// The router named a reason the update failed —
  /// [FirmwareInstallResult.errorCode] is which one.
  ///
  /// **This verdict was deleted on 2026-09-16 and is back for a different reason.**
  /// The version that went away keyed off `fwup_state=5`, which is measured to be
  /// the reboot — see [FirmwareAutoUpdateStatus.rebooting] — so nothing could reach
  /// it that was not a success. `fwup_state` still publishes no failure value at
  /// all; what changed is that `fwup_error_code` does
  /// (`linksys/usp_framework#66`), so there is finally something to report a
  /// failure *from* rather than a state to misread.
  ///
  /// It does not replace `verify()`. A flash that fails silently — no code, wrong
  /// bank booted — is still only separable after the reboot by comparing versions,
  /// and `FirmwareFailure.bootedOldImage` is still the answer for it. This verdict
  /// is the case where the router says so before the reboot, which saves the user
  /// the wait rather than replacing the check.
  failed,

  /// The ceiling elapsed and the update never got as far as downloading.
  ///
  /// Install path only. Distinct from [noUpdateFound] because nothing concluded:
  /// the state sat at `1`, or at a value this build does not recognise, for the
  /// whole window. Reporting that as "no update found" would be the one
  /// substitution this feature is written to avoid. The observe path ends the same
  /// window as [idle], because there it is not a run of ours that stalled.
  timedOut,

  /// Nothing was dispatched: the router was already updating when asked.
  ///
  /// Both paths. The notifier is autoDispose, so the OTA page and the manual page
  /// hold different instances and neither can know what the other started — the
  /// router's own `fwup_state` (`FirmwareAutoUpdateUIModel.isBusy`) is the only
  /// thing both can see. A `checking` router counts, because mode 2 checks before it
  /// downloads.
  alreadyRunning,

  /// The caller stopped watching — the page was left, or the flow was cancelled.
  ///
  /// A verdict rather than an exception because nothing went wrong; the poll loop
  /// has to have a way to say "I was asked to stop" that a caller can ignore
  /// without catching anything.
  abandoned,
}

/// The outcome of one install or one `observe()`, with the evidence for it.
class FirmwareInstallResult extends Equatable {
  final FirmwareInstallVerdict verdict;

  /// The router's own reason, for [FirmwareInstallVerdict.failed] only.
  final FirmwareUpdateErrorCode? errorCode;

  /// `fwup_state` as the router last spelled it, or empty if it was never read.
  ///
  /// Carried separately from [lastProgress] so REQ-A7 holds without the UI having
  /// to reach through a nullable: a failure keeps the number the router sent, even
  /// when that number is one this build does not recognise.
  final String rawState;

  /// The last reading taken, for a failure card that wants to say where it stopped.
  final FirmwareOtaInstallProgress? lastProgress;

  /// `fwup_error_code` as it stood before the dispatch, or null when it could not be
  /// read or nothing was dispatched.
  ///
  /// The same reading the watch compared against, handed back so `verify()`'s
  /// post-reboot backstop compares against it too — one baseline per install
  /// (#1996). Before, the notifier took its own copy, and the OTA path once had
  /// none at all (`3b3974e5a`).
  final FirmwareUpdateErrorCode? codeBeforeDispatch;

  const FirmwareInstallResult({
    required this.verdict,
    this.rawState = '',
    this.lastProgress,
    this.errorCode,
    this.codeBeforeDispatch,
  }) : assert(
            verdict != FirmwareInstallVerdict.failed ||
                (errorCode != null &&
                    errorCode != FirmwareUpdateErrorCode.none &&
                    errorCode != FirmwareUpdateErrorCode.unknown &&
                    errorCode != FirmwareUpdateErrorCode.unreported),
            'a failed verdict needs a reason the router actually named');

  bool get isFlashing => verdict == FirmwareInstallVerdict.flashing;

  @override
  List<Object?> get props =>
      [verdict, rawState, lastProgress, errorCode, codeBeforeDispatch];
}
