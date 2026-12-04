import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/instant_setup/troubleshooter/views/call_support/call_support_main_region_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../common/di.dart';
import '../../../../../common/semantics_identifiers.dart';
import '../../../../../common/testable_router.dart';

const _mainRegionIds = [
  'pnp-call-support-region-us',
  'pnp-call-support-region-canada',
  'pnp-call-support-region-latin-america',
  'pnp-call-support-region-europe',
  'pnp-call-support-region-middle-east-and-africa',
  'pnp-call-support-region-asia-pacific',
];

// E2E tests locate the region cards by these (constitution 11.2, 11.3).
void main() {
  mockDependencyRegister();

  group('CallSupportRegion.identifierKey', () {
    test('is the region name in kebab case', () {
      expect(CallSupportRegion.latinAmerica.identifierKey, 'latin-america');
      expect(CallSupportRegion.middleEastAndAfrica.identifierKey,
          'middle-east-and-africa');
      expect(CallSupportRegion.unitedArabEmirates.identifierKey,
          'united-arab-emirates');
    });

    test('keeps a one-word name as it is', () {
      expect(CallSupportRegion.us.identifierKey, 'us');
      expect(CallSupportRegion.hongkong.identifierKey, 'hongkong');
    });

    test('gives every region a key of its own', () {
      final keys = CallSupportRegion.values.map((r) => r.identifierKey);
      expect(keys.toSet(), hasLength(CallSupportRegion.values.length));
    });
  });

  Future<void> pumpMain(WidgetTester tester) async {
    await tester.pumpWidget(testableSingleRoute(
      child: const CallSupportMainRegionView(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      extraRoutes: [
        LinksysRoute(
          path: '/more',
          config: LinksysRouteConfig(noNaviRail: true),
          name: RouteNamed.callSupportMoreRegion,
          // Which region the page was opened for.
          builder: (context, state) =>
              Text(((state.extra as Map)['region'] as CallSupportRegion).name),
        ),
      ],
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('each main region has its card', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpMain(tester);

    final found = identifierCounts(_mainRegionIds);
    semantics.dispose();

    expect(found, {for (final id in _mainRegionIds) id: 1});
  });

  testWidgets('a region with a number of its own shows it in a dialog',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpMain(tester);

    await tester.tap(find.bySemanticsIdentifier('pnp-call-support-region-us'));
    await tester.pumpAndSettle();
    final found = identifierCounts(['dialog-ok']);
    semantics.dispose();

    expect(found, {'dialog-ok': 1});
    expect(find.text('(800) 326-7114'), findsOneWidget);
  });

  testWidgets('a region of several countries opens them on a page of its own',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpMain(tester);

    await tester
        .tap(find.bySemanticsIdentifier('pnp-call-support-region-europe'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(find.text('europe'), findsOneWidget);
  });
}
