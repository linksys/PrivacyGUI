import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/page/components/styled/styled_page_view.dart';
import 'package:privacy_gui/page/components/styled/styled_tab_page_view.dart';

import '../../../common/di.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';

const _tabs = [Tab(text: 'First'), Tab(text: 'Second')];
const _tabViews = [SizedBox(), SizedBox()];

PageMenu _menu() => PageMenu(title: 'Menu', items: [
      PageMenuItem(label: 'Item', icon: Icons.list, identifier: 'test-item'),
    ]);

// Every page is built on these, so their own controls carry fixed identifiers
// and a page passes nothing for them (issue #1937, Rules). The tabs
// themselves are the page's, which names them (constitution 11.4).
void main() {
  // The top bar reads its theme from get_it.
  mockDependencyRegister();

  /// Pumps [page] in a window [width] wide: under 768 it lays out for a
  /// phone, where the menu moves behind a button in the app bar.
  Future<void> pump(WidgetTester tester, Widget page,
      {double width = 1280}) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      overrides: [accessPolicyProvider.overrideWithValue(AccessPolicy.full)],
      child: DefaultTabController(length: _tabs.length, child: page),
    ));
    await tester.pumpAndSettle();
  }

  /// Taps `page-menu-open` and reports why `page-menu-open`, and then the
  /// menu it opens, would not reach the DOM.
  Future<List<String?>> openMenu(WidgetTester tester) async {
    final button = identifierProblem(tester, 'page-menu-open');
    await tester.tap(find.bySemanticsIdentifier('page-menu-open'));
    await tester.pumpAndSettle();
    return [button, identifierProblem(tester, 'page-menu')];
  }

  group('StyledAppPageView', () {
    testWidgets('its tab bar is page-tabs', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(
          tester,
          StyledAppPageView(
              title: 'Tabs', tabs: _tabs, tabContentViews: _tabViews));
      final problem = identifierProblem(tester, 'page-tabs');
      semantics.dispose();

      expect(problem, isNull);
    });

    testWidgets('on a phone, page-menu-open opens the menu', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(
        tester,
        StyledAppPageView(
            title: 'Menu', menu: _menu(), child: (_, __) => const SizedBox()),
        width: 400,
      );
      final problems = await openMenu(tester);
      semantics.dispose();

      expect(problems, [null, null]);
    });
  });

  // Nothing builds it any more (constitution 3.3), but it keeps the same
  // identifiers as the view it is to be migrated into.
  group('StyledAppTabPageView', () {
    testWidgets('its tab bar is page-tabs', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(
          tester,
          // ignore: deprecated_member_use_from_same_package
          StyledAppTabPageView(
              title: 'Tabs', tabs: _tabs, tabContentViews: _tabViews));
      final problem = identifierProblem(tester, 'page-tabs');
      semantics.dispose();

      expect(problem, isNull);
    });

    testWidgets('on a phone, page-menu-open opens the menu', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(
        tester,
        // ignore: deprecated_member_use_from_same_package
        StyledAppTabPageView(
            title: 'Menu',
            menu: _menu(),
            tabs: _tabs,
            tabContentViews: _tabViews),
        width: 400,
      );
      final problems = await openMenu(tester);
      semantics.dispose();

      expect(problems, [null, null]);
    });
  });
}
