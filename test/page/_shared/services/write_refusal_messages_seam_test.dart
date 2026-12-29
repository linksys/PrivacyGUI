import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/generated/firewall_chain_rules.g.dart';
import 'package:privacy_gui/page/admin/services/usp_admin_service.dart';
import 'package:privacy_gui/page/admin/services/usp_system_info_data_service.dart';
import 'package:privacy_gui/page/administration/services/usp_administration_service.dart';
import 'package:privacy_gui/page/firewall/models/firewall_ui_model.dart';
import 'package:privacy_gui/page/firewall/services/usp_firewall_service.dart';
import 'package:privacy_gui/page/instant_safety/models/safe_browsing_ui_model.dart';
import 'package:privacy_gui/page/instant_safety/services/instant_safety_service.dart';
import 'package:privacy_gui/page/devices/services/usp_devices_data_service.dart';
import 'package:privacy_gui/page/local_network/models/local_network_ui_model.dart';
import 'package:privacy_gui/page/local_network/services/usp_local_network_service.dart';
import 'package:privacy_gui/page/port_forwarding/services/usp_port_forwarding_service.dart';
import 'package:privacy_gui/framework/preservable.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_settings.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_write.dart';
import 'package:privacy_gui/page/instant_setup/services/pnp_service.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_advanced_settings.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_advanced_service.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_settings_service.dart';

import '../../../mocks/test_data/local_network_test_data.dart';
import '../../../mocks/test_data/wifi_settings_test_data.dart';
import '../../../util/refusal_seam.dart';

class _MockUspClient extends Mock implements UspClient {}

