import 'package:equatable/equatable.dart';
import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_models.dart';

enum AutoIPoEIssueCategory {
  retryable,
  validation,
  provider,
  runtime,
  unknown,
}

/// The settings sections of the Auto-IPoE form. The form uses it to tell a
/// mode that takes parameters from one that takes none.
enum AutoIPoEFieldGroup {
  none,
  mode,
  biglobeStaticIp,
  standardIpip,
  v6PlusStaticIp,
  transixStaticIp,
  asahiNetStaticIp,
  xpassStaticIp,
}

enum AutoIPoERecoveryAction {
  none,
  continueChecking,
  retrySetup,
  scheduledRetry,
}

class AutoIPoEIssue extends Equatable {
  const AutoIPoEIssue({
    required this.category,
    required this.code,
    required this.retryable,
    this.recoveryAction = AutoIPoERecoveryAction.none,
  });

  final AutoIPoEIssueCategory category;
  final String code;
  final bool retryable;
  final AutoIPoERecoveryAction recoveryAction;

  bool get requiresFreshApply =>
      recoveryAction == AutoIPoERecoveryAction.retrySetup;
  bool get hasScheduledRecovery =>
      recoveryAction == AutoIPoERecoveryAction.scheduledRetry;

  @override
  List<Object?> get props => [category, code, retryable, recoveryAction];
}

class AutoIPoEIssueMapper {
  const AutoIPoEIssueMapper._();

  static const _retryableTokens = <String>{
    'wan6',
    'ipv6prefix',
    'prefixnotready',
    'prefixunavailable',
    'dad',
    'connectivity',
    'internetconnect',
    'networkunavailable',
    'temporar',
    'timeout',
    'notready',
    'pending',
    'alreadyrunning',
  };

  static const _providerTokens = <String>{
    'provider',
    'credential',
    'authentication',
    'ruleapi',
    'ddns',
  };

  static const _validationTokens = <String>{
    'missing',
    'invalid',
    'unsupportedmode',
    'disabled',
    'requiredparameter',
  };

  static const _runtimeTokens = <String>{
    'execution',
    'resetfailed',
    'refreshfailed',
    'featurenotsupported',
  };

  static const _endedRetryTokens = <String>{
    'failed',
    'timeout',
    'unavailable',
    'wan6notready',
    'prefixnotready',
  };

  static const _knownTerminalFailureCodes = <String>{
    'WaitingForIPv6',
    'DADPending',
    'DADDuplicate',
    'ConnectivityFailed',
    'MAPEInterfaceDown',
    'DSLiteInterfaceDown',
    'IPIPInterfaceDown',
    'ProviderUnavailable',
    'CompletionUnconfirmed',
    'ProcessFailed',
    'StateCommitFailed',
    'InvalidBIGLOBEStaticIPSettings',
    'BIGLOBECredentialsHandoffFailed',
    'InvalidMode',
    'Disabled',
    'AlreadyRunning',
    'ResetFailed',
    'reset_failed',
    'FeatureNotSupported',
  };

