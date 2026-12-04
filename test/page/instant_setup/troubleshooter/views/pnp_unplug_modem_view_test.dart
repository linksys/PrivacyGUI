import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/pnp_unplug_modem_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_router.dart';

const _ids = ['pnp-unplug-modem-tip', 'pnp-unplug-modem-next'];

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  mockDependencyRegister();

  Future<void> pumpPage(WidgetTester tester) async {
    // Tall enough that every control is on screen, where a tap lands.
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testableSingleRoute(
      child: const PnpUnplugModemView(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      extraRoutes: [
        LinksysRoute(
          path: '/lights-off',
          name: RouteNamed.pnpModemLightsOff,
          config: LinksysRouteConfig(noNaviRail: true),
          builder: (context, state) => const Text('lights off'),
        ),
      ],
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the tip and Next have their identifiers', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    final found = identifierCounts(_ids);
    semantics.dispose();

    expect(found, {for (final id in _ids) id: 1});
  });

  testWidgets('the tip opens in a dialog', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tester.tap(find.bySemanticsIdentifier('pnp-unplug-modem-tip'));
    await tester.pumpAndSettle();
    final found = identifierCounts(['dialog-ok']);
    semantics.dispose();

    expect(found, {'dialog-ok': 1});
  });

  testWidgets('Next goes on to the modem lights', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tester.tap(find.bySemanticsIdentifier('pnp-unplug-modem-next'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(find.text('lights off'), findsOneWidget);
  });
}
