import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/data/data_invalidation_provider.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/active_ipv4_connection.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/components/tunnel_forwarding_notice.dart';
import 'package:privacy_gui/page/internet_settings/cards/usp_network_status_card.dart';
import 'package:privacy_gui/page/internet_settings/services/usp_wan_data_service.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/unified_diagnostics_service.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../mocks/test_data/internet_settings_test_data.dart';
import '../../util/diagnostics_seam.dart' show screenOf;

class _MockUspClient extends Mock implements UspClient {}

final _theme = AppTheme.create(
  brightness: Brightness.light,
  seedColor: Colors.blue,
  designThemeBuilder: (c) => CustomDesignTheme.fromJson({'style': 'flat'}),
);

/// How the router reports the WAN's type: through Auto-IPoE's native
/// connection object (`tunnelType`, `protocol`), or, without Auto-IPoE, the
/// TR-181 `IPv4Address.AddressingType`.
typedef _Case = ({
  Map<String, dynamic>? connection, // null: no Auto-IPoE, TR-181 only
  String addressingType,
});

Map<String, dynamic> _native({String? tunnelType, String? protocol}) => {
      'apiVersion': 1,
      'available': true,
      'state': 'Up',
      'activeIPv4Route': true,
      'address': '198.51.100.7',
      'gateway': '198.51.100.1',
      'mtu': 1460,
      if (tunnelType != null) 'tunnelType': tunnelType,
      if (protocol != null) 'protocol': protocol,
    };

final _cases = <String, _Case>{
  'native: MAP-E': (
    connection: _native(tunnelType: 'MAP-E'),
    addressingType: 'DHCP'
  ),
  'native: DS-Lite': (
    connection: _native(tunnelType: 'DS-Lite'),
    addressingType: 'DHCP'
  ),
  'native: IPIP': (
    connection: _native(tunnelType: 'IPIP'),
    addressingType: 'DHCP'
  ),
  'native: a tunnel the app does not name': (
    connection: _native(tunnelType: 'GRE'),
    addressingType: 'DHCP'
  ),
  'native: dhcp': (
    connection: _native(protocol: 'dhcp'),
    addressingType: 'DHCP'
  ),
  'native: pppoe': (
    connection: _native(protocol: 'pppoe'),
    addressingType: 'DHCP'
  ),
  'native: static': (
    connection: _native(protocol: 'static'),
    addressingType: 'DHCP'
  ),
  'native: a protocol the app does not name': (
    connection: _native(protocol: 'lte'),
    addressingType: 'DHCP'
  ),
  'TR-181: DHCP': (connection: null, addressingType: 'DHCP'),
  'TR-181: Static': (connection: null, addressingType: 'Static'),
  'TR-181: dhcp in lower case': (connection: null, addressingType: 'dhcp'),
};