  /// The issue an Apply's [status] reports, read under the terminal-result
  /// contract: only a terminal result for the Apply ends it.
  static AutoIPoEIssue from({required AutoIPoEStatus status}) {
    final terminalFailure = status.hasTerminalApplyFailure
        ? _terminalFailureCode(status.terminalResult?.reason)
        : null;
    final terminalBusy = status.hasTerminalApplyBusy;
    final terminalBusyReason =
        terminalBusy ? status.terminalResult?.reason : null;
    final terminalRetryScheduled = status.hasTerminalApplyRetryScheduled;
    final terminalRetryScheduledReason =
        terminalRetryScheduled ? status.terminalResult?.reason : null;
    final statusError =
        status.hasTerminalApplyFailure ? status.lastError : null;
    final terminalResultPending = status.isTerminalApplyResultPending;
    final explicitCategory = _firstText(status.errorCategory);
    final explicitRetryable =
        terminalResultPending || terminalBusy || terminalRetryScheduled
            ? true
            : status.retryable;
    final code = _firstText(
          terminalRetryScheduledReason,
          terminalBusyReason,
          terminalFailure,
          statusError,
        ) ??
        'Unknown';
    final normalized = '${explicitCategory ?? ''} $code'.toLowerCase();
    final retryable = explicitRetryable ??
        explicitCategory?.toLowerCase().contains('retry') == true ||
            _containsAny(normalized, _retryableTokens);
    final category = terminalRetryScheduled
        ? AutoIPoEIssueCategory.provider
        : retryable
            ? AutoIPoEIssueCategory.retryable
            : _category(explicitCategory, normalized);
    final failedOperation =
        !terminalResultPending && status.hasTerminalApplyOutcome;
    return AutoIPoEIssue(
      category: category,
      code: code,
      retryable: retryable,
      recoveryAction: terminalRetryScheduled
          ? AutoIPoERecoveryAction.scheduledRetry
          : !retryable
              ? AutoIPoERecoveryAction.none
              : failedOperation
                  ? AutoIPoERecoveryAction.retrySetup
                  : AutoIPoERecoveryAction.continueChecking,
    );
  }

  /// The issue a refused request reports: [error] is the receipt's error
  /// code. No job ran, so only the code says what went wrong.
  static AutoIPoEIssue fromRejection(String error) {
    final code = _firstText(error) ?? 'Unknown';
    final normalized = ' $code'.toLowerCase();
    final retryable = _containsAny(normalized, _retryableTokens);
    // A refusal whose code says an earlier attempt ended needs a new Apply;
    // any other retryable refusal is waiting on a job still running.
    final failedOperation =
        _containsAny(code.toLowerCase(), _endedRetryTokens) && retryable;
    return AutoIPoEIssue(
      category: retryable
          ? AutoIPoEIssueCategory.retryable
          : _category(null, normalized),
      code: code,
      retryable: retryable,
      recoveryAction: !retryable
          ? AutoIPoERecoveryAction.none
          : failedOperation
              ? AutoIPoERecoveryAction.retrySetup
              : AutoIPoERecoveryAction.continueChecking,
    );
  }

  static AutoIPoEIssueCategory _category(
    String? explicitCategory,
    String normalized,
  ) {
    final explicit = explicitCategory?.toLowerCase() ?? '';
    if (explicit.contains('validation')) {
      return AutoIPoEIssueCategory.validation;
    }
    if (explicit.contains('provider')) {
      return AutoIPoEIssueCategory.provider;
    }
    if (explicit.contains('runtime')) {
      return AutoIPoEIssueCategory.runtime;
    }
    if (_containsAny(normalized, _validationTokens)) {
      return AutoIPoEIssueCategory.validation;
    }
    if (_containsAny(normalized, _providerTokens)) {
      return AutoIPoEIssueCategory.provider;
    }
    if (_containsAny(normalized, _runtimeTokens)) {
      return AutoIPoEIssueCategory.runtime;
    }
    return AutoIPoEIssueCategory.unknown;
  }

  static bool _containsAny(String value, Set<String> tokens) {
    return tokens.any(value.contains);
  }

  static String? _terminalFailureCode(String? reason) {
    if (reason == null || reason.isEmpty) {
      return null;
    }
    if (_knownTerminalFailureCodes.contains(reason) ||
        (reason.startsWith('Missing') && reason.endsWith('Settings'))) {
      return reason;
    }
    // The backend may add a new stable reason before the UI knows how to
    // explain it. Fail closed with generic guidance instead of guessing a
    // category from a substring or accidentally presenting success.
    return 'ExecutionFailed';
  }

  static String? _firstText(
    Object? first, [
    Object? second,
    Object? third,
    Object? fourth,
  ]) {
    for (final value in [first, second, third, fourth]) {
      final text = value?.toString().trim();
      if (text != null && text.isNotEmpty) {
        return text;
      }
    }
    return null;
  }
}
