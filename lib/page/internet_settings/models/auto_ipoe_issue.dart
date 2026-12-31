import 'package:equatable/equatable.dart';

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

  /// The issue of a status with no terminal result yet, as the service maps
  /// it: still in progress, so retryable, and checking goes on.
  static const pending = AutoIPoEIssue(
    category: AutoIPoEIssueCategory.retryable,
    code: 'Unknown',
    retryable: true,
    recoveryAction: AutoIPoERecoveryAction.continueChecking,
  );

  @override
  List<Object?> get props => [category, code, retryable, recoveryAction];
}
