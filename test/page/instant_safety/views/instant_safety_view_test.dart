import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/instant_safety/providers/_providers.dart';
import 'package:privacy_gui/page/instant_safety/views/instant_safety_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/instant_safety_notifier_mocks.dart';
import '../../../test_data/safe_browsing_test_state.dart';

final _kebabCase = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

void main() {
  group('instantSafetyTypeIdentifierKey', () {
    test('is the provider\'s name in lower case', () {
      expect(instantSafetyTypeIdentifierKey(InstantSafetyType.fortinet),
          'fortinet');
      expect(
          instantSafetyTypeIdentifierKey(InstantSafetyType.openDNS), 'opendns');
    });

    test('is kebab case and tells every type apart', () {
      final keys =
          InstantSafetyType.values.map(instantSafetyTypeIdentifierKey).toList();

      expect(keys, everyElement(matches(_kebabCase)));
      expect(keys.toSet(), hasLength(keys.length));
    });
  });

  // E2E tests locate the page's controls by these (constitution 11.2, 11.3): a
  // provider by its type, never by its translated name.
  group('identifiers', () {
    late MockInstantSafetyNotifier notifier;

    mockDependencyRegister();

    setUp(() {
      notifier = MockInstantSafetyNotifier();
      // Fortinet is on, and the router offers both providers.
      when(notifier.build())
          .thenReturn(InstantSafetyState.fromMap(instantSafetyTestState1));
      when(notifier.fetchLANSettings()).thenAnswer((_) async {});
    });

    testWidgets('a provider by its type, and the restart dialog\'s buttons',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.setScreenSize(device1440w);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
        locale: const Locale('en'),
        config: LinksysRouteConfig(noNaviRail: true),
        overrides: [instantSafetyProvider.overrideWith(() => notifier)],
        child: const InstantSafetyView(),
      ));
      await tester.pumpAndSettle();

      final page = {
        for (final id in [
          'instant-safety-enable',
          'instant-safety-provider',
          'instant-safety-provider-item-fortinet',
          'instant-safety-provider-item-opendns',
        ])
          id: identifierProblem(tester, id),
      };
      // Switching the provider is a change, which the bar saves after the
      // restart dialog.
      await tester.tap(
          find.bySemanticsIdentifier('instant-safety-provider-item-opendns'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('page-save'));
      await tester.pumpAndSettle();
      final dialog = {
        for (final id in [
          'instant-safety-restart-cancel',
          'instant-safety-restart-confirm',
        ])
          id: identifierProblem(tester, id),
      };
      await tester
          .tap(find.bySemanticsIdentifier('instant-safety-restart-cancel'));
      await tester.pumpAndSettle();
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(page.values, everyElement(isNull), reason: '$page');
      expect(dialog.values, everyElement(isNull), reason: '$dialog');
      verifyNever(notifier.setSafeBrowsing(any));
    });
  });
}
