import 'package:equatable/equatable.dart';

enum AutoIPoEMode {
  disabled,
  auto,
  biglobeStaticIp,
  standardIpip,
  v6PlusStaticIp,
  ocnVirtualConnectStaticIp,
  transixStaticIp,
  asahiNetStaticIp,
  xpassStaticIp,
  ocxHikariV6ixStaticIp,
}

enum AutoIPoERuntimeType {
  none,
  dhcpAuto,
  mape,
  dsLite,
  ipip6,
  unknown,
}

enum AutoIPoEApplyState {
  idle,
  applying,
  active,
  failed,
  resetting,
}

/// The runtime progress phase the backend reports (read by the service's
/// `AutoIPoEWire.progressPhase`; an unknown one reads as none).
enum AutoIPoEProgressPhase {
  detecting,
  provisioning,
  applyingNetwork,
  validatingTunnel,
  checkingInternet,
  retryScheduled,
  completed,
  failed,
}

enum AutoIPoETerminalPhase {
  completed,
  failed,
  busy,
  retryScheduled,
}

class AutoIPoETerminalResult extends Equatable {
  const AutoIPoETerminalResult({
    required this.phase,
    required this.operation,
    required this.exitCode,
    required this.reason,
    required this.connectivityVerified,
  });

  static const applyOperation = 'auto_ipoe';

  final AutoIPoETerminalPhase phase;
  final String operation;
  final int exitCode;
  final String reason;
  final bool connectivityVerified;

  bool get isValid {
    return switch (phase) {
      AutoIPoETerminalPhase.completed =>
        exitCode == 0 && reason == 'Completed' && connectivityVerified,
      AutoIPoETerminalPhase.busy =>
        exitCode == 75 && reason == 'Busy' && !connectivityVerified,
      AutoIPoETerminalPhase.retryScheduled =>
        exitCode == 0 && reason == 'RetryScheduled' && !connectivityVerified,
      AutoIPoETerminalPhase.failed => reason != 'Completed' &&
          reason != 'Busy' &&
          reason != 'RetryScheduled' &&
          !connectivityVerified,
    };
  }

  bool isSuccessfulFor(String expectedOperation) =>
      isValid &&
      operation == expectedOperation &&
      phase == AutoIPoETerminalPhase.completed;

  bool isFailureFor(String expectedOperation) =>
      isValid &&
      operation == expectedOperation &&
      phase == AutoIPoETerminalPhase.failed;

  bool isBusyFor(String expectedOperation) =>
      isValid &&
      operation == expectedOperation &&
      phase == AutoIPoETerminalPhase.busy;

  bool isRetryScheduledFor(String expectedOperation) =>
      isValid &&
      operation == expectedOperation &&
      phase == AutoIPoETerminalPhase.retryScheduled;

  @override
  List<Object?> get props => [
        phase,
        operation,
        exitCode,
        reason,
        connectivityVerified,
      ];
}

class AutoIPoESecret extends Equatable {
  const AutoIPoESecret({this.value, this.hasStoredValue = false});

  final String? value;
  final bool hasStoredValue;

  AutoIPoESecret copyWith({String? value, bool? hasStoredValue}) {
    return AutoIPoESecret(
      value: value ?? this.value,
      hasStoredValue: hasStoredValue ?? this.hasStoredValue,
    );
  }

  @override
  List<Object?> get props => [value, hasStoredValue];
}

class AutoIPoECapabilities extends Equatable {
  const AutoIPoECapabilities({
    required this.isSupported,
    required this.supportedModes,
  });

  final bool isSupported;
  final List<AutoIPoEMode> supportedModes;

  const AutoIPoECapabilities.init()
      : isSupported = false,
        supportedModes = const [];

  AutoIPoECapabilities copyWith({
    bool? isSupported,
    List<AutoIPoEMode>? supportedModes,
  }) {
    return AutoIPoECapabilities(
      isSupported: isSupported ?? this.isSupported,
      supportedModes: supportedModes ?? this.supportedModes,
    );
  }

  @override
  List<Object?> get props => [isSupported, supportedModes];
}

class AutoIPoELog extends Equatable {
  const AutoIPoELog({required this.content});

