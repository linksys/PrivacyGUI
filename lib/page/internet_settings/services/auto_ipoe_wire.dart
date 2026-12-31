import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_models.dart';

/// The Auto-IPoE adapter's JSON (`Device.X_LINKSYS_AutoIPoE.*`), read into the
/// page's models and written back from them. Only the service reads or writes
/// the adapter's values; the models hold the app's own (#2189).
abstract final class AutoIPoEWire {
  // ---------------------------------------------------------------------------
  // Enumerations: each wire value, and what an unknown one reads as.
  // ---------------------------------------------------------------------------

  static const _modes = {
    AutoIPoEMode.disabled: 'Disabled',
    AutoIPoEMode.auto: 'Auto',
    AutoIPoEMode.biglobeStaticIp: 'BIGLOBEStaticIP',
    AutoIPoEMode.standardIpip: 'StandardIPIP',
    AutoIPoEMode.v6PlusStaticIp: 'V6PlusStaticIP',
    AutoIPoEMode.ocnVirtualConnectStaticIp: 'OCNVirtualConnectStaticIP',
    AutoIPoEMode.transixStaticIp: 'TransixStaticIP',
    AutoIPoEMode.asahiNetStaticIp: 'AsahiNetStaticIP',
    AutoIPoEMode.xpassStaticIp: 'XpassStaticIP',
    AutoIPoEMode.ocxHikariV6ixStaticIp: 'OCXHikariV6IXStaticIP',
  };

  static const _runtimeKinds = {
    AutoIPoERuntimeType.none: 'None',
    AutoIPoERuntimeType.dhcpAuto: 'DHCPAuto',
    AutoIPoERuntimeType.mape: 'MAPE',
    AutoIPoERuntimeType.dsLite: 'DSLite',
    AutoIPoERuntimeType.ipip6: 'IPIP6',
    AutoIPoERuntimeType.unknown: 'Unknown',
  };

  static const _applyStates = {
    AutoIPoEApplyState.idle: 'Idle',
    AutoIPoEApplyState.applying: 'Applying',
    AutoIPoEApplyState.active: 'Active',
    AutoIPoEApplyState.failed: 'Failed',
    AutoIPoEApplyState.resetting: 'Resetting',
  };

  static const _progressPhases = {
    AutoIPoEProgressPhase.detecting: 'Detecting',
    AutoIPoEProgressPhase.provisioning: 'Provisioning',
    AutoIPoEProgressPhase.applyingNetwork: 'ApplyingNetwork',
    AutoIPoEProgressPhase.validatingTunnel: 'ValidatingTunnel',
    AutoIPoEProgressPhase.checkingInternet: 'CheckingInternet',
    AutoIPoEProgressPhase.retryScheduled: 'RetryScheduled',
    AutoIPoEProgressPhase.completed: 'Completed',
    AutoIPoEProgressPhase.failed: 'Failed',
  };

  static const _terminalPhases = {
    AutoIPoETerminalPhase.completed: 'completed',
    AutoIPoETerminalPhase.failed: 'failed',
    AutoIPoETerminalPhase.busy: 'busy',
    AutoIPoETerminalPhase.retryScheduled: 'retry_scheduled',
  };

  static T _read<T>(Map<T, String> table, String? value, T orElse) {
    for (final MapEntry(:key, value: wire) in table.entries) {
      if (wire == value) return key;
    }
    return orElse;
  }

  /// An unknown mode reads as [AutoIPoEMode.disabled].
  static AutoIPoEMode mode(String? value) =>
      _read(_modes, value, AutoIPoEMode.disabled);
  static String modeValue(AutoIPoEMode mode) => _modes[mode]!;

  /// An unknown runtime reads as [AutoIPoERuntimeType.unknown].
  static AutoIPoERuntimeType runtimeKind(String? value) =>
      _read(_runtimeKinds, value, AutoIPoERuntimeType.unknown);
  static String runtimeKindValue(AutoIPoERuntimeType kind) =>
      _runtimeKinds[kind]!;

