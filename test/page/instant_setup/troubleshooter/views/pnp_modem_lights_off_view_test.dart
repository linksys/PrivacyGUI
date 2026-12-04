import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/pnp_modem_lights_off_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_router.dart';

const _ids = ['pnp-modem-lights-off-tip', 'pnp-modem-lights-off-next'];

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  mockDependencyRegister();

  Future<void> pumpPage(WidgetTester tester) async {
    // Tall enough that every control is on screen, where a tap lands.
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testableSingleRoute(
      child: const PnpModemLightsOffView(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      extraRoutes: [
        LinksysRoute(
          path: '/waiting',
          name: RouteNamed.pnpWaitingModem,
          config: LinksysRouteConfig(noNaviRail: true),
          builder: (context, state) => const Text('waiting'),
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

    await tester.tap(find.bySemanticsIdentifier('pnp-modem-lights-off-tip'));
    await tester.pumpAndSettle();
    final found = identifierCounts(['dialog-ok']);
    semantics.dispose();

    expect(found, {'dialog-ok': 1});
  });

  testWidgets('Next goes on to waiting for the modem', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    await tester.tap(find.bySemanticsIdentifier('pnp-modem-lights-off-next'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(find.text('waiting'), findsOneWidget);
  });
}