  final String content;

  const AutoIPoELog.init() : content = '';

  @override
  List<Object?> get props => [content];
}

/// Determinate five-stage progress for one Auto-IPoE operation, worked out by
/// the service from the phase the backend reports
/// (`AutoIPoEService.progressOf`). Tunnel validation and the connectivity
/// attempts share step 4.
class AutoIPoEReconciliationProgress extends Equatable {
  const AutoIPoEReconciliationProgress({required this.currentStep});

  static const int totalSteps = 5;
  static const int statusCheckingStep = 1;
  static const int providerSettingsStep = 2;
  static const int applyingNetworkStep = 3;
  static const int tunnelValidationStep = 4;
  static const int connectivityCheckingStep = 4;

  final int currentStep;

  const AutoIPoEReconciliationProgress.initial()
      : currentStep = statusCheckingStep;

  double get value => currentStep / totalSteps;

  @override
  List<Object?> get props => [currentStep];
}

class StandardIPIPSettings extends Equatable {
  const StandardIPIPSettings({
    this.ipv6Remote,
    this.ipv6InterfaceId,
    this.ipv4Address,
  });

  final String? ipv6Remote;
  final String? ipv6InterfaceId;
  final String? ipv4Address;

  StandardIPIPSettings copyWith({
    String? ipv6Remote,
    String? ipv6InterfaceId,
    String? ipv4Address,
  }) {
    return StandardIPIPSettings(
      ipv6Remote: ipv6Remote ?? this.ipv6Remote,
      ipv6InterfaceId: ipv6InterfaceId ?? this.ipv6InterfaceId,
      ipv4Address: ipv4Address ?? this.ipv4Address,
    );
  }

  @override
  List<Object?> get props => [ipv6Remote, ipv6InterfaceId, ipv4Address];
}

class BiglobeStaticIPSettings extends Equatable {
  const BiglobeStaticIPSettings({
    this.userId = const AutoIPoESecret(),
    this.userPassword = const AutoIPoESecret(),
  });

  final AutoIPoESecret userId;
  final AutoIPoESecret userPassword;

  BiglobeStaticIPSettings copyWith({
    AutoIPoESecret? userId,
    AutoIPoESecret? userPassword,
  }) {
    return BiglobeStaticIPSettings(
      userId: userId ?? this.userId,
      userPassword: userPassword ?? this.userPassword,
    );
  }

  @override
  List<Object?> get props => [userId, userPassword];
}

class V6PlusStaticIPSettings extends Equatable {
  const V6PlusStaticIPSettings({
    this.ipv6Remote,
    this.ipv6InterfaceId,
    this.ipv4Address,
    this.userId,
    this.userPassword = const AutoIPoESecret(),
  });

  final String? ipv6Remote;
  final String? ipv6InterfaceId;
  final String? ipv4Address;
  final String? userId;
  final AutoIPoESecret userPassword;

  V6PlusStaticIPSettings copyWith({
    String? ipv6Remote,
    String? ipv6InterfaceId,
    String? ipv4Address,
    String? userId,
    AutoIPoESecret? userPassword,
  }) {
    return V6PlusStaticIPSettings(
      ipv6Remote: ipv6Remote ?? this.ipv6Remote,
      ipv6InterfaceId: ipv6InterfaceId ?? this.ipv6InterfaceId,
      ipv4Address: ipv4Address ?? this.ipv4Address,
      userId: userId ?? this.userId,
      userPassword: userPassword ?? this.userPassword,
    );
  }

  @override
  List<Object?> get props => [
        ipv6Remote,
        ipv6InterfaceId,
        ipv4Address,
        userId,
        userPassword,
      ];
}

class TransixStaticIPSettings extends Equatable {
  const TransixStaticIPSettings({
    this.ipv6Remote,
    this.ipv6InterfaceId,
    this.ipv4Address,
    this.updateUserId,
    this.updatePassword = const AutoIPoESecret(),
  });

  final String? ipv6Remote;
  final String? ipv6InterfaceId;
  final String? ipv4Address;
  final String? updateUserId;
  final AutoIPoESecret updatePassword;

