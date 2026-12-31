import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/internet_settings/services/auto_ipoe_verdicts.dart';
import 'package:privacy_gui/page/internet_settings/services/auto_ipoe_wire.dart';
import 'package:privacy_gui/page/internet_settings/services/auto_ipoe_service.dart';
import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_models.dart';

void main() {
  group('BIGLOBE static IP settings', () {
    test('parses the wire mode and stored credential markers', () {
      final settings = AutoIPoEWire.settings(const {
        'isEnabled': true,
        'selectedMode': 'BIGLOBEStaticIP',
        'biglobeStaticIpSettings': {
          'userId': {'hasStoredValue': true},
          'userPassword': {'hasStoredValue': true},
        },
      });

      expect(settings.selectedMode, AutoIPoEMode.biglobeStaticIp);
      expect(settings.biglobeStaticIpSettings.userId.value, isNull);
      expect(
        settings.biglobeStaticIpSettings.userId.hasStoredValue,
        isTrue,
      );
      expect(settings.biglobeStaticIpSettings.userPassword.value, isNull);
      expect(
        settings.biglobeStaticIpSettings.userPassword.hasStoredValue,
        isTrue,
      );
    });

    test('serializes the exact settings key and SecretValue envelopes', () {
      final settings = const AutoIPoESettings.init().copyWith(
        isEnabled: true,
        selectedMode: AutoIPoEMode.biglobeStaticIp,
        biglobeStaticIpSettings: const BiglobeStaticIPSettings(
          userId: AutoIPoESecret(value: 'biglobe_id'),
          userPassword: AutoIPoESecret(value: 'pw-123'),
        ),
      );

      final map = AutoIPoEWire.settingsMap(settings);
      expect(map['selectedMode'], 'BIGLOBEStaticIP');
      expect(map['biglobeStaticIpSettings'], {
        'userId': {'value': 'biglobe_id', 'hasStoredValue': false},
        'userPassword': {'value': 'pw-123', 'hasStoredValue': false},
      });
    });
  });

  group('AutoIPoE reconciliation progress', () {
    test('maps structured runtime phases onto five friendly stages', () {
      AutoIPoEStatus statusFor(
        AutoIPoEProgressPhase phase, {
        bool? connectivityVerified,
        AutoIPoETerminalResult? terminalResult,
      }) =>
          const AutoIPoEStatus.init().copyWith(
            progressPhase: phase,
            connectivityVerified: connectivityVerified,
            terminalResult: terminalResult,
          );

      expect(
        AutoIPoEService.progressOf(
          statusFor(AutoIPoEProgressPhase.detecting),
        ).currentStep,
        1,
      );
      expect(
        AutoIPoEService.progressOf(
          statusFor(AutoIPoEProgressPhase.provisioning),
        ).currentStep,
        2,
      );
      expect(
        AutoIPoEService.progressOf(
          statusFor(AutoIPoEProgressPhase.retryScheduled),
        ).currentStep,
        2,
      );
      expect(
        AutoIPoEService.progressOf(
          statusFor(AutoIPoEProgressPhase.applyingNetwork),
        ).currentStep,
        3,
      );
      expect(
        AutoIPoEService.progressOf(
          statusFor(AutoIPoEProgressPhase.validatingTunnel),
        ).currentStep,
        4,
      );

      expect(
        AutoIPoEService.progressOf(
          statusFor(AutoIPoEProgressPhase.checkingInternet),
        ).currentStep,
        4,
      );

      expect(
        AutoIPoEService.progressOf(
          statusFor(
            AutoIPoEProgressPhase.completed,
            connectivityVerified: true,
            terminalResult: const AutoIPoETerminalResult(
              phase: AutoIPoETerminalPhase.completed,
              operation: 'auto_ipoe',
              exitCode: 0,
              reason: 'Completed',
              connectivityVerified: true,
            ),
          ),
        ).currentStep,
        5,
      );
    });
  });

  group('AutoIPoEStatus structured progress', () {
    test('parses the exact operation-correlated terminal result', () {
      final status = AutoIPoEWire.status(const {
        'terminalResultSupported': true,
        'terminalResult': {
          'phase': 'completed',
          'operation': 'auto_ipoe',
          'exitCode': 0,
          'reason': 'Completed',
          'connectivityVerified': true,
        },
      });

      expect(status.terminalResult?.phase, AutoIPoETerminalPhase.completed);
      expect(status.terminalResult?.operation, 'auto_ipoe');
      expect(status.terminalResult?.exitCode, 0);
      expect(status.terminalResult?.reason, 'Completed');
      expect(AutoIPoEVerdicts.backendVerified(status), isTrue);
      expect(AutoIPoEVerdicts.applyFailed(status), isFalse);
    });

    test('reads a present malformed terminal result as no result', () {
      final status = AutoIPoEWire.status(const {
        'applyState': 'Failed',
        'progressPhase': 'Failed',
        'terminalResult': {
          'phase': 'completed',
          'operation': 'auto_ipoe',
          'exitCode': '0',
          'reason': 'Completed',
          'connectivityVerified': true,
        },
      });

      expect(status.terminalResult, isNull);
      expect(AutoIPoEVerdicts.backendVerified(status), isFalse);
      expect(AutoIPoEVerdicts.applyFailed(status), isFalse);
      expect(AutoIPoEVerdicts.applyPending(status), isTrue);
    });

    test('does not accept mismatched or internally inconsistent results', () {
      final mismatched = AutoIPoEWire.status(const {
        'applyState': 'Failed',
        'terminalResultSupported': true,
        'terminalResult': {
          'phase': 'completed',
          'operation': 'static_ip',
          'exitCode': 0,
          'reason': 'Completed',
          'connectivityVerified': true,
        },
      });
      final malformed = AutoIPoEWire.status(const {
        'applyState': 'Failed',
        'terminalResultSupported': true,
        'terminalResult': {
          'phase': 'completed',
          'operation': 'auto_ipoe',
          'exitCode': 1,
          'reason': 'Completed',
          'connectivityVerified': true,
        },
      });

      expect(AutoIPoEVerdicts.isValid(mismatched.terminalResult!), isTrue);
      expect(AutoIPoEVerdicts.backendVerified(mismatched), isFalse);
      expect(AutoIPoEVerdicts.applyFailed(mismatched), isFalse);
      expect(AutoIPoEVerdicts.applyPending(mismatched), isTrue);
      expect(AutoIPoEVerdicts.isValid(malformed.terminalResult!), isFalse);
      expect(AutoIPoEVerdicts.backendVerified(malformed), isFalse);
      expect(AutoIPoEVerdicts.applyFailed(malformed), isFalse);
      expect(AutoIPoEVerdicts.applyPending(malformed), isTrue);
    });

    test('parses a correlated failed result as terminal failure', () {
      final status = AutoIPoEWire.status(const {
        'terminalResultSupported': true,
        'terminalResult': {
          'phase': 'failed',
          'operation': 'auto_ipoe',
          'exitCode': 1,
          'reason': 'ConnectivityFailed',
          'connectivityVerified': false,
        },
      });

      expect(AutoIPoEVerdicts.applyFailed(status), isTrue);
      expect(AutoIPoEVerdicts.backendVerified(status), isFalse);
      expect(AutoIPoEVerdicts.applyPending(status), isFalse);
    });

    test('accepts a backend-correlated failed result with exit code zero', () {
      final status = AutoIPoEWire.status(const {
        'terminalResultSupported': true,
        'terminalResult': {
          'phase': 'failed',
          'operation': 'auto_ipoe',
          'exitCode': 0,
          'reason': 'MAPEInterfaceDown',
          'connectivityVerified': false,
        },
      });

      expect(AutoIPoEVerdicts.isValid(status.terminalResult!), isTrue);
      expect(AutoIPoEVerdicts.applyFailed(status), isTrue);
      expect(AutoIPoEVerdicts.backendVerified(status), isFalse);
      expect(AutoIPoEVerdicts.applyPending(status), isFalse);
    });

    test('parses a correlated Busy result as an immediate outcome', () {
      final status = AutoIPoEWire.status(const {
        'applyState': 'Failed',
        'terminalResultSupported': true,
        'terminalResult': {
          'phase': 'busy',
          'operation': 'auto_ipoe',
          'exitCode': 75,
          'reason': 'Busy',
          'connectivityVerified': false,
        },
      });

      expect(AutoIPoEVerdicts.isValid(status.terminalResult!), isTrue);
      expect(AutoIPoEVerdicts.applyFailed(status), isFalse);
      expect(AutoIPoEVerdicts.applyBusy(status), isTrue);
      expect(AutoIPoEVerdicts.applyEnded(status), isTrue);
      expect(AutoIPoEVerdicts.applyPending(status), isFalse);
    });

    test('parses scheduled provider recovery as a distinct outcome', () {
      final status = AutoIPoEWire.status(const {
        'applyState': 'Idle',
        'progressPhase': 'RetryScheduled',
        'lastResult': 'RetryScheduled',
        'retryable': true,
        'terminalResultSupported': true,
        'terminalResult': {
          'phase': 'retry_scheduled',
          'operation': 'auto_ipoe',
          'exitCode': 0,
          'reason': 'RetryScheduled',
          'connectivityVerified': false,
        },
      });

      expect(status.progressPhase, AutoIPoEProgressPhase.retryScheduled);
      expect(AutoIPoEVerdicts.isValid(status.terminalResult!), isTrue);
      expect(AutoIPoEVerdicts.applyRetryScheduled(status), isTrue);
      expect(AutoIPoEVerdicts.backendVerified(status), isFalse);
      expect(AutoIPoEVerdicts.applyFailed(status), isFalse);
      expect(AutoIPoEVerdicts.applyEnded(status), isTrue);
      expect(AutoIPoEVerdicts.applyPending(status), isFalse);
    });

    test('never promotes completed progress without verified connectivity', () {
      final status = AutoIPoEWire.status(const {
        'applyState': 'Active',
        'progressPhase': 'Completed',
        'connectivityVerified': false,
        'terminalResultSupported': true,
        'terminalResult': {
          'phase': 'completed',
          'operation': 'auto_ipoe',
          'exitCode': 0,
          'reason': 'Completed',
          'connectivityVerified': false,
        },
      });

      expect(AutoIPoEVerdicts.backendVerified(status), isFalse);
      expect(AutoIPoEVerdicts.isValid(status.terminalResult!), isFalse);
      expect(AutoIPoEVerdicts.applyPending(status), isTrue);
    });

    test('parses optional progress and connectivity fields', () {
      final status = AutoIPoEWire.status(const {
        'progressPhase': 'checking_internet',
        'progressAttempt': 3,
        'progressTotal': 5,
        'connectivityVerified': false,
      });

      expect(status.progressPhase, AutoIPoEProgressPhase.checkingInternet);
      expect(status.connectivityVerified, isFalse);
      expect(AutoIPoEVerdicts.backendVerified(status), isFalse);
    });

    test('accepts every runtime phase and its normalized JNAP value', () {
      const mappings = <String, AutoIPoEProgressPhase>{
        'checking_ipv6': AutoIPoEProgressPhase.detecting,
        'Detecting': AutoIPoEProgressPhase.detecting,
        'getting_isp_settings': AutoIPoEProgressPhase.provisioning,
        'Provisioning': AutoIPoEProgressPhase.provisioning,
        'applying_network': AutoIPoEProgressPhase.applyingNetwork,
        'ApplyingNetwork': AutoIPoEProgressPhase.applyingNetwork,
        'validating_connection': AutoIPoEProgressPhase.validatingTunnel,
        'ValidatingTunnel': AutoIPoEProgressPhase.validatingTunnel,
        'checking_internet': AutoIPoEProgressPhase.checkingInternet,
        'CheckingInternet': AutoIPoEProgressPhase.checkingInternet,
        'retry_scheduled': AutoIPoEProgressPhase.retryScheduled,
        'RetryScheduled': AutoIPoEProgressPhase.retryScheduled,
        'completed': AutoIPoEProgressPhase.completed,
        'Completed': AutoIPoEProgressPhase.completed,
        'failed': AutoIPoEProgressPhase.failed,
        'Failed': AutoIPoEProgressPhase.failed,
      };

      for (final entry in mappings.entries) {
        expect(
          AutoIPoEWire.status({
            'progressPhase': entry.key,
          }).progressPhase,
          entry.value,
          reason: 'wire value ${entry.key}',
        );
      }
    });

    test('without a terminal result nothing has finished', () {
      final none = AutoIPoEWire.status(const {});
      final failedState = AutoIPoEWire.status(const {
        'applyState': 'Failed',
      });
      final completedPhase = AutoIPoEWire.status(const {
        'progressPhase': 'Completed',
        'connectivityVerified': true,
      });

      expect(none.progressPhase, isNull);
      expect(none.connectivityVerified, isNull);
      expect(AutoIPoEVerdicts.applyFailed(failedState), isFalse);
      expect(AutoIPoEVerdicts.applyPending(failedState), isTrue);
      expect(AutoIPoEVerdicts.backendVerified(completedPhase), isFalse);
    });
  });
}
