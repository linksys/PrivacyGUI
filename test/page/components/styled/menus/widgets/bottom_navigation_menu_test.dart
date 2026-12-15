import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/components/styled/menus/menu_consts.dart';
import 'package:privacy_gui/page/components/styled/menus/widgets/bottom_navigation_menu.dart';

import '../../../../../common/di.dart';
import '../../../../../common/testable_router.dart';
import '../../../../../constitution/semantics_identifier.dart';

// The dashboard's navigation in the phone layout's bottom bar. E2E tests move between Home, Menu
// and Support through these identifiers, the same in both layouts
// (constitution 11.2).
void main() {
  // The menu reads its theme from get_it.
  mockDependencyRegister();

  testWidgets('each item is nav-{type}, and tapping one picks it',
      (tester) async {
    int? clicked;
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      child: Scaffold(
        body: BottomNavigationMenu(
          items: NaviType.values,
          selected: NaviType.home,
          onItemClick: (index) => clicked = index,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    const ids = ['nav-home', 'nav-menu', 'nav-support'];
    final found = {for (final id in ids) id: identifierProblem(tester, id)};
    await tester.tap(find.bySemanticsIdentifier('nav-support'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(found, {for (final id in ids) id: null});
    expect(clicked, NaviType.values.indexOf(NaviType.support));
  });
}