  TransixStaticIPSettings copyWith({
    String? ipv6Remote,
    String? ipv6InterfaceId,
    String? ipv4Address,
    String? updateUserId,
    AutoIPoESecret? updatePassword,
  }) {
    return TransixStaticIPSettings(
      ipv6Remote: ipv6Remote ?? this.ipv6Remote,
      ipv6InterfaceId: ipv6InterfaceId ?? this.ipv6InterfaceId,
      ipv4Address: ipv4Address ?? this.ipv4Address,
      updateUserId: updateUserId ?? this.updateUserId,
      updatePassword: updatePassword ?? this.updatePassword,
    );
  }

  @override
  List<Object?> get props => [
        ipv6Remote,
        ipv6InterfaceId,
        ipv4Address,
        updateUserId,
        updatePassword,
      ];
}

class AsahiNetStaticIPSettings extends Equatable {
  const AsahiNetStaticIPSettings({
    this.authenticationKey,
    this.authenticationPassword = const AutoIPoESecret(),
  });

  final String? authenticationKey;
  final AutoIPoESecret authenticationPassword;

  AsahiNetStaticIPSettings copyWith({
    String? authenticationKey,
    AutoIPoESecret? authenticationPassword,
  }) {
    return AsahiNetStaticIPSettings(
      authenticationKey: authenticationKey ?? this.authenticationKey,
      authenticationPassword:
          authenticationPassword ?? this.authenticationPassword,
    );
  }

  @override
  List<Object?> get props => [authenticationKey, authenticationPassword];
}

class XpassStaticIPSettings extends Equatable {
  const XpassStaticIPSettings({
    this.fqdn,
    this.ddnsId,
    this.ddnsPassword = const AutoIPoESecret(),
    this.basicAuthId,
    this.basicAuthPassword = const AutoIPoESecret(),
    this.ddnsUpdateUrl,
    this.ipv6Remote,
    this.ipv4Address,
  });

  final String? fqdn;
  final String? ddnsId;
  final AutoIPoESecret ddnsPassword;
  final String? basicAuthId;
  final AutoIPoESecret basicAuthPassword;
  final String? ddnsUpdateUrl;
  final String? ipv6Remote;
  final String? ipv4Address;

  XpassStaticIPSettings copyWith({
    String? fqdn,
    String? ddnsId,
    AutoIPoESecret? ddnsPassword,
    String? basicAuthId,
    AutoIPoESecret? basicAuthPassword,
    String? ddnsUpdateUrl,
    String? ipv6Remote,
    String? ipv4Address,
  }) {
    return XpassStaticIPSettings(
      fqdn: fqdn ?? this.fqdn,
      ddnsId: ddnsId ?? this.ddnsId,
      ddnsPassword: ddnsPassword ?? this.ddnsPassword,
      basicAuthId: basicAuthId ?? this.basicAuthId,
      basicAuthPassword: basicAuthPassword ?? this.basicAuthPassword,
      ddnsUpdateUrl: ddnsUpdateUrl ?? this.ddnsUpdateUrl,
      ipv6Remote: ipv6Remote ?? this.ipv6Remote,
      ipv4Address: ipv4Address ?? this.ipv4Address,
    );
  }

  @override
  List<Object?> get props => [
        fqdn,
        ddnsId,
        ddnsPassword,
        basicAuthId,
        basicAuthPassword,
        ddnsUpdateUrl,
        ipv6Remote,
        ipv4Address,
      ];
}

class AutoIPoESettings extends Equatable {
  const AutoIPoESettings({
    required this.isEnabled,
    required this.selectedMode,
    this.biglobeStaticIpSettings = const BiglobeStaticIPSettings(),
    this.standardIpipSettings = const StandardIPIPSettings(),
    this.v6PlusStaticIpSettings = const V6PlusStaticIPSettings(),
    this.transixStaticIpSettings = const TransixStaticIPSettings(),
    this.asahiNetStaticIpSettings = const AsahiNetStaticIPSettings(),
    this.xpassStaticIpSettings = const XpassStaticIPSettings(),
  });

