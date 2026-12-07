import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/models/ipv6_firewall_rule.dart';
import 'package:privacy_gui/page/advanced_settings/firewall/_firewall.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_router.dart';

const _rule = IPv6FirewallRule(
  isEnabled: true,
  description: 'Game',
  ipv6Address: '2001:db8::10',
  portRanges: [PortRange(protocol: 'TCP', firstPort: 8000, lastPort: 8010)],
);

/// The form's identifiers in both modes. Only an existing rule has the switch.
/// The bottom bar keeps its default label, so its button is `page-save`
/// (constitution 11.2).
const _formIds = [
  'ipv6-rule-description',
  'ipv6-rule-protocol',
  'ipv6-rule-address',
  'ipv6-rule-select-device',
  'ipv6-rule-start-port',
  'ipv6-rule-end-port',
  'page-save',
];

// E2E tests locate the rule form's controls by these (constitution 11.2,
// 11.3).
void main() {
  mockDependencyRegister();

  Future<void> pumpRule(WidgetTester tester, Map<String, dynamic> args) async {
    await tester.pumpWidget(testableSingleRoute(
      child: Ipv6PortServiceRuleView(args: args),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
    ));
    await tester.pumpAndSettle();
  }

  IPv6FirewallRule? ruleOf(WidgetTester tester) => ProviderScope.containerOf(
          tester.element(find.byType(Ipv6PortServiceRuleView)))
      .read(ipv6PortServiceRuleProvider)
      .rule;

  testWidgets('a new rule has every field but the switch', (tester) async {
    final semantics = tester.ensureSemantics();
    // The list's add passes its rules, as the edit does.
    await pumpRule(tester, {
      'items': const [_rule]
    });

    final found = identifierCounts([..._formIds, 'ipv6-rule-enabled']);
    semantics.dispose();

    expect(found, {for (final id in _formIds) id: 1, 'ipv6-rule-enabled': 0});
  });

  testWidgets(
      'a test toggles a rule, picks its protocol and types its ports by '
      'identifiers', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpRule(tester, {
      'items': [_rule],
      'edit': _rule,
    });

    final found = identifierCounts([..._formIds, 'ipv6-rule-enabled']);
    await tester.tap(find.bySemanticsIdentifier('ipv6-rule-enabled'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('ipv6-rule-protocol'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('ipv6-rule-protocol-item-udp'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.bySemanticsIdentifier('ipv6-rule-end-port'), '8020');
    await tester.pumpAndSettle();
    final rule = ruleOf(tester);
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
    expect(rule?.isEnabled, isFalse);
    expect(rule?.portRanges.first.protocol, 'UDP');
    expect(rule?.portRanges.first.lastPort, 8020);
  });
}
