import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/advanced_settings/internet_settings/providers/_providers.dart';
import 'package:privacy_gui/page/advanced_settings/internet_settings/views/internet_settings_view.dart';

import '../../../../common/config.dart';
import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/test_responsive_widget.dart';
import '../../../../common/testable_router.dart';
import '../../../../common/theme_data.dart';
import '../../../../mocks/internet_settings_notifier_mocks.dart';
import '../../../../test_data/internet_settings_state_data.dart';

const _tabIds = [
  'internet-tab-ipv4',
  'internet-tab-ipv6',
  'internet-tab-release-renew',
];

/// What the IPv4 tab shows while editing, whatever the connection type.
const _ipv4EditIds = [
  'internet-ipv4-edit',
  'internet-connection-type',
  'internet-mtu',
  'internet-mtu-size',
  'internet-mac-clone',
  'internet-mac-clone-address',
  'internet-mac-clone-current',
  'page-save',
];

final _staticIds = [
  ..._octets('internet-ipv4-address'),
  ..._octets('internet-subnet-mask'),
  ..._octets('internet-default-gateway'),
  ..._octets('internet-dns1'),
  ..._octets('internet-dns2'),
  ..._octets('internet-dns3'),
];

const _connectionModeIds = [
  'internet-connection-mode',
  'internet-connection-mode-item-connect-on-demand',
  'internet-connection-mode-item-keep-alive',
  'internet-max-idle-time',
  'internet-redial-period',
];

final _tunnelIds = [
  ..._octets('internet-tunnel-server'),
  'internet-username',
  'internet-password',
  ..._connectionModeIds,
];

/// The four octet fields of the IP address field [id].
List<String> _octets(String id) => [
      for (final i in [0, 1, 2, 3]) '$id-octet-$i'
    ];

