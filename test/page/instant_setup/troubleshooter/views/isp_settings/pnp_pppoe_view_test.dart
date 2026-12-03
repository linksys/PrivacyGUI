import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/advanced_settings/internet_settings/providers/_providers.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/isp_settings/pnp_pppoe_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../common/di.dart';
import '../../../../../common/semantics_identifiers.dart';
import '../../../../../common/testable_router.dart';
import '../../../../../mocks/internet_settings_notifier_mocks.dart';
import '../../../../../test_data/internet_settings_state_data.dart';

const _fieldIds = [
  'pnp-pppoe-username',
  'pnp-pppoe-password',
  'pnp-pppoe-next'
];

// E2E tests locate the page's controls by these (constitution 11.2, 11.3,
// 11.5: a text field with a controller and no callback is driven too).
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

  Future<void> pumpPage(WidgetTester tester, {bool needVlanId = false}) async {
    // Tall enough that every control is on screen, where a tap lands.
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testableSingleRoute(
      child: PnpPPPOEView(args: {'needVlanId': needVlanId}),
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

  testWidgets('without a VLAN, it offers to add one', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final found = identifierCounts([
      ..._fieldIds,
      'pnp-pppoe-add-vlan',
      'pnp-pppoe-vlan-id',
      'pnp-pppoe-remove-vlan'
    ]);
    semantics.dispose();

    expect(found, {
      for (final id in _fieldIds) id: 1,
      'pnp-pppoe-add-vlan': 1,
      'pnp-pppoe-vlan-id': 0,
      'pnp-pppoe-remove-vlan': 0,
    });
  });

  testWidgets('adding a VLAN shows its ID, and removing it hides it again',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tester.tap(find.bySemanticsIdentifier('pnp-pppoe-add-vlan'));
    await tester.pumpAndSettle();
    final added = identifierCounts(
        ['pnp-pppoe-add-vlan', 'pnp-pppoe-vlan-id', 'pnp-pppoe-remove-vlan']);
    await tester.tap(find.bySemanticsIdentifier('pnp-pppoe-remove-vlan'));
    await tester.pumpAndSettle();
    final removed = identifierCounts(
        ['pnp-pppoe-add-vlan', 'pnp-pppoe-vlan-id', 'pnp-pppoe-remove-vlan']);
    semantics.dispose();

    expect(added, {
      'pnp-pppoe-add-vlan': 0,
      'pnp-pppoe-vlan-id': 1,
      'pnp-pppoe-remove-vlan': 1,
    });
    expect(removed, {
      'pnp-pppoe-add-vlan': 1,
      'pnp-pppoe-vlan-id': 0,
      'pnp-pppoe-remove-vlan': 0,
    });
  });

  testWidgets('Next saves PPPoE with what was typed', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester, needVlanId: true);

    await tester.enterText(
        find.bySemanticsIdentifier('pnp-pppoe-username'), 'linksys');
    await tester.enterText(
        find.bySemanticsIdentifier('pnp-pppoe-password'), 'secret');
    await tester.enterText(
        find.bySemanticsIdentifier('pnp-pppoe-vlan-id'), '5');
    await tester.tap(find.bySemanticsIdentifier('pnp-pppoe-next'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(saved?.ipv4Setting.ipv4ConnectionType, WanType.pppoe.type);
    expect(saved?.ipv4Setting.username, 'linksys');
    expect(saved?.ipv4Setting.password, 'secret');
    expect(saved?.ipv4Setting.vlanId, 5);
  });
}
