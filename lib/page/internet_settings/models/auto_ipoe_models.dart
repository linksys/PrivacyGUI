import 'package:equatable/equatable.dart';

enum AutoIPoEMode {
  disabled('Disabled'),
  auto('Auto'),
  biglobeStaticIp('BIGLOBEStaticIP'),
  standardIpip('StandardIPIP'),
  v6PlusStaticIp('V6PlusStaticIP'),
  ocnVirtualConnectStaticIp('OCNVirtualConnectStaticIP'),
  transixStaticIp('TransixStaticIP'),
  asahiNetStaticIp('AsahiNetStaticIP'),
  xpassStaticIp('XpassStaticIP'),
  ocxHikariV6ixStaticIp('OCXHikariV6IXStaticIP');

  const AutoIPoEMode(this.value);

  final String value;

  static AutoIPoEMode fromValue(String? value) {
    return AutoIPoEMode.values.firstWhere(
      (entry) => entry.value == value,
      orElse: () => AutoIPoEMode.disabled,
    );
  }
}

enum AutoIPoERuntimeType {
  none('None'),
  dhcpAuto('DHCPAuto'),
  mape('MAPE'),
  dsLite('DSLite'),
  ipip6('IPIP6'),
  unknown('Unknown');

  const AutoIPoERuntimeType(this.value);

  final String value;

  static AutoIPoERuntimeType fromValue(String? value) {
    return AutoIPoERuntimeType.values.firstWhere(
      (entry) => entry.value == value,
      orElse: () => AutoIPoERuntimeType.unknown,
    );
  }
}

enum AutoIPoEApplyState {
  idle('Idle'),
  applying('Applying'),
  active('Active'),
  failed('Failed'),
  resetting('Resetting');

  const AutoIPoEApplyState(this.value);

  final String value;

  static AutoIPoEApplyState fromValue(String? value) {
    return AutoIPoEApplyState.values.firstWhere(
      (entry) => entry.value == value,
      orElse: () => AutoIPoEApplyState.idle,
    );
  }
}

/// The runtime progress phase the backend reports. [fromValue] returns null for
/// a value it does not know, which the progress reads as the first step.
enum AutoIPoEProgressPhase {
  detecting('Detecting'),
  provisioning('Provisioning'),
  applyingNetwork('ApplyingNetwork'),
  validatingTunnel('ValidatingTunnel'),
  checkingInternet('CheckingInternet'),
  retryScheduled('RetryScheduled'),
  completed('Completed'),
  failed('Failed');

  const AutoIPoEProgressPhase(this.value);

  final String value;

  static AutoIPoEProgressPhase? fromValue(String? value) {
    return switch (value) {
      'Detecting' || 'checking_ipv6' => AutoIPoEProgressPhase.detecting,
      'Provisioning' ||
      'getting_isp_settings' =>
        AutoIPoEProgressPhase.provisioning,
      'ApplyingNetwork' ||
      'applying_network' =>
        AutoIPoEProgressPhase.applyingNetwork,
      'ValidatingTunnel' ||
      'validating_connection' =>
        AutoIPoEProgressPhase.validatingTunnel,
      'CheckingInternet' ||
      'checking_internet' =>
        AutoIPoEProgressPhase.checkingInternet,
      'RetryScheduled' ||
      'retry_scheduled' =>
        AutoIPoEProgressPhase.retryScheduled,
      'Completed' || 'completed' => AutoIPoEProgressPhase.completed,
      'Failed' || 'failed' => AutoIPoEProgressPhase.failed,
      _ => null,
    };
  }
}

enum AutoIPoETerminalPhase {
  completed('completed'),
  failed('failed'),
  busy('busy'),
  retryScheduled('retry_scheduled');

  const AutoIPoETerminalPhase(this.value);

  final String value;

  static AutoIPoETerminalPhase? fromValue(String? value) {
    for (final entry in AutoIPoETerminalPhase.values) {
      if (entry.value == value) {
        return entry;
      }
    }
    return null;
  }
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

  Map<String, dynamic> toMap() => {
        'phase': phase.value,
        'operation': operation,
        'exitCode': exitCode,
        'reason': reason,
        'connectivityVerified': connectivityVerified,
      };

