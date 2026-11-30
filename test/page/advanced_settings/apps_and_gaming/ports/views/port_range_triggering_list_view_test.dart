import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/port_range_triggering_rule.dart';
import 'package:privacy_gui/page/advanced_settings/apps_and_gaming/ports/_ports.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../common/config.dart';
import '../../../../../common/di.dart';
import '../../../../../common/screen.dart';
import '../../../../../common/semantics_identifiers.dart';
import '../../../../../common/test_responsive_widget.dart';
import '../../../../../common/testable_router.dart';
import '../../../../../mocks/port_range_triggering_list_notifier_mocks.dart';

/// Two rules on one triggered range and with one name, which only their
/// forwarded ranges tell apart.
final _forwardTo7000 = _rule(
    firstTriggerPort: 6000,
    lastTriggerPort: 6010,
    firstForwardedPort: 7000,
    lastForwardedPort: 7010);
final _forwardTo8000 = _rule(
    firstTriggerPort: 6000,
    lastTriggerPort: 6010,
    firstForwardedPort: 8000,
    lastForwardedPort: 8010);

PortRangeTriggeringRule _rule({
  required int firstTriggerPort,
  required int lastTriggerPort,
  required int firstForwardedPort,
  required int lastForwardedPort,
  String description = 'Game',
}) =>
    PortRangeTriggeringRule(
      isEnabled: true,
      firstTriggerPort: firstTriggerPort,
      lastTriggerPort: lastTriggerPort,
      firstForwardedPort: firstForwardedPort,
      lastForwardedPort: lastForwardedPort,
      description: description,
    );

void main() {
  group('portRangeTriggeringRuleKey', () {
    test('is the triggered range, then the forwarded range', () {
      expect(
        portRangeTriggeringRuleKey(_rule(
            firstTriggerPort: 6000,
            lastTriggerPort: 6010,
            firstForwardedPort: 7000,
            lastForwardedPort: 7010)),
        '6000-6010-7000-7010',
      );
    });

    // The page saves two rules with one triggered range (issue #1946), so the
    // forwarded range is part of the key.
    test('tells apart two rules with one triggered range', () {
      expect(
        portRangeTriggeringRuleKey(_rule(
            firstTriggerPort: 6000,
            lastTriggerPort: 6010,
            firstForwardedPort: 8000,
            lastForwardedPort: 8010)),
        '6000-6010-8000-8010',
      );
    });

    // Two rules may share a name, and a name in another script has no
    // kebab-case letters, so the name is left out.
    test('does not depend on the rule\'s name', () {
      expect(
        portRangeTriggeringRuleKey(_rule(
            firstTriggerPort: 6000,
            lastTriggerPort: 6010,
            firstForwardedPort: 7000,
            lastForwardedPort: 7010,
            description: '遊戲主機')),
        '6000-6010-7000-7010',
      );
    });
  });

  // E2E tests locate the list's controls by these (constitution 11.2, 11.3):
  // a rule's actions are keyed by portRangeTriggeringRuleKey, never by its
  // position.
  group('identifiers', () {
    late MockPortRangeTriggeringListNotifier mockNotifier;

    mockDependencyRegister();

    setUp(() {
      mockNotifier = MockPortRangeTriggeringListNotifier();
      when(mockNotifier.build()).thenReturn(PortRangeTriggeringListState(
          rules: [_forwardTo7000, _forwardTo8000]));
    });

    Future<void> pumpList(WidgetTester tester, ScreenSize screen) async {
      await tester.setScreenSize(screen);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
        child: const PortRangeTriggeringListView(),
        locale: const Locale('en'),
        config: LinksysRouteConfig(noNaviRail: true),
        overrides: [
          portRangeTriggeringListProvider.overrideWith(() => mockNotifier),
        ],
      ));
      await tester.pumpAndSettle();
    }

    const rowIds = [
      'pf-trigger-add',
      'pf-trigger-edit-6000-6010-7000-7010',
      'pf-trigger-delete-6000-6010-7000-7010',
      'pf-trigger-edit-6000-6010-8000-8010',
      'pf-trigger-delete-6000-6010-8000-8010',
    ];

    testWidgets('a mobile card is deleted by its rule\'s key', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpList(tester, device480w);

      final found = identifierCounts(rowIds);
      await tester.tap(
          find.bySemanticsIdentifier('pf-trigger-delete-6000-6010-8000-8010'));
      await tester.pumpAndSettle();
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(found.values, everyElement(1), reason: '$found');
      verify(mockNotifier.deleteRule(_forwardTo8000)).called(1);
    });

    // An identifier does not change with state (constitution 11.3): a test
    // that found the row's save keeps it while it edits the key's own fields.
    testWidgets(
        'a desktop row is edited in place, with the form\'s fields, and '
        'keeps its key', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpList(tester, device1440w);

      final rows = identifierCounts(rowIds);
      await tester.tap(
          find.bySemanticsIdentifier('pf-trigger-edit-6000-6010-7000-7010'));
      await tester.pumpAndSettle();
      final editing = identifierCounts([
        'pf-trigger-save-6000-6010-7000-7010',
        'pf-trigger-cancel-6000-6010-7000-7010',
        'pf-trigger-description',
        'pf-trigger-trigger-port-start',
        'pf-trigger-trigger-port-end',
        'pf-trigger-forward-port-start',
        'pf-trigger-forward-port-end',
      ]);
      await tester.enterText(
          find.bySemanticsIdentifier('pf-trigger-forward-port-end'), '7020');
      await tester.pumpAndSettle();
      final afterEdit = identifierCounts([
        'pf-trigger-save-6000-6010-7000-7010',
        'pf-trigger-cancel-6000-6010-7000-7010',
        'pf-trigger-save-6000-6010-7000-7020',
      ]);
      final edited = ProviderScope.containerOf(
              tester.element(find.byType(PortRangeTriggeringListView)))
          .read(portRangeTriggeringRuleProvider)
          .rule;
      semantics.dispose();

      expect(rows.values, everyElement(1), reason: '$rows');
      expect(editing.values, everyElement(1), reason: '$editing');
      expect(edited?.lastForwardedPort, 7020, reason: 'the edit took');
      expect(afterEdit, {
        'pf-trigger-save-6000-6010-7000-7010': 1,
        'pf-trigger-cancel-6000-6010-7000-7010': 1,
        'pf-trigger-save-6000-6010-7000-7020': 0,
      });
    });
  });
}
