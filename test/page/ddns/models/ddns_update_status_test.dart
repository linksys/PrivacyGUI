import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/ddns/models/ddns_update_status.dart';
import 'package:privacy_gui/page/ddns/services/usp_ddns_status_data_service.dart';

void main() {
  // The rows of the implementation doc's §7.3 on linksys/FWDEV#191: each 1.0
  // status is a distinct combination of standard TR-181 values.
  group('UspDdnsStatusDataService.statusFromWire', () {
    for (final (client, lastError, hostname, expected) in [
      ('Disabled', 'NO_ERROR', 'Disabled', DdnsUpdateStatus.disabled),
      ('Connecting', 'NO_ERROR', 'Updating', DdnsUpdateStatus.connecting),
      ('Updated', 'NO_ERROR', 'Registered', DdnsUpdateStatus.success),
      (
        'Error',
        'AUTHENTICATION_ERROR',
        'Error',
        DdnsUpdateStatus.authenticationFailed
      ),
      (
        'Error_Misconfigured',
        'MISCONFIGURATION_ERROR',
        'Error',
        DdnsUpdateStatus.invalidHostname
      ),
      (
        'Error_Misconfigured',
        'MISCONFIGURATION_ERROR',
        'UpdateNeeded',
        DdnsUpdateStatus.settingsIncomplete
      ),
      (
        'Error',
        'CONNECTION_ERROR',
        'UpdateNeeded',
        DdnsUpdateStatus.connectionFailed
      ),
      ('Error', 'PROTOCOL_ERROR', 'Error', DdnsUpdateStatus.failed),
    ]) {
      test('$client + $lastError + host name $hostname → ${expected.name}', () {
        expect(
          UspDdnsStatusDataService.statusFromWire(
            clientStatus: client,
            lastError: lastError,
            hostnameStatus: hostname,
          ),
          expected,
        );
      });
    }

    test(
        'Error_Misconfigured with no enabled host name is settings '
        'incomplete, not an invalid host name', () {
      expect(
        UspDdnsStatusDataService.statusFromWire(
          clientStatus: 'Error_Misconfigured',
          lastError: 'MISCONFIGURATION_ERROR',
          hostnameStatus: 'Disabled',
        ),
        DdnsUpdateStatus.settingsIncomplete,
      );
    });

    test(
        'Error_Misconfigured on a client with no host name row is settings '
        'incomplete', () {
      expect(
        UspDdnsStatusDataService.statusFromWire(
          clientStatus: 'Error_Misconfigured',
          lastError: 'MISCONFIGURATION_ERROR',
          hostnameStatus: null,
        ),
        DdnsUpdateStatus.settingsIncomplete,
      );
    });

    test("TR-181's Authenticating reads as connecting", () {
      expect(
        UspDdnsStatusDataService.statusFromWire(
          clientStatus: 'Authenticating',
          lastError: 'NO_ERROR',
          hostnameStatus: 'Updating',
        ),
        DdnsUpdateStatus.connecting,
      );
    });

    test('a status outside the contract is unknown, not guessed', () {
      expect(
        UspDdnsStatusDataService.statusFromWire(
          clientStatus: 'Something',
          lastError: 'NO_ERROR',
          hostnameStatus: 'Disabled',
        ),
        DdnsUpdateStatus.unknown,
      );
    });
  });
}
