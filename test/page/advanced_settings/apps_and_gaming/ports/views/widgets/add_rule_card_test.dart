import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/advanced_settings/apps_and_gaming/ports/views/widgets/add_rule_card.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../../common/di.dart';
import '../../../../../../common/semantics_identifiers.dart';
import '../../../../../../common/testable_router.dart';

// The card names its feature's add action, so it carries the caller's
// identifier (constitution 11.2, 11.3).
void main() {
  mockDependencyRegister();

  testWidgets('a test taps the card by the caller\'s identifier',
      (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(testableSingleRoute(
      child: AddRuleCard(identifier: 'pf-trigger-add', onTap: () => taps++),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
    ));
    await tester.pumpAndSettle();

    final found = identifierCounts(['pf-trigger-add']);
    await tester.tap(find.bySemanticsIdentifier('pf-trigger-add'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found, {'pf-trigger-add': 1});
    expect(taps, 1);
  });
}