// E2E tests locate Internet Settings' controls by these (constitution 11.2,
// 11.3): a raw Tab takes no identifier, and the labels are translated.
void main() {
  group('internetIdentifierKey', () {
    test('turns a connection type into kebab case', () {
      const types = [
        'DHCP',
        'IPoE',
        'PPPoE',
        'PPTP',
        'L2TP',
        'Static',
        'Bridge',
        'DSLite',
        'WirelessBridge',
        'Automatic',
        '6rd Tunnel',
        'SLAAC',
        'DHCPv6',
        'Pass-through',
      ];
      expect({
        for (final type in types) type: internetIdentifierKey(type)
      }, {
        'DHCP': 'dhcp',
        'IPoE': 'ipoe',
        'PPPoE': 'pppoe',
        'PPTP': 'pptp',
        'L2TP': 'l2tp',
        'Static': 'static',
        'Bridge': 'bridge',
        'DSLite': 'dslite',
        'WirelessBridge': 'wireless-bridge',
        'Automatic': 'automatic',
        '6rd Tunnel': '6rd-tunnel',
        'SLAAC': 'slaac',
        'DHCPv6': 'dhcpv6',
        'Pass-through': 'pass-through',
      });
    });

    test('turns an option into kebab case', () {
      const options = [
        'ConnectOnDemand',
        'KeepAlive',
        'Disabled',
        'Manual',
        'dhcp',
        'specify',
        'Auto',
      ];
      expect({
        for (final option in options) option: internetIdentifierKey(option)
      }, {
        'ConnectOnDemand': 'connect-on-demand',
        'KeepAlive': 'keep-alive',
        'Disabled': 'disabled',
        'Manual': 'manual',
        'dhcp': 'dhcp',
        'specify': 'specify',
        'Auto': 'auto',
      });
    });
  });

  group('the page', () {
    late MockInternetSettingsNotifier mockNotifier;

    mockDependencyRegister();

    void stubState(Map<String, dynamic> data) {
      final state = InternetSettingsState.fromMap(data);
      when(mockNotifier.build()).thenReturn(state);
      when(mockNotifier.fetch(fetchRemote: anyNamed('fetchRemote')))
          .thenAnswer((_) async => state);
    }

    setUp(() {
      mockNotifier = MockInternetSettingsNotifier();
      stubState(internetSettingsStateDHCP);
      when(mockNotifier.renewDHCPWANLease()).thenAnswer((_) async {});
      when(mockNotifier.renewDHCPIPv6WANLease()).thenAnswer((_) async {});
    });

    Future<void> pumpPage(WidgetTester tester) async {
      // Real fonts: under the test font the title row overflows at 1440,
      // where the margin is 256px (issue #1876).
      await loadTestFonts();
      await tester.setScreenSize(device1440w.copyWith(height: 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
        locale: const Locale('en'),
        overrides: [
          internetSettingsProvider.overrideWith(() => mockNotifier),
        ],
        child: const InternetSettingsView(),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> tapId(WidgetTester tester, String id) async {
      await tester.tap(find.bySemanticsIdentifier(id));
      await tester.pumpAndSettle();
    }

    testWidgets('a test opens each tab by its identifier', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPage(tester);

      final ipv4 = identifierCounts([..._tabIds, 'internet-ipv4-edit']);
      await tapId(tester, 'internet-tab-ipv6');
      final ipv6 = identifierCounts(['internet-ipv6-edit']);
      await tapId(tester, 'internet-tab-release-renew');
      final renew = identifierCounts([
        'internet-ipv4-release-renew',
        'internet-ipv6-release-renew',
      ]);
      semantics.dispose();

      expect(ipv4.values, everyElement(1), reason: '$ipv4');
      expect(ipv6.values, everyElement(1), reason: '$ipv6');
      expect(renew.values, everyElement(1), reason: '$renew');
    });

    testWidgets('a test renews the IPv4 lease by identifiers', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPage(tester);

      await tapId(tester, 'internet-tab-release-renew');
      await tapId(tester, 'internet-ipv4-release-renew');
      final dialog = identifierCounts([
        'internet-release-renew-cancel',
        'internet-release-renew-confirm',
      ]);
      await tapId(tester, 'internet-release-renew-confirm');
      semantics.dispose();

      expect(dialog.values, everyElement(1), reason: '$dialog');
      verify(mockNotifier.renewDHCPWANLease()).called(1);
    });

    testWidgets('DHCP shows the shared IPv4 controls while editing',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPage(tester);

      await tapId(tester, 'internet-ipv4-edit');
      final found = identifierCounts(_ipv4EditIds);
      semantics.dispose();

      expect(found.values, everyElement(1), reason: '$found');
    });

    testWidgets('a test picks a connection type by its identifier',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPage(tester);

      await tapId(tester, 'internet-ipv4-edit');
      await tapId(tester, 'internet-connection-type');
      final items = identifierCounts([
        for (final type in [
          'dhcp',
          'static',
          'pppoe',
          'pptp',
          'l2tp',
          'bridge'
        ])
          'internet-connection-type-item-$type',
      ]);
      await tapId(tester, 'internet-connection-type-item-pppoe');
      semantics.dispose();

      expect(items.values, everyElement(1), reason: '$items');
      final picked = verify(mockNotifier.updateIpv4Settings(captureAny))
          .captured
          .last as Ipv4Setting;
      expect(picked.ipv4ConnectionType, 'PPPoE');
    });

    testWidgets('a test sets the MTU to manual by its identifier',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPage(tester);

      await tapId(tester, 'internet-ipv4-edit');
      await tapId(tester, 'internet-mtu');
      final items = identifierCounts(
          ['internet-mtu-item-auto', 'internet-mtu-item-manual']);
      await tapId(tester, 'internet-mtu-item-manual');
      semantics.dispose();

      expect(items.values, everyElement(1), reason: '$items');
      // The largest MTU a DHCP WAN takes.
      verify(mockNotifier.updateMtu(1500)).called(1);
    });

    for (final (name, data, ids) in [
      (
        'Static',
        internetSettingsStateStatic,
        ['internet-domain-name', ..._staticIds],
      ),
      (
        'PPPoE',
        internetSettingsStatePppoe,
        [
          'internet-username',
          'internet-password',
          'internet-vlan-id',
          'internet-service-name',
          ..._connectionModeIds,
        ],
      ),
      (
        'PPTP with a static address',
        internetSettingsStatePptpWithStaticIp,
        [
          'internet-pptp-ip-mode',
          'internet-pptp-ip-mode-item-dhcp',
          'internet-pptp-ip-mode-item-specify',
          ..._staticIds,
          ..._tunnelIds,
        ],
      ),
      ('L2TP', internetSettingsStateL2tp, _tunnelIds),
    ]) {
      testWidgets('$name shows its fields by identifier', (tester) async {
        stubState(data);
        final semantics = tester.ensureSemantics();
        await pumpPage(tester);

        await tapId(tester, 'internet-ipv4-edit');
        final found = identifierCounts([..._ipv4EditIds, ...ids]);
        semantics.dispose();

        expect(found.values, everyElement(1), reason: '$found');
      });
    }

    testWidgets('a test switches PPPoE to connect on demand by identifier',
        (tester) async {
      stubState(internetSettingsStatePppoe);
      final semantics = tester.ensureSemantics();
      await pumpPage(tester);

      await tapId(tester, 'internet-ipv4-edit');
      await tapId(tester, 'internet-connection-mode-item-connect-on-demand');
      semantics.dispose();

      final picked = verify(mockNotifier.updateIpv4Settings(captureAny))
          .captured
          .last as Ipv4Setting;
      expect(picked.behavior, PPPConnectionBehavior.connectOnDemand);
    });

    testWidgets('Bridge mode links to the local address by identifier',
        (tester) async {
      stubState(internetSettingsStateBridge);
      final semantics = tester.ensureSemantics();
      await pumpPage(tester);

      final found = identifierCounts(['internet-bridge-local-url']);
      semantics.dispose();

      expect(found, {'internet-bridge-local-url': 1});
    });

    testWidgets('IPv6 automatic shows its fields by identifier',
        (tester) async {
      stubState(internetSettingsStateIpv6Automatic);
      final semantics = tester.ensureSemantics();
      await pumpPage(tester);

      await tapId(tester, 'internet-tab-ipv6');
      await tapId(tester, 'internet-ipv6-edit');
      final found = identifierCounts([
        'internet-ipv6-connection-type',
        'internet-ipv6-automatic',
        'internet-6rd-tunnel',
        'internet-6rd-prefix',
        'internet-6rd-prefix-length',
        ..._octets('internet-6rd-border-relay'),
        'internet-6rd-border-relay-length',
        'page-save',
      ]);
      await tapId(tester, 'internet-ipv6-connection-type');
      final items = identifierCounts([
        for (final type in ['automatic', 'pppoe', 'pass-through'])
          'internet-ipv6-connection-type-item-$type',
      ]);
      semantics.dispose();

      expect(found.values, everyElement(1), reason: '$found');
      expect(items.values, everyElement(1), reason: '$items');
    });

    testWidgets('a test answers the restart prompt by identifiers',
        (tester) async {
      // The router has a manual MTU, so the page's own Auto is an edit.
      final state = InternetSettingsState.fromMap(internetSettingsStateDHCP);
      when(mockNotifier.build()).thenReturn(state);
      when(mockNotifier.fetch(fetchRemote: anyNamed('fetchRemote'))).thenAnswer(
          (_) async => state.copyWith(
              ipv4Setting: state.ipv4Setting.copyWith(mtu: 1400)));
      final semantics = tester.ensureSemantics();
      await pumpPage(tester);

      await tapId(tester, 'internet-ipv4-edit');
      await tapId(tester, 'page-save');
      final prompt = identifierCounts([
        'internet-restart-cancel',
        'internet-restart-confirm',
      ]);
      await tapId(tester, 'internet-restart-cancel');
      final afterCancel = identifierCounts(['internet-restart-confirm']);
      semantics.dispose();

      expect(prompt.values, everyElement(1), reason: '$prompt');
      expect(afterCancel, {'internet-restart-confirm': 0});
      verifyNever(mockNotifier.saveInternetSettings(any, any));
    });
  });
}
