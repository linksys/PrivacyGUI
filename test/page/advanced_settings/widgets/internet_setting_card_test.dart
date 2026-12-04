import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/advanced_settings/widgets/internet_setting_card.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';

// The card opens a setting of the caller's page, so it carries the caller's
// identifier (constitution 11.2, 11.3).
void main() {
  mockDependencyRegister();

  testWidgets('a test taps the card by the caller\'s identifier',
      (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(testableSingleRoute(
      child: InternetSettingCard(
        identifier: 'advanced-settings-mtu',
        title: 'MTU',
        onTap: () => taps++,
      ),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
    ));
    await tester.pumpAndSettle();

    final found = identifierCounts(['advanced-settings-mtu']);
    await tester.tap(find.bySemanticsIdentifier('advanced-settings-mtu'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found, {'advanced-settings-mtu': 1});
    expect(taps, 1);
  });
}
