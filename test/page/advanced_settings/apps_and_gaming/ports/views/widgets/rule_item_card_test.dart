import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/advanced_settings/apps_and_gaming/ports/views/widgets/rule_item_card.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../../common/di.dart';
import '../../../../../../common/semantics_identifiers.dart';
import '../../../../../../common/testable_router.dart';

// One card per rule, so the caller gives each its whole identifier, with the
// rule's key (constitution 11.3).
void main() {
  mockDependencyRegister();

  testWidgets('a test taps a rule\'s card by the caller\'s identifier',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final tapped = <String>[];
    await tester.pumpWidget(testableSingleRoute(
      child: Column(children: [
        for (final key in ['6000-6010-7000-7010', '6000-6010-8000-8010'])
          RuleItemCard(
            identifier: 'pf-trigger-edit-$key',
            title: 'Game',
            isEnabled: true,
            onTap: () => tapped.add(key),
          ),
      ]),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
    ));
    await tester.pumpAndSettle();

    final found = identifierCounts([
      'pf-trigger-edit-6000-6010-7000-7010',
      'pf-trigger-edit-6000-6010-8000-8010',
    ]);
    await tester
        .tap(find.bySemanticsIdentifier('pf-trigger-edit-6000-6010-8000-8010'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
    expect(tapped, ['6000-6010-8000-8010']);
  });
}
