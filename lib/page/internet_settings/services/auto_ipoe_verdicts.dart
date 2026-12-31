import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_models.dart';
import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_snapshot.dart';

/// What the Auto-IPoE adapter's results mean: which terminal results count,
/// whether an Apply or Reset ended and how, and whether IPoE is up now
/// (#2189). Only the services read the adapter's exit codes, reasons and
/// operation names; the pages get the verdicts.
///
/// Two verdicts answer two questions (decided on #2189): [isUp] is "is IPoE
/// up now", which PnP's Internet check asks; [outcomeOf] is "how did this
/// request end", which the pages ask about the request they sent. They share
/// one rule for "up".
abstract final class AutoIPoEVerdicts {
  /// The operation an Apply's terminal result names.
  static const applyOperation = 'auto_ipoe';

  /// The operation a Reset's terminal result names.
  static const resetOperation = 'reset';

  // ---------------------------------------------------------------------------
  // Terminal results.
  // ---------------------------------------------------------------------------

  /// Whether [r] is one the contract allows: each phase with the exit code,
  /// reason and connectivity it must carry.
  static bool isValid(AutoIPoETerminalResult r) {
    return switch (r.phase) {
      AutoIPoETerminalPhase.completed =>
        r.exitCode == 0 && r.reason == 'Completed' && r.connectivityVerified,
      AutoIPoETerminalPhase.busy =>
        r.exitCode == 75 && r.reason == 'Busy' && !r.connectivityVerified,
      AutoIPoETerminalPhase.retryScheduled => r.exitCode == 0 &&
          r.reason == 'RetryScheduled' &&
          !r.connectivityVerified,
      AutoIPoETerminalPhase.failed => r.reason != 'Completed' &&
          r.reason != 'Busy' &&
          r.reason != 'RetryScheduled' &&
          !r.connectivityVerified,
    };
  }

  static bool _is(AutoIPoETerminalResult? r, AutoIPoETerminalPhase phase,
          String operation) =>
      r != null && isValid(r) && r.operation == operation && r.phase == phase;

  // ---------------------------------------------------------------------------
  // A status, under the terminal-result contract.
  // ---------------------------------------------------------------------------

  /// Whether the Apply is conclusively known to have failed: only a valid
  /// result correlated to the Apply says so. The apply state can briefly show
  /// a stale or log-derived Failed while the current result is still pending.
  static bool applyFailed(AutoIPoEStatus s) =>
      _is(s.terminalResult, AutoIPoETerminalPhase.failed, applyOperation);

  static bool applyBusy(AutoIPoEStatus s) =>
      _is(s.terminalResult, AutoIPoETerminalPhase.busy, applyOperation);

  static bool applyRetryScheduled(AutoIPoEStatus s) => _is(
      s.terminalResult, AutoIPoETerminalPhase.retryScheduled, applyOperation);

  static bool _applyCompleted(AutoIPoEStatus s) =>
      _is(s.terminalResult, AutoIPoETerminalPhase.completed, applyOperation);

  /// Whether the Apply ended other than by completing.
  static bool applyEnded(AutoIPoEStatus s) =>
      applyFailed(s) || applyBusy(s) || applyRetryScheduled(s);

  /// Whether the Apply has no terminal result yet.
  static bool applyPending(AutoIPoEStatus s) =>
      !_applyCompleted(s) && !applyEnded(s);

  /// Whether the backend verified the connection the Apply set up.
  ///
  /// DHCPAuto is a valid Auto-mode outcome behind an upstream router. A DHCP
  /// lease alone must never complete IPoE setup or satisfy a static-mode
  /// request.
  static bool backendVerified(AutoIPoEStatus s) {
    if (s.runtimeKind == AutoIPoERuntimeType.dhcpAuto &&
        (s.selectedMode != AutoIPoEMode.auto ||
            s.connectivityVerified != true)) {
      return false;
    }
    return _applyCompleted(s);
  }

  /// "Is IPoE up now": enabled, active, not busy, and connected as the
  /// backend verified it.
  static bool isUp(AutoIPoEStatus s) =>
      !s.isBusy &&
      s.isEnabled &&
      s.applyState == AutoIPoEApplyState.active &&
      s.connectivityVerified == true &&
      backendVerified(s);

  // ---------------------------------------------------------------------------
  // How the job a snapshot describes ended.
  // ---------------------------------------------------------------------------

  /// How the job a status describes ended, from its [runtime] and the
  /// [exitCode] its status carries, read as an Apply or, with [reset], as a
  /// Reset. The caller matches the job to its own request first
  /// (`AutoIPoESnapshot.outcomeFor`).
  static AutoIPoEOutcome outcomeOf(
    AutoIPoEStatus runtime,
    int? exitCode, {
    required bool reset,
  }) {
    if (runtime.isBusy || exitCode == null) return AutoIPoEOutcome.pending;
    if (exitCode == 75 || applyBusy(runtime)) return AutoIPoEOutcome.busy;
    if (applyRetryScheduled(runtime)) return AutoIPoEOutcome.retryScheduled;
    if (exitCode != 0) return AutoIPoEOutcome.failed;
    if (reset) {
      final terminal = runtime.terminalResult;
      return runtime.lastResult == 'ResetCompleted' &&
              terminal?.operation == resetOperation &&
              terminal?.phase == AutoIPoETerminalPhase.completed &&
              terminal?.exitCode == 0 &&
              terminal?.reason == 'ResetCompleted' &&
              terminal?.connectivityVerified == false
          ? AutoIPoEOutcome.succeeded
          : AutoIPoEOutcome.failed;
    }
    // Not busy here, so this is the same rule as [isUp].
    return isUp(runtime) ? AutoIPoEOutcome.succeeded : AutoIPoEOutcome.failed;
  }

  // ---------------------------------------------------------------------------
  // ResolvePending receipts.
  // ---------------------------------------------------------------------------

  /// Whether [receipt] fenced [submission]: the backend never saw it, and has
  /// now refused it for good.
  static bool fences(AutoIPoEReceipt receipt, AutoIPoESubmission submission) =>
      receipt.cancelled &&
      !receipt.accepted &&
      receipt.requestId == submission.requestId &&
      receipt.operationId == submission.requestId;

  /// Whether [receipt] proves [submission]'s job ended, so a newer job may
  /// replace it: an accepted job's terminal result, or a refusal of a claimed
  /// Apply that preparation failed. Never true for a fenced or running job.
  static bool provesEnded(
    AutoIPoEReceipt receipt,
    AutoIPoESubmission submission,
  ) {
    final terminal = receipt.status.terminalResult;
    // Preparation can reject a claimed Apply before a worker is accepted.
    // Its durable failure still retires this UUID after newer work starts.
    final rejectedApply = !submission.reset &&
        !receipt.accepted &&
        receipt.error?.trim().isNotEmpty == true &&
        receipt.exitCode != null &&
        receipt.exitCode != 0 &&
        _is(terminal, AutoIPoETerminalPhase.failed, applyOperation);
    return (receipt.accepted || rejectedApply) &&
        !receipt.cancelled &&
        receipt.requestId == submission.requestId &&
        receipt.operationId == submission.requestId &&
        !receipt.status.isBusy &&
        receipt.exitCode != null &&
        terminal?.exitCode == receipt.exitCode &&
        terminal?.operation ==
            (submission.reset ? resetOperation : applyOperation);
  }
}
