import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/call_support/call_support_main_region_view.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/call_support/call_support_more_region_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../common/di.dart';
import '../../../../../common/semantics_identifiers.dart';
import '../../../../../common/testable_router.dart';

const _europeIds = [
  'pnp-call-support-region-belgium',
  'pnp-call-support-region-denmark',
  'pnp-call-support-region-netherlands',
  'pnp-call-support-region-norway',
  'pnp-call-support-region-sweden',
  'pnp-call-support-region-uk',
];

// E2E tests locate the region cards by these (constitution 11.2, 11.3). Their
// keys are tested with the main region page, which declares them.
void main() {
  mockDependencyRegister();

  Future<void> pumpEurope(WidgetTester tester) async {
    await tester.pumpWidget(testableSingleRoute(
      child: const CallSupportMoreRegionView(
          args: {'region': CallSupportRegion.europe}),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('each country of the region has its card', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpEurope(tester);

    final found = identifierCounts(_europeIds);
    semantics.dispose();

    expect(found, {for (final id in _europeIds) id: 1});
  });

  testWidgets('a country shows its number in a dialog', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpEurope(tester);

    await tester.tap(find.bySemanticsIdentifier('pnp-call-support-region-uk'));
    await tester.pumpAndSettle();
    final found = identifierCounts(['dialog-ok']);
    semantics.dispose();

    expect(found, {'dialog-ok': 1});
    expect(find.text('02 030 274 625'), findsOneWidget);
  });
}