/// What the WAN's reported type does on the pages that decide by it: the
/// Auto-IPoE forwarding notice, the Network Status card (its label and its
/// Renew Lease button) and Diagnostics' "uses a tunnel" — through the real WAN
/// data service and provider over a mocked [UspClient] (#2189).
///
/// Pinned on `0395ad2c6` before the tunnel kind and "is DHCP" move out of the
/// string compares in those pages into values the service sets.
void main() {
  late _MockUspClient usp;

  void routerWith(_Case c) {
    const wan = InternetSettingsTestData.wanInterface;
    Future<Map<String, dynamic>> answer(Invocation inv) async {
      final paths = inv.positionalArguments[0] as List<String>;
      if (paths.contains(ActiveIpv4Connection.path)) {
        return {
          if (c.connection != null)
            ActiveIpv4Connection.path: jsonEncode(c.connection),
        };
      }
      if (paths.contains('Device.IP.Interface.*.Alias')) {
        return InternetSettingsTestData.interfaceAliases();
      }
      if (paths.contains('${wan}Enable')) {
        return {
          '${wan}Enable': true,
          '${wan}MaxMTUSize': '1500',
          '${wan}IPv6Enable': false,
        };
      }
      if (paths.contains('${wan}Status')) {
        return InternetSettingsTestData.wanStatus(
            addressingType: c.addressingType);
      }
      if (paths.any((p) => p.startsWith('Device.Routing.'))) {
        return InternetSettingsTestData.routing();
      }
      if (paths.contains('${wan}IPv6Address.*.IPAddress')) {
        return InternetSettingsTestData.wanIpv6Addresses(const []);
      }
      return <String, dynamic>{};
    }

    when(() => usp.get(any())).thenAnswer(answer);
    when(() => usp.get(any(), priority: any(named: 'priority')))
        .thenAnswer(answer);
    when(() => usp.get(any(), fresh: any(named: 'fresh'))).thenAnswer(answer);
  }

  setUp(() {
    usp = _MockUspClient();
    when(() => usp.isAuthenticated).thenReturn(true);
  });

  ProviderContainer containerFor(_Case c) => ProviderContainer(overrides: [
        uspClientProvider.overrideWithValue(usp),
        deviceCapabilitiesProvider.overrideWithValue(c.connection == null
            ? DeviceCapabilities.empty
            : DeviceCapabilities(const {DeviceCapability.autoIPoE})),
        dataInvalidationProvider.overrideWith((ref) => const Stream.empty()),
      ]);

  Future<List<String>> render(
    WidgetTester tester,
    ProviderContainer container,
    Widget child,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => Scaffold(body: child)),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: _theme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final screen = screenOf(tester, find.byType(child.runtimeType));
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    return screen;
  }

  for (final MapEntry(key: name, value: c) in _cases.entries) {
    group(name, () {
      setUp(() => routerWith(c));

      testWidgets('the forwarding notice', (tester) async {
        pin(
            'notice',
            name,
            await render(
                tester, containerFor(c), const TunnelForwardingNotice()));
      });

      testWidgets('the Network Status card', (tester) async {
        pin(
            'card',
            name,
            await render(
                tester, containerFor(c), const UspNetworkStatusCard()));
      });

      test('Diagnostics: the WAN check', () async {
        final wan = await UspWanDataService(usp,
                autoIPoESupported: c.connection != null)
            .fetch();
        final service = UnifiedDiagnosticsService(usp,
            fetchWan: () async => wan, autoIPoESupported: c.connection != null);
        final check = await service.checkWanStatus();
        pin('diagnostics', name, [
          'addressingType: ${check.addressingType}',
          'usesTunnel: ${check.usesTunnel}',
        ]);
      });
    });
  }
}

/// Compares [actual] with what the base showed for [kind] / [name].
void pin(String kind, String name, List<String> actual) {
  final expected = _expected[kind]?[name];
  expect(expected, isNotNull, reason: 'no expectation for $kind / $name');
  expect(actual, expected);
}

