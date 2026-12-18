import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/dashboard/models/dashboard_style.dart';
import 'package:privacy_gui/page/dashboard/models/live_card_column.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_controller.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_preferences_provider.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_map.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_pane.dart';
import 'package:privacy_gui/page/topology/helpers/node_identifier.dart';
import 'package:privacy_gui/page/topology/views/components/node_detail_popup.dart';
import 'package:sliver_dashboard/sliver_dashboard.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../util/dashboard_page_harness.dart';
import '../../../util/settle.dart';

/// The Live dashboard (#2145): the network map with the user's cards beside
/// it (desktop) or in a drawer (tablet, phone). Pumped as the real dashboard
/// page, switched to Live the way a user does it where the header has room.
void main() {
  const desktop = Size(1280, 900);
  const tablet = Size(800, 1000);
  const phone = Size(400, 900);

  /// The first card the column should list, read from the grid the page is
  /// showing rather than restated here.
  String firstCardOf(ProviderContainer container) {
    final controller = container.read(uspSliverDashboardControllerProvider);
    return liveCardColumn(
      controller.layout.value,
      slotCount: controller.slotCount.value,
    ).first.id;
  }

  Future<void> switchToLive(WidgetTester tester) async {
    await tester.tap(find.bySemanticsIdentifier('dashboard-style-live'));
    await settleIgnoringAnimations(tester);
  }

  /// For the widths whose header folds its actions into a menu: the header's
  /// own tap is covered at desktop, and this is the same call it makes.
  Future<void> setLive(WidgetTester tester, ProviderContainer container) async {
    await container
        .read(uspLayoutPreferencesProvider.notifier)
        .setStyle(DashboardStyle.live);
    await settleIgnoringAnimations(tester);
  }

  Future<void> tapMasterNode(WidgetTester tester) async {
    final master = find.bySemanticsIdentifier(kTopologyMasterIdentifier);
    expect(master, findsOneWidget, reason: 'no master node on the map to tap');
    await tester.tap(master, warnIfMissed: false);
    await settleIgnoringAnimations(tester);
  }

  /// `find.bySemanticsIdentifier` needs the semantics tree, and the handle has
  /// to be disposed inside the test body, before the end-of-test checks run.
  void testLive(String description, Future<void> Function(WidgetTester) body) {
    testWidgets(description, (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await body(tester);
      } finally {
        handle.dispose();
      }
    });
  }

  group('desktop', () {
    testLive('Live shows the map, and the cards in a 360px column beside it',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      final firstCard = firstCardOf(container);

      await switchToLive(tester);

      expect(find.byType(SliverDashboard), findsNothing,
          reason: 'Live replaces the grid');
      expect(find.byType(LiveDashboardMap), findsOneWidget);
      final column = find.byType(AppSideSheet);
      expect(column, findsOneWidget);
      expect(tester.widget<AppSideSheet>(column).displayMode,
          SideSheetDisplayMode.persistent,
          reason: 'on a desktop the cards sit beside the map, not over it');
      expect(tester.getSize(column).width, 360);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
      expect(find.byKey(const ValueKey('live-card-topology')), findsNothing,
          reason: 'the map is the topology');
    });

    testLive('picking a node shows its details in the column, and back returns',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      final firstCard = firstCardOf(container);
      await switchToLive(tester);

      await tapMasterNode(tester);

      expect(find.byType(NodeDetailPopup), findsOneWidget);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsNothing);

      await tester.tap(find.bySemanticsIdentifier('live-dashboard-back'));
      await settleIgnoringAnimations(tester);

      expect(find.byType(NodeDetailPopup), findsNothing);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
    });

    testLive('switching back to the grid finds every card where it was',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      final before =
          container.read(uspSliverDashboardControllerProvider).exportLayout();

      await switchToLive(tester);
      await tester.tap(find.bySemanticsIdentifier('dashboard-style-grid'));
      await settleIgnoringAnimations(tester);

      expect(find.byType(SliverDashboard), findsOneWidget);
      expect(
        container.read(uspSliverDashboardControllerProvider).exportLayout(),
        before,
      );
    });
  });

  group('tablet', () {
    testLive('the cards open in a 360px drawer from the side', (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      final firstCard = firstCardOf(container);
      await setLive(tester, container);

      expect(find.byType(LiveDashboardMap), findsOneWidget);
      expect(find.byType(LiveDashboardPane), findsNothing,
          reason: 'the map has the whole width until the cards are asked for');

      await tester.tap(find.bySemanticsIdentifier('live-dashboard-open-cards'));
      await settleIgnoringAnimations(tester);

      final drawer = find.byType(AppSideSheet);
      expect(drawer, findsOneWidget);
      final sheet = tester.widget<AppSideSheet>(drawer);
      expect(sheet.displayMode, SideSheetDisplayMode.overlay);
      expect(sheet.position, SideSheetPosition.right);
      expect(sheet.width, 360);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
    });

    testLive('picking a node opens the drawer on its details', (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);

      await tapMasterNode(tester);

      expect(find.byType(AppSideSheet), findsOneWidget);
      expect(find.byType(NodeDetailPopup), findsOneWidget);
    });
  });

  group('phone', () {
    testLive('Live is the map too, and the cards open in a sheet from below',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      final firstCard = firstCardOf(container);
      await setLive(tester, container);

      expect(find.byType(LiveDashboardMap), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('live-dashboard-open-cards'));
      await settleIgnoringAnimations(tester);

      expect(find.byType(AppBottomSheet), findsOneWidget);
      expect(find.byType(AppSideSheet), findsNothing);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
    });
  });
}
