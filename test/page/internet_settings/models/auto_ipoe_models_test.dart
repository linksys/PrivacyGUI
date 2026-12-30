import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_models.dart';

void main() {
  group('BIGLOBE static IP settings', () {
    test('parses the wire mode and stored credential markers', () {
      final settings = AutoIPoESettings.fromMap(const {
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

      final map = settings.toMap();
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
        AutoIPoEReconciliationProgress.fromStructuredStatus(
          statusFor(AutoIPoEProgressPhase.detecting),
        ).currentStep,
        1,
      );
      expect(
        AutoIPoEReconciliationProgress.fromStructuredStatus(
          statusFor(AutoIPoEProgressPhase.provisioning),
        ).currentStep,
        2,
      );
      expect(
        AutoIPoEReconciliationProgress.fromStructuredStatus(
          statusFor(AutoIPoEProgressPhase.retryScheduled),
        ).currentStep,
        2,
      );
      expect(
        AutoIPoEReconciliationProgress.fromStructuredStatus(
          statusFor(AutoIPoEProgressPhase.applyingNetwork),
        ).currentStep,
        3,
      );
      expect(
        AutoIPoEReconciliationProgress.fromStructuredStatus(
          statusFor(AutoIPoEProgressPhase.validatingTunnel),
        ).currentStep,
        4,
      );

      expect(
        AutoIPoEReconciliationProgress.fromStructuredStatus(
          statusFor(AutoIPoEProgressPhase.checkingInternet),
        ).currentStep,
        4,
      );

      expect(
        AutoIPoEReconciliationProgress.fromStructuredStatus(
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
      final status = AutoIPoEStatus.fromMap(const {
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
      expect(status.hasVerifiedBackendConnectivity, isTrue);
      expect(status.hasTerminalApplyFailure, isFalse);
    });

    test('reads a present malformed terminal result as no result', () {
      final status = AutoIPoEStatus.fromMap(const {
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
      expect(status.hasVerifiedBackendConnectivity, isFalse);
      expect(status.hasTerminalApplyFailure, isFalse);
      expect(status.isTerminalApplyResultPending, isTrue);
    });

    test('does not accept mismatched or internally inconsistent results', () {
      final mismatched = AutoIPoEStatus.fromMap(const {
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
      final malformed = AutoIPoEStatus.fromMap(const {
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

      expect(mismatched.terminalResult?.isValid, isTrue);
      expect(mismatched.hasVerifiedBackendConnectivity, isFalse);
      expect(mismatched.hasTerminalApplyFailure, isFalse);
      expect(mismatched.isTerminalApplyResultPending, isTrue);
      expect(malformed.terminalResult?.isValid, isFalse);
      expect(malformed.hasVerifiedBackendConnectivity, isFalse);
      expect(malformed.hasTerminalApplyFailure, isFalse);
      expect(malformed.isTerminalApplyResultPending, isTrue);
    });

    test('parses a correlated failed result as terminal failure', () {
      final status = AutoIPoEStatus.fromMap(const {
        'terminalResultSupported': true,
        'terminalResult': {
          'phase': 'failed',
          'operation': 'auto_ipoe',
          'exitCode': 1,
          'reason': 'ConnectivityFailed',
          'connectivityVerified': false,
        },
      });

      expect(status.hasTerminalApplyFailure, isTrue);
      expect(status.hasVerifiedBackendConnectivity, isFalse);
      expect(status.isTerminalApplyResultPending, isFalse);
    });

    test('accepts a backend-correlated failed result with exit code zero', () {
      final status = AutoIPoEStatus.fromMap(const {
        'terminalResultSupported': true,
        'terminalResult': {
          'phase': 'failed',
          'operation': 'auto_ipoe',
          'exitCode': 0,
          'reason': 'MAPEInterfaceDown',
          'connectivityVerified': false,
        },
      });

      expect(status.terminalResult?.isValid, isTrue);
      expect(status.hasTerminalApplyFailure, isTrue);
      expect(status.hasVerifiedBackendConnectivity, isFalse);
      expect(status.isTerminalApplyResultPending, isFalse);
    });

    test('parses a correlated Busy result as an immediate outcome', () {
      final status = AutoIPoEStatus.fromMap(const {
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

      expect(status.terminalResult?.isValid, isTrue);
      expect(status.hasTerminalApplyFailure, isFalse);
      expect(status.hasTerminalApplyBusy, isTrue);
      expect(status.hasTerminalApplyOutcome, isTrue);
      expect(status.isTerminalApplyResultPending, isFalse);
    });

    test('parses scheduled provider recovery as a distinct outcome', () {
      final status = AutoIPoEStatus.fromMap(const {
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
      expect(status.terminalResult?.isValid, isTrue);
      expect(status.hasTerminalApplyRetryScheduled, isTrue);
      expect(status.hasVerifiedBackendConnectivity, isFalse);
      expect(status.hasTerminalApplyFailure, isFalse);
      expect(status.hasTerminalApplyOutcome, isTrue);
      expect(status.isTerminalApplyResultPending, isFalse);
    });

    test('never promotes completed progress without verified connectivity', () {
      final status = AutoIPoEStatus.fromMap(const {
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

      expect(status.hasVerifiedBackendConnectivity, isFalse);
      expect(status.terminalResult?.isValid, isFalse);
      expect(status.isTerminalApplyResultPending, isTrue);
    });

    test('parses optional progress and connectivity fields', () {
      final status = AutoIPoEStatus.fromMap(const {
        'progressPhase': 'checking_internet',
        'progressAttempt': 3,
        'progressTotal': 5,
        'connectivityVerified': false,
      });

      expect(status.progressPhase, AutoIPoEProgressPhase.checkingInternet);
      expect(status.connectivityVerified, isFalse);
      expect(status.hasVerifiedBackendConnectivity, isFalse);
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
          AutoIPoEStatus.fromMap({
            'progressPhase': entry.key,
          }).progressPhase,
          entry.value,
          reason: 'wire value ${entry.key}',
        );
      }
    });

    test('without a terminal result nothing has finished', () {
      final none = AutoIPoEStatus.fromMap(const {});
      final failedState = AutoIPoEStatus.fromMap(const {
        'applyState': 'Failed',
      });
      final completedPhase = AutoIPoEStatus.fromMap(const {
        'progressPhase': 'Completed',
        'connectivityVerified': true,
      });

      expect(none.progressPhase, isNull);
      expect(none.connectivityVerified, isNull);
      expect(failedState.hasTerminalApplyFailure, isFalse);
      expect(failedState.isTerminalApplyResultPending, isTrue);
      expect(completedPhase.hasVerifiedBackendConnectivity, isFalse);
    });
  });
}
