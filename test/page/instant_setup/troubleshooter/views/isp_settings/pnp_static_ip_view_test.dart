import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/advanced_settings/internet_settings/providers/_providers.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/isp_settings/pnp_static_ip_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../common/di.dart';
import '../../../../../common/semantics_identifiers.dart';
import '../../../../../common/testable_router.dart';
import '../../../../../mocks/internet_settings_notifier_mocks.dart';
import '../../../../../test_data/internet_settings_state_data.dart';

final _alwaysIds = [
  ..._octets('pnp-static-ipv4-address'),
  ..._octets('pnp-static-subnet-mask'),
  ..._octets('pnp-static-default-gateway'),
  ..._octets('pnp-static-dns1'),
  'pnp-static-next',
];

final _dns2Ids = _octets('pnp-static-dns2');

List<String> _octets(String id) => [for (var i = 0; i < 4; i++) '$id-octet-$i'];

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  late MockInternetSettingsNotifier mockInternetSettingsNotifier;
  InternetSettingsState? saved;

  mockDependencyRegister();

  setUp(() {
    saved = null;
    mockInternetSettingsNotifier = MockInternetSettingsNotifier();
    final state = InternetSettingsState.fromJson(internetSettingsStateData);
    when(mockInternetSettingsNotifier.build()).thenReturn(state);
  });

  Future<void> pumpPage(WidgetTester tester) async {
    // Tall enough that every control is on screen, where a tap lands.
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testableSingleRoute(
      child: const PnpStaticIpView(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [
        internetSettingsProvider
            .overrideWith(() => mockInternetSettingsNotifier),
      ],
      extraRoutes: [
        LinksysRoute(
          path: '/save',
          name: RouteNamed.pnpIspSaveSettings,
          config: LinksysRouteConfig(noNaviRail: true),
          builder: (context, state) {
            saved =
                (state.extra as Map)['newSettings'] as InternetSettingsState;
            return const Text('save');
          },
        ),
      ],
    ));
    await tester.pumpAndSettle();
  }

  Future<void> enterIp(WidgetTester tester, String id, String ip) async {
    final parts = ip.split('.');
    for (var i = 0; i < 4; i++) {
      await tester.enterText(
          find.bySemanticsIdentifier('$id-octet-$i'), parts[i]);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('each address has its octets, and a second DNS is added',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final before =
        identifierCounts([..._alwaysIds, 'pnp-static-add-dns', ..._dns2Ids]);
    await tester.tap(find.bySemanticsIdentifier('pnp-static-add-dns'));
    await tester.pumpAndSettle();
    final after = identifierCounts(['pnp-static-add-dns', ..._dns2Ids]);
    semantics.dispose();

    expect(before, {
      for (final id in _alwaysIds) id: 1,
      'pnp-static-add-dns': 1,
      for (final id in _dns2Ids) id: 0,
    });
    expect(after, {
      'pnp-static-add-dns': 0,
      for (final id in _dns2Ids) id: 1,
    });
  });

  testWidgets('Next saves the addresses typed', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await enterIp(tester, 'pnp-static-ipv4-address', '203.0.113.10');
    await enterIp(tester, 'pnp-static-subnet-mask', '255.255.255.0');
    await enterIp(tester, 'pnp-static-default-gateway', '203.0.113.1');
    await enterIp(tester, 'pnp-static-dns1', '8.8.8.8');
    // Leaving the last field is what checks it, and enables Next.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('pnp-static-next'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(saved?.ipv4Setting.ipv4ConnectionType, WanType.static.type);
    expect(saved?.ipv4Setting.staticIpAddress, '203.0.113.10');
    expect(saved?.ipv4Setting.networkPrefixLength, 24);
    expect(saved?.ipv4Setting.staticGateway, '203.0.113.1');
    expect(saved?.ipv4Setting.staticDns1, '8.8.8.8');
  });
}