  static AutoIPoETerminalResult? fromMap(Object? value) {
    if (value is! Map) {
      return null;
    }
    final map = Map<String, dynamic>.from(value);
    final phase = AutoIPoETerminalPhase.fromValue(map['phase'] as String?);
    final operation = map['operation'];
    final exitCodeValue = map['exitCode'];
    final reason = map['reason'];
    final connectivityVerified = map['connectivityVerified'];
    if (phase == null ||
        operation is! String ||
        operation.isEmpty ||
        operation.length > 32 ||
        !RegExp(r'^[A-Za-z0-9_]+$').hasMatch(operation) ||
        exitCodeValue is! num ||
        exitCodeValue != exitCodeValue.toInt() ||
        exitCodeValue < 0 ||
        exitCodeValue > 255 ||
        reason is! String ||
        reason.isEmpty ||
        reason.length > 64 ||
        !RegExp(r'^[A-Za-z0-9_]+$').hasMatch(reason) ||
        connectivityVerified is! bool) {
      return null;
    }
    return AutoIPoETerminalResult(
      phase: phase,
      operation: operation,
      exitCode: exitCodeValue.toInt(),
      reason: reason,
      connectivityVerified: connectivityVerified,
    );
  }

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

  Map<String, dynamic> toMap() => {
        'value': value,
        'hasStoredValue': hasStoredValue
      }..removeWhere((key, value) => value == null);

  factory AutoIPoESecret.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const AutoIPoESecret();
    }
    return AutoIPoESecret(
      value: map['value'] as String?,
      hasStoredValue: map['hasStoredValue'] as bool? ?? false,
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

  Map<String, dynamic> toMap() => {
        'isSupported': isSupported,
        'supportedModes': supportedModes.map((entry) => entry.value).toList(),
      };

  factory AutoIPoECapabilities.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const AutoIPoECapabilities.init();
    }
    return AutoIPoECapabilities(
      isSupported: map['isSupported'] as bool? ?? false,
      supportedModes: ((map['supportedModes'] as List?) ?? const [])
          .map((entry) => AutoIPoEMode.fromValue(entry as String?))
          .toList(),
    );
  }

  @override
  List<Object?> get props => [isSupported, supportedModes];
}

class AutoIPoELog extends Equatable {
  const AutoIPoELog({required this.content});

  final String content;

  const AutoIPoELog.init() : content = '';

  Map<String, dynamic> toMap() => {'content': content};

  factory AutoIPoELog.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const AutoIPoELog.init();
    }
    return AutoIPoELog(content: map['content'] as String? ?? '');
  }

  @override
  List<Object?> get props => [content];
}

