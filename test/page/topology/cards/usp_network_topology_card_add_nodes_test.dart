import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/page/_shared/components/card_density_scope.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/card_density.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/topology/cards/usp_network_topology_card.dart';
import 'package:privacy_gui/page/topology/models/node_reset_cleanup_state.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../layout_gate/families/page_surface_family.dart';
import '../../../mocks/provider_overrides/mock_add_nodes.dart';
import '../../../mocks/provider_overrides/mock_topology.dart';
import '../../../mocks/test_data/devices_test_data.dart';
import '../../../mocks/test_data/firmware_update_test_data.dart';
import '../../../mocks/test_data/scenes/topology_scene_data.dart'
    as topology_scene;
import '../../../util/settle.dart';

const _routerUpdating = 'Your router is updating its firmware. Add nodes '
    'after it restarts. If you still see this after that, restart your '
    'router.';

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
    ResetCleanupState cleanup = const ResetCleanupState(),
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
        addNodesFwupReading(FirmwareUpdateTestData.autoUpdateModel(
            status: fwupState == '0'
                ? FirmwareAutoUpdateStatus.idle
                : FirmwareAutoUpdateStatus.downloading,
            rawState: fwupState)),
        ...resetCleanupOverrides(cleanup),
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

  // #2117: a node the cleanup just reset is unconfigured again, and a scan
  // could add it back.
  testWidgets(
      'while a reset cleanup runs, the invitation says why and opens nothing',
      (tester) async {
    final handle = tester.ensureSemantics();
    await pumpCard(tester,
        network: routerOnly,
        cleanup: const ResetCleanupState(phase: ResetCleanupPhase.waiting));

    await tester.tap(invitation());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('add nodes page'), findsNothing);
    expect(
        find.text('Nodes are being reset and removed. Add nodes once that '
            'has finished.'),
        findsOneWidget);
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
    expect(find.text(_routerUpdating), findsOneWidget);
    handle.dispose();
  });
  testWidgets(
      'refused in the presented copy, the reason is shown and the '
      'presentation closes, so the reason is not under it', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(pageSurfaceHost(
      view: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(
                  // What `showCardNormalForm` marks its presentation with.
                  child: CardDensityScope(
                    density: CardDensity.normal,
                    presented: true,
                    child: SizedBox(
                      width: 600,
                      height: 640,
                      child: UspNetworkTopologyCard(
                        info: topology_scene.testSystemInfoData.model,
                        meshNetwork: routerOnly,
                      ),
                    ),
                  ),
                ),
              ),
              child: const Text('present'),
            ),
          ),
        ),
      ),
      locale: const Locale('en'),
      overrides: [
        deviceCapabilitiesProvider.overrideWithValue(
            DeviceCapabilities(const {DeviceCapability.bleOnboarding})),
        addNodesFwupReading(FirmwareUpdateTestData.autoUpdateModel(
            status: FirmwareAutoUpdateStatus.downloading, rawState: '3')),
      ],
    ));
    await settleIgnoringAnimations(tester);
    await tester.tap(find.text('present'));
    await settleIgnoringAnimations(tester);
    expect(find.byType(Dialog), findsOneWidget);

    await tester.tap(invitation());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Dialog), findsNothing,
        reason: 'the presentation closes, as it does when add nodes opens');
    expect(find.text(_routerUpdating), findsOneWidget);
    handle.dispose();
  });
}
