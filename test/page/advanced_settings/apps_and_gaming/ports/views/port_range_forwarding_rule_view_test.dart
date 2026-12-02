import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/models/port_range_forwarding_rule.dart';
import 'package:privacy_gui/page/advanced_settings/apps_and_gaming/ports/_ports.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../common/di.dart';
import '../../../../../common/semantics_identifiers.dart';
import '../../../../../common/testable_router.dart';

const _rule = PortRangeForwardingRule(
  isEnabled: true,
  firstExternalPort: 5000,
  lastExternalPort: 5100,
  protocol: 'TCP',
  internalServerIPAddress: '192.168.1.150',
  description: 'Game',
);

/// The form's identifiers in both modes. Only an existing rule has the switch.
/// The bottom bar keeps its default label, so its button is `page-save`
/// (constitution 11.2).
const _formIds = [
  'pf-range-description',
  'pf-range-external-port-start',
  'pf-range-external-port-end',
  'pf-range-protocol',
  'pf-range-internal-ip-octet-0',
  'pf-range-internal-ip-octet-1',
  'pf-range-internal-ip-octet-2',
  'pf-range-internal-ip-octet-3',
  'pf-range-select-device',
  'page-save',
];

// E2E tests locate the rule form's controls by these (constitution 11.2,
// 11.3).
void main() {
  mockDependencyRegister();

  Future<void> pumpRule(WidgetTester tester, Map<String, dynamic> args) async {
    await tester.pumpWidget(testableSingleRoute(
      child: PortRangeForwardingRuleView(args: args),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
    ));
    await tester.pumpAndSettle();
  }

  PortRangeForwardingRule? ruleOf(WidgetTester tester) =>
      ProviderScope.containerOf(
              tester.element(find.byType(PortRangeForwardingRuleView)))
          .read(portRangeForwardingRuleProvider)
          .rule;

  testWidgets('a new rule has every field but the switch', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpRule(tester, {});

    final found = identifierCounts([..._formIds, 'pf-range-enabled']);
    semantics.dispose();

    expect(found, {for (final id in _formIds) id: 1, 'pf-range-enabled': 0});
  });

  testWidgets('a test toggles a rule and picks its protocol by identifiers',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpRule(tester, {
      'items': [_rule],
      'edit': _rule,
    });

    final found = identifierCounts([..._formIds, 'pf-range-enabled']);
    await tester.tap(find.bySemanticsIdentifier('pf-range-enabled'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('pf-range-protocol'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('pf-range-protocol-item-udp'));
    await tester.pumpAndSettle();
    final rule = ruleOf(tester);
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
    expect(rule?.isEnabled, isFalse);
    expect(rule?.protocol, 'UDP');
  });
}
