import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/ddns/services/usp_ddns_status_data_service.dart';

class _MockUspClient extends Mock implements UspClient {}

/// The router's DynamicDNS table with one client, one server and, unless
/// [hostnameStatus] is null, one host name.
Map<String, dynamic> _ddns({
  required String clientStatus,
  String lastError = 'NO_ERROR',
  String? hostnameStatus,
}) =>
    {
      'Device.DynamicDNS.SupportedServices': 'dyndns.org,tzo.com,no-ip.com',
      'Device.DynamicDNS.Server.1.Enable': true,
      'Device.DynamicDNS.Server.1.Name': 'dyndns.org',
      'Device.DynamicDNS.Client.1.Enable': true,
      'Device.DynamicDNS.Client.1.Server': 'Device.DynamicDNS.Server.1',
      'Device.DynamicDNS.Client.1.Interface': 'Device.IP.Interface.1',
      'Device.DynamicDNS.Client.1.Username': 'user',
      'Device.DynamicDNS.Client.1.Password': '',
      'Device.DynamicDNS.Client.1.Status': clientStatus,
      'Device.DynamicDNS.Client.1.LastError': lastError,
      if (hostnameStatus != null) ...{
        'Device.DynamicDNS.Client.1.Hostname.1.Enable': true,
        'Device.DynamicDNS.Client.1.Hostname.1.Name': 'home.example.com',
        'Device.DynamicDNS.Client.1.Hostname.1.Status': hostnameStatus,
        'Device.DynamicDNS.Client.1.Hostname.1.LastUpdate': '',
      },
    };

/// What the DDNS status card is given (a `DdnsUpdateStatus`) for each value
/// the router sends, read through the real service over a mocked [UspClient]
/// (#2189). Pinned on `1f8098526` before the reading of those TR-181 values
/// moved from the page model into the service.
void main() {
  late _MockUspClient usp;
  late Map<String, dynamic> router;

  setUpAll(() => registerFallbackValue(<String>[]));

  setUp(() {
    usp = _MockUspClient();
    router = {};
    when(() => usp.throttler).thenReturn(null);
    Future<Map<String, dynamic>> answer(Invocation _) async => router;
    when(() => usp.get(any())).thenAnswer(answer);
    when(() => usp.get(any(), priority: any(named: 'priority')))
        .thenAnswer(answer);
  });

  final cases = <String, Map<String, dynamic>>{
    'no client row': {
      'Device.DynamicDNS.SupportedServices': 'dyndns.org',
    },
    'Disabled': _ddns(clientStatus: 'Disabled', hostnameStatus: 'Registered'),
    'Connecting':
        _ddns(clientStatus: 'Connecting', hostnameStatus: 'UpdateNeeded'),
    'Authenticating':
        _ddns(clientStatus: 'Authenticating', hostnameStatus: 'UpdateNeeded'),
    'Updated': _ddns(clientStatus: 'Updated', hostnameStatus: 'Registered'),
    'Updated with no host name': _ddns(clientStatus: 'Updated'),
    'Error_Misconfigured, host name Error':
        _ddns(clientStatus: 'Error_Misconfigured', hostnameStatus: 'Error'),
    'Error_Misconfigured, host name Registered': _ddns(
        clientStatus: 'Error_Misconfigured', hostnameStatus: 'Registered'),
    'Error_Misconfigured, no host name':
        _ddns(clientStatus: 'Error_Misconfigured'),
    'Error, AUTHENTICATION_ERROR': _ddns(
        clientStatus: 'Error',
        lastError: 'AUTHENTICATION_ERROR',
        hostnameStatus: 'Error'),
    'Error, CONNECTION_ERROR': _ddns(
        clientStatus: 'Error',
        lastError: 'CONNECTION_ERROR',
        hostnameStatus: 'Error'),
    'Error, DNS_ERROR': _ddns(
        clientStatus: 'Error', lastError: 'DNS_ERROR', hostnameStatus: 'Error'),
    'Error, NO_ERROR': _ddns(clientStatus: 'Error', hostnameStatus: 'Error'),
    'Error, authentication_error in lower case': _ddns(
        clientStatus: 'Error',
        lastError: 'authentication_error',
        hostnameStatus: 'Error'),
    'Error_Misconfigured, host name error in lower case':
        _ddns(clientStatus: 'Error_Misconfigured', hostnameStatus: 'error'),
    'updated in lower case':
        _ddns(clientStatus: 'updated', hostnameStatus: 'Registered'),
    'an empty Status': _ddns(clientStatus: '', hostnameStatus: 'Registered'),
    'a Status outside the contract':
        _ddns(clientStatus: 'Error_Timeout', hostnameStatus: 'Registered'),
  };

  for (final MapEntry(key: name, value: leaves) in cases.entries) {
    test(name, () async {
      router = leaves;

      final status = await UspDdnsStatusDataService(usp).fetch();

      expect(status.name, _expected[name]);
    });
  }
}

// Read from a run on the base (1f8098526). A case missing here fails.
const _expected = <String, String>{
  "no client row": "disabled",
  "Disabled": "disabled",
  "Connecting": "connecting",
  "Authenticating": "connecting",
  "Updated": "success",
  "Updated with no host name": "success",
  "Error_Misconfigured, host name Error": "invalidHostname",
  "Error_Misconfigured, host name Registered": "settingsIncomplete",
  "Error_Misconfigured, no host name": "settingsIncomplete",
  "Error, AUTHENTICATION_ERROR": "authenticationFailed",
  "Error, CONNECTION_ERROR": "connectionFailed",
  "Error, DNS_ERROR": "failed",
  "Error, NO_ERROR": "failed",
  "Error, authentication_error in lower case": "failed",
  "Error_Misconfigured, host name error in lower case": "settingsIncomplete",
  "updated in lower case": "unknown",
  "an empty Status": "unknown",
  "a Status outside the contract": "unknown",
};