  final bool isEnabled;
  final AutoIPoEMode selectedMode;
  final BiglobeStaticIPSettings biglobeStaticIpSettings;
  final StandardIPIPSettings standardIpipSettings;
  final V6PlusStaticIPSettings v6PlusStaticIpSettings;
  final TransixStaticIPSettings transixStaticIpSettings;
  final AsahiNetStaticIPSettings asahiNetStaticIpSettings;
  final XpassStaticIPSettings xpassStaticIpSettings;

  const AutoIPoESettings.init()
      : isEnabled = false,
        selectedMode = AutoIPoEMode.disabled,
        biglobeStaticIpSettings = const BiglobeStaticIPSettings(),
        standardIpipSettings = const StandardIPIPSettings(),
        v6PlusStaticIpSettings = const V6PlusStaticIPSettings(),
        transixStaticIpSettings = const TransixStaticIPSettings(),
        asahiNetStaticIpSettings = const AsahiNetStaticIPSettings(),
        xpassStaticIpSettings = const XpassStaticIPSettings();

  AutoIPoESettings copyWith({
    bool? isEnabled,
    AutoIPoEMode? selectedMode,
    BiglobeStaticIPSettings? biglobeStaticIpSettings,
    StandardIPIPSettings? standardIpipSettings,
    V6PlusStaticIPSettings? v6PlusStaticIpSettings,
    TransixStaticIPSettings? transixStaticIpSettings,
    AsahiNetStaticIPSettings? asahiNetStaticIpSettings,
    XpassStaticIPSettings? xpassStaticIpSettings,
  }) {
    return AutoIPoESettings(
      isEnabled: isEnabled ?? this.isEnabled,
      selectedMode: selectedMode ?? this.selectedMode,
      biglobeStaticIpSettings:
          biglobeStaticIpSettings ?? this.biglobeStaticIpSettings,
      standardIpipSettings: standardIpipSettings ?? this.standardIpipSettings,
      v6PlusStaticIpSettings:
          v6PlusStaticIpSettings ?? this.v6PlusStaticIpSettings,
      transixStaticIpSettings:
          transixStaticIpSettings ?? this.transixStaticIpSettings,
      asahiNetStaticIpSettings:
          asahiNetStaticIpSettings ?? this.asahiNetStaticIpSettings,
      xpassStaticIpSettings:
          xpassStaticIpSettings ?? this.xpassStaticIpSettings,
    );
  }

  @override
  List<Object?> get props => [
        isEnabled,
        selectedMode,
        biglobeStaticIpSettings,
        standardIpipSettings,
        v6PlusStaticIpSettings,
        transixStaticIpSettings,
        asahiNetStaticIpSettings,
        xpassStaticIpSettings,
      ];
}

/// What the router reports about Auto-IPoE, read under the terminal-result
/// contract: an Apply or Reset ends only with its terminal result.
class AutoIPoEStatus extends Equatable {
  const AutoIPoEStatus({
    required this.isEnabled,
    required this.isCurrentWANType,
    required this.selectedMode,
    required this.applyState,
    required this.runtimeKind,
    this.currentVNE,
    required this.blockIPv6ManualConfiguration,
    required this.isBusy,
    required this.needsResetBeforeLeaving,
    this.lastResult,
    this.lastError,
    this.errorCategory,
    this.retryable,
    this.progressPhase,
    this.connectivityVerified,
    this.terminalResult,
  });

  final bool isEnabled;
  final bool isCurrentWANType;
  final AutoIPoEMode selectedMode;
  final AutoIPoEApplyState applyState;
  final AutoIPoERuntimeType runtimeKind;
  final String? currentVNE;
  final bool blockIPv6ManualConfiguration;
  final bool isBusy;
  final bool needsResetBeforeLeaving;
  final String? lastResult;
  final String? lastError;
  final String? errorCategory;
  final bool? retryable;
  final AutoIPoEProgressPhase? progressPhase;
  final bool? connectivityVerified;
  final AutoIPoETerminalResult? terminalResult;

