import 'dart:convert';
import 'package:privacy_gui/page/internet_settings/services/auto_ipoe_verdicts.dart';
import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_models.dart';
import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_snapshot.dart';
import 'package:privacy_gui/page/internet_settings/services/auto_ipoe_issue_mapper.dart';
import 'package:privacy_gui/page/internet_settings/services/auto_ipoe_service.dart';
import 'package:privacy_gui/page/internet_settings/services/auto_ipoe_wire.dart';

class AutoIPoETestData {
  static const id = 'f954a865-22c0-4dad-96d0-714cd58af8f4';
  static const settings =
      AutoIPoESettings(isEnabled: true, selectedMode: AutoIPoEMode.auto);
  static AutoIPoESnapshot snapshot(
          {String? requestId,
          int? exitCode,
          bool busy = false,
          bool verified = false,
          String phase = 'completed',
          bool reset = false}) =>
      read(AutoIPoESnapshot(
        capabilities: const AutoIPoECapabilities(
            isSupported: true, supportedModes: [AutoIPoEMode.auto]),
        settings: settings,
        requestId: requestId,
        operationId: requestId,
        exitCode: exitCode,
        runtime: const AutoIPoEStatus.init().copyWith(
            isEnabled: true,
            isCurrentWANType: true,
            applyState:
                verified ? AutoIPoEApplyState.active : AutoIPoEApplyState.idle,
            connectivityVerified: verified,
            isBusy: busy,
            lastResult: reset && exitCode == 0 ? 'ResetCompleted' : null,
            terminalResult: exitCode == null
                ? null
                : AutoIPoETerminalResult(
                    phase: AutoIPoEWire.terminalPhase(phase)!,
                    operation: reset ? 'reset' : 'auto_ipoe',
                    exitCode: exitCode,
                    reason: phase == 'retry_scheduled'
                        ? 'RetryScheduled'
                        : phase == 'busy'
                            ? 'Busy'
                            : exitCode == 0
                                ? (reset ? 'ResetCompleted' : 'Completed')
                                : 'ProcessFailed',
                    connectivityVerified: verified)),
      ));
  static AutoIPoESnapshot recoverySnapshot({
    required bool capabilitiesAvailable,
    bool supported = false,
    String? resetRequestId,
  }) {
    final resetComplete = resetRequestId != null;
    final result = snapshot(
      requestId: resetRequestId,
      exitCode: resetComplete ? 0 : null,
      reset: resetComplete,
    );
    return read(AutoIPoESnapshot(
      capabilities:
          supported ? result.capabilities : const AutoIPoECapabilities.init(),
      capabilitiesAvailable: capabilitiesAvailable,
      settings: resetComplete ? const AutoIPoESettings.init() : result.settings,
      runtime: result.runtime.copyWith(
        isEnabled: !resetComplete,
        isCurrentWANType: !resetComplete,
        needsResetBeforeLeaving: !resetComplete,
      ),
      requestId: result.requestId,
      operationId: result.operationId,
      exitCode: result.exitCode,
    ));
  }

  /// [s] with [status] for its runtime, and the progress and issue the
  /// service works out for it (`AutoIPoEService.fetch` does the same).
  static AutoIPoESnapshot withRuntime(AutoIPoESnapshot s, AutoIPoEStatus status,
          {String? requestId, String? operationId, int? exitCode}) =>
      read(AutoIPoESnapshot(
        capabilities: s.capabilities,
        capabilitiesAvailable: s.capabilitiesAvailable,
        settings: s.settings,
        runtime: status,
        log: s.log,
        requestId: requestId ?? s.requestId,
        operationId: operationId ?? s.operationId,
        exitCode: exitCode ?? s.exitCode,
      ));

  /// [s] with the progress, issue and outcomes the service works out for it.
  static AutoIPoESnapshot read(AutoIPoESnapshot s) => AutoIPoESnapshot(
        capabilities: s.capabilities,
        capabilitiesAvailable: s.capabilitiesAvailable,
        settings: s.settings,
        runtime: s.runtime,
        log: s.log,
        requestId: s.requestId,
        operationId: s.operationId,
        exitCode: s.exitCode,
        progress: AutoIPoEService.progressOf(s.runtime),
        issue: AutoIPoEIssueMapper.from(status: s.runtime),
        applyOutcome:
            AutoIPoEVerdicts.outcomeOf(s.runtime, s.exitCode, reset: false),
        resetOutcome:
            AutoIPoEVerdicts.outcomeOf(s.runtime, s.exitCode, reset: true),
      );

  static Map<String, dynamic> wire({String apiVersion = '1'}) {
    final s = snapshot();
    return {
      'Device.X_LINKSYS_AutoIPoE.APIVersion': apiVersion,
      'Device.X_LINKSYS_AutoIPoE.Capabilities':
          jsonEncode(AutoIPoEWire.capabilitiesMap(s.capabilities)),
      'Device.X_LINKSYS_AutoIPoE.Settings':
          jsonEncode(AutoIPoEWire.settingsMap(s.settings)),
      'Device.X_LINKSYS_AutoIPoE.Status':
          jsonEncode(AutoIPoEWire.statusMap(s.runtime)),
      'Device.X_LINKSYS_AutoIPoE.Log': jsonEncode(AutoIPoEWire.logMap(s.log)),
    };
  }
}
