import 'dart:math' as math;

import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_actions_notifier.dart';
import '../../../mocks/provider_overrides/mock_mac_filter.dart';
import '../../../mocks/provider_overrides/mock_wan_data.dart' show LoadingWan;
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/page/admin/models/network_action_models.dart';
import 'package:privacy_gui/page/admin/providers/usp_admin_notifier.dart';
import 'package:privacy_gui/page/admin/providers/usp_admin_state.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/utils/device_classifier.dart';
import 'package:privacy_gui/page/_shared/models/port_forwarding_rule_ui_model.dart'
    show ruleIdentifierKey;
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/wifi_connection_info.dart';
import 'package:privacy_gui/page/dashboard/models/dashboard_style.dart';
import 'package:privacy_gui/page/dashboard/models/live_card_column.dart';
import 'package:privacy_gui/page/topology/helpers/topology_search.dart';
import 'package:privacy_gui/page/dashboard/models/usp_layout_envelope.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_controller.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_provider.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_state.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_search_bar.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_preferences_provider.dart';
import 'package:privacy_gui/page/dashboard/views/components/dashboard_header_bar.dart';
import 'package:privacy_gui/page/_shared/providers/usp_bars_visible_provider.dart';
import 'package:privacy_gui/page/shell/usp_dashboard_shell.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_map.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_pane.dart';
import 'package:privacy_gui/page/topology/helpers/node_identifier.dart';
import 'package:privacy_gui/page/devices/views/components/usp_device_list_tile.dart';
import 'package:privacy_gui/page/devices/views/usp_device_detail_view.dart';
import 'package:privacy_gui/page/internet_settings/providers/wan_data_provider.dart';
import 'package:privacy_gui/page/topology/views/usp_node_detail_view.dart';
import 'package:privacy_gui/page/dhcp/providers/usp_dhcp_reservations_notifier.dart';
import 'package:privacy_gui/page/local_network/providers/lan_data_provider.dart';
import 'package:privacy_gui/page/local_network/providers/dhcp_data_provider.dart';
import 'package:privacy_gui/page/_shared/models/dhcp_reservation_ui_model.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/topology/helpers/topology_tree_labels.dart';
import 'package:privacy_gui/page/dashboard/views/usp_sliver_dashboard_view.dart';
import 'package:privacy_gui/page/topology/views/components/node_actions_card.dart';
import 'package:privacy_gui/page/topology/providers/node_action_notifier.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_topo_api.dart';
import 'package:privacy_gui/page/dashboard/providers/live_open_cards_provider.dart';
import 'package:privacy_gui/page/_shared/components/layout_blocks.dart';
import 'package:privacy_gui/page/_shared/components/dashboard_card_template.dart';
import 'package:sliver_dashboard/sliver_dashboard.dart'
    show LayoutItem, SliverDashboard;
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/provider_overrides/mock_devices.dart'
    show SwitchableDevicesDataNotifier;
import '../../../mocks/test_data/scenes/cards_scene_data.dart';
import '../../../mocks/test_data/scenes/topology_scene_data.dart';
import '../../../mocks/provider_overrides/mock_dhcp.dart'
    show FixedDhcpReservationsNotifier, FixedLanDataNotifier;
import '../../../mocks/test_data/local_network_test_data.dart';
import '../../../mocks/test_data/scenes/dhcp_scene_data.dart' show dataState;
import '../../../mocks/test_data/devices_test_data.dart';
import '../../../util/dashboard_page_harness.dart';
import '../../../util/settle.dart';

/// The router's devices, recording each rename sent to it.
class _RecordingDevicesData extends SwitchableDevicesDataNotifier {
  _RecordingDevicesData(super.data);

  final renames = <({List<String> macs, String name})>[];

  @override
  Future<void> updateIdentity({
    required List<String> macs,
    required String name,
    String? userTypeCode,
  }) async =>
      renames.add((macs: macs, name: name));
}

/// The DHCP reservations, recording each one added.
class _RecordingReservations extends FixedDhcpReservationsNotifier {
  _RecordingReservations(this.added) : super(dataState());

  final List<(String mac, String ip)> added;

  @override
  Future<void> immediateAdd({
    required String mac,
    required String ip,
    bool enable = true,
    String name = '',
  }) async =>
      added.add((mac, ip));
}

/// Records each node removal a confirmed Remove asks for.
class _RecordingNodeActions extends NodeActionNotifier {
  final removed = <String>[];

  @override
  Future<void> remove(SlaveNode node) async => removed.add(node.deviceId);
}

/// Records which router operation a confirmed node action asked for, and
/// answers it. Never finishes loading, because the flow reads none of its state.
class _RecordingAdminNotifier extends UspAdminNotifier {
  final calls = <String>[];

  @override
  Future<UspAdminState> build() => Completer<UspAdminState>().future;

  @override
  Future<RouterRestartStart> reboot() async {
    calls.add('reboot');
    return RouterRestartStart.router;
  }
}

