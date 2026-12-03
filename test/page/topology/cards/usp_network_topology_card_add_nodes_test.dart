import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_auto_update_data_provider.dart';
import 'package:privacy_gui/page/topology/cards/usp_network_topology_card.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../layout_gate/families/page_surface_family.dart';
import '../../../mocks/provider_overrides/mock_firmware_update.dart';
import '../../../mocks/test_data/devices_test_data.dart';
import '../../../mocks/test_data/firmware_update_test_data.dart';
import '../../../mocks/test_data/scenes/topology_scene_data.dart'
    as topology_scene;
import '../../../util/settle.dart';

/// The dashboard's Topology card invites a node when the network has only the
/// router (#2017, REQ-16): "the topology still renders … on the home card and
/// topology page, with an invitation to add a node".
void main() {
  final routerOnly =
      MeshNetwork(master: DevicesTestData.createMaster(), nodesKnown: true);
  final withChild = MeshNetwork(
    master: DevicesTestData.createMaster(),
    slaves: [
      DevicesTestData.createWifiSlave(
        backhaul: BackhaulInfo(
            linkType: 'Wi-Fi', parentNodeId: DevicesTestData.masterMac),
      ),
    ],
  );

  Future<void> pumpCard(
    WidgetTester tester, {
    required MeshNetwork network,
    String fwupState = '0',
  }) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(pageSurfaceHost(
      view: Scaffold(
        body: Center(
          child: SizedBox(
            width: 600,
            height: 640,
            child: UspNetworkTopologyCard(
              info: topology_scene.testSystemInfoData.model,
              meshNetwork: network,
            ),
          ),
        ),
      ),
      locale: const Locale('en'),
      overrides: [
        deviceCapabilitiesProvider.overrideWithValue(
            DeviceCapabilities(const {DeviceCapability.bleOnboarding})),
        firmwareAutoUpdateDataProvider.overrideWith(() =>
            FixedFirmwareAutoUpdateNotifier(
                FirmwareUpdateTestData.autoUpdateModel(
                    status: fwupState == '0'
                        ? FirmwareAutoUpdateStatus.idle
                        : FirmwareAutoUpdateStatus.downloading,
                    rawState: fwupState))),
      ],
      extraRoutes: [
        LinksysRoute(
          path: '/test-add-nodes',
          name: RouteNamed.addNodes,
          builder: (context, state) =>
              const Scaffold(body: Text('add nodes page')),
        ),
      ],
    ));
    await settleIgnoringAnimations(tester);
  }

  Finder invitation() => find.bySemanticsIdentifier('topology-card-add-nodes');

  testWidgets(
      'a network with only the router invites a node, beside View '
      'details, and opens add nodes', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpCard(tester, network: routerOnly);

    expect(invitation(), findsOneWidget);
    expect(find.text('View details'), findsOneWidget,
        reason: 'the detail link stays in the footer');
    await tester.tap(invitation());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('add nodes page'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a network with a child node has no invitation', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpCard(tester, network: withChild);

    expect(invitation(), findsNothing);
    expect(find.text('View details'), findsOneWidget);
    handle.dispose();
  });

  testWidgets(
      'no invitation before the router has listed its nodes, though none '
      'is drawn yet', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpCard(tester,
        network: MeshNetwork(master: DevicesTestData.createMaster()));

    expect(invitation(), findsNothing);
    handle.dispose();
  });

  testWidgets(
      'while the router updates its firmware, the invitation says why and '
      'opens nothing (REQ-17)', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpCard(tester, network: routerOnly, fwupState: '3');

    await tester.tap(invitation());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('add nodes page'), findsNothing);
    expect(
        find.text('Your router is updating its firmware. Add nodes after it '
            'restarts.'),
        findsOneWidget);
    handle.dispose();
  });
}
