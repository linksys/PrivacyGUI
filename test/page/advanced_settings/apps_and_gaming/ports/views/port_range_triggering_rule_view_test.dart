import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/models/port_range_triggering_rule.dart';
import 'package:privacy_gui/page/advanced_settings/apps_and_gaming/ports/_ports.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../common/di.dart';
import '../../../../../common/semantics_identifiers.dart';
import '../../../../../common/testable_router.dart';

const _rule = PortRangeTriggeringRule(
  isEnabled: true,
  firstTriggerPort: 6000,
  lastTriggerPort: 6010,
  firstForwardedPort: 7000,
  lastForwardedPort: 7010,
  description: 'Game',
);

/// The form's identifiers in both modes. Only an existing rule has the switch.
/// The bottom bar keeps its default label, so its button is `page-save`
/// (constitution 11.2).
const _formIds = [
  'pf-trigger-description',
  'pf-trigger-trigger-port-start',
  'pf-trigger-trigger-port-end',
  'pf-trigger-forward-port-start',
  'pf-trigger-forward-port-end',
  'page-save',
];

// E2E tests locate the rule form's controls by these (constitution 11.2,
// 11.3).
void main() {
  mockDependencyRegister();

  Future<void> pumpRule(WidgetTester tester, Map<String, dynamic> args) async {
    await tester.pumpWidget(testableSingleRoute(
      child: PortRangeTriggeringRuleView(args: args),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
    ));
    await tester.pumpAndSettle();
  }

  PortRangeTriggeringRule? ruleOf(WidgetTester tester) =>
      ProviderScope.containerOf(
              tester.element(find.byType(PortRangeTriggeringRuleView)))
          .read(portRangeTriggeringRuleProvider)
          .rule;

  testWidgets('a new rule has every field but the switch', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpRule(tester, {});

    final found = identifierCounts([..._formIds, 'pf-trigger-enabled']);
    semantics.dispose();

    expect(found, {for (final id in _formIds) id: 1, 'pf-trigger-enabled': 0});
  });

  testWidgets('a test toggles a rule and sets its ports by identifiers',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpRule(tester, {
      'items': [_rule],
      'edit': _rule,
    });

    final found = identifierCounts([..._formIds, 'pf-trigger-enabled']);
    await tester.tap(find.bySemanticsIdentifier('pf-trigger-enabled'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.bySemanticsIdentifier('pf-trigger-trigger-port-end'), '6020');
    await tester.pumpAndSettle();
    final rule = ruleOf(tester);
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
    expect(rule?.isEnabled, isFalse);
    expect(rule?.lastTriggerPort, 6020);
  });
}