  /// An unknown apply state reads as [AutoIPoEApplyState.idle].
  static AutoIPoEApplyState applyState(String? value) =>
      _read(_applyStates, value, AutoIPoEApplyState.idle);
  static String applyStateValue(AutoIPoEApplyState state) =>
      _applyStates[state]!;

  /// A phase this app does not know reads as null, which the progress reads
  /// as its first step. The snake_case spellings are accepted as well.
  static AutoIPoEProgressPhase? progressPhase(String? value) {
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

  static String progressPhaseValue(AutoIPoEProgressPhase phase) =>
      _progressPhases[phase]!;

  /// A phase this app does not know reads as null.
  static AutoIPoETerminalPhase? terminalPhase(String? value) =>
      _read<AutoIPoETerminalPhase?>(_terminalPhases, value, null);
  static String terminalPhaseValue(AutoIPoETerminalPhase phase) =>
      _terminalPhases[phase]!;

  // ---------------------------------------------------------------------------
  // Objects.
  // ---------------------------------------------------------------------------

  static Map<String, dynamic> terminalResultMap(AutoIPoETerminalResult r) => {
        'phase': terminalPhaseValue(r.phase),
        'operation': r.operation,
        'exitCode': r.exitCode,
        'reason': r.reason,
        'connectivityVerified': r.connectivityVerified,
      };

  static AutoIPoETerminalResult? terminalResult(Object? value) {
    if (value is! Map) {
      return null;
    }
    final map = Map<String, dynamic>.from(value);
    final phase = terminalPhase(map['phase'] as String?);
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

  static Map<String, dynamic> secretMap(AutoIPoESecret s) => {
        'value': s.value,
        'hasStoredValue': s.hasStoredValue
      }..removeWhere((key, value) => value == null);

  static AutoIPoESecret secret(Map<String, dynamic>? map) {
    if (map == null) {
      return const AutoIPoESecret();
    }
    return AutoIPoESecret(
      value: map['value'] as String?,
      hasStoredValue: map['hasStoredValue'] as bool? ?? false,
    );
  }

  static Map<String, dynamic> capabilitiesMap(AutoIPoECapabilities c) => {
        'isSupported': c.isSupported,
        'supportedModes': c.supportedModes.map(modeValue).toList(),
      };

  static AutoIPoECapabilities capabilities(Map<String, dynamic>? map) {
    if (map == null) {
      return const AutoIPoECapabilities.init();
    }
    return AutoIPoECapabilities(
      isSupported: map['isSupported'] as bool? ?? false,
      supportedModes: ((map['supportedModes'] as List?) ?? const [])
          .map((entry) => mode(entry as String?))
          .toList(),
    );
  }

  static Map<String, dynamic> logMap(AutoIPoELog l) => {'content': l.content};

  static AutoIPoELog log(Map<String, dynamic>? map) {
    if (map == null) {
      return const AutoIPoELog.init();
    }
    return AutoIPoELog(content: map['content'] as String? ?? '');
  }

  static Map<String, dynamic> standardIpipMap(StandardIPIPSettings s) => {
        'ipv6Remote': s.ipv6Remote,
        'ipv6InterfaceId': s.ipv6InterfaceId,
        'ipv4Address': s.ipv4Address,
      }..removeWhere((key, value) => value == null);

  static StandardIPIPSettings standardIpip(Map<String, dynamic>? map) {
    if (map == null) {
      return const StandardIPIPSettings();
    }
    return StandardIPIPSettings(
      ipv6Remote: map['ipv6Remote'] as String?,
      ipv6InterfaceId: map['ipv6InterfaceId'] as String?,
      ipv4Address: map['ipv4Address'] as String?,
    );
  }

  static Map<String, dynamic> biglobeMap(BiglobeStaticIPSettings s) => {
        'userId': secretMap(s.userId),
        'userPassword': secretMap(s.userPassword),
      };

  static BiglobeStaticIPSettings biglobe(Map<String, dynamic>? map) {
    if (map == null) {
      return const BiglobeStaticIPSettings();
    }
    return BiglobeStaticIPSettings(
      userId: secret(map['userId'] as Map<String, dynamic>?),
      userPassword: secret(map['userPassword'] as Map<String, dynamic>?),
    );
  }

  static Map<String, dynamic> v6PlusMap(V6PlusStaticIPSettings s) => {
        'ipv6Remote': s.ipv6Remote,
        'ipv6InterfaceId': s.ipv6InterfaceId,
        'ipv4Address': s.ipv4Address,
        'userId': s.userId,
        'userPassword': secretMap(s.userPassword),
      }..removeWhere((key, value) => value == null);

  static V6PlusStaticIPSettings v6Plus(Map<String, dynamic>? map) {
    if (map == null) {
      return const V6PlusStaticIPSettings();
    }
    return V6PlusStaticIPSettings(
      ipv6Remote: map['ipv6Remote'] as String?,
      ipv6InterfaceId: map['ipv6InterfaceId'] as String?,
      ipv4Address: map['ipv4Address'] as String?,
      userId: map['userId'] as String?,
      userPassword: secret(map['userPassword'] as Map<String, dynamic>?),
    );
  }

  static Map<String, dynamic> transixMap(TransixStaticIPSettings s) => {
        'ipv6Remote': s.ipv6Remote,
        'ipv6InterfaceId': s.ipv6InterfaceId,
        'ipv4Address': s.ipv4Address,
        'updateUserId': s.updateUserId,
        'updatePassword': secretMap(s.updatePassword),
      }..removeWhere((key, value) => value == null);

  static TransixStaticIPSettings transix(Map<String, dynamic>? map) {
    if (map == null) {
      return const TransixStaticIPSettings();
    }
    return TransixStaticIPSettings(
      ipv6Remote: map['ipv6Remote'] as String?,
      ipv6InterfaceId: map['ipv6InterfaceId'] as String?,
      ipv4Address: map['ipv4Address'] as String?,
      updateUserId: map['updateUserId'] as String?,
      updatePassword: secret(map['updatePassword'] as Map<String, dynamic>?),
    );
  }

  static Map<String, dynamic> asahiNetMap(AsahiNetStaticIPSettings s) => {
        'authenticationKey': s.authenticationKey,
        'authenticationPassword': secretMap(s.authenticationPassword),
      }..removeWhere((key, value) => value == null);

  static AsahiNetStaticIPSettings asahiNet(Map<String, dynamic>? map) {
    if (map == null) {
      return const AsahiNetStaticIPSettings();
    }
    return AsahiNetStaticIPSettings(
      authenticationKey: map['authenticationKey'] as String?,
      authenticationPassword:
          secret(map['authenticationPassword'] as Map<String, dynamic>?),
    );
  }

  static Map<String, dynamic> xpassMap(XpassStaticIPSettings s) => {
        'fqdn': s.fqdn,
        'ddnsId': s.ddnsId,
        'ddnsPassword': secretMap(s.ddnsPassword),
        'basicAuthId': s.basicAuthId,
        'basicAuthPassword': secretMap(s.basicAuthPassword),
        'ddnsUpdateUrl': s.ddnsUpdateUrl,
        'ipv6Remote': s.ipv6Remote,
        'ipv4Address': s.ipv4Address,
      }..removeWhere((key, value) => value == null);

  static XpassStaticIPSettings xpass(Map<String, dynamic>? map) {
    if (map == null) {
      return const XpassStaticIPSettings();
    }
    return XpassStaticIPSettings(
      fqdn: map['fqdn'] as String?,
      ddnsId: map['ddnsId'] as String?,
      ddnsPassword: secret(map['ddnsPassword'] as Map<String, dynamic>?),
      basicAuthId: map['basicAuthId'] as String?,
      basicAuthPassword:
          secret(map['basicAuthPassword'] as Map<String, dynamic>?),
      ddnsUpdateUrl: map['ddnsUpdateUrl'] as String?,
      ipv6Remote: map['ipv6Remote'] as String?,
      ipv4Address: map['ipv4Address'] as String?,
    );
  }

  static Map<String, dynamic> settingsMap(AutoIPoESettings s) => {
        'isEnabled': s.isEnabled,
        'selectedMode': modeValue(s.selectedMode),
        'biglobeStaticIpSettings': biglobeMap(s.biglobeStaticIpSettings),
        'standardIpipSettings': standardIpipMap(s.standardIpipSettings),
        'v6PlusStaticIpSettings': v6PlusMap(s.v6PlusStaticIpSettings),
        'transixStaticIpSettings': transixMap(s.transixStaticIpSettings),
        'asahiNetStaticIpSettings': asahiNetMap(s.asahiNetStaticIpSettings),
        'xpassStaticIpSettings': xpassMap(s.xpassStaticIpSettings),
      };

  static AutoIPoESettings settings(Map<String, dynamic>? map) {
    if (map == null) {
      return const AutoIPoESettings.init();
    }
    return AutoIPoESettings(
      isEnabled: map['isEnabled'] as bool? ?? false,
      selectedMode: mode(map['selectedMode'] as String?),
      biglobeStaticIpSettings:
          biglobe(map['biglobeStaticIpSettings'] as Map<String, dynamic>?),
      standardIpipSettings:
          standardIpip(map['standardIpipSettings'] as Map<String, dynamic>?),
      v6PlusStaticIpSettings:
          v6Plus(map['v6PlusStaticIpSettings'] as Map<String, dynamic>?),
      transixStaticIpSettings:
          transix(map['transixStaticIpSettings'] as Map<String, dynamic>?),
      asahiNetStaticIpSettings:
          asahiNet(map['asahiNetStaticIpSettings'] as Map<String, dynamic>?),
      xpassStaticIpSettings:
          xpass(map['xpassStaticIpSettings'] as Map<String, dynamic>?),
    );
  }

  static Map<String, dynamic> statusMap(AutoIPoEStatus s) => {
        'isEnabled': s.isEnabled,
        'isCurrentWANType': s.isCurrentWANType,
        'selectedMode': modeValue(s.selectedMode),
        'applyState': applyStateValue(s.applyState),
        'runtimeType': runtimeKindValue(s.runtimeKind),
        'currentVNE': s.currentVNE,
        'blockIPv6ManualConfiguration': s.blockIPv6ManualConfiguration,
        'isBusy': s.isBusy,
        'needsResetBeforeLeaving': s.needsResetBeforeLeaving,
        'lastResult': s.lastResult,
        'lastError': s.lastError,
        'errorCategory': s.errorCategory,
        'retryable': s.retryable,
        'progressPhase': switch (s.progressPhase) {
          final phase? => progressPhaseValue(phase),
          null => null,
        },
        'connectivityVerified': s.connectivityVerified,
        'terminalResult': switch (s.terminalResult) {
          final result? => terminalResultMap(result),
          null => null,
        },
      }..removeWhere((key, value) => value == null);

  static AutoIPoEStatus status(Map<String, dynamic>? map) {
    if (map == null) {
      return const AutoIPoEStatus.init();
    }
    return AutoIPoEStatus(
      isEnabled: map['isEnabled'] as bool? ?? false,
      isCurrentWANType: map['isCurrentWANType'] as bool? ?? false,
      selectedMode: mode((map['selectedMode'] ?? map['mode']) as String?),
      applyState: applyState(map['applyState'] as String?),
      runtimeKind: runtimeKind(map['runtimeType'] as String?),
      currentVNE: map['currentVNE'] as String?,
      blockIPv6ManualConfiguration:
          map['blockIPv6ManualConfiguration'] as bool? ?? false,
      isBusy: map['isBusy'] as bool? ?? false,
      needsResetBeforeLeaving: map['needsResetBeforeLeaving'] as bool? ?? false,
      lastResult: map['lastResult'] as String?,
      lastError: map['lastError'] as String?,
      errorCategory: map['errorCategory'] as String?,
      retryable: map['retryable'] as bool?,
      progressPhase: progressPhase(map['progressPhase'] as String?),
      connectivityVerified: map['connectivityVerified'] as bool?,
      terminalResult: terminalResult(map['terminalResult']),
    );
  }
}