/// Determinate five-stage progress for one Auto-IPoE operation, from the
/// phase the backend reports. Tunnel validation and the connectivity attempts
/// share step 4.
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

  factory AutoIPoEReconciliationProgress.fromStructuredStatus(
    AutoIPoEStatus status,
  ) {
    return AutoIPoEReconciliationProgress(
      currentStep: switch (status.progressPhase) {
        AutoIPoEProgressPhase.detecting => statusCheckingStep,
        AutoIPoEProgressPhase.provisioning => providerSettingsStep,
        AutoIPoEProgressPhase.applyingNetwork => applyingNetworkStep,
        AutoIPoEProgressPhase.validatingTunnel => tunnelValidationStep,
        AutoIPoEProgressPhase.checkingInternet => connectivityCheckingStep,
        AutoIPoEProgressPhase.retryScheduled => providerSettingsStep,
        AutoIPoEProgressPhase.completed
            when status.hasVerifiedBackendConnectivity =>
          totalSteps,
        AutoIPoEProgressPhase.completed => connectivityCheckingStep,
        AutoIPoEProgressPhase.failed => statusCheckingStep,
        null => statusCheckingStep,
      },
    );
  }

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

  Map<String, dynamic> toMap() => {
        'ipv6Remote': ipv6Remote,
        'ipv6InterfaceId': ipv6InterfaceId,
        'ipv4Address': ipv4Address,
      }..removeWhere((key, value) => value == null);

  factory StandardIPIPSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const StandardIPIPSettings();
    }
    return StandardIPIPSettings(
      ipv6Remote: map['ipv6Remote'] as String?,
      ipv6InterfaceId: map['ipv6InterfaceId'] as String?,
      ipv4Address: map['ipv4Address'] as String?,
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

  Map<String, dynamic> toMap() => {
        'userId': userId.toMap(),
        'userPassword': userPassword.toMap(),
      };

  factory BiglobeStaticIPSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const BiglobeStaticIPSettings();
    }
    return BiglobeStaticIPSettings(
      userId: AutoIPoESecret.fromMap(
        map['userId'] as Map<String, dynamic>?,
      ),
      userPassword: AutoIPoESecret.fromMap(
        map['userPassword'] as Map<String, dynamic>?,
      ),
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

  Map<String, dynamic> toMap() => {
        'ipv6Remote': ipv6Remote,
        'ipv6InterfaceId': ipv6InterfaceId,
        'ipv4Address': ipv4Address,
        'userId': userId,
        'userPassword': userPassword.toMap(),
      }..removeWhere((key, value) => value == null);

  factory V6PlusStaticIPSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const V6PlusStaticIPSettings();
    }
    return V6PlusStaticIPSettings(
      ipv6Remote: map['ipv6Remote'] as String?,
      ipv6InterfaceId: map['ipv6InterfaceId'] as String?,
      ipv4Address: map['ipv4Address'] as String?,
      userId: map['userId'] as String?,
      userPassword: AutoIPoESecret.fromMap(
        map['userPassword'] as Map<String, dynamic>?,
      ),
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

  Map<String, dynamic> toMap() => {
        'ipv6Remote': ipv6Remote,
        'ipv6InterfaceId': ipv6InterfaceId,
        'ipv4Address': ipv4Address,
        'updateUserId': updateUserId,
        'updatePassword': updatePassword.toMap(),
      }..removeWhere((key, value) => value == null);

  factory TransixStaticIPSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const TransixStaticIPSettings();
    }
    return TransixStaticIPSettings(
      ipv6Remote: map['ipv6Remote'] as String?,
      ipv6InterfaceId: map['ipv6InterfaceId'] as String?,
      ipv4Address: map['ipv4Address'] as String?,
      updateUserId: map['updateUserId'] as String?,
      updatePassword: AutoIPoESecret.fromMap(
        map['updatePassword'] as Map<String, dynamic>?,
      ),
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

  Map<String, dynamic> toMap() => {
        'authenticationKey': authenticationKey,
        'authenticationPassword': authenticationPassword.toMap(),
      }..removeWhere((key, value) => value == null);

  factory AsahiNetStaticIPSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const AsahiNetStaticIPSettings();
    }
    return AsahiNetStaticIPSettings(
      authenticationKey: map['authenticationKey'] as String?,
      authenticationPassword: AutoIPoESecret.fromMap(
        map['authenticationPassword'] as Map<String, dynamic>?,
      ),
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

  Map<String, dynamic> toMap() => {
        'fqdn': fqdn,
        'ddnsId': ddnsId,
        'ddnsPassword': ddnsPassword.toMap(),
        'basicAuthId': basicAuthId,
        'basicAuthPassword': basicAuthPassword.toMap(),
        'ddnsUpdateUrl': ddnsUpdateUrl,
        'ipv6Remote': ipv6Remote,
        'ipv4Address': ipv4Address,
      }..removeWhere((key, value) => value == null);

  factory XpassStaticIPSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const XpassStaticIPSettings();
    }
    return XpassStaticIPSettings(
      fqdn: map['fqdn'] as String?,
      ddnsId: map['ddnsId'] as String?,
      ddnsPassword: AutoIPoESecret.fromMap(
        map['ddnsPassword'] as Map<String, dynamic>?,
      ),
      basicAuthId: map['basicAuthId'] as String?,
      basicAuthPassword: AutoIPoESecret.fromMap(
        map['basicAuthPassword'] as Map<String, dynamic>?,
      ),
      ddnsUpdateUrl: map['ddnsUpdateUrl'] as String?,
      ipv6Remote: map['ipv6Remote'] as String?,
      ipv4Address: map['ipv4Address'] as String?,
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

  Map<String, dynamic> toMap() => {
        'isEnabled': isEnabled,
        'selectedMode': selectedMode.value,
        'biglobeStaticIpSettings': biglobeStaticIpSettings.toMap(),
        'standardIpipSettings': standardIpipSettings.toMap(),
        'v6PlusStaticIpSettings': v6PlusStaticIpSettings.toMap(),
        'transixStaticIpSettings': transixStaticIpSettings.toMap(),
        'asahiNetStaticIpSettings': asahiNetStaticIpSettings.toMap(),
        'xpassStaticIpSettings': xpassStaticIpSettings.toMap(),
      };

  factory AutoIPoESettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const AutoIPoESettings.init();
    }
    return AutoIPoESettings(
      isEnabled: map['isEnabled'] as bool? ?? false,
      selectedMode: AutoIPoEMode.fromValue(map['selectedMode'] as String?),
      biglobeStaticIpSettings: BiglobeStaticIPSettings.fromMap(
        map['biglobeStaticIpSettings'] as Map<String, dynamic>?,
      ),
      standardIpipSettings: StandardIPIPSettings.fromMap(
        map['standardIpipSettings'] as Map<String, dynamic>?,
      ),
      v6PlusStaticIpSettings: V6PlusStaticIPSettings.fromMap(
        map['v6PlusStaticIpSettings'] as Map<String, dynamic>?,
      ),
      transixStaticIpSettings: TransixStaticIPSettings.fromMap(
        map['transixStaticIpSettings'] as Map<String, dynamic>?,
      ),
      asahiNetStaticIpSettings: AsahiNetStaticIPSettings.fromMap(
        map['asahiNetStaticIpSettings'] as Map<String, dynamic>?,
      ),
      xpassStaticIpSettings: XpassStaticIPSettings.fromMap(
        map['xpassStaticIpSettings'] as Map<String, dynamic>?,
      ),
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

  Map<String, dynamic> toMap() => {
        'isEnabled': isEnabled,
        'isCurrentWANType': isCurrentWANType,
        'selectedMode': selectedMode.value,
        'applyState': applyState.value,
        'runtimeType': runtimeKind.value,
        'currentVNE': currentVNE,
        'blockIPv6ManualConfiguration': blockIPv6ManualConfiguration,
        'isBusy': isBusy,
        'needsResetBeforeLeaving': needsResetBeforeLeaving,
        'lastResult': lastResult,
        'lastError': lastError,
        'errorCategory': errorCategory,
        'retryable': retryable,
        'progressPhase': progressPhase?.value,
        'connectivityVerified': connectivityVerified,
        'terminalResult': terminalResult?.toMap(),
      }..removeWhere((key, value) => value == null);

  factory AutoIPoEStatus.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const AutoIPoEStatus.init();
    }
    return AutoIPoEStatus(
      isEnabled: map['isEnabled'] as bool? ?? false,
      isCurrentWANType: map['isCurrentWANType'] as bool? ?? false,
      selectedMode: AutoIPoEMode.fromValue(
        (map['selectedMode'] ?? map['mode']) as String?,
      ),
      applyState: AutoIPoEApplyState.fromValue(map['applyState'] as String?),
      runtimeKind: AutoIPoERuntimeType.fromValue(
        map['runtimeType'] as String?,
      ),
      currentVNE: map['currentVNE'] as String?,
      blockIPv6ManualConfiguration:
          map['blockIPv6ManualConfiguration'] as bool? ?? false,
      isBusy: map['isBusy'] as bool? ?? false,
      needsResetBeforeLeaving: map['needsResetBeforeLeaving'] as bool? ?? false,
      lastResult: map['lastResult'] as String?,
      lastError: map['lastError'] as String?,
      errorCategory: map['errorCategory'] as String?,
      retryable: map['retryable'] as bool?,
      progressPhase: AutoIPoEProgressPhase.fromValue(
        map['progressPhase'] as String?,
      ),
      connectivityVerified: map['connectivityVerified'] as bool?,
      terminalResult: AutoIPoETerminalResult.fromMap(map['terminalResult']),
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