/// What a write the router refuses shows and logs, service by service, for
/// the services no page-level seam test covers (#2169).
///
/// Each case runs the real service over a mocked UspClient, has the router
/// refuse the write (as a whole, then in part where the service tells the
/// two apart), and asserts the message and the error as the log prints it.
/// It never names the error type. Written before ServiceError's USP-only
/// failure types are replaced, and it needs no edit after.
void main() {
  late _MockUspClient usp;

  setUp(() => usp = _MockUspClient());

  group('Admin: the password', () {
    const user = 'Device.Users.User.1.';
    Future<void> write() => UspAdminService(usp)
        .updatePassword(row: uspRowId(user), newPassword: 'n3w-Passw0rd!');

    testWidgets('refused as a whole', (tester) async {
      answerSets(usp, setRefused('${user}Password', code: 7004));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            'Password update failed: Device.Users.User.1.Password: Request denied',
      ));
    });

    testWidgets('refused in part', (tester) async {
      answerSets(
          usp,
          setPartlyRefused('${user}Password',
              code: 7004, written: {'${user}Enable': 'true'}));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            '(Partial) Password update partial failure: Device.Users.User.1.Password: Request denied',
      ));
    });
  });

  group('System info: the router name', () {
    const leaf = 'Device.DeviceInfo.X_LINKSYS_UserDeviceLocation';
    Future<void> write() =>
        UspSystemInfoDataService(usp).updateRouterName('Den');

    testWidgets('refused as a whole', (tester) async {
      answerSets(usp, setRefused(leaf, code: 7004));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            'Router name update failed: Device.DeviceInfo.X_LINKSYS_UserDeviceLocation: Request denied',
      ));
    });

    testWidgets('refused in part', (tester) async {
      answerSets(
          usp,
          setPartlyRefused(leaf,
              code: 7004, written: {'Device.DeviceInfo.Description': 'x'}));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            '(Partial) Router name partial failure: Device.DeviceInfo.X_LINKSYS_UserDeviceLocation: Request denied',
      ));
    });
  });

  group('Administration: UPnP', () {
    const leaf = 'Device.UPnP.Device.Enable';
    Future<void> write() => UspAdministrationService(usp).setUpnpEnabled(true);

    testWidgets('refused as a whole', (tester) async {
      answerSets(usp, setRefused(leaf, code: 9001));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'You do not have permission to perform this action.',
        logged: 'UPnP update failed: Request denied',
      ));
    });

    testWidgets('refused in part', (tester) async {
      answerSets(
          usp,
          setPartlyRefused(leaf,
              code: 9001, written: {'Device.UPnP.Device.UPnPIGD': 'true'}));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'You do not have permission to perform this action.',
        logged: '(Partial) UPnP update partial failure: Request denied',
      ));
    });
  });

  group('Instant Safety', () {
    const leaf = 'Device.DHCPv4.Server.Pool.1.DNSServers';
    Future<void> write() {
      when(() => usp.get(any())).thenAnswer(
          (_) async => {'Device.DHCPv4.Server.Pool.1.Alias': 'dhcp-lan'});
      return UspInstantSafetyService(usp).save(SafeBrowsingType.openDNS);
    }

    testWidgets('refused as a whole', (tester) async {
      answerSets(usp, setRefused(leaf, code: 7004));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            'Safe browsing update failed: Device.DHCPv4.Server.Pool.1.DNSServers: Request denied',
      ));
    });

    testWidgets('refused in part', (tester) async {
      answerSets(
          usp,
          setPartlyRefused(leaf,
              code: 7004, written: {'Device.DNS.Relay.Enable': 'true'}));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            '(Partial) Safe browsing update partial failure: Device.DHCPv4.Server.Pool.1.DNSServers: Request denied',
      ));
    });
  });

  group('Firewall', () {
    const rule = 'Device.Firewall.Chain.7.Rule.23.';
    Future<void> write() => UspFirewallService(usp).save(
          original: FirewallUIModel(blockPPTP: false),
          pending: FirewallUIModel(blockPPTP: true),
          context: FirewallRuleContext.fromMap(const {
            'pptp': FirewallChainRule(
              instancePath: rule,
              enable: false,
              description: 'RULE_LAN2WAN_PPTP',
              target: 'Drop',
            ),
          }),
        );

    testWidgets('refused as a whole', (tester) async {
      answerSets(usp, setRefused('${rule}Enable', code: 9001));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'You do not have permission to perform this action.',
        logged:
            'Firewall update failed: Device.Firewall.Chain.7.Rule.23.Enable: Request denied',
      ));
    });

    testWidgets('refused in part', (tester) async {
      answerSets(
          usp,
          setPartlyRefused('${rule}Enable',
              code: 9001,
              written: {'Device.Firewall.Chain.7.Rule.24.Enable': 'true'}));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'You do not have permission to perform this action.',
        logged:
            '(Partial) Firewall update partial failure: Device.Firewall.Chain.7.Rule.23.Enable: Request denied',
      ));
    });
  });

  // A refusal the client throws rather than answers: the USP layer reads the
  // reason the router named from the thrown text (`mapUspErrorToServiceError`).
  testWidgets('a thrown refusal that names its reason', (tester) async {
    // The client's text for it, as `usp_error_test` has it (#1775).
    const thrown = 'Set failed: Protocol error: Decoding error: Received error '
        'response: ErrorRulesOverlap: external port 18080 is already '
        'forwarded. (code: 7012)';
    when(() => usp.set(any())).thenThrow(thrown);
    when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
        .thenThrow(thrown);
    final seen = await refusalOf(
        tester,
        () => UspPortForwardingService(usp).immediateToggleForwarding(
            uspRowId('Device.NAT.PortMapping.2.'), true));
    expect(seen, (
      message:
          'The router did not accept this rule: its ports overlap another rule on the same protocol.',
      logged:
          'Decoding error: Received error response: ErrorRulesOverlap: external port 18080 is already forwarded. (code: 7012)',
    ));
  });

  group('Wi-Fi Settings: an advanced save', () {
    const ssid = 'Device.WiFi.SSID.1.';
    Future<Object?> write() {
      final net = WifiSettingsTestData.createNetworkUIModel();
      return UspWifiSettingsService(usp).saveAdvanced(
          original: [net], current: [net.copyWith(ssid: 'Renamed')]).send();
    }

    testWidgets('refused as a whole', (tester) async {
      answerSets(usp, setRefused('${ssid}SSID', code: 7004));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged: 'WiFi Advanced update failed: Request denied',
      ));
    });

    testWidgets('refused in part', (tester) async {
      answerSets(
          usp,
          setPartlyRefused('${ssid}SSID',
              code: 7004, written: {'${ssid}Enable': 'true'}));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            '(Partial) WiFi Advanced update partial failure: Request denied',
      ));
    });
  });

  group('Wi-Fi Advanced: a steering save', () {
    const leaf = 'Device.X_LINKSYS_Mesh.ClientSteeringEnabled';
    Future<Object?> write() => UspWifiAdvancedService(usp)
        .planSave(
          original: const WifiAdvancedSettings(ieee80211hByRadio: {}),
          current: const WifiAdvancedSettings(
              ieee80211hByRadio: {}, clientSteering: true),
        )
        .send();

    testWidgets('refused as a whole', (tester) async {
      answerSets(usp, setRefused(leaf, code: 7004));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged: 'WiFi Advanced update failed: Request denied',
      ));
    });

    testWidgets('refused in part', (tester) async {
      answerSets(
          usp,
          setPartlyRefused(leaf,
              code: 7004,
              written: {'Device.X_LINKSYS_Mesh.NodeSteeringEnabled': 'true'}));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged: '(Partial) WiFi Advanced partial failure: Request denied',
      ));
    });
  });

  group('PnP: the Wi-Fi write', () {
    const ssid = 'Device.WiFi.SSID.1.';
    Future<Object?> write() {
      final router = PnpMainWifiSettings(
        ssid: 'Home',
        password: 'home-pass-123',
        ssidRows: [uspRowId(ssid)],
        accessPointRows: [uspRowId('Device.WiFi.AccessPoint.1.')],
      );
      return PnpService(usp).saveWifi(PnpWifiWrite(
          main: Preservable(
              original: router, current: router.copyWith(ssid: 'New'))));
    }

    testWidgets('refused as a whole', (tester) async {
      answerSets(usp, setRefused('${ssid}SSID', code: 7004));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged: 'WiFi update failed: Request denied',
      ));
    });

    testWidgets('refused in part', (tester) async {
      answerSets(
          usp,
          setPartlyRefused('${ssid}SSID',
              code: 7004, written: {'${ssid}Enable': 'true'}));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged: '(Partial) WiFi update partial failure: Request denied',
      ));
    });
  });

  group('Devices: a device\'s name', () {
    const host = 'Device.Hosts.Host.1.';
    Future<Object?> write() {
      when(() => usp.get(any(), fresh: true))
          .thenAnswer((_) async => {'${host}PhysAddress': 'aa:bb:cc:dd:ee:01'});
      return UspDevicesDataService(usp)
          .updateIdentity(macs: ['AA:BB:CC:DD:EE:01'], name: 'Work laptop');
    }

    testWidgets('refused as a whole', (tester) async {
      answerSets(
          usp, setRefused('${host}X_LINKSYS_UserDeviceLocation', code: 7004));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            'Device identity update failed: Device.Hosts.Host.1.X_LINKSYS_UserDeviceLocation: Request denied',
      ));
    });

    testWidgets('refused in part', (tester) async {
      answerSets(
          usp,
          setPartlyRefused('${host}X_LINKSYS_UserDeviceType',
              code: 7004,
              written: {'${host}X_LINKSYS_UserDeviceLocation': 'Work laptop'}));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            '(Partial) Device identity partial failure: Device.Hosts.Host.1.X_LINKSYS_UserDeviceType: Request denied',
      ));
    });
  });

  group('Local network: a host name change', () {
    LocalNetworkUIModel lan({String hostName = 'MyRouter'}) =>
        LocalNetworkUIModel(
          hostName: hostName,
          ipAddress: '192.168.1.1',
          subnetMask: '255.255.255.0',
          dhcpEnabled: true,
          minAddress: '192.168.1.100',
          maxAddress: '192.168.1.200',
          leaseTimeMinutes: 1440,
          dnsServer1: '8.8.8.8',
          dnsServer2: '8.8.4.4',
          dnsServer3: '',
        );
    Future<Object?> write() {
      when(() => usp.get(any())).thenAnswer((inv) async =>
          LocalNetworkTestData.answer(
              inv.positionalArguments[0] as List<String>));
      return UspLocalNetworkService(usp)
          .save(original: lan(), pending: lan(hostName: 'NewRouter'));
    }

    testWidgets('refused as a whole', (tester) async {
      answerSets(usp, setRefused('Device.DeviceInfo.HostName', code: 7004));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            'Local network update failed: Device.DeviceInfo.HostName: Request denied',
      ));
    });

    testWidgets('refused in part', (tester) async {
      answerSets(
          usp,
          setPartlyRefused('Device.DeviceInfo.HostName',
              code: 7004, written: {'Device.IP.Interface.3.Enable': 'true'}));
      final seen = await refusalOf(tester, write);
      expect(seen, (
        message: 'The value entered is not valid. Please check and try again.',
        logged:
            '(Partial) Local network update partial failure: Device.DeviceInfo.HostName: Request denied',
      ));
    });
  });
}