// Read from a run on the base (0395ad2c6). A case missing here fails.
const _expected = <String, Map<String, List<String>>>{
  'notice': {
    'native: MAP-E': [
      'MAP-E: only ports assigned by your ISP can receive inbound IPv4 connections.',
    ],
    'native: DS-Lite': [
      'DS-Lite: inbound IPv4 access is controlled by your ISP’s NAT. Local port rules alone cannot open it.',
    ],
    'native: IPIP': [
      'IPIP: inbound IPv4 access depends on the address and service supplied by your ISP.',
    ],
    'native: a tunnel the app does not name': [],
    'native: dhcp': [],
    'native: pppoe': [],
    'native: static': [],
    'native: a protocol the app does not name': [],
    'TR-181: DHCP': [],
    'TR-181: Static': [],
    'TR-181: dhcp in lower case': [],
  },
  'card': {
    'native: MAP-E': [
      'Network Status',
      'icon:check',
      '198.51.100.7',
      'Online - MAP-E',
      'icon:e542',
      'Gateway',
      '198.51.100.1',
      'icon:e60e',
      'MTU',
      '1460',
      'SUBNET',
      '',
      'IPV6',
      'Enabled',
      'View details',
      'icon:e09b',
    ],
    'native: DS-Lite': [
      'Network Status',
      'icon:check',
      '198.51.100.7',
      'Online - DS-Lite',
      'icon:e542',
      'Gateway',
      '198.51.100.1',
      'icon:e60e',
      'MTU',
      '1460',
      'SUBNET',
      '',
      'IPV6',
      'Enabled',
      'View details',
      'icon:e09b',
    ],
    'native: IPIP': [
      'Network Status',
      'icon:check',
      '198.51.100.7',
      'Online - IPIP',
      'icon:e542',
      'Gateway',
      '198.51.100.1',
      'icon:e60e',
      'MTU',
      '1460',
      'SUBNET',
      '',
      'IPV6',
      'Enabled',
      'View details',
      'icon:e09b',
    ],
    'native: a tunnel the app does not name': [
      'Network Status',
      'icon:check',
      '198.51.100.7',
      'Online - GRE',
      'icon:e542',
      'Gateway',
      '198.51.100.1',
      'icon:e60e',
      'MTU',
      '1460',
      'SUBNET',
      '',
      'IPV6',
      'Enabled',
      'View details',
      'icon:e09b',
    ],
    'native: dhcp': [
      'Network Status',
      'Renew Lease',
      'icon:check',
      '198.51.100.7',
      'Online - DHCP',
      'icon:e542',
      'Gateway',
      '198.51.100.1',
      'icon:e60e',
      'MTU',
      '1460',
      'SUBNET',
      '',
      'View details',
      'icon:e09b',
    ],
    'native: pppoe': [
      'Network Status',
      'icon:check',
      '198.51.100.7',
      'Online - PPPoE',
      'icon:e542',
      'Gateway',
      '198.51.100.1',
      'icon:e60e',
      'MTU',
      '1460',
      'SUBNET',
      '',
      'View details',
      'icon:e09b',
    ],
    'native: static': [
      'Network Status',
      'icon:check',
      '198.51.100.7',
      'Online - Static',
      'icon:e542',
      'Gateway',
      '198.51.100.1',
      'icon:e60e',
      'MTU',
      '1460',
      'SUBNET',
      '',
      'View details',
      'icon:e09b',
    ],
    'native: a protocol the app does not name': [
      'Network Status',
      'icon:check',
      '198.51.100.7',
      'Online - lte',
      'icon:e542',
      'Gateway',
      '198.51.100.1',
      'icon:e60e',
      'MTU',
      '1460',
      'SUBNET',
      '',
      'View details',
      'icon:e09b',
    ],
    'TR-181: DHCP': [
      'Network Status',
      'Renew Lease',
      'icon:check',
      '203.0.113.1',
      'Online - DHCP',
      'icon:e542',
      'Gateway',
      '203.0.113.254',
      'icon:e60e',
      'MTU',
      '1500',
      'SUBNET',
      '255.255.255.0',
      'View details',
      'icon:e09b',
    ],
    'TR-181: Static': [
      'Network Status',
      'icon:check',
      '203.0.113.1',
      'Online - Static',
      'icon:e542',
      'Gateway',
      '203.0.113.254',
      'icon:e60e',
      'MTU',
      '1500',
      'SUBNET',
      '255.255.255.0',
      'View details',
      'icon:e09b',
    ],
    'TR-181: dhcp in lower case': [
      'Network Status',
      'Renew Lease',
      'icon:check',
      '203.0.113.1',
      'Online - dhcp',
      'icon:e542',
      'Gateway',
      '203.0.113.254',
      'icon:e60e',
      'MTU',
      '1500',
      'SUBNET',
      '255.255.255.0',
      'View details',
      'icon:e09b',
    ],
  },
  'diagnostics': {
    'native: MAP-E': [
      'addressingType: MAP-E',
      'usesTunnel: true',
    ],
    'native: DS-Lite': [
      'addressingType: DS-Lite',
      'usesTunnel: true',
    ],
    'native: IPIP': [
      'addressingType: IPIP',
      'usesTunnel: true',
    ],
    'native: a tunnel the app does not name': [
      'addressingType: GRE',
      'usesTunnel: false',
    ],
    'native: dhcp': [
      'addressingType: DHCP',
      'usesTunnel: false',
    ],
    'native: pppoe': [
      'addressingType: PPPoE',
      'usesTunnel: false',
    ],
    'native: static': [
      'addressingType: Static',
      'usesTunnel: false',
    ],
    'native: a protocol the app does not name': [
      'addressingType: lte',
      'usesTunnel: false',
    ],
    'TR-181: DHCP': [
      'addressingType: DHCP',
      'usesTunnel: false',
    ],
    'TR-181: Static': [
      'addressingType: Static',
      'usesTunnel: false',
    ],
    'TR-181: dhcp in lower case': [
      'addressingType: dhcp',
      'usesTunnel: false',
    ],
  },
};
