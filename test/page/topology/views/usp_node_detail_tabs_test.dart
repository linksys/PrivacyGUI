import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/components/detail_widgets.dart';
import 'package:privacy_gui/page/devices/views/components/usp_device_list_tile.dart';
import 'package:privacy_gui/page/topology/providers/node_detail_provider.dart';
import 'package:privacy_gui/page/topology/views/usp_node_detail_view.dart';

import '../../../layout_gate/families/page_surface_family.dart';
import '../../../layout_gate/surface.dart';
import '../../../mocks/provider_overrides/mock_topology.dart';
import '../../../mocks/test_data/scenes/topology_scene_data.dart';
import '../../../util/settle.dart';

/// A node's connected devices on a narrow layout (#2152): a tab of their own,
/// as a desktop gives them a column of their own, rather than the whole list
/// after the node's actions.
void main() {
  const phone = Size(400, 1800);
  const desktop = Size(1280, 1800);

  Future<SemanticsHandle> pump(
    WidgetTester tester,
    UspNodeDetailState state,
    Size size, {
    int initialTab = 0,
  }) async {
    final handle = tester.ensureSemantics();
    await setLayoutSurface(tester, size);
    await tester.pumpWidget(pageSurfaceHost(
      view: UspNodeDetailView(
        deviceId: state.node!.deviceId,
        initialTab: initialTab,
      ),
      locale: const Locale('en'),
      overrides: nodeDetailOverrides(state),
    ));
    // The node card's `AppImage.provider` never settles under the test binding.
    await settleIgnoringAnimations(tester);
    return handle;
  }

  final deviceRows = find.byType(UspDeviceListTile);
  Finder tab(String which) =>
      find.bySemanticsIdentifier('node-detail-tab-$which');
  Finder header(String title) =>
      find.byWidgetPredicate((w) => w is DetailCardHeader && w.title == title);

  testWidgets('on a narrow layout the node and its devices are two tabs',
      (tester) async {
    final state = slaveNodeOnlineWithDevices;
    final handle = await pump(tester, state, phone);

    expect(tab('node'), findsOneWidget);
    expect(tab('devices'), findsOneWidget);
    expect(deviceRows, findsNothing, reason: 'the first tab is the node');

    await tester.tap(tab('devices'));
    await settleIgnoringAnimations(tester);

    expect(deviceRows, findsNWidgets(state.connectedClients.length));
    expect(header('Network'), findsNothing,
        reason: 'the second tab is the devices alone');
    handle.dispose();
  });

  testWidgets('the devices tab says how many there are', (tester) async {
    final state = slaveNodeOnlineWithDevices;
    final handle = await pump(tester, state, phone);

    expect(find.text('Connected Devices (${state.connectedClients.length})'),
        findsOneWidget);
    handle.dispose();
  });

  testWidgets('the router\'s first tab is named for the router',
      (tester) async {
    final handle = await pump(tester, masterNodeWithDevices, phone);

    expect(find.text('Router'), findsWidgets);
    expect(tab('node'), findsOneWidget);
    handle.dispose();
  });

  // Ordered by what a reader needs first: how the node reaches the network
  // before the addresses it has there.
  testWidgets('a node\'s backhaul comes before its network', (tester) async {
    final handle = await pump(tester, slaveNodeOnlineWithDevices, phone);

    expect(tester.getTopLeft(header('Backhaul Connection')).dy,
        lessThan(tester.getTopLeft(header('Network')).dy));
    handle.dispose();
  });

  testWidgets('a link can open the devices tab', (tester) async {
    final state = slaveNodeOnlineWithDevices;
    final handle = await pump(tester, state, phone, initialTab: 1);

    expect(deviceRows, findsNWidgets(state.connectedClients.length));
    handle.dispose();
  });

  testWidgets('a desktop keeps its two columns, with no tabs', (tester) async {
    final state = slaveNodeOnlineWithDevices;
    final handle = await pump(tester, state, desktop);

    expect(tab('node'), findsNothing);
    expect(deviceRows, findsNWidgets(state.connectedClients.length));
    expect(header('Network'), findsOneWidget);
    handle.dispose();
  });
}
