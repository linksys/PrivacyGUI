import 'package:equatable/equatable.dart';
import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_issue.dart';
import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_models.dart';

enum AutoIPoEOutcome {
  idle,
  pending,
  succeeded,
  failed,
  busy,
  retryScheduled,
  rejected
}

/// A persisted correlation key contains no ISP credentials or settings.
class AutoIPoESubmission extends Equatable {
  const AutoIPoESubmission(this.requestId, {required this.reset});
  final String requestId;
  final bool reset;
  @override
  List<Object?> get props => [requestId, reset];
}

/// One bounded read from the native USP adapter, preserving the original forms.
class AutoIPoESnapshot extends Equatable {
  const AutoIPoESnapshot({
    this.capabilities = const AutoIPoECapabilities.init(),
    this.capabilitiesAvailable = true,
    this.settings = const AutoIPoESettings.init(),
    this.runtime = const AutoIPoEStatus.init(),
    this.log = const AutoIPoELog.init(),
    this.requestId,
    this.operationId,
    this.exitCode,
    this.progress = const AutoIPoEReconciliationProgress.initial(),
    this.issue = AutoIPoEIssue.pending,
  });
  final AutoIPoECapabilities capabilities;

  /// The step the runtime's phase stands for, worked out by the service
  /// (#2189). Not part of equality: it follows [runtime].
  final AutoIPoEReconciliationProgress progress;

  /// What the runtime says went wrong, as the service maps it (#2189). Not
  /// part of equality: it follows [runtime].
  final AutoIPoEIssue issue;

  /// An unreadable capability leaf is different from an unsupported router.
  final bool capabilitiesAvailable;
  final AutoIPoESettings settings;
  final AutoIPoEStatus runtime;
  final AutoIPoELog log;
  final String? requestId;
  final String? operationId;
  final int? exitCode;

  AutoIPoEOutcome outcomeFor(AutoIPoESubmission? submission) {
    if (submission == null) return AutoIPoEOutcome.idle;
    if (requestId != submission.requestId ||
        operationId != submission.requestId) {
      return AutoIPoEOutcome.pending;
    }
    if (runtime.isBusy || exitCode == null) return AutoIPoEOutcome.pending;
    if (exitCode == 75 || runtime.hasTerminalApplyBusy) {
      return AutoIPoEOutcome.busy;
    }
    if (runtime.hasTerminalApplyRetryScheduled) {
      return AutoIPoEOutcome.retryScheduled;
    }
    if (exitCode != 0) return AutoIPoEOutcome.failed;
    if (submission.reset) {
      final terminal = runtime.terminalResult;
      return runtime.lastResult == 'ResetCompleted' &&
              terminal?.operation == 'reset' &&
              terminal?.phase == AutoIPoETerminalPhase.completed &&
              terminal?.exitCode == 0 &&
              terminal?.reason == 'ResetCompleted' &&
              terminal?.connectivityVerified == false
          ? AutoIPoEOutcome.succeeded
          : AutoIPoEOutcome.failed;
    }
    return runtime.isEnabled &&
            runtime.applyState == AutoIPoEApplyState.active &&
            runtime.connectivityVerified == true &&
            runtime.hasVerifiedBackendConnectivity
        ? AutoIPoEOutcome.succeeded
        : AutoIPoEOutcome.failed;
  }

  @override
  List<Object?> get props => [
        capabilities,
        capabilitiesAvailable,
        settings,
        runtime,
        log,
        requestId,
        operationId,
        exitCode,
      ];
}

/// Native command acknowledgment, distinct from verified Internet completion.
class AutoIPoEReceipt extends Equatable {
  const AutoIPoEReceipt(
      {required this.accepted,
      this.cancelled = false,
      this.error,
      this.requestId,
      this.operationId,
      this.exitCode,
      this.status = const AutoIPoEStatus.init(),
      this.rejection});
  final bool accepted;

  /// What a refusal says went wrong, as the service maps its error (#2189);
  /// null when the request was accepted. Not part of equality: it follows
  /// [error].
  final AutoIPoEIssue? rejection;
  final bool cancelled;
  final String? error;
  final String? requestId;
  final String? operationId;
  final int? exitCode;
  final AutoIPoEStatus status;
  @override
  List<Object?> get props =>
      [accepted, cancelled, error, requestId, operationId, exitCode, status];
}
