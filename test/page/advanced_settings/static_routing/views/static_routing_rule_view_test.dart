import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/models/get_routing_settings.dart';
import 'package:privacy_gui/page/advanced_settings/static_routing/providers/static_routing_rule_provider.dart';
import 'package:privacy_gui/page/advanced_settings/static_routing/static_routing_rule_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_router.dart';

const _route = NamedStaticRouteEntry(
  name: 'Office VPN',
  settings: StaticRouteEntry(
    destinationLAN: '10.0.0.0',
    networkPrefixLength: 24,
    gateway: '192.168.1.5',
    interface: 'LAN',
  ),
);

/// An IP field's four octets (constitution 11.3).
List<String> _octets(String id) => [for (var i = 0; i < 4; i++) '$id-octet-$i'];

/// The form's identifiers in both modes. The bottom bar's label is Save, its
/// default, so its button is `page-save` (constitution 11.2).
final _formIds = [
  'static-route-name',
  ..._octets('static-route-dest-ip'),
  ..._octets('static-route-subnet-mask'),
  ..._octets('static-route-gateway'),
  'static-route-interface',
  'page-save',
];

// E2E tests locate the route form's controls by these (constitution 11.2,
// 11.3).
void main() {
  mockDependencyRegister();

  Future<void> pumpRule(WidgetTester tester, Map<String, dynamic> args) async {
    await tester.pumpWidget(testableSingleRoute(
      child: StaticRoutingRuleView(args: args),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
    ));
    await tester.pumpAndSettle();
  }

  NamedStaticRouteEntry? routeOf(WidgetTester tester) =>
      ProviderScope.containerOf(
              tester.element(find.byType(StaticRoutingRuleView)))
          .read(staticRoutingRuleProvider)
          .rule;

  testWidgets('a new route has every field', (tester) async {
    final semantics = tester.ensureSemantics();
    // The list's add passes its routes, as the edit does.
    await pumpRule(tester, {
      'items': const [_route]
    });

    final found = identifierCounts(_formIds);
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
  });

  testWidgets('a test renames a route and picks its interface by identifiers',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpRule(tester, {
      'items': const [_route],
      'edit': _route,
    });

    final found = identifierCounts(_formIds);
    await tester.enterText(
        find.bySemanticsIdentifier('static-route-name'), 'Lab');
    await tester.pumpAndSettle();
    // It is below the fold, where a browser test scrolls it into view too.
    await tester
        .ensureVisible(find.bySemanticsIdentifier('static-route-interface'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('static-route-interface'));
    await tester.pumpAndSettle();
    await tester.tap(
        find.bySemanticsIdentifier('static-route-interface-item-internet'));
    await tester.pumpAndSettle();
    final route = routeOf(tester);
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
    expect(route?.name, 'Lab');
    expect(route?.settings.interface, 'Internet');
  });
}