/// Declines the recovery a reboot asks for, so no recovery dialog has to be
/// driven.
class _DecliningConnectionNotifier extends AppConnectionStateNotifier {
  @override
  bool enterWaiting({required RecoveryContext context}) => false;
}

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
  /// By the focus node the living view gives each disc (`living-<id>`): the
  /// disc's `Focus` sits *below* the semantics node that carries its E2E
  /// identifier, so `Focus.of` from that identifier finds an outer scope.
  Future<void> focusMapNode(WidgetTester tester, String nodeId) async {
    FocusManager.instance.rootScope.descendants
        .firstWhere((node) => node.debugLabel == 'living-$nodeId')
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

  /// The phone's sheet, raised a rest from where it is: its handle takes a
  /// tap, and is the one way up there besides a pick (Austin, 2026-12-23).
  Future<void> raiseSheet(WidgetTester tester) async {
    await tester.tap(find.bySemanticsIdentifier('dashboard-live-sheet-handle'));
    await settleIgnoringAnimations(tester);
  }

  /// The one-line summary a tap on the map shows below a desktop, in place
  /// of the pick's details (Austin, 2026-12-24).
  Finder pickSummary() =>
      find.bySemanticsIdentifier('dashboard-live-pick-summary');

  String? pickedOn(WidgetTester tester) => mapOf(tester).controller!.selected;

  Future<void> tapMasterNode(WidgetTester tester) async {
    final master = find.bySemanticsIdentifier(kTopologyMasterIdentifier);
    expect(master, findsOneWidget, reason: 'no master node on the map to tap');
    await tester.tap(master, warnIfMissed: false);
    await settleIgnoringAnimations(tester);
  }

  /// The router's details below a desktop: a tap on the map picks it and
  /// shows its summary, and the summary opens them.
  Future<void> openMasterDetails(WidgetTester tester) async {
    await tapMasterNode(tester);
    await tester.tap(pickSummary());
    await settleIgnoringAnimations(tester);
  }

  /// The fixture's mesh with [client] put back through [change], or taken out
  /// when [change] returns null.
  DevicesData withClient(
      String clientId, ClientDevice? Function(ClientDevice) change) {
    final mac = clientId.substring('client-'.length);
    final master = testMeshNetwork.master;
    return DevicesData(
      meshNetwork: testMeshNetwork.copyWith(
        master: master.copyWith(connectedClients: [
          for (final c in master.connectedClients)
            if (c.mac != mac) c else if (change(c) case final changed?) changed,
        ]),
      ),
    );
  }

  /// A picked item's details in the panel: its own detail page's body, the
  /// device's or the node's (#2152).
  final itemDetails = find.byWidgetPredicate(
      (w) => w is UspNodeDetailBody || w is UspDeviceDetailBody);

  Finder inPane(Finder finder) =>
      find.descendant(of: find.byType(LiveDashboardPane), matching: finder);

  Future<void> resizeTo(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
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
    testLive('Live shows the map, and the cards in a 400px column beside it',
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
      expect(tester.getSize(column).width, 400);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
      expect(find.byKey(const ValueKey('live-card-topology')), findsNothing,
          reason: 'the map is the topology');
    });

    // Decided 2026-12-18. The grid sizes a card for the grid's own column
    // width, so in the column a card would otherwise scroll inside a box with
    // room to spare, or sit half empty.
    // Since 2026-12-31 the slot is the body's, under Live's frame: a card shut
    // is its title and summary alone.
    testLive(
        'each open card\'s body is as tall as its content, up to a ceiling',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      container.read(liveOpenCardsProvider.notifier).state = {...liveCardIds};
      await settleIgnoringAnimations(tester);

      final slots = liveCardColumn(desktopGridOf(container),
          slotCount: UspLayoutEnvelope.desktopSlotCount);
      double heightOf(String id) =>
          tester.getSize(find.byKey(ValueKey('live-card-body-$id'))).height;
      for (final slot in slots) {
        if (find
            .byKey(ValueKey('live-card-body-${slot.id}'))
            .evaluate()
            .isEmpty) {
          continue; // below what the list has built
        }
        expect(
          heightOf(slot.id),
          slot.fitsContent ? lessThanOrEqualTo(slot.maxHeight) : slot.height,
          reason: slot.id,
        );
      }

      final networks = slots.singleWhere((slot) => slot.id == 'wifi_networks');
      // The cards' own list: the search field above it scrolls too.
      await tester.scrollUntilVisible(
        find.byKey(ValueKey('live-card-${networks.id}')),
        200,
        scrollable: find
            .descendant(
              of: inPane(find.byType(ListView)).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(heightOf(networks.id), lessThan(networks.height),
          reason: 'the router\'s networks need less than the rows the grid '
              'gives the card');
    });

    testLive('picking a node shows its details in the column, and back returns',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      final firstCard = firstCardOf(container);
      await switchToLive(tester);

      await tapMasterNode(tester);

      expect(itemDetails, findsOneWidget);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsNothing);

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-back'));
      await settleIgnoringAnimations(tester);

      expect(itemDetails, findsNothing);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
    });

    // The living view lights a locked item's path itself; what the dashboard
    // owns is that the lock and the column agree, both ways.
    testLive('picking a node locks it on the map, and back releases it',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final device = aDevice(tester);

      await tester.tap(find.bySemanticsIdentifier(device.identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);

      expect(mapOf(tester).viewMode, TopologyViewMode.living);
      expect(mapOf(tester).controller!.selected, device.id);

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-back'));
      await settleIgnoringAnimations(tester);

      expect(mapOf(tester).controller!.selected, isNull,
          reason: 'back in the column releases the lock on the map');
    });

    testLive(
        'each item on the map is spoken as its name, its kind and its state',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final router =
          mapOf(tester).topology!.nodes.singleWhere((n) => n.parentId == null);

      expect(find.bySemanticsLabel('${router.name}, Router, Online'),
          findsOneWidget);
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
      expect(itemDetails, findsOneWidget,
          reason: 'Enter on a focused node opens it');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settleIgnoringAnimations(tester);

      expect(itemDetails, findsNothing);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
    });

    // The pick is an id, read against the graph the map draws now, so what the
    // column shows is the router's latest answer rather than the one it gave
    // when the item was tapped.
    testLive('a picked device renamed on the router is renamed in the column',
        (tester) async {
      final devices = SwitchableDevicesDataNotifier(testDevicesData);
      await pumpDashboardPage(tester, size: desktop, extraOverrides: [
        devicesDataProvider.overrideWith(() => devices),
      ]);
      await switchToLive(tester);
      final device = aDevice(tester);
      await tester.tap(find.bySemanticsIdentifier(device.identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);
      expect(inPane(find.text(device.name)), findsWidgets);

      devices.replace(withClient(
          device.id,
          (c) => c.copyWith(
              friendlyName: 'Renamed-Device', hostName: 'Renamed-Device')));
      await settleIgnoringAnimations(tester);

      expect(inPane(find.text('Renamed-Device')), findsWidgets);
      expect(inPane(find.text(device.name)), findsNothing);
    });

    // The panel is the device's own page body, so what the page writes, the
    // panel writes: a rename and an IP reservation (#2152 criterion 3).
    testLive('a picked device is renamed from the column', (tester) async {
      final devices = _RecordingDevicesData(testDevicesData);
      await pumpDashboardPage(tester, size: desktop, extraOverrides: [
        devicesDataProvider.overrideWith(() => devices),
      ]);
      await switchToLive(tester);
      final device = aDevice(tester);
      // A device the router has a Hosts row for, which is what a rename
      // writes to.
      devices.replace(withClient(device.id,
          (c) => c.copyWith(hostInstancePath: 'Device.Hosts.Host.7.')));
      await settleIgnoringAnimations(tester);
      await tester.tap(find.bySemanticsIdentifier(device.identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);

      final edit =
          inPane(find.bySemanticsIdentifier('device-detail-edit-identity'));
      await tester.ensureVisible(edit);
      await tester.pump();
      await tester.tap(edit);
      await settleIgnoringAnimations(tester);
      await tester.enterText(
          find.descendant(
              of: find.bySemanticsIdentifier('device-identity-name'),
              matching: find.byType(EditableText)),
          'Study-PC');
      await tester.tap(find.bySemanticsIdentifier('device-identity-save'));
      await settleIgnoringAnimations(tester);

      expect(devices.renames, hasLength(1));
      expect(
          devices.renames.single.macs, [device.id.substring('client-'.length)]);
      expect(devices.renames.single.name, 'Study-PC');
    });

    testLive('a picked device\'s address is reserved from the column',
        (tester) async {
      final added = <(String, String)>[];
      final container =
          await pumpDashboardPage(tester, size: desktop, extraOverrides: [
        uspDhcpReservationsProvider
            .overrideWith(() => _RecordingReservations(added)),
        lanDataProvider.overrideWith(
            () => FixedLanDataNotifier(LocalNetworkTestData.createLanData())),
      ]);
      await switchToLive(tester);
      // A device with no reservation yet: the dashboard's DHCP fixture has
      // some reserved already.
      final reserved = {
        for (final r in container
                .read(dhcpDataProvider)
                .valueOrNull
                ?.reservationModels ??
            const <DhcpReservationUIModel>[])
          r.mac.toUpperCase(),
      };
      final device = mapOf(tester).topology!.nodes.firstWhere((n) =>
          (n.identifier?.startsWith('topology-node-client-') ?? false) &&
          !reserved.contains((n.metadata?['mac'] as String?)?.toUpperCase()));
      await tester.tap(find.bySemanticsIdentifier(device.identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);

      final reserve = inPane(find.byWidgetPredicate((w) =>
          w is AppButton && w.identifier == 'device-reservation-reserve'));
      await tester.ensureVisible(reserve);
      await tester.pump();
      await tester.tap(reserve);
      await settleIgnoringAnimations(tester);

      expect(added, [
        (device.id.substring('client-'.length), device.metadata!['ip']),
      ]);
    });

    testLive('a picked device that leaves the network closes its details',
        (tester) async {
      final devices = SwitchableDevicesDataNotifier(testDevicesData);
      final container = await pumpDashboardPage(tester,
          size: desktop,
          extraOverrides: [devicesDataProvider.overrideWith(() => devices)]);
      final firstCard = firstCardOf(container);
      await switchToLive(tester);
      final device = aDevice(tester);
      await tester.tap(find.bySemanticsIdentifier(device.identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);
      expect(itemDetails, findsOneWidget);

      devices.replace(withClient(device.id, (_) => null));
      await settleIgnoringAnimations(tester);

      expect(itemDetails, findsNothing);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
      expect(mapOf(tester).controller!.selected, isNull,
          reason: 'nothing is picked, so nothing is locked');
    });

    // A refresh that adds a device leaves the pick where it is, on the map and
    // in the column; lighting the newcomer on the router's path is the living
    // view's own work.
    testLive('a pick survives a refresh that adds a device', (tester) async {
      final devices = SwitchableDevicesDataNotifier(testDevicesData);
      await pumpDashboardPage(tester,
          size: desktop,
          extraOverrides: [devicesDataProvider.overrideWith(() => devices)]);
      await switchToLive(tester);
      await tapMasterNode(tester);

      final master = testMeshNetwork.master;
      final newcomer = master.connectedClients
          .firstWhere((c) => c.isActive)
          .copyWith(
              mac: 'AA:BB:CC:DD:EE:99',
              hostName: 'Newcomer',
              friendlyName: 'Newcomer');
      devices.replace(DevicesData(
        meshNetwork: testMeshNetwork.copyWith(
          master: master.copyWith(
              connectedClients: [...master.connectedClients, newcomer]),
        ),
      ));
      await settleIgnoringAnimations(tester);

      final router =
          mapOf(tester).topology!.nodes.singleWhere((n) => n.parentId == null);
      expect(mapOf(tester).topology!.nodes.map((n) => n.id),
          contains('client-AA:BB:CC:DD:EE:99'));
      expect(mapOf(tester).controller!.selected, router.id);
      expect(itemDetails, findsOneWidget);
    });

    testLive('shrinking to a tablet drops a pick nothing would show',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final device = aDevice(tester);
      await tester.tap(find.bySemanticsIdentifier(device.identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);
      expect(mapOf(tester).controller!.selected, device.id);

      await resizeTo(tester, tablet);

      expect(mapOf(tester).controller!.selected, isNull,
          reason: 'the column is gone and no drawer opened, so a locked path '
              'would point at details nobody can see');
    });

    // The map's own menus were small to hit, a device's most of all (Austin,
    // 2026-12-29): on Live a pick's actions take the panel's top row, in place
    // of the dashboard's while the pick lasts, and the details carry none.
    testLive('the map draws no menus; a pick\'s actions take the top row',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      expect(
          find.descendant(
            of: find.byType(LiveDashboardMap),
            matching: find.byType(AppPopupMenu<String>),
          ),
          findsNothing);
      final dashboardAction =
          find.bySemanticsIdentifier('dashboard-style-grid');
      expect(dashboardAction, findsOneWidget,
          reason: 'the premise: the dashboard\'s actions in the top row');

      await tapMasterNode(tester);
      expect(inPane(find.bySemanticsIdentifier('dashboard-live-action-reboot')),
          findsOneWidget);
      expect(
          inPane(find
              .bySemanticsIdentifier('dashboard-live-action-factory-reset')),
          findsOneWidget);
      expect(dashboardAction, findsNothing,
          reason: 'the pick\'s actions are in their place');
      expect(inPane(find.byType(NodeActionsCard)), findsNothing,
          reason: 'the details carry no actions of their own');

      // And an action runs: the topology page's confirmation.
      await tester
          .tap(find.bySemanticsIdentifier('dashboard-live-action-reboot'));
      await settleIgnoringAnimations(tester);
      expect(find.text('Reboot Router'), findsWidgets,
          reason: 'a router with no nodes asks to reboot the router');
      // Closed through its own navigator: its Cancel pops through GoRouter,
      // which this harness does not mount.
      Navigator.of(tester.element(find.text('Reboot Router').first)).pop();
      await settleIgnoringAnimations(tester);

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-back'));
      await settleIgnoringAnimations(tester);
      expect(dashboardAction, findsOneWidget,
          reason: 'back gives the dashboard its actions back');
    });

    // Each action is an icon, so its name is a tooltip a pointer brings up
    // (Austin, 2026-12-30: "沒有 tip"). ui_kit's AppIconButton draws its
    // `tooltip` since 3.10.11 (linksys/privacyGUI-UI-kit#203).
    testLive('a pick\'s actions name themselves under the pointer',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      await tapMasterNode(tester);
      expect(find.text('Reboot'), findsNothing, reason: 'the premise');

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(
          find.bySemanticsIdentifier('dashboard-live-action-reboot')));
      await settleIgnoringAnimations(tester);

      expect(find.text('Reboot'), findsOneWidget);
    });

    // Every icon button Live draws names itself in a visible tooltip
    // (Austin, 2026-12-30: "live topology 的 button 都要有 tip"), the map's own
    // aside, which are the kit's. ui_kit's AppIconButton draws its `tooltip`
    // since 3.10.11 (linksys/privacyGUI-UI-kit#203), so each has one, and a
    // pointer resting on it brings the name up.
    Future<void> expectEveryButtonNamed(
        WidgetTester tester, String where) async {
      final onMap = find
          .descendant(
              of: find.byType(AppTopology),
              matching: find.byType(AppIconButton))
          .evaluate()
          .map((e) => e.widget)
          .toSet();
      final buttons = [
        for (final element in find
            .descendant(
                of: find.byType(LiveDashboard),
                matching: find.byType(AppIconButton))
            .evaluate())
          if (!onMap.contains(element.widget)) element.widget as AppIconButton,
      ];
      expect(buttons.length, greaterThan(3), reason: '$where: the premise');
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      for (final button in buttons) {
        final name = button.tooltip;
        expect(name, isNotNull,
            reason: '$where: ${button.identifier} has no name');
        final before = find.text(name!).evaluate().length;
        await mouse.moveTo(tester.getCenter(find.byWidget(button)));
        await settleIgnoringAnimations(tester);
        expect(find.text(name).evaluate().length, greaterThan(before),
            reason: '$where: ${button.identifier} "$name" shows no tooltip');
        await mouse.moveTo(Offset.zero);
        await settleIgnoringAnimations(tester);
      }
      await mouse.removePointer();
    }

    testLive('every button Live draws names itself in a tooltip',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop, extraOverrides: [
        deviceCapabilitiesProvider.overrideWithValue(
            DeviceCapabilities(const {DeviceCapability.wifiMacFilter})),
      ]);
      await switchToLive(tester);
      await tester.enterText(
          find.bySemanticsIdentifier('dashboard-live-search'), 'zz');
      await settleIgnoringAnimations(tester);
      await expectEveryButtonNamed(tester, 'desktop, searching');
      await tapMasterNode(tester);
      await expectEveryButtonNamed(tester, 'desktop, a pick');

      await resizeTo(tester, tablet);
      await tapMasterNode(tester);
      await expectEveryButtonNamed(tester, 'tablet, a pick and its summary');
      await tester.tap(pickSummary());
      await settleIgnoringAnimations(tester);
      await expectEveryButtonNamed(tester, 'tablet, the panel up');

      await resizeTo(tester, phone);
      await tapMasterNode(tester);
      await expectEveryButtonNamed(tester, 'phone, a pick');
    });

    testLive('the router\'s actions add nodes where the router onboards them',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop, extraOverrides: [
        deviceCapabilitiesProvider.overrideWithValue(
            DeviceCapabilities(const {DeviceCapability.bleOnboarding})),
      ]);
      await switchToLive(tester);
      await tapMasterNode(tester);
      expect(find.bySemanticsIdentifier('dashboard-live-action-add-nodes'),
          findsOneWidget);
    });

    testLive('without onboarding, the router\'s actions add no nodes',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop, extraOverrides: [
        deviceCapabilitiesProvider
            .overrideWithValue(DeviceCapabilities(const {})),
      ]);
      await switchToLive(tester);
      await tapMasterNode(tester);
      expect(find.bySemanticsIdentifier('dashboard-live-action-add-nodes'),
          findsNothing);
      expect(find.bySemanticsIdentifier('dashboard-live-action-reboot'),
          findsOneWidget,
          reason: 'the premise: the router\'s actions are there');
    });

    // An offline node whose record can go (#2117): removed from Live's top
    // row, Live stays and the panel goes back to the cards, where the detail
    // page's own Remove left the dashboard.
    testLive('an offline node removed from the top row leaves Live in place',
        (tester) async {
      final offline = DevicesTestData.createWifiSlave(
        deviceId: 'AA:00:00:00:01:09',
        dataElementsId: null,
        hostName: 'Hallway-Node',
      ).copyWith(hostRowActive: false);
      final nodes = _RecordingNodeActions();
      await pumpDashboardPage(tester, size: desktop, extraOverrides: [
        devicesDataProvider.overrideWith(() => SwitchableDevicesDataNotifier(
            DevicesData(
                meshNetwork: testMeshNetwork.copyWith(slaves: [offline])))),
        nodeActionProvider.overrideWith(() => nodes),
      ]);
      await switchToLive(tester);
      final node = mapOf(tester)
          .topology!
          .nodes
          .firstWhere((n) => n.metadata?['deviceId'] == offline.deviceId);
      expect(offline.canBeRemoved, isTrue, reason: 'the premise');
      await tester.tap(find.bySemanticsIdentifier(node.identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);

      await tester
          .tap(find.bySemanticsIdentifier('dashboard-live-action-remove'));
      await settleIgnoringAnimations(tester);
      Navigator.of(tester.element(find.text('Remove node').last)).pop(true);
      await settleIgnoringAnimations(tester);

      expect(nodes.removed, [offline.deviceId]);
      expect(find.byType(LiveDashboard), findsOneWidget);
      expect(pickedOn(tester), isNull, reason: 'back to the cards');
    });

    // A width class change builds the map again, under another parent. An
    // action confirmed after that must still run: the flow holds a context,
    // and the map's own would no longer be mounted by then.
    testLive('a node action confirmed after a resize is still sent',
        (tester) async {
      final admin = _RecordingAdminNotifier();
      await pumpDashboardPage(tester, size: desktop, extraOverrides: [
        uspAdminProvider.overrideWith(() => admin),
        appConnectionStateProvider
            .overrideWith(_DecliningConnectionNotifier.new),
      ]);
      await switchToLive(tester);
      await tapMasterNode(tester);
      await tester
          .tap(find.bySemanticsIdentifier('dashboard-live-action-reboot'));
      await settleIgnoringAnimations(tester);
      expect(find.text('Reboot Router'), findsWidgets);

      await resizeTo(tester, tablet);
      // Confirmed through the dialog's own navigator, with the result its
      // confirm button returns: the button pops through GoRouter, which this
      // harness does not mount.
      Navigator.of(tester.element(find.text('Reboot Router').first)).pop(true);
      await settleIgnoringAnimations(tester);

      expect(admin.calls, ['reboot'],
          reason: 'a confirmed reboot that sends nothing and says nothing is '
              'the failure this pins');
    });

    // The same from the panel: the details' own actions card, in a drawer the
    // resize takes away while its confirmation is open (review finding 6).
    testLive('a node action from the panel confirmed after a resize is sent',
        (tester) async {
      final admin = _RecordingAdminNotifier();
      final container =
          await pumpDashboardPage(tester, size: tablet, extraOverrides: [
        uspAdminProvider.overrideWith(() => admin),
        appConnectionStateProvider
            .overrideWith(_DecliningConnectionNotifier.new),
      ]);
      await setLive(tester, container);
      await openMasterDetails(tester);
      await tester.tap(
          inPane(find.bySemanticsIdentifier('dashboard-live-action-reboot')));
      await settleIgnoringAnimations(tester);
      expect(find.text('Reboot Router'), findsWidgets);

      await resizeTo(tester, desktop);
      Navigator.of(tester.element(find.text('Reboot Router').first)).pop(true);
      await settleIgnoringAnimations(tester);

      expect(admin.calls, ['reboot'],
          reason: 'the drawer it was asked from is gone, the request is not');
    });

    // Review finding 8: a backhaul hovering at the poor threshold.
    testLive('a node at the poor threshold keeps one state across readings',
        (tester) async {
      final mesh = meshNetworkDevicesData.meshNetwork;
      DevicesData at(int rssi) => DevicesData(
            meshNetwork: mesh.copyWith(slaves: [
              mesh.slaves.first.copyWith(
                backhaul: BackhaulInfo(linkType: 'Wi-Fi', signalStrength: rssi),
              ),
            ]),
          );
      final devices = SwitchableDevicesDataNotifier(at(-79));
      await pumpDashboardPage(tester, size: desktop, extraOverrides: [
        devicesDataProvider.overrideWith(() => devices),
      ]);
      await switchToLive(tester);
      NodeState meshNodeState() => mapOf(tester)
          .topology!
          .nodes
          .firstWhere((n) => n.styleSlot == TopologySlots.slave)
          .status;
      expect(meshNodeState(), NodeState.alert, reason: 'the premise');

      devices.replace(at(-77));
      await settleIgnoringAnimations(tester);
      expect(meshNodeState(), NodeState.alert,
          reason: 'held, where the reading alone would read it as fine');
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

  // Below a desktop, entering Live moves the grid to the desktop breakpoint,
  // which a desktop never sees: the column is read from there (decided
  // 2026-12-18). Coming back has to find the narrower grid as it was, every
  // breakpoint's arrangement included (#2145 criterion 2).
  group('back to the grid below a desktop', () {
    for (final (name, size) in [('phone', phone), ('tablet', tablet)]) {
      testLive('on a $name, every card is where it was', (tester) async {
        final container = await pumpDashboardPage(tester, size: size);
        final controller = container.read(uspSliverDashboardControllerProvider);
        final notifier =
            container.read(uspSliverDashboardControllerProvider.notifier);
        final before = controller.exportLayout();
        final beforeAll = notifier.exportAllBreakpoints();
        final gridSlots = controller.slotCount.value;
        expect(gridSlots, lessThan(UspLayoutEnvelope.desktopSlotCount),
            reason: 'premise: the $name grid is narrower than the desktop\'s');

        await setLive(tester, container);
        expect(controller.slotCount.value, UspLayoutEnvelope.desktopSlotCount,
            reason: 'premise: Live reads the desktop grid');
        await container
            .read(uspLayoutPreferencesProvider.notifier)
            .setStyle(DashboardStyle.grid);
        await settleIgnoringAnimations(tester);

        expect(find.byType(SliverDashboard), findsOneWidget);
        expect(controller.slotCount.value, gridSlots,
            reason: 'the grid is back at its own width');
        expect(controller.exportLayout(), before,
            reason: 'the $name grid on screen is the one left');
        expect(notifier.exportAllBreakpoints(), beforeAll,
            reason: 'no breakpoint\'s arrangement moved');
      });
    }
  });

  // The kit decides when the map moves: what the app asks for, what the
  // platform asks for, and whether the map is on screen (ui_kit's
  // `LivingMotionScope`). These pin that the dashboard passes all three
  // through: it overrides neither the platform's setting nor a covered
  // route's ticker mode. Each first checks the map does move, so a map that
  // never moves cannot pass them.
  group('motion', () {
    testLive('the map holds still when the platform asks for less motion',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      expect(tester.binding.hasScheduledFrame, isTrue,
          reason: 'the map drifts while motion is allowed');

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await settleIgnoringAnimations(tester);

      expect(tester.binding.hasScheduledFrame, isFalse,
          reason: 'with less motion the map settles once and stays still');
      expect(find.byType(LiveDashboardPane), findsOneWidget);
    });

    // Below a desktop too, and with the panel and the sheet still doing their
    // work (#2145 criterion 9: "the column and drawers work the same").
    for (final (name, size) in [('tablet', tablet), ('phone', phone)]) {
      testLive(
          'on a $name with less motion, the map holds still and a pick '
          'still opens its details', (tester) async {
        final container = await pumpDashboardPage(tester, size: size);
        await setLive(tester, container);
        expect(tester.binding.hasScheduledFrame, isTrue,
            reason: 'the map drifts while motion is allowed');

        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
        await settleIgnoringAnimations(tester);
        expect(tester.binding.hasScheduledFrame, isFalse,
            reason: 'with less motion the map settles once and stays still');

        await openMasterDetails(tester);
        expect(pickedOn(tester), isNotNull);
        expect(inPane(itemDetails), findsOneWidget,
            reason: 'the $name\'s panel opens on the pick\'s details');
        await tester.tap(find.bySemanticsIdentifier('dashboard-live-back'));
        await settleIgnoringAnimations(tester);
        expect(pickedOn(tester), isNull);
        expect(inPane(itemDetails), findsNothing,
            reason: 'and back returns to the cards');
      });
    }

    testLive('a page over the dashboard stops the map until it closes',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      expect(tester.binding.hasScheduledFrame, isTrue,
          reason: 'the map drifts while it is on screen');

      // How the app opens a page from the dashboard: a route over it.
      final navigator =
          Navigator.of(tester.element(find.byType(LiveDashboardMap)));
      unawaited(navigator
          .push(MaterialPageRoute<void>(builder: (_) => const Scaffold())));
      await settleIgnoringAnimations(tester);
      expect(tester.binding.hasScheduledFrame, isFalse,
          reason: 'nothing is drawn on the map while it is not on screen');

      navigator.pop();
      await settleIgnoringAnimations(tester);
      expect(tester.binding.hasScheduledFrame, isTrue,
          reason: 'back on screen, the map moves again');
    });
  });

  // #2153: the user finds things on the map. A search marks what it matches
  // through the map's highlight, and a single result is picked; while the
  // search is empty, the device list's own filter marks what it keeps.
  group('search and filter', () {
    Finder search() => find.bySemanticsIdentifier('dashboard-live-search');
    Set<String> marked(WidgetTester tester) =>
        mapOf(tester).controller!.highlighted;
    String? picked(WidgetTester tester) => mapOf(tester).controller!.selected;

    /// The map's items for the fixture's devices ending in [suffixes]: wired
    /// are 01 and 05, offline is 06.
    Set<String> itemsOf(WidgetTester tester, List<String> suffixes) => {
          for (final node in mapOf(tester).topology!.nodes)
            if (suffixes.any((s) =>
                (node.metadata?['mac'] as String?)?.toUpperCase() ==
                'AA:BB:CC:DD:EE:$s'))
              node.id,
        };

    GraphNode deviceNode(WidgetTester tester, String suffix) =>
        mapOf(tester).topology!.nodes.firstWhere((n) =>
            (n.metadata?['mac'] as String?)?.toUpperCase() ==
            'AA:BB:CC:DD:EE:$suffix');

    /// The [index]th result listed, found by the key its item gives it
    /// (constitution Article XVI §16.3), not by its place.
    Finder resultAt(WidgetTester tester, int index) {
      final entry = tester
          .widget<LiveSearchResults>(find.byType(LiveSearchResults))
          .results[index];
      return find.bySemanticsIdentifier('dashboard-live-result-${entry.key}');
    }

    /// The map's id of the item the [index]th result names.
    String idOfResult(WidgetTester tester, int index) {
      final key = tester
          .widget<LiveSearchResults>(find.byType(LiveSearchResults))
          .results[index]
          .key;
      return mapOf(tester)
          .topology!
          .nodes
          .firstWhere(
              (n) => topologyNodeIdentifierKey(n.identifier, n.id) == key)
          .id;
    }

    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(search(), text);
      await settleIgnoringAnimations(tester);
    }

    String subnetOf(WidgetTester tester) {
      final ip = aDevice(tester).metadata!['ip'] as String;
      return ip.substring(0, ip.lastIndexOf('.'));
    }

    testLive('typing marks what matches on the map', (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final topology = mapOf(tester).topology!;
      // A query several items match: the subnet the devices share.
      final subnet = subnetOf(tester);
      final matches = TopologySearch.match(topology, subnet);
      expect(matches.length, greaterThan(1), reason: 'the premise');

      await type(tester, subnet);

      expect(marked(tester), matches);
      expect(picked(tester), isNull,
          reason: 'several match, so none is picked');
      expect(
          tester
              .widget<LiveSearchResults>(find.byType(LiveSearchResults))
              .results
              .length,
          matches.length);
      for (var i = 0; i < matches.length; i++) {
        expect(resultAt(tester, i), findsOneWidget,
            reason: 'each row has a key of its own');
      }

      await tester.tap(resultAt(tester, 0));
      await settleIgnoringAnimations(tester);
      expect(matches, contains(picked(tester)),
          reason: 'a result tapped is picked on the map');
    });

    testLive('a query only one item matches picks it', (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final device = aDevice(tester);
      expect(TopologySearch.match(mapOf(tester).topology!, device.name),
          {device.id},
          reason: 'the premise');

      await type(tester, device.name);

      expect(picked(tester), device.id);
      expect(inPane(find.byType(UspDeviceDetailBody)), findsOneWidget);
    });

    testLive('Enter picks the first of several', (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final subnet = subnetOf(tester);
      await type(tester, subnet);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settleIgnoringAnimations(tester);

      final topology = mapOf(tester).topology!;
      expect(
          picked(tester),
          TopologySearch.targetAmong(
              topology, TopologySearch.match(topology, subnet)));
    });

    testLive('the device list\'s filter marks the map as Live opens',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      container
          .read(deviceFilterConfigProvider.notifier)
          .setConnections({ConnectionType.wired});

      await switchToLive(tester);

      expect(itemsOf(tester, ['01', '05']), hasLength(2),
          reason: 'the premise: both wired devices are on the map');
      expect(marked(tester), itemsOf(tester, ['01', '05']));
    });

    testLive(
        'the filter opened from the panel marks the map, and unset clears it',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      expect(find.byType(LiveFilterPopup), findsNothing);

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-filter'));
      await settleIgnoringAnimations(tester);
      expect(find.byType(LiveFilterPopup), findsOneWidget);

      await tester
          .tap(find.bySemanticsIdentifier('device-filter-status-offline'));
      await settleIgnoringAnimations(tester);
      expect(container.read(deviceFilterConfigProvider).status,
          DeviceStatusFilter.offline,
          reason: 'the popup sets the device list\'s own filter');
      expect(itemsOf(tester, ['06']), hasLength(1), reason: 'the premise');
      expect(marked(tester), itemsOf(tester, ['06']));
      expect(find.byKey(const ValueKey('dashboard-live-filter-count')),
          findsOneWidget,
          reason: 'the button says a dimension is set');

      await tester.tap(find.bySemanticsIdentifier('device-filter-status-all'));
      await settleIgnoringAnimations(tester);
      expect(marked(tester), isEmpty);
      expect(find.byKey(const ValueKey('dashboard-live-filter-count')),
          findsNothing);
    });

    // Every chip in the popup is on Live's interaction path, so each has a
    // hook of its own (constitution Article XVI §16.2); a per-value chip's
    // key is its value's, not its place (§16.3).
    testLive('every chip in the filter popup has an identifier',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      await tester.tap(find.bySemanticsIdentifier('dashboard-live-filter'));
      await settleIgnoringAnimations(tester);
      final options = container.read(deviceFilterOptionsProvider);

      final ids = [
        for (final status in DeviceStatusFilter.values)
          'device-filter-status-${status.name}',
        'device-filter-connection-wifi',
        'device-filter-connection-wired',
        for (final node in options.nodes)
          'device-filter-node-${ruleIdentifierKey(node.id, null)}',
        for (final category in DeviceCategory.values)
          'device-filter-category-${category.name}',
        'device-filter-mac-private',
        'device-filter-mac-public',
        for (final level in ['excellent', 'good', 'fair', 'poor'])
          'device-filter-signal-$level',
        if (options.hasUnknownSignalDevices) 'device-filter-signal-unknown',
        for (final ssid in options.ssids)
          'device-filter-ssid-${ruleIdentifierKey(ssid, null)}',
        for (final band in options.bands)
          'device-filter-band-${ruleIdentifierKey(band, null)}',
      ];
      expect(options.ssids, isNotEmpty, reason: 'the premise');
      expect(options.bands, isNotEmpty, reason: 'the premise');
      for (final id in ids) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
      }

      // Each hook is on its own chip: a tap sets that value. The band first:
      // a wired-only filter turns the Wi-Fi chips off.
      Future<void> tapChip(String id) async {
        await tester.ensureVisible(find.bySemanticsIdentifier(id));
        await settleIgnoringAnimations(tester);
        await tester.tap(find.bySemanticsIdentifier(id));
        await settleIgnoringAnimations(tester);
      }

      final band = options.bands.last;
      await tapChip('device-filter-band-${ruleIdentifierKey(band, null)}');
      expect(container.read(deviceFilterConfigProvider).bands, {band});
      await tapChip('device-filter-connection-wired');
      expect(container.read(deviceFilterConfigProvider).connections,
          {ConnectionType.wired});
    });

    testLive('a search wins over the filter, and cleared gives the map back',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      container
          .read(deviceFilterConfigProvider.notifier)
          .setConnections({ConnectionType.wired});
      await switchToLive(tester);
      final subnet = subnetOf(tester);

      await type(tester, subnet);
      expect(marked(tester),
          TopologySearch.match(mapOf(tester).topology!, subnet));

      await tester
          .tap(find.bySemanticsIdentifier('dashboard-live-search-clear'));
      await settleIgnoringAnimations(tester);
      expect(marked(tester), itemsOf(tester, ['01', '05']));
      expect(container.read(deviceFilterConfigProvider).connections,
          {ConnectionType.wired},
          reason: 'a search leaves the device list\'s filter as it was');
    });

    testLive('a pick wins over the filter, and going back returns to it',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      container
          .read(deviceFilterConfigProvider.notifier)
          .setConnections({ConnectionType.wired});
      await switchToLive(tester);

      await tapMasterNode(tester);
      expect(picked(tester), isNotNull);

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-back'));
      await settleIgnoringAnimations(tester);
      expect(picked(tester), isNull);
      expect(marked(tester), itemsOf(tester, ['01', '05']));
    });

    testLive('a result hovered is the one mark, and left gives the search back',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final subnet = subnetOf(tester);
      await type(tester, subnet);
      final matches = TopologySearch.match(mapOf(tester).topology!, subnet);
      final second = idOfResult(tester, 1);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(resultAt(tester, 1)));
      await settleIgnoringAnimations(tester);
      expect(marked(tester), {second});

      await mouse.moveTo(Offset.zero);
      await settleIgnoringAnimations(tester);
      expect(marked(tester), matches);
    });

    testLive('a result reached by keyboard is the one mark too',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      await type(tester, subnetOf(tester));
      final second = idOfResult(tester, 1);

      // The tile's own focus, as Tab gives it: the closest one above its text.
      Focus.of(tester.element(find
              .descendant(of: resultAt(tester, 1), matching: find.byType(Text))
              .first))
          .requestFocus();
      await settleIgnoringAnimations(tester);
      expect(marked(tester), {second});
    });

    testLive('a search writes what it found under each mark', (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      await type(tester, '192.168.1.10');
      final lineOf = mapOf(tester).nodeSubtitleBuilder!;

      expect(lineOf(deviceNode(tester, '02')), '192.168.1.102');
      expect(lineOf(mapOf(tester).topology!.anchorNode!), isNull,
          reason: 'the router is not a match');
    });

    testLive('a filter writes each mark\'s value under it', (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      container
          .read(deviceFilterConfigProvider.notifier)
          .setSsidNames({'HomeNetwork'});
      await switchToLive(tester);
      final lineOf = mapOf(tester).nodeSubtitleBuilder!;

      expect(lineOf(deviceNode(tester, '02')), 'HomeNetwork');
      expect(lineOf(deviceNode(tester, '01')), isNull,
          reason: 'Desktop-PC is wired, so the filter does not mark it');
    });

    testLive('nothing marked, nothing written', (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final lineOf = mapOf(tester).nodeSubtitleBuilder!;

      expect(lineOf(deviceNode(tester, '02')), isNull);
    });

    testLive('a search that no longer singles one item out lets its pick go',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final device = aDevice(tester);

      await type(tester, device.name);
      expect(picked(tester), device.id, reason: 'one match is picked');

      await type(tester, subnetOf(tester));
      expect(picked(tester), isNull, reason: 'several match now');
      expect(resultAt(tester, 0), findsOneWidget);

      await type(tester, device.name);
      await tester
          .tap(find.bySemanticsIdentifier('dashboard-live-search-clear'));
      await settleIgnoringAnimations(tester);
      expect(picked(tester), isNull,
          reason: 'nothing matches a cleared search');
    });

    testLive(
        'a hovered result picked, then backed out of, gives the search back',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final subnet = subnetOf(tester);
      await type(tester, subnet);
      final matches = TopologySearch.match(mapOf(tester).topology!, subnet);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(resultAt(tester, 1)));
      await settleIgnoringAnimations(tester);
      await tester.tap(resultAt(tester, 1));
      await settleIgnoringAnimations(tester);
      await mouse.moveTo(Offset.zero);
      await settleIgnoringAnimations(tester);

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-back'));
      await settleIgnoringAnimations(tester);
      expect(marked(tester), matches);
    });

    testLive('the popup\'s header counts the status and clears it too',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      await tester.tap(find.bySemanticsIdentifier('dashboard-live-filter'));
      await settleIgnoringAnimations(tester);
      await tester
          .tap(find.bySemanticsIdentifier('device-filter-status-online'));
      await settleIgnoringAnimations(tester);
      Finder inPopup(Finder finder) =>
          find.descendant(of: find.byType(LiveFilterPopup), matching: finder);
      expect(inPopup(find.text('1')), findsOneWidget,
          reason: 'the header counts what the button counts');

      await tester.tap(inPopup(find.text('Clear')));
      await settleIgnoringAnimations(tester);
      expect(container.read(deviceFilterConfigProvider).status,
          DeviceStatusFilter.all);
      expect(marked(tester), isEmpty);
    });

    testLive('another item picked opens afresh, not in the last one\'s state',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final devices = mapOf(tester)
          .topology!
          .nodes
          .where(
              (n) => n.identifier?.startsWith('topology-node-client-') ?? false)
          .toList();

      await tester.tap(find.bySemanticsIdentifier(devices[0].identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);
      final first = tester.state(find.byType(UspDeviceDetailBody));
      await tester.tap(find.bySemanticsIdentifier(devices[1].identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);
      expect(picked(tester), devices[1].id, reason: 'the premise');

      expect(
          tester.state(find.byType(UspDeviceDetailBody)), isNot(same(first)));
    });

    // The search and the filter are on the map, at every width: nothing has
    // to be opened to search, and what lights the map is in sight beside it
    // (Austin, 2026-12-23). The panel keeps the header, the cards and a pick.
    Rect rectOf(WidgetTester tester, Finder finder) => tester.getRect(finder);
    bool within(Rect inner, Rect outer) =>
        inner.left >= outer.left - 0.5 &&
        inner.right <= outer.right + 0.5 &&
        inner.top >= outer.top - 0.5 &&
        inner.bottom <= outer.bottom + 0.5;

    for (final (name, size) in [
      ('desktop', desktop),
      ('tablet', tablet),
      ('phone', phone),
    ]) {
      testLive('on a $name the search and the filter are on the map',
          (tester) async {
        final container = await pumpDashboardPage(tester, size: size);
        await setLive(tester, container);

        expect(search(), findsOneWidget, reason: 'nothing to open first');
        expect(inPane(find.byType(LiveSearchBar)), findsNothing);
        final map = rectOf(tester, find.byType(LiveDashboardMap));
        expect(within(rectOf(tester, search()), map), isTrue,
            reason: 'over the map');
        expect(
            within(
                rectOf(tester,
                    find.bySemanticsIdentifier('dashboard-live-filter')),
                map),
            isTrue);
        expect(find.bySemanticsIdentifier('dashboard-live-open-search'),
            findsNothing,
            reason: 'no button opens a search that is already there');
      });
    }

    // Over the map the field is filled, so the map's items do not show
    // through it as though drawn on it.
    testLive('the search field is filled over the map', (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);

      final field = tester.widget<AppTextField>(find.descendant(
          of: find.byType(LiveSearchBar), matching: find.byType(AppTextField)));
      expect(
          field.fillColor,
          Theme.of(tester.element(find.byType(LiveSearchBar)))
              .colorScheme
              .surface);
    });

    testLive('several results are listed under the search, on the map',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);

      await type(tester, subnetOf(tester));

      final results = find.byType(LiveSearchResults);
      expect(results, findsOneWidget);
      expect(inPane(results), findsNothing, reason: 'not in the column');
      final list = rectOf(tester, results);
      final bar = rectOf(tester, find.byType(LiveSearchBar));
      expect(list.top, greaterThanOrEqualTo(bar.bottom),
          reason: 'below the search');
      expect(list.left, closeTo(bar.left, 0.5));
      expect(
          within(list, rectOf(tester, find.byType(LiveDashboardMap))), isTrue);
    });

    testLive('a result picked closes the list, and typing brings it back',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final subnet = subnetOf(tester);
      await type(tester, subnet);

      await tester.tap(resultAt(tester, 0));
      await settleIgnoringAnimations(tester);
      expect(picked(tester), isNotNull, reason: 'the premise');
      expect(find.byType(LiveSearchResults), findsNothing,
          reason: 'the pick is in the column; the map is in sight again');
      expect(inPane(itemDetails), findsOneWidget);

      await type(tester, subnet.substring(0, subnet.length - 1));
      expect(find.byType(LiveSearchResults), findsOneWidget,
          reason: 'a new search lists what it finds');
      expect(picked(tester), isNull, reason: 'and the list replaces the pick');
      expect(inPane(itemDetails), findsNothing);
    });

    // At every width (#2153 criterion 2): the back is in the column's top
    // row on a desktop, in the panel's on a tablet, and leads the sheet's
    // handle row on a phone.
    for (final (name, size) in [
      ('desktop', desktop),
      ('tablet', tablet),
      ('phone', phone),
    ]) {
      testLive('on a $name, back from a picked result lists the results again',
          (tester) async {
        final container = await pumpDashboardPage(tester, size: size);
        await setLive(tester, container);
        await type(tester, subnetOf(tester));
        final first = idOfResult(tester, 0);
        await tester.tap(resultAt(tester, 0));
        await settleIgnoringAnimations(tester);
        expect(picked(tester), first, reason: 'the premise: it is picked');
        expect(find.byType(LiveSearchResults), findsNothing,
            reason: 'the premise: the pick closed the list');
        expect(inPane(itemDetails), findsOneWidget,
            reason: 'a result Live picks opens its details at once');

        await tester.tap(find.bySemanticsIdentifier('dashboard-live-back'));
        await settleIgnoringAnimations(tester);

        expect(picked(tester), isNull);
        expect(find.byType(LiveSearchResults), findsOneWidget);
      });
    }

    // On a tablet narrow enough that the search at its widest would reach
    // under the panel: 12 + 360 + 400 > 700.
    testLive('on a tablet the panel leaves the search in sight',
        (tester) async {
      final container =
          await pumpDashboardPage(tester, size: const Size(700, 1000));
      await setLive(tester, container);
      await tester.tap(find.bySemanticsIdentifier('dashboard-live-open-cards'));
      await settleIgnoringAnimations(tester);

      final panel = rectOf(tester, find.byType(AppSideSheet));
      expect(rectOf(tester, search()).right, lessThanOrEqualTo(panel.left),
          reason: 'beside the panel, not under it');
      expect(
          rectOf(tester, find.bySemanticsIdentifier('dashboard-live-filter'))
              .right,
          lessThanOrEqualTo(panel.left));

      // And the results the search lists (#2153: "The list stays clear of the
      // tablet's panel").
      await type(tester, subnetOf(tester));
      expect(find.byType(AppSideSheet), findsOneWidget,
          reason: 'the premise: the panel is still up');
      expect(rectOf(tester, find.byType(LiveSearchResults)).right,
          lessThanOrEqualTo(panel.left),
          reason: 'beside the panel, not under it');
    });

    testLive('on a phone the results stop above the sheet', (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      await raiseSheet(tester);
      await settleIgnoringAnimations(tester);

      await type(tester, subnetOf(tester));

      final sheetTop = phone.height - mapOf(tester).framingInsets.bottom;
      expect(rectOf(tester, find.byType(LiveSearchResults)).bottom,
          lessThanOrEqualTo(sheetTop));
    });

    // The map's search button counted the filter and the search while the
    // panel that held them was shut. Both are on the map now, the filter's
    // count on its button.
    // The cards button is the map's, not the search's: at its far end,
    // level with the search bar (Austin, 2026-12-23).
    for (final (name, size) in [('tablet', tablet)]) {
      testLive('on a $name the cards button is at the map\'s far end',
          (tester) async {
        final container = await pumpDashboardPage(tester, size: size);
        await setLive(tester, container);

        final cards = rectOf(
            tester, find.bySemanticsIdentifier('dashboard-live-open-cards'));
        final map = rectOf(tester, find.byType(LiveDashboardMap));
        final bar = rectOf(tester, find.byType(LiveSearchBar));
        expect(cards.right, closeTo(map.right - AppSpacing.md, 0.5));
        expect(cards.center.dy, closeTo(bar.center.dy, 0.5),
            reason: 'level with the search bar');
        expect(bar.right, lessThan(cards.left), reason: 'clear of the search');
      });
    }

    testLive('on a tablet the filter\'s count is on the map', (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);

      container
          .read(deviceFilterConfigProvider.notifier)
          .setConnections({ConnectionType.wired});
      await settleIgnoringAnimations(tester);

      final badge = find.byKey(const ValueKey('dashboard-live-filter-count'));
      expect(badge, findsOneWidget);
      expect(inPane(badge), findsNothing);
      expect(
          find.descendant(of: badge, matching: find.text('1')), findsOneWidget);
    });
  });

  // Live's frame around the grid's cards (Austin, 2026-12-31): each card's
  // title and summary in one row, its body under it while open. The cards
  // themselves are the grid's, drawn through DashboardCardFrameScope.
  group('cards in Live\'s frame', () {
    Finder row(String id) =>
        find.bySemanticsIdentifier('dashboard-live-card-$id');
    Finder body(String id) => find.byKey(ValueKey('live-card-body-$id'));
    Finder inCard(String id, Finder finder) => find.descendant(
        of: find.byKey(ValueKey('live-card-$id')), matching: finder);

    /// Scrolls the column by its position until [finder] is built.
    Future<void> reach(WidgetTester tester, Finder finder) async {
      final list = tester
          .state<ScrollableState>(inPane(find.byType(Scrollable)).first)
          .position;
      while (finder.evaluate().isEmpty && list.pixels < list.maxScrollExtent) {
        list.jumpTo(math.min(list.pixels + 200, list.maxScrollExtent));
        await tester.pump();
      }
      await tester.ensureVisible(finder);
      await tester.pump();
    }

    testLive('the first card is open, and every other is its title and summary',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);

      expect(body(liveCardIds.first), findsOneWidget);
      await reach(tester, row('wifi_networks'));
      expect(body('wifi_networks'), findsNothing);
      expect(inCard('wifi_networks', find.byType(NetworkRow)), findsNothing);
      expect(
          inCard('wifi_networks', find.text('WiFi Networks')), findsOneWidget);
      expect(inCard('wifi_networks', find.text('HomeNetwork')), findsOneWidget,
          reason: 'its summary: the main network\'s name');
    });

    testLive(
        'a card\'s own action is on a line of its own under the row, and '
        'only while the card is open', (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);

      final action =
          find.byKey(const ValueKey('live-card-action-network_status'));
      final tile = inCard('network_status', find.byType(AppListTile));
      expect(action, findsOneWidget);
      expect(tester.getTopLeft(action).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(tile).dy),
          reason: 'in the row it cut the title short');
      expect(find.byKey(const ValueKey('live-card-action-traffic_analysis')),
          findsNothing,
          reason: 'shut, the card has its title and summary only');
    });

    testLive('a shut row is its tile, with nothing padded around it',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);

      final card =
          tester.getSize(inCard('network_health', find.byType(AppCard)));
      final tile =
          tester.getSize(inCard('network_health', find.byType(AppListTile)));
      expect(card.height - tile.height, lessThanOrEqualTo(2),
          reason: 'the card\'s border at most: its padding would add 32');
    });

    testLive(
        'a card still loading is a row like the shut ones, not the grid\'s '
        'placeholder box', (tester) async {
      await pumpDashboardPage(tester,
          size: desktop,
          extraOverrides: [wanDataProvider.overrideWith(LoadingWan.new)]);
      await switchToLive(tester);

      final loading =
          find.byKey(const ValueKey('live-card-loading-network_status'));
      expect(loading, findsOneWidget);
      expect(body('network_status'), findsNothing,
          reason: 'open, but nothing to show yet');
      expect(inCard('network_status', find.byType(AppCard)), findsOneWidget,
          reason: 'the row\'s card, and no placeholder box inside it');
      expect(
          tester.getSize(loading).height,
          lessThanOrEqualTo(tester
              .getSize(inCard('network_health', find.byType(AppCard)))
              .height),
          reason: 'no taller than the shut row under it');
    });

    testLive('a tap on a card\'s row opens it, and another shuts it',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      await reach(tester, row('wifi_networks'));

      await tester.tap(row('wifi_networks'));
      await settleIgnoringAnimations(tester);
      expect(inCard('wifi_networks', find.byType(NetworkRow)), findsWidgets);

      await tester.tap(row('wifi_networks'));
      await settleIgnoringAnimations(tester);
      expect(inCard('wifi_networks', find.byType(NetworkRow)), findsNothing);
    });

    testLive('a card stays as it was left when the column becomes a panel',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      await reach(tester, row('wifi_networks'));
      await tester.tap(row('wifi_networks'));
      await settleIgnoringAnimations(tester);

      await resizeTo(tester, tablet);
      await tester.tap(find.bySemanticsIdentifier('dashboard-live-open-cards'));
      await settleIgnoringAnimations(tester);
      await reach(tester, body('wifi_networks'));

      expect(body('wifi_networks'), findsOneWidget);
    });

    testLive(
        'the device analytics show the last day: the trend and the '
        'activity', (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      container.read(liveOpenCardsProvider.notifier).state = {
        'device_analytics'
      };
      await settleIgnoringAnimations(tester);
      await reach(tester, body('device_analytics'));

      final card = find.byKey(const ValueKey('live-card-device_analytics'));
      Finder text(String s) =>
          find.descendant(of: card, matching: find.text(s));
      expect(text('Trend'), findsOneWidget);
      expect(text('Activity'), findsOneWidget);
      expect(text('Distribution'), findsNothing,
          reason: 'the map draws the devices\' distribution');
      expect(text('Signal'), findsNothing, reason: 'and their signal');
    });

    testLive('the way to a card\'s page is in its row', (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);

      expect(
          find.bySemanticsIdentifier(
              'dashboard-live-card-detail-network_status'),
          findsOneWidget);
      expect(
          find.bySemanticsIdentifier(
              'dashboard-live-card-detail-network_health'),
          findsNothing,
          reason: 'a card with no page has no way to one');
    });

    testLive('the grid draws its cards in their own frame', (tester) async {
      await pumpDashboardPage(tester, size: desktop);

      expect(find.byType(DashboardCardTemplate), findsWidgets);
      expect(find.bySemanticsIdentifier(RegExp(r'^dashboard-live-card-')),
          findsNothing);
    });
  });

  // What the map offers the components beside it (#2145), seen from one of
  // them: anything Live holds reaches it, and Live's own search and filter are
  // components too. The fixture's devices: 01 and 05 wired, 02 to 04 on Wi‑Fi,
  // 06 offline.
  group('LiveTopoApi', () {
    LiveTopoApi apiOf(WidgetTester tester) =>
        LiveTopoApi.maybeOf(tester.element(find.byType(LiveDashboardPane)))!;

    LiveTopoItem device(String suffix) =>
        LiveTopoItem.device('AA:BB:CC:DD:EE:$suffix');

    Set<String> marked(WidgetTester tester) =>
        mapOf(tester).controller!.highlighted;

    Set<String> itemsOf(WidgetTester tester, List<String> suffixes) => {
          for (final node in mapOf(tester).topology!.nodes)
            if (suffixes.any((s) =>
                (node.metadata?['mac'] as String?)?.toUpperCase() ==
                'AA:BB:CC:DD:EE:$s'))
              node.id,
        };

    testLive(
        'a component inside Live reaches the map, and nothing outside '
        'does', (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      expect(LiveTopoApi.maybeOf(tester.element(find.byType(Scaffold).first)),
          isNull,
          reason: 'the grid offers none');

      await switchToLive(tester);
      expect(
          LiveTopoApi.maybeOf(tester.element(find.byType(LiveDashboardPane))),
          isNotNull);
    });

    testLive('what the map draws is listed by what a component knows it by',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);

      final entries = apiOf(tester).items.value;
      expect(entries.map((e) => e.item),
          containsAll([const LiveTopoItem.router(), device('03')]));
      final phone = entries.singleWhere((e) => e.item == device('03'));
      final node = mapOf(tester)
          .topology!
          .nodes
          .singleWhere((n) => itemsOf(tester, ['03']).contains(n.id));
      expect(phone.name, node.name);
    });

    testLive(
        'a component\'s highlight lights over the filter, and the '
        'filter\'s mark comes back as it goes', (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      container
          .read(deviceFilterConfigProvider.notifier)
          .setConnections({ConnectionType.wired});
      await switchToLive(tester);
      final wired = itemsOf(tester, ['01', '05']);
      expect(marked(tester), wired, reason: 'the premise');

      final lit = apiOf(tester).highlight({device('03')});
      await settleIgnoringAnimations(tester);
      expect(marked(tester), itemsOf(tester, ['03']));

      lit.release();
      await settleIgnoringAnimations(tester);
      expect(marked(tester), wired);
    });

    testLive(
        'a search typed over a component\'s highlight shows, and the '
        'component\'s comes back as the search is cleared', (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final api = apiOf(tester);
      api.highlight({device('03')});
      await settleIgnoringAnimations(tester);

      final ip = aDevice(tester).metadata!['ip'] as String;
      final subnet = ip.substring(0, ip.lastIndexOf('.'));
      await tester.enterText(
          find.bySemanticsIdentifier('dashboard-live-search'), subnet);
      await settleIgnoringAnimations(tester);
      expect(marked(tester),
          TopologySearch.match(mapOf(tester).topology!, subnet));

      await tester.enterText(
          find.bySemanticsIdentifier('dashboard-live-search'), '');
      await settleIgnoringAnimations(tester);
      expect(marked(tester), itemsOf(tester, ['03']));
    });

    testLive('a pick is a tap\'s, and every pick is heard', (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final api = apiOf(tester);
      final heard = <LiveTopoItem?>[];
      api.picked.addListener(() => heard.add(api.picked.value));

      expect(api.pick(device('03')), isTrue);
      await settleIgnoringAnimations(tester);
      expect(pickedOn(tester), itemsOf(tester, ['03']).single);
      expect(inPane(itemDetails), findsOneWidget,
          reason: 'its details open, as a tap opens them');

      await tapMasterNode(tester);
      expect(api.picked.value, const LiveTopoItem.router(),
          reason: 'a viewer\'s tap is heard too');

      expect(api.pick(LiveTopoItem.device('00:11:22:33:44:55')), isFalse,
          reason: 'not on the map');
      api.unpick();
      await settleIgnoringAnimations(tester);
      expect(pickedOn(tester), isNull);
      expect(heard, [device('03'), const LiveTopoItem.router(), null]);
    });

    testLive(
        'once Live has gone, nothing is picked and a highlight held is '
        'inert', (tester) async {
      final container = await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final api = apiOf(tester);
      final lit = api.highlight({device('03')});
      api.pick(device('03'));
      await settleIgnoringAnimations(tester);

      await container
          .read(uspLayoutPreferencesProvider.notifier)
          .setStyle(DashboardStyle.grid);
      await settleIgnoringAnimations(tester);

      expect(find.byType(LiveDashboard), findsNothing, reason: 'the premise');
      expect(api.picked.value, isNull);
      lit.release();
      expect(api.pick(device('03')), isFalse);
      expect(tester.takeException(), isNull);
    });
  });

  // ui_kit 3.10.0 lets the app write a second line under each name and ask an
  // item for a ripple (#2145, linksys/privacyGUI-UI-kit#162, #172).
  // Block and Unblock on a Wi‑Fi device, from its menu on the map (#2180):
  // one verb whatever the filter's mode, the list the mode keeps picked for
  // the user.
  group('MAC filter', () {
    const wifiMac = 'AA:BB:CC:DD:EE:02';
    const wiredMac = 'AA:BB:CC:DD:EE:01';
    const off = MacFilterData(mode: MacFilterMode.disabled, macs: []);
    late RecordingMacFilterActions filter;

    Future<void> pumpWith(WidgetTester tester, MacFilterData inForce,
        {bool supported = true}) async {
      filter = RecordingMacFilterActions();
      await pumpDashboardPage(tester, size: desktop, extraOverrides: [
        macFilterDataProvider
            .overrideWith(() => FixedMacFilterDataNotifier(inForce)),
        macFilterActionsProvider.overrideWith(() => filter),
        deviceCapabilitiesProvider.overrideWithValue(DeviceCapabilities(
            supported ? const {DeviceCapability.wifiMacFilter} : const {})),
      ]);
      await switchToLive(tester);
    }

    GraphNode deviceWith(WidgetTester tester, String mac) =>
        mapOf(tester).topology!.nodes.firstWhere(
            (n) => (n.metadata?['mac'] as String?)?.toUpperCase() == mac);

    /// Picks the device with [mac] on the map: its actions take the top row.
    Future<void> pick(WidgetTester tester, String mac) async {
      await tester.tap(
          find.bySemanticsIdentifier(deviceWith(tester, mac).identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);
    }

    Finder macAction(String what) =>
        inPane(find.bySemanticsIdentifier('dashboard-live-mac-$what'));

    Future<void> choose(WidgetTester tester, String id) async {
      await tester.tap(find.bySemanticsIdentifier(id));
      await settleIgnoringAnimations(tester);
    }

    /// Yes to the dialog titled [title], through its own navigator: its
    /// button pops through GoRouter, which this harness does not mount.
    Future<void> confirm(WidgetTester tester, String title) async {
      Navigator.of(tester.element(find.text(title).first)).pop(true);
      await settleIgnoringAnimations(tester);
    }

    // One source for the filter (Austin, 2026-12-29): Live reads the session's
    // L1, which a page's Save brings up to date. A device unblocked on the MAC
    // Filtering page read "Blocked" on Live while it was back online, because
    // Live kept a copy of its own.
    testLive('a list a page saved reaches the map', (tester) async {
      final session = FixedMacFilterDataNotifier(
          const MacFilterData(mode: MacFilterMode.deny, macs: [wifiMac]));
      await pumpDashboardPage(tester, size: desktop, extraOverrides: [
        macFilterDataProvider.overrideWith(() => session),
        deviceCapabilitiesProvider.overrideWithValue(
            DeviceCapabilities(const {DeviceCapability.wifiMacFilter})),
      ]);
      await switchToLive(tester);
      expect(TopologyTreeLabels.isBlocked(deviceWith(tester, wifiMac)), isTrue,
          reason: 'the premise: the session lists it');

      // What the MAC Filtering page's Save leaves in the L1.
      session.push(off);
      await settleIgnoringAnimations(tester);

      expect(
          TopologyTreeLabels.isBlocked(deviceWith(tester, wifiMac)), isFalse);
    });

    // The list is not pushed, so the session's copy is read again as Live
    // opens, and again when a device it keeps off is online on Wi‑Fi: the list
    // changed where no push comes from.
    for (final (name, inForce, reads) in [
      ('as Live opens', off, 1),
      (
        'and when a device the list keeps off is online on Wi‑Fi',
        const MacFilterData(mode: MacFilterMode.deny, macs: [wifiMac]),
        2
      ),
    ]) {
      testLive('the session\'s list is read again $name', (tester) async {
        final session = FixedMacFilterDataNotifier(inForce);
        await pumpDashboardPage(tester, size: desktop, extraOverrides: [
          macFilterDataProvider.overrideWith(() => session),
          deviceCapabilitiesProvider.overrideWithValue(
              DeviceCapabilities(const {DeviceCapability.wifiMacFilter})),
        ]);
        final online = ProviderScope.containerOf(
                tester.element(find.byType(UspSliverDashboardView)))
            .read(devicesDataProvider)
            .valueOrNull!
            .clientDevices
            .firstWhere((d) => d.mac.toUpperCase() == wifiMac);
        expect(online.isActive && online.isWifi, isTrue,
            reason: 'the premise: the device is online on Wi‑Fi');
        await switchToLive(tester);

        expect(session.refreshes, reads);
      });
    }

    // Decision 2, with its rule of 2026-12-29: a blocked device is drawn as
    // the map draws an offline item, "Blocked" under its name over any mark's
    // line, and spoken as blocked.
    testLive(
        'a blocked device is drawn offline and reads Blocked, over a '
        'search\'s line', (tester) async {
      await pumpWith(tester,
          const MacFilterData(mode: MacFilterMode.deny, macs: [wifiMac]));
      final blocked = deviceWith(tester, wifiMac);
      final lineOf = mapOf(tester).nodeSubtitleBuilder!;

      expect(blocked.status, NodeState.inactive);
      expect(lineOf(blocked), 'Blocked');
      expect(mapOf(tester).semanticLabelBuilder!(blocked), endsWith('Blocked'));
      expect(lineOf(deviceWith(tester, wiredMac)), isNull,
          reason: 'a device the filter lets on has no line of its own');

      // A search that matches it by its address marks it, with a line saying
      // so on every other match; its own still reads Blocked.
      await tester.enterText(
          find.bySemanticsIdentifier('dashboard-live-search'),
          blocked.metadata!['ip'] as String);
      await settleIgnoringAnimations(tester);
      expect(mapOf(tester).controller!.highlighted, contains(blocked.id),
          reason: 'the premise: the search marks it');
      expect(mapOf(tester).nodeSubtitleBuilder!(deviceWith(tester, wifiMac)),
          'Blocked');
    });

    // Decision 4: the protection in force, with the Instant Privacy switch,
    // in the drawer of global functions since #2202 (a popup from a button on
    // the map before). Decision 5: a switch writes at once, after a
    // confirmation.
    Future<void> openProtection(WidgetTester tester) async {
      await tester
          .tap(find.bySemanticsIdentifier('dashboard-live-drawer-open'));
      await settleIgnoringAnimations(tester);
    }

    String? protectionState(WidgetTester tester) => tester
        .widget<Text>(find
            .descendant(
                of: find
                    .bySemanticsIdentifier('dashboard-live-protection-state'),
                matching: find.byType(Text))
            .first)
        .data;

    Future<void> flipInstantPrivacy(WidgetTester tester) async {
      await tester.tap(find
          .bySemanticsIdentifier('dashboard-live-protection-instant-privacy'));
      await settleIgnoringAnimations(tester);
    }

    List<String> onlineWifi(WidgetTester tester) => [
          for (final d in ProviderScope.containerOf(
                  tester.element(find.byType(LiveDashboardMap)))
              .read(devicesDataProvider)
              .valueOrNull!
              .clientDevices)
            if (d.isActive && d.isWifi) d.mac,
        ];

    for (final (name, inForce, says) in [
      ('off', off, 'Off'),
      (
        'MAC Filtering',
        const MacFilterData(mode: MacFilterMode.deny, macs: [wifiMac]),
        'MAC Filtering · Blocked: 1'
      ),
      (
        'Instant Privacy',
        const MacFilterData(
            mode: MacFilterMode.allow, macs: [wifiMac, wiredMac]),
        'Instant-Privacy · Allowed: 2'
      ),
    ]) {
      testLive(
          'the protection says what is in force, and how many: '
          '$name', (tester) async {
        await pumpWith(tester, inForce);
        await openProtection(tester);

        expect(protectionState(tester), says);
        expect(
            find.bySemanticsIdentifier(
                'dashboard-live-protection-open-mac-filter'),
            findsOneWidget);
        expect(
            find.bySemanticsIdentifier(
                'dashboard-live-protection-open-instant-privacy'),
            findsOneWidget);
      });
    }

    testLive('without the feature there is no protection', (tester) async {
      await pumpWith(tester, off, supported: false);
      await openProtection(tester);

      expect(
          find.bySemanticsIdentifier('dashboard-live-drawer'), findsOneWidget,
          reason: 'the premise: the drawer is open');
      expect(find.bySemanticsIdentifier('dashboard-live-protection-state'),
          findsNothing);
      expect(
          find.bySemanticsIdentifier(
              'dashboard-live-protection-instant-privacy'),
          findsNothing);
    });

    testLive(
        'Instant Privacy turned on confirms, then allows the Wi‑Fi devices '
        'online over MAC Filtering', (tester) async {
      await pumpWith(tester,
          const MacFilterData(mode: MacFilterMode.deny, macs: [wifiMac]));
      final online = onlineWifi(tester);
      expect(online, isNotEmpty, reason: 'the premise');
      await openProtection(tester);
      await flipInstantPrivacy(tester);

      expect(find.text('Turn on Instant-Privacy?'), findsOneWidget);
      expect(
          find.textContaining(
              'The Wi-Fi devices online now (${online.length})'),
          findsOneWidget);
      expect(find.textContaining('MAC Filtering is on now'), findsOneWidget,
          reason: 'its list is replaced, and the confirmation says so');
      expect(filter.instantPrivacy, isEmpty, reason: 'nothing before a yes');

      await confirm(tester, 'Turn on Instant-Privacy?');
      expect(filter.instantPrivacy.single.on, isTrue);
      expect(filter.instantPrivacy.single.onlineWifiMacs, online);
    });

    testLive('Instant Privacy turned off confirms first', (tester) async {
      await pumpWith(tester,
          const MacFilterData(mode: MacFilterMode.allow, macs: [wifiMac]));
      await openProtection(tester);
      await flipInstantPrivacy(tester);

      expect(find.text('Turn off Instant-Privacy?'), findsOneWidget);
      await confirm(tester, 'Turn off Instant-Privacy?');
      expect(filter.instantPrivacy.single.on, isFalse);
    });

    testLive('a switch declined writes nothing', (tester) async {
      await pumpWith(tester, off);
      await openProtection(tester);
      await flipInstantPrivacy(tester);

      Navigator.of(tester.element(find.text('Turn on Instant-Privacy?').first))
          .pop(false);
      await settleIgnoringAnimations(tester);
      expect(filter.instantPrivacy, isEmpty);
    });

    testLive('a picked Wi‑Fi device offers Block, and a wired one nothing',
        (tester) async {
      await pumpWith(tester, off);

      await pick(tester, wiredMac);
      expect(macAction('block'), findsNothing,
          reason: 'the filter never keeps a wire off');
      await pick(tester, wifiMac);
      expect(macAction('block'), findsOneWidget);
    });

    testLive('Block confirms first, saying MAC Filtering comes on, then blocks',
        (tester) async {
      await pumpWith(tester, off);
      final name = deviceWith(tester, wifiMac).name;
      await pick(tester, wifiMac);

      await choose(tester, 'dashboard-live-mac-block');
      expect(find.text('Block $name?'), findsOneWidget);
      expect(
          find.textContaining('This turns MAC Filtering on.'), findsOneWidget);
      expect(filter.applied, isEmpty, reason: 'nothing before the yes');

      await confirm(tester, 'Block $name?');
      expect(filter.applied, [(wifiMac, MacFilterBlockAction.block)]);
      expect(find.text('$name is blocked'), findsOneWidget);
    });

    testLive('a blocked device offers Unblock, the last one turning it off',
        (tester) async {
      await pumpWith(tester,
          const MacFilterData(mode: MacFilterMode.deny, macs: [wifiMac]));
      final name = deviceWith(tester, wifiMac).name;
      await pick(tester, wifiMac);

      await choose(tester, 'dashboard-live-mac-unblock');
      expect(
          find.textContaining('this turns MAC Filtering off'), findsOneWidget);
      await confirm(tester, 'Unblock $name?');
      expect(filter.applied, [(wifiMac, MacFilterBlockAction.unblock)]);
    });

    testLive(
        'Instant Privacy\'s last allowed device warns that every Wi‑Fi '
        'device is cut off', (tester) async {
      await pumpWith(tester,
          const MacFilterData(mode: MacFilterMode.allow, macs: [wifiMac]));
      final name = deviceWith(tester, wifiMac).name;
      await pick(tester, wifiMac);

      await choose(tester, 'dashboard-live-mac-block');
      expect(find.textContaining('$name is the last device'), findsOneWidget);
    });

    testLive('a full list offers no Block, and says why', (tester) async {
      await pumpWith(
          tester,
          MacFilterData(mode: MacFilterMode.deny, macs: [
            for (var i = 0; i < 64; i++)
              'AA:BB:CC:00:00:${i.toRadixString(16).padLeft(2, '0').toUpperCase()}',
          ]));
      await pick(tester, wifiMac);

      expect(macAction('block'), findsNothing);
      expect(macAction('full'), findsOneWidget);
      expect(find.text('List full (64)'), findsNothing, reason: 'the premise');

      // Disabled, it still names itself under the pointer (ui_kit 3.10.11).
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(macAction('full')));
      await settleIgnoringAnimations(tester);

      expect(find.text('List full (64)'), findsOneWidget,
          reason: 'the disabled action says why');
    });

    testLive('without the feature, no device offers Block', (tester) async {
      await pumpWith(tester, off, supported: false);

      await pick(tester, wifiMac);
      expect(macAction('block'), findsNothing);
    });
  });

  group('names and ripples', () {
    GraphNode deviceEndingIn(WidgetTester tester, String suffix) =>
        mapOf(tester).topology!.nodes.firstWhere((n) =>
            (n.metadata?['mac'] as String?)?.toUpperCase() ==
            'AA:BB:CC:DD:EE:$suffix');

    testLive('Live draws its lines at least 90 px long', (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);

      expect(mapOf(tester).livingConfig?.minEdgeLength, 90);
    });

    testLive('the router ripples green while the Internet is up',
        (tester) async {
      await pumpDashboardPage(tester,
          size: desktop,
          extraOverrides: [wanIsUpProvider.overrideWithValue(true)]);
      await switchToLive(tester);
      final map = mapOf(tester);

      expect(map.nodeRippleBuilder!(map.topology!.anchorNode!)!.tone,
          TopologyRippleTone.success);
      expect(map.nodeRippleBuilder!(deviceEndingIn(tester, '02')), isNull,
          reason: 'a device takes the signal, it does not send one');
    });

    testLive('the router is graded by its stations\' median signal',
        (tester) async {
      // Every station of the router's at -75 dBm: fair, which the app's one
      // grading tones red.
      final fair = DevicesData(
        meshNetwork: testMeshNetwork.copyWith(
          master: testMeshNetwork.master.copyWith(connectedClients: [
            for (final c in testMeshNetwork.master.connectedClients)
              c.isWifi
                  ? c.copyWith(
                      wifi:
                          WifiConnectionInfo(signalStrength: -75, band: c.band))
                  : c,
          ]),
        ),
      );
      await pumpDashboardPage(tester, size: desktop, extraOverrides: [
        wanIsUpProvider.overrideWithValue(true),
        devicesDataProvider
            .overrideWith(() => SwitchableDevicesDataNotifier(fair)),
      ]);
      await switchToLive(tester);
      final map = mapOf(tester);

      expect(map.nodeRippleBuilder!(map.topology!.anchorNode!)!.tone,
          TopologyRippleTone.danger);
    });

    testLive('and red when it is down', (tester) async {
      await pumpDashboardPage(tester,
          size: desktop,
          extraOverrides: [wanIsUpProvider.overrideWithValue(false)]);
      await switchToLive(tester);
      final map = mapOf(tester);

      expect(map.nodeRippleBuilder!(map.topology!.anchorNode!)!.tone,
          TopologyRippleTone.danger);
    });
  });

  // Decided 2026-12-21 (#2152): a picked item's panel shows everything its own
  // page shows, from the page's own body, so the map stays in view and there
  // is no link away from it. A step to another item is a pick on the map.
  group('picked item', () {
    testLive('the router shows its whole detail, with no link away',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);

      await tapMasterNode(tester);

      expect(inPane(find.byType(UspNodeDetailBody)), findsOneWidget);
      expect(find.bySemanticsIdentifier(kTopologyNodeDetailButtonIdentifier),
          findsNothing);
      expect(
          find.bySemanticsIdentifier('node-detail-tab-devices'), findsOneWidget,
          reason: 'the panel is narrow on a desktop too, so the node has tabs');
    });

    testLive('a device shows its whole detail, and its node is a pick away',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final device = aDevice(tester);
      final parent = mapOf(tester).topology!.parentOf(device.id)!;

      await tester.tap(find.bySemanticsIdentifier(device.identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);
      expect(inPane(find.byType(UspDeviceDetailBody)), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-parent'));
      await settleIgnoringAnimations(tester);

      expect(mapOf(tester).controller!.selected, parent.id);
      expect(inPane(find.byType(UspNodeDetailBody)), findsOneWidget);
    });

    testLive('a device in a node\'s devices tab is picked on the map',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      await tapMasterNode(tester);

      await tester.tap(find.bySemanticsIdentifier('node-detail-tab-devices'));
      await settleIgnoringAnimations(tester);
      await tester.tap(inPane(find.byType(UspDeviceListTile)).first);
      await settleIgnoringAnimations(tester);

      expect(mapOf(tester).controller!.selected, startsWith('client-'),
          reason: 'the device is picked on the map, not opened on a page');
      expect(inPane(find.byType(UspDeviceDetailBody)), findsOneWidget);
    });
  });

  // Decided 2026-12-21: in Live the dashboard's header — its title, print,
  // refresh and the switch back to the grid — is the panel's, at every width,
  // so the map has the page's whole height.
  group('header', () {
    // Over the cards; a pick's actions take its place while the pick lasts
    // (Austin, 2026-12-29), the cards and what they act on being out of view.
    testLive(
        'on a desktop it heads the column; a pick\'s actions take its place',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      final inColumn = find.descendant(
        of: find.byType(AppSideSheet),
        matching: find.byType(DashboardHeaderBar),
      );
      expect(find.byType(DashboardHeaderBar), findsOneWidget);
      expect(inColumn, findsOneWidget);

      await tapMasterNode(tester);
      expect(itemDetails, findsOneWidget);
      expect(inColumn, findsNothing);
      expect(inPane(find.bySemanticsIdentifier('dashboard-live-action-reboot')),
          findsOneWidget);
    });

    testLive('on a tablet it is in the drawer, and the grid switch closes it',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);
      expect(find.byType(DashboardHeaderBar), findsNothing,
          reason: 'the map has the page to itself');

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-open-cards'));
      await settleIgnoringAnimations(tester);
      expect(inPane(find.byType(DashboardHeaderBar)), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('dashboard-style-grid'));
      await settleIgnoringAnimations(tester);
      expect(find.byType(SliverDashboard), findsOneWidget);
      expect(find.byType(LiveDashboardPane), findsNothing,
          reason: 'the drawer goes with Live');
    });

    // Live drops the page's title: the navigation names the page, and the map
    // is it. What stays is the dashboard's actions, at the top of what holds
    // the cards (Austin, 2026-12-23). The grid keeps its title.
    Rect rectOfId(WidgetTester tester, String id) =>
        tester.getRect(find.bySemanticsIdentifier(id));
    final title = find.text('Dashboard');

    testLive('the grid keeps its title', (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      expect(title, findsOneWidget, reason: 'the premise: the en title');
    });

    testLive(
        'on a desktop the column opens on its actions, untitled, at the end',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);

      expect(title, findsNothing);
      final column = tester.getRect(find.byType(AppSideSheet));
      for (final id in [
        'dashboard-print',
        'dashboard-refresh',
        'dashboard-style-grid'
      ]) {
        expect(inPane(find.bySemanticsIdentifier(id)), findsOneWidget,
            reason: id);
      }
      expect(rectOfId(tester, 'dashboard-style-grid').right,
          closeTo(column.right - AppSpacing.lg, 1),
          reason: 'at the column\'s end');
    });

    testLive(
        'on a tablet the panel opens on its actions, and its close at the end',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);
      await tester.tap(find.bySemanticsIdentifier('dashboard-live-open-cards'));
      await settleIgnoringAnimations(tester);

      expect(title, findsNothing);
      final panel = tester.getRect(find.byType(AppSideSheet));
      expect(rectOfId(tester, 'dashboard-print').left,
          closeTo(panel.left + AppSpacing.lg, 1),
          reason: 'the actions at the panel\'s start');
      expect(rectOfId(tester, 'dashboard-live-close-panel').right,
          closeTo(panel.right - AppSpacing.lg, 1),
          reason: 'its close at the end');
    });

    // A pick's way back leads the actions' row rather than taking a row of its
    // own over the details (Austin, 2026-12-23).
    testLive('on a desktop a pick\'s back leads the actions\' row',
        (tester) async {
      await pumpDashboardPage(tester, size: desktop);
      await switchToLive(tester);
      expect(inPane(find.bySemanticsIdentifier('dashboard-live-back')),
          findsNothing,
          reason: 'nothing picked, nothing to go back from');

      await tapMasterNode(tester);

      final column = tester.getRect(find.byType(AppSideSheet));
      final back = rectOfId(tester, 'dashboard-live-back');
      expect(back.left, closeTo(column.left + AppSpacing.lg, 1));
      expect(
          back.center.dy,
          closeTo(
              rectOfId(tester, 'dashboard-live-action-reboot').center.dy, 0.5),
          reason: 'in the actions\' row');
    });

    testLive('on a tablet a pick\'s back leads the panel\'s row',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);

      await openMasterDetails(tester);

      final panel = tester.getRect(find.byType(AppSideSheet));
      final back = rectOfId(tester, 'dashboard-live-back');
      final reboot = rectOfId(tester, 'dashboard-live-action-reboot');
      expect(back.left, closeTo(panel.left + AppSpacing.lg, 1));
      expect(reboot.left, greaterThan(back.right),
          reason: 'the pick\'s actions follow');
      expect(back.center.dy, closeTo(reboot.center.dy, 0.5));
      expect(rectOfId(tester, 'dashboard-live-close-panel').right,
          closeTo(panel.right - AppSpacing.lg, 1));
    });

    testLive('on a phone the sheet opens on its actions, untitled',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      await raiseSheet(tester);
      await settleIgnoringAnimations(tester);

      expect(title, findsNothing);
    });

    testLive('on a phone it is in the sheet', (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);

      // The sheet is there from the start, its handle alone at rest, and the
      // header is in the handle's row: in reach at rest, out of the content.
      expect(
          find.descendant(
              of: find.byType(AppPersistentBottomSheet),
              matching: find.byType(DashboardHeaderBar)),
          findsOneWidget);
      expect(inPane(find.byType(DashboardHeaderBar)), findsNothing);
    });
  });

  // The shell hides its top bar as a page scrolls down. Live is not a page that
  // scrolls: its column, drawer and sheet do, and the bar stays (Austin,
  // 2026-12-21). Pumped inside the shell's own listener and a navigator of the
  // page's own, as the app nests them, so a route Live opens on the nearest
  // navigator is inside the listener, as it is in the app.
  group('top bar', () {
    Widget shell(Widget page) => BarsVisibilityScrollListener(
          child: Navigator(
            onGenerateRoute: (_) =>
                MaterialPageRoute<void>(builder: (_) => page),
          ),
        );

    testLive('scrolling the grid hides it, as on every page', (tester) async {
      final container =
          await pumpDashboardPage(tester, size: desktop, around: shell);

      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await settleIgnoringAnimations(tester);

      expect(container.read(uspBarsVisibleProvider), isFalse,
          reason: 'the control: the listener this group relies on hides it');
    });

    testLive('scrolling the column keeps it', (tester) async {
      final container =
          await pumpDashboardPage(tester, size: desktop, around: shell);
      await switchToLive(tester);

      await tester.drag(
          inPane(find.byType(Scrollable)).first, const Offset(0, -300));
      await settleIgnoringAnimations(tester);

      expect(container.read(uspBarsVisibleProvider), isTrue);
    });

    testLive('scrolling the sheet keeps it', (tester) async {
      final container =
          await pumpDashboardPage(tester, size: phone, around: shell);
      await setLive(tester, container);
      await raiseSheet(tester);
      await settleIgnoringAnimations(tester);

      await tester.drag(
          find
              .descendant(
                  of: find.byType(AppPersistentBottomSheet),
                  matching: find.byType(Scrollable))
              .first,
          const Offset(0, -300));
      await settleIgnoringAnimations(tester);

      expect(container.read(uspBarsVisibleProvider), isTrue);
    });

    // On a tablet, where Live puts nothing on the page that scrolls, so no
    // viewport of its own arriving at the top could show the bar by accident.
    testLive('Live shows a top bar the grid had hidden', (tester) async {
      final container =
          await pumpDashboardPage(tester, size: tablet, around: shell);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await settleIgnoringAnimations(tester);
      expect(container.read(uspBarsVisibleProvider), isFalse);

      expect(container.read(uspMenuController).isVisible, isFalse);

      await setLive(tester, container);

      expect(container.read(uspBarsVisibleProvider), isTrue,
          reason: 'nothing in Live would scroll it back');
      expect(container.read(uspMenuController).isVisible, isTrue,
          reason: 'and the bottom menu with it, on a phone the only way to '
              'another page');
    });
  });

  group('tablet', () {
    // A tap picks on the map and says what it picked in one line, at the
    // map's bottom; the details open from that line. So the map can be tapped
    // around without the panel taking its side each time (Austin,
    // 2026-12-24).
    testLive('a tap picks on the map and shows a summary, the panel shut',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);

      await tapMasterNode(tester);

      expect(pickedOn(tester), isNotNull, reason: 'the map has the pick');
      expect(find.byType(AppSideSheet), findsNothing);
      expect(pickSummary(), findsOneWidget);
    });

    testLive('the summary opens the panel on the pick', (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);
      await tapMasterNode(tester);

      await tester.tap(pickSummary());
      await settleIgnoringAnimations(tester);

      expect(find.byType(AppSideSheet), findsOneWidget);
      expect(inPane(itemDetails), findsOneWidget);
      expect(pickSummary(), findsNothing, reason: 'the panel shows it now');
    });

    testLive('the summary\'s close lets the pick go', (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);
      await tapMasterNode(tester);

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-pick-clear'));
      await settleIgnoringAnimations(tester);

      expect(pickedOn(tester), isNull);
      expect(pickSummary(), findsNothing);
    });

    testLive('the cards open in a 400px panel over the map\'s side',
        (tester) async {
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
      expect(sheet.displayMode, SideSheetDisplayMode.persistent,
          reason: 'no scrim: the map stays in reach beside it (Austin, '
              '2026-12-22)');
      expect(sheet.position, SideSheetPosition.right);
      expect(sheet.width, 400);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
    });

    // A pick on a tablet opens the drawer over the map's right side, and the
    // kit frames the lit path at the moment of the pick, so the path has to be
    // framed in the part of the map the drawer leaves. Telling the kit once
    // the drawer is up is too late: it does not re-frame for new insets.
    // Since a tap shows a summary and the panel opens from it, the panel comes
    // up after the pick: ui_kit 3.10.9 frames a held lock again when its
    // insets change, once they have held still for 150 ms
    // (linksys/privacyGUI-UI-kit#195).
    testLive('a path picked on a tablet is framed clear of the drawer',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);
      final device = aDevice(tester);

      await tester.tap(find.bySemanticsIdentifier(device.identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);
      await tester.tap(pickSummary());
      await settleIgnoringAnimations(tester);
      await tester.pump(const Duration(milliseconds: 300));
      await settleIgnoringAnimations(tester);

      expect(itemDetails, findsOneWidget,
          reason: 'the pick\'s summary opens the drawer on its details');
      final drawerEdge = tablet.width - kLiveCardColumnWidth;
      for (final id in [kTopologyMasterIdentifier, device.identifier!]) {
        expect(tester.getRect(find.bySemanticsIdentifier(id)).right,
            lessThanOrEqualTo(drawerEdge),
            reason: '$id is on the lit path, so it must not be under the '
                'drawer');
      }
    });

    testLive('picking a node opens the drawer on its details', (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);

      await openMasterDetails(tester);

      expect(find.byType(AppSideSheet), findsOneWidget);
      expect(itemDetails, findsOneWidget);
    });

    testLive('in the drawer, back and Escape both return to the cards',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      final firstCard = firstCardOf(container);
      await setLive(tester, container);

      await openMasterDetails(tester);
      await tester.tap(find.bySemanticsIdentifier('dashboard-live-back'));
      await settleIgnoringAnimations(tester);
      expect(itemDetails, findsNothing);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget,
          reason: 'back stays in the drawer, on the cards');

      // The panel is still open, on the cards, and the map beside it takes a
      // tap: the node opens on its details with no closing in between.
      await tapMasterNode(tester);
      expect(itemDetails, findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settleIgnoringAnimations(tester);
      expect(itemDetails, findsNothing);
      // As back does: the drawer stays, on the cards. Closing the drawer
      // would also clear the details, so the cards are what tells them apart.
      expect(find.byType(LiveDashboardPane), findsOneWidget,
          reason: 'Escape goes back to the cards; it does not close the panel');
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
    });

    // A page opened over Live while its panel is up, and the window widened
    // under it: going back finds the desktop's column, once.
    testLive('a page over the panel, then widening, comes back to one column',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);
      await tester.tap(find.bySemanticsIdentifier('dashboard-live-open-cards'));
      await settleIgnoringAnimations(tester);

      Navigator.of(tester.element(find.byType(LiveDashboardPane))).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('a page over the panel')),
        ),
      );
      await settleIgnoringAnimations(tester);

      await resizeTo(tester, desktop);
      Navigator.of(tester.element(find.text('a page over the panel'))).pop();
      await settleIgnoringAnimations(tester);

      expect(find.byType(AppSideSheet), findsOneWidget,
          reason: 'the desktop column alone; the panel belonged to the tablet');
    });

    testLive('widening to a desktop closes the drawer and keeps the pick',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);
      await openMasterDetails(tester);
      expect(find.byType(AppSideSheet), findsOneWidget);

      await resizeTo(tester, desktop);

      expect(find.byType(AppSideSheet), findsOneWidget,
          reason: 'a panel over the two panes would show the column twice');
      expect(itemDetails, findsOneWidget,
          reason: 'the column takes over what the drawer was showing');
    });

    testLive('with the panel open the map still takes a pick', (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);
      await tester.tap(find.bySemanticsIdentifier('dashboard-live-open-cards'));
      await settleIgnoringAnimations(tester);

      await tapMasterNode(tester);

      expect(itemDetails, findsOneWidget,
          reason: 'the tap reached the map, and the panel shows the pick');
    });

    testLive('the panel\'s close button shuts it and lets the pick go',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);
      await openMasterDetails(tester);
      expect(mapOf(tester).controller!.selected, isNotNull,
          reason: 'the premise');

      await tester
          .tap(find.bySemanticsIdentifier('dashboard-live-close-panel'));
      await settleIgnoringAnimations(tester);

      expect(find.byType(LiveDashboardPane), findsNothing);
      expect(mapOf(tester).controller!.selected, isNull);
      expect(mapOf(tester).framingInsets, EdgeInsets.zero);
    });

    // The map binds Escape itself, to release a lock, and takes the key
    // whatever it holds: from the map, Escape goes back from a pick; from the
    // panel, it shuts the panel.
    testLive('Escape on the map goes back from a pick, in the panel shuts it',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: tablet);
      await setLive(tester, container);
      await openMasterDetails(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settleIgnoringAnimations(tester);
      expect(itemDetails, findsNothing);
      expect(find.byType(LiveDashboardPane), findsOneWidget);

      Focus.of(tester.element(find
              .descendant(
                  of: find.bySemanticsIdentifier('dashboard-live-close-panel'),
                  matching: find.byType(Icon))
              .first))
          .requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settleIgnoringAnimations(tester);
      expect(find.byType(LiveDashboardPane), findsNothing);
    });
  });

  group('phone', () {
    testLive('a pick\'s actions take the handle row\'s end while it lasts',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      // A phone's header folds its actions into a menu: the header itself.
      final dashboardAction = find.byType(DashboardHeaderBar);
      expect(dashboardAction, findsOneWidget, reason: 'the premise');

      await tapMasterNode(tester);
      expect(find.bySemanticsIdentifier('dashboard-live-action-reboot'),
          findsOneWidget);
      expect(dashboardAction, findsNothing);

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-back'));
      await settleIgnoringAnimations(tester);
      expect(dashboardAction, findsOneWidget);
    });

    // A tap picks on the map and says what it picked in one line under the
    // handle; the sheet stays down, and the details open from that line
    // (Austin, 2026-12-24).
    testLive('a tap picks on the map and shows a summary, the sheet down',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);

      await tapMasterNode(tester);

      expect(pickedOn(tester), isNotNull, reason: 'the map has the pick');
      expect(mapOf(tester).framingInsets.bottom, lessThan(phone.height * 0.25),
          reason: 'the sheet stays down');
      expect(pickSummary(), findsOneWidget);
    });

    // The sheet comes up after the pick, from its summary, so the lit path is
    // framed again above it once the sheet stops (ui_kit 3.10.9, #195).
    testLive('a pick\'s path stays clear of the sheet raised from its summary',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      final device = aDevice(tester);
      await tester.tap(find.bySemanticsIdentifier(device.identifier!),
          warnIfMissed: false);
      await settleIgnoringAnimations(tester);

      await tester.tap(pickSummary());
      await settleIgnoringAnimations(tester);
      await tester.pump(const Duration(milliseconds: 300));
      await settleIgnoringAnimations(tester);

      final sheetTop = phone.height - mapOf(tester).framingInsets.bottom;
      for (final id in [kTopologyMasterIdentifier, device.identifier!]) {
        expect(tester.getRect(find.bySemanticsIdentifier(id)).bottom,
            lessThanOrEqualTo(sheetTop),
            reason: '$id is on the lit path, so it must not be under the '
                'sheet');
      }
    });

    testLive('the summary opens the pick\'s details', (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      await tapMasterNode(tester);

      await tester.tap(pickSummary());
      await settleIgnoringAnimations(tester);

      expect(mapOf(tester).framingInsets.bottom,
          greaterThanOrEqualTo(phone.height * 0.4));
      expect(inPane(itemDetails), findsOneWidget);
    });

    // An item the viewer searched for is one they mean to read about.
    testLive('a search\'s pick opens its details', (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      final device = aDevice(tester);

      await tester.enterText(
          find.bySemanticsIdentifier('dashboard-live-search'), device.name);
      await settleIgnoringAnimations(tester);

      expect(pickedOn(tester), device.id, reason: 'the premise: one match');
      expect(mapOf(tester).framingInsets.bottom,
          greaterThanOrEqualTo(phone.height * 0.4));
    });

    // The column is read from the desktop grid at every width, so a card the
    // user made taller on the phone grid keeps the height the desktop grid
    // gives it here. Without that, a session that opened straight into Live
    // and one that came from the phone grid listed different columns. Shown on
    // a card the column keeps at the grid's height, since the others are as
    // tall as their content.
    testLive(
        'a card resized on the phone grid keeps its desktop height in Live',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      final fixed = liveCardColumn(desktopGridOf(container),
              slotCount: UspLayoutEnvelope.desktopSlotCount)
          .firstWhere((slot) => !slot.fitsContent);
      final desktopRows =
          desktopGridOf(container).firstWhere((i) => i.id == fixed.id).h;
      final notifier =
          container.read(uspSliverDashboardControllerProvider.notifier);
      await notifier.updateItemSize(
          fixed.id, UspLayoutEnvelope.mobileSlotCount, desktopRows + 2);
      await settleIgnoringAnimations(tester);

      await setLive(tester, container);
      container.read(liveOpenCardsProvider.notifier).state = {fixed.id};
      await raiseSheet(tester);
      await settleIgnoringAnimations(tester);
      // The sheet builds a card as it comes into view: its one scroll view.
      final body = find.byKey(ValueKey('live-card-body-${fixed.id}'));
      await tester.scrollUntilVisible(body, 200,
          scrollable: inPane(find.byType(Scrollable)).first);

      expect(tester.getSize(body).height, fixed.height);
    });

    testLive('the map frames a pick clear of the sheet', (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);

      await raiseSheet(tester);
      await settleIgnoringAnimations(tester);

      // The sheet's own height, followed as it moves: at half now.
      expect(
          mapOf(tester).framingInsets.bottom, greaterThan(phone.height * 0.4));
    });

    // A camera the viewer had moved stopped following the graph, so a pick
    // framed above the sheet stayed there once the sheet shut. Since ui_kit
    // 3.10.4 the release eases it back to where the viewer had it
    // (linksys/privacyGUI-UI-kit#183).
    testLive('a pick let go gives back the camera the viewer had',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      Matrix4 camera() => tester
          .widget<InteractiveViewer>(find.descendant(
              of: find.byType(LiveDashboardMap),
              matching: find.byType(InteractiveViewer)))
          .transformationController!
          .value
          .clone();
      final fitted = camera();
      await tester.dragFrom(
          Offset(phone.width / 2, phone.height * 0.8), const Offset(0, -30));
      await settleIgnoringAnimations(tester);
      final moved = camera();
      expect(moved, isNot(fitted), reason: 'the premise: the viewer moved it');

      await tapMasterNode(tester);
      // The sheet has no scrim to shut it: Back lets the pick go.
      await tester.tap(find.bySemanticsIdentifier('dashboard-live-back'));
      await settleIgnoringAnimations(tester);

      expect(
          camera().getTranslation().y, closeTo(moved.getTranslation().y, 0.5),
          reason: 'where the viewer had it, not the whole map\'s fit');
      expect(camera().getMaxScaleOnAxis(),
          closeTo(moved.getMaxScaleOnAxis(), 0.001));
    });

    testLive('the sheet takes half the screen, so the map stays in sight',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);

      await raiseSheet(tester);
      await settleIgnoringAnimations(tester);

      expect(
          tester
              .getRect(
                  find.bySemanticsIdentifier('dashboard-live-sheet-handle'))
              .top,
          greaterThanOrEqualTo(phone.height / 2),
          reason: 'the sheet is held to the lower half');
    });

    testLive('Live is the map too, and the cards open in a sheet from below',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      final firstCard = firstCardOf(container);
      await setLive(tester, container);

      expect(find.byType(LiveDashboardMap), findsOneWidget);

      await raiseSheet(tester);
      await settleIgnoringAnimations(tester);

      expect(find.byType(AppPersistentBottomSheet), findsOneWidget);
      expect(find.byType(AppSideSheet), findsNothing);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
    });

    testLive('widening a phone to a tablet closes the sheet', (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      await raiseSheet(tester);
      await settleIgnoringAnimations(tester);
      expect(find.byType(AppPersistentBottomSheet), findsOneWidget);

      await resizeTo(tester, tablet);

      expect(find.byType(AppPersistentBottomSheet), findsNothing,
          reason: 'a tablet opens its cards from the side, not from below');
    });

    testLive('picking a node opens the sheet on its details, and back returns',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      final firstCard = firstCardOf(container);
      await setLive(tester, container);

      await openMasterDetails(tester);
      expect(find.byType(AppPersistentBottomSheet), findsOneWidget);
      expect(itemDetails, findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('dashboard-live-back'));
      await settleIgnoringAnimations(tester);

      expect(itemDetails, findsNothing);
      expect(find.byKey(ValueKey('live-card-$firstCard')), findsOneWidget);
    });

    testLive('the sheet rests collapsed until it is asked for', (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);

      expect(find.byType(AppPersistentBottomSheet), findsOneWidget,
          reason: 'in the layout, not a route: no scrim, the map in reach');
      final collapsed = mapOf(tester).framingInsets.bottom;
      expect(collapsed, greaterThan(0));
      expect(collapsed, lessThan(phone.height * 0.25));

      await raiseSheet(tester);
      await settleIgnoringAnimations(tester);
      expect(mapOf(tester).framingInsets.bottom, greaterThan(collapsed),
          reason: 'the cards raise it, and the map frames clear of it');
    });

    // The sheet is in the layout from the start, so a pane that built every
    // card at once would have every card load from the moment Live opened, on
    // the phone alone: the desktop column builds what it shows.
    testLive('the sheet builds the cards it shows, not every card',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      final column = liveCardColumn(desktopGridOf(container),
          slotCount: UspLayoutEnvelope.desktopSlotCount);
      expect(column.length, greaterThan(4), reason: 'the premise: a long list');
      await setLive(tester, container);
      await raiseSheet(tester);
      await settleIgnoringAnimations(tester);

      Finder built(String id) =>
          find.byKey(ValueKey('live-card-$id'), skipOffstage: false);
      expect(built(column.first.id), findsOneWidget);
      expect(built(column.last.id), findsNothing,
          reason: 'the last card is far below the half-open sheet');
    });

    // The cards are the one scroll view the sheet moves from: a drag on them
    // at the top of their scroll takes the sheet up as one on the handle
    // would.
    testLive('a drag on the sheet\'s content raises the sheet', (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      await raiseSheet(tester);
      final half = mapOf(tester).framingInsets.bottom;

      await tester.drag(
          find.byKey(ValueKey('live-card-${firstCardOf(container)}')),
          Offset(0, -phone.height / 3));
      await settleIgnoringAnimations(tester);

      expect(mapOf(tester).framingInsets.bottom, greaterThan(half));
    });

    // At rest the sheet is its handle and nothing more: the map has the
    // screen, and the handle, or the cards button, brings the rest up
    // (Austin, 2026-12-23).
    testLive('at rest the sheet shows its handle and none of its content',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);

      final content = find.descendant(
          of: find.byType(AppPersistentBottomSheet),
          matching: find.byType(CustomScrollView));
      expect(tester.getSize(content).height, 0);
      // The handle's row: the handle, and the dashboard's actions beside it.
      final row = [
        AppSizingConfig.minTouchTarget,
        tester.getSize(find.byType(DashboardHeaderBar)).height,
      ].reduce((a, b) => a > b ? a : b);
      expect(mapOf(tester).framingInsets.bottom, closeTo(row, 0.5),
          reason: 'the map frames clear of the handle\'s row alone');
    });

    // A mouse moves the sheet from anywhere on it, as a touch does, since
    // ui_kit 3.10.6 (Austin, in linksys/privacyGUI-UI-kit#187): from the
    // handle at rest, and from the content once it is up.
    testLive('a mouse moves the sheet from its handle and from its content',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      final collapsed = mapOf(tester).framingInsets.bottom;

      await tester.dragFrom(
          tester.getCenter(
              find.bySemanticsIdentifier('dashboard-live-sheet-handle')),
          Offset(0, -phone.height / 3),
          kind: PointerDeviceKind.mouse);
      await settleIgnoringAnimations(tester);
      final raised = mapOf(tester).framingInsets.bottom;
      expect(raised, greaterThan(collapsed), reason: 'by the handle');

      await tester.dragFrom(
          tester.getCenter(
              find.byKey(ValueKey('live-card-${firstCardOf(container)}'))),
          Offset(0, -phone.height / 3),
          kind: PointerDeviceKind.mouse);
      await settleIgnoringAnimations(tester);
      expect(mapOf(tester).framingInsets.bottom, greaterThan(raised),
          reason: 'by the content');
    });

    // At rest the sheet is its handle, so the handle is where a wheel is: a
    // turn down takes the sheet up a rest (ui_kit 3.10.6, #187).
    testLive('a mouse wheel over the resting sheet raises it', (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      final collapsed = mapOf(tester).framingInsets.bottom;

      final mouse = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(mouse.hover(tester.getCenter(
          find.bySemanticsIdentifier('dashboard-live-sheet-handle'))));
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 100)));
      await settleIgnoringAnimations(tester);

      expect(mapOf(tester).framingInsets.bottom, greaterThan(collapsed));
    });

    // The handle is the phone's way to the cards: the map carries no cards
    // button there, and the handle says what it brings up (Austin,
    // 2026-12-23).
    testLive('the handle is the way to the cards, and is named for them',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);

      expect(find.bySemanticsIdentifier('dashboard-live-open-cards'),
          findsNothing);
      final handle = find.bySemanticsIdentifier('dashboard-live-sheet-handle');
      expect(handle, findsOneWidget);
      expect(tester.getSemantics(handle).label, contains('Cards'));

      final collapsed = mapOf(tester).framingInsets.bottom;
      await raiseSheet(tester);
      expect(mapOf(tester).framingInsets.bottom, greaterThan(collapsed));
    });

    // The dashboard's actions sit in the handle's row, in reach at rest; the
    // sheet's content holds no row of them (Austin, 2026-12-23).
    testLive('the dashboard\'s actions are in the handle\'s row',
        (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      final sheetTop = phone.height - mapOf(tester).framingInsets.bottom;

      for (final id in ['dashboard-refresh', 'dashboard-header-more']) {
        final rect = tester.getRect(find.bySemanticsIdentifier(id));
        expect(rect.top, greaterThanOrEqualTo(sheetTop - 0.5), reason: id);
        expect(rect.bottom, lessThanOrEqualTo(phone.height + 0.5), reason: id);
        expect(inPane(find.bySemanticsIdentifier(id)), findsNothing,
            reason: '$id: not in the content');
      }
    });

    // A pick's way back leads the handle's row, as the dashboard's actions end
    // it, rather than the sheet's content (Austin, 2026-12-24; ui_kit 3.10.8's
    // handleLeading).
    testLive('a pick\'s back leads the handle\'s row', (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      final back = find.bySemanticsIdentifier('dashboard-live-back');
      expect(back, findsNothing,
          reason: 'nothing picked, nothing to go back from');

      await tapMasterNode(tester);

      expect(back, findsOneWidget);
      expect(inPane(back), findsNothing, reason: 'not in the content');
      final handle = tester
          .getRect(find.bySemanticsIdentifier('dashboard-live-sheet-handle'));
      final rect = tester.getRect(back);
      expect(rect.center.dy, closeTo(handle.center.dy, 0.5),
          reason: 'in the handle\'s row');
      expect(rect.left, lessThan(phone.width / 4), reason: 'at its start');

      await tester.tap(back);
      await settleIgnoringAnimations(tester);
      expect(itemDetails, findsNothing, reason: 'back to the cards');
      expect(back, findsNothing);
    });

    testLive('with the sheet up the map still takes a pick', (tester) async {
      final container = await pumpDashboardPage(tester, size: phone);
      await setLive(tester, container);
      await raiseSheet(tester);
      await settleIgnoringAnimations(tester);

      await tapMasterNode(tester);

      expect(itemDetails, findsOneWidget,
          reason: 'the tap reached the map, and the sheet shows the pick');
    });
  });
}
