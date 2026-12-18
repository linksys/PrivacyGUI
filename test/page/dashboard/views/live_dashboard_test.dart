import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/dashboard/models/dashboard_style.dart';
import 'package:privacy_gui/page/dashboard/models/live_card_column.dart';
import 'package:privacy_gui/page/dashboard/models/usp_layout_envelope.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_controller.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_preferences_provider.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_map.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_pane.dart';
import 'package:privacy_gui/page/topology/helpers/node_identifier.dart';
import 'package:privacy_gui/page/topology/helpers/topology_path.dart';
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

  /// The desktop grid, which the column is read from whatever width Live is
  /// opened at, so that it lists the same cards at the same heights however the
  /// user got there.
  List<LayoutItem> desktopGridOf(ProviderContainer container) => container
      .read(uspSliverDashboardControllerProvider.notifier)
      .exportAllBreakpoints()[UspLayoutEnvelope.desktopSlotCount]!;

  /// The first card the column should list, read from the desktop grid rather
  /// than restated here.
  String firstCardOf(ProviderContainer container) => liveCardColumn(
        desktopGridOf(container),
        slotCount: UspLayoutEnvelope.desktopSlotCount,
      ).first.id;

  AppTopology mapOf(WidgetTester tester) =>
      tester.widget<AppTopology>(find.descendant(
        of: find.byType(LiveDashboardMap),
        matching: find.byType(AppTopology),
      ));

  /// A device on the map: an item whose path is not the whole map, which the
  /// router's is, since it is the root and everything hangs off it. The
  /// fixture's network is a router and its devices.
  GraphNode aDevice(WidgetTester tester) =>
      mapOf(tester).topology!.nodes.firstWhere(
          (n) => n.identifier?.startsWith('topology-node-client-') ?? false);

  /// Puts the keyboard focus on [nodeId]'s node on the map, as Tab would.
  ///
  /// By the focus node the kit gives each map node (`topology-node-<id>`):
  /// the node's `Focus` sits *below* the semantics node that carries its E2E
  /// identifier, so `Focus.of` from that identifier finds an outer scope.
  Future<void> focusMapNode(WidgetTester tester, String nodeId) async {
    FocusManager.instance.rootScope.descendants
        .firstWhere((node) => node.debugLabel == 'topology-node-$nodeId')
        .requestFocus();
    await tester.pump();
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

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-back'));
      await settleIgnoringAnimations(tester);

      expect(find.byType(NodeDetailPopup), findsNothing);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
    });

    testLive('picking a node lights its path on the map, and back unlights it',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final device = aDevice(tester);

      await tester.tap(find.bySemanticsIdentifier(device.identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);

      final lit = mapOf(tester).controller!.highlighted;
      expect(lit, topologyPathIds(mapOf(tester).topology!, device.id));
      expect(lit, contains(device.id));
      expect(lit.length, lessThan(mapOf(tester).topology!.nodes.length),
          reason: 'a path that lights every node lights nothing');

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-back'));
      await settleIgnoringAnimations(tester);

      expect(mapOf(tester).controller!.highlighted, isEmpty);
    });

    testLive('Escape goes back to the cards from a node opened by keyboard',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      final firstCard = firstCardOf(container);
      await switchToLive(tester);

      // The keyboard's way in: focus on the node, then Enter. Focus stays on the
      // node, which is outside the column, so Escape has to be heard there too.
      final master = mapOf(tester)
          .topology!
          .nodes
          .firstWhere((n) => n.identifier == kTopologyMasterIdentifier);
      await focusMapNode(tester, master.id);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settleIgnoringAnimations(tester);
      expect(find.byType(NodeDetailPopup), findsOneWidget,
          reason: 'Enter on a focused node opens it');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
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

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-open-cards'));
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
    // The column is read from the desktop grid at every width, so a card the
    // user made taller on the phone grid keeps the height the desktop grid
    // gives it here. Without that, a session that opened straight into Live
    // and one that came from the phone grid listed different columns.
    testLive(
        'a card resized on the phone grid keeps its desktop height in Live',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      final firstCard = firstCardOf(container);
      final desktopRows =
          desktopGridOf(container).firstWhere((i) => i.id == firstCard).h;
      final notifier =
          container.read(uspSliverDashboardControllerProvider.notifier);
      await notifier.updateItemSize(
          firstCard, UspLayoutEnvelope.mobileSlotCount, desktopRows + 2);
      await settleIgnoringAnimations(tester);

      await setLive(tester, container);
      await tester.tap(find.bySemanticsIdentifier('dashboard-live-open-cards'));
      await settleIgnoringAnimations(tester);

      expect(
        tester.getSize(find.byKey(ValueKey('live-card-$firstCard'))).height,
        liveCardColumn(desktopGridOf(container),
                slotCount: UspLayoutEnvelope.desktopSlotCount)
            .first
            .height,
      );
    });

    testLive('Live is the map too, and the cards open in a sheet from below',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      final firstCard = firstCardOf(container);
      await setLive(tester, container);

      expect(find.byType(LiveDashboardMap), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-open-cards'));
      await settleIgnoringAnimations(tester);

      expect(find.byType(AppBottomSheet), findsOneWidget);
      expect(find.byType(AppSideSheet), findsNothing);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
    });
  });
}