  const AutoIPoEStatus.init()
      : isEnabled = false,
        isCurrentWANType = false,
        selectedMode = AutoIPoEMode.disabled,
        applyState = AutoIPoEApplyState.idle,
        runtimeKind = AutoIPoERuntimeType.none,
        currentVNE = null,
        blockIPv6ManualConfiguration = false,
        isBusy = false,
        needsResetBeforeLeaving = false,
        lastResult = null,
        lastError = null,
        errorCategory = null,
        retryable = null,
        progressPhase = null,
        connectivityVerified = null,
        terminalResult = null;

  AutoIPoEStatus copyWith({
    bool? isEnabled,
    bool? isCurrentWANType,
    AutoIPoEMode? selectedMode,
    AutoIPoEApplyState? applyState,
    AutoIPoERuntimeType? runtimeKind,
    String? currentVNE,
    bool? blockIPv6ManualConfiguration,
    bool? isBusy,
    bool? needsResetBeforeLeaving,
    String? lastResult,
    String? lastError,
    String? errorCategory,
    bool? retryable,
    AutoIPoEProgressPhase? progressPhase,
    bool? connectivityVerified,
    AutoIPoETerminalResult? terminalResult,
  }) {
    return AutoIPoEStatus(
      isEnabled: isEnabled ?? this.isEnabled,
      isCurrentWANType: isCurrentWANType ?? this.isCurrentWANType,
      selectedMode: selectedMode ?? this.selectedMode,
      applyState: applyState ?? this.applyState,
      runtimeKind: runtimeKind ?? this.runtimeKind,
      currentVNE: currentVNE ?? this.currentVNE,
      blockIPv6ManualConfiguration:
          blockIPv6ManualConfiguration ?? this.blockIPv6ManualConfiguration,
      isBusy: isBusy ?? this.isBusy,
      needsResetBeforeLeaving:
          needsResetBeforeLeaving ?? this.needsResetBeforeLeaving,
      lastResult: lastResult ?? this.lastResult,
      lastError: lastError ?? this.lastError,
      errorCategory: errorCategory ?? this.errorCategory,
      retryable: retryable ?? this.retryable,
      progressPhase: progressPhase ?? this.progressPhase,
      connectivityVerified: connectivityVerified ?? this.connectivityVerified,
      terminalResult: terminalResult ?? this.terminalResult,
    );
  }

  // DHCPAuto is a valid Auto-mode outcome behind an upstream router. A DHCP
  // lease alone must never complete IPoE setup or satisfy a static-mode request.
  bool get hasVerifiedBackendConnectivity {
    if (runtimeKind == AutoIPoERuntimeType.dhcpAuto &&
        (selectedMode != AutoIPoEMode.auto || connectivityVerified != true)) {
      return false;
    }
    return terminalResult?.isSuccessfulFor(
          AutoIPoETerminalResult.applyOperation,
        ) ==
        true;
  }

  /// Whether the current Apply is conclusively known to have failed: only a
  /// valid result correlated to the Auto-IPoE Apply operation says so. The
  /// apply state can briefly expose a stale or log-derived Failed value while
  /// the current result is still pending.
  bool get hasTerminalApplyFailure =>
      terminalResult?.isFailureFor(AutoIPoETerminalResult.applyOperation) ==
      true;

  bool get hasTerminalApplyBusy =>
      terminalResult?.isBusyFor(AutoIPoETerminalResult.applyOperation) == true;

  bool get hasTerminalApplyRetryScheduled =>
      terminalResult?.isRetryScheduledFor(
        AutoIPoETerminalResult.applyOperation,
      ) ==
      true;

  bool get hasTerminalApplyOutcome =>
      hasTerminalApplyFailure ||
      hasTerminalApplyBusy ||
      hasTerminalApplyRetryScheduled;

  bool get isTerminalApplyResultPending =>
      terminalResult?.isSuccessfulFor(
            AutoIPoETerminalResult.applyOperation,
          ) !=
          true &&
      !hasTerminalApplyOutcome;

  @override
  List<Object?> get props => [
        isEnabled,
        isCurrentWANType,
        selectedMode,
        applyState,
        runtimeKind,
        currentVNE,
        blockIPv6ManualConfiguration,
        isBusy,
        needsResetBeforeLeaving,
        lastResult,
        lastError,
        errorCategory,
        retryable,
        progressPhase,
        connectivityVerified,
        terminalResult,
      ];
}
