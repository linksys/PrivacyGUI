import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/page/_shared/mode/remote_surface.dart';
import 'package:privacy_gui/page/_shared/mode/surface_strategy_provider.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_entry_gate_provider.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_auto_update_data_provider.dart';
import 'package:privacy_gui/page/topology/helpers/topology_node_menu.dart';
import 'package:privacy_gui/page/topology/views/usp_topology_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../layout_gate/families/page_surface_family.dart';
import '../../../mocks/provider_overrides/mock_firmware_update.dart';
import '../../../mocks/provider_overrides/mock_topology.dart';
import '../../../mocks/test_data/devices_test_data.dart';
import '../../../mocks/test_data/firmware_update_test_data.dart';
import '../../../mocks/test_data/scenes/topology_scene_data.dart'
    as topology_scene;
import '../../../util/settle.dart';

/// The Topology page's ways into add nodes (#2017): the controller's menu, and
/// for a network with only the router, an invitation (REQ-16). Both open add
/// nodes only while the router is not updating its firmware (REQ-17).
void main() {
  final routerOnly =
      MeshNetwork(master: DevicesTestData.createMaster(), nodesKnown: true);
  final withChild = MeshNetwork(
    master: DevicesTestData.createMaster(),
    slaves: [
      DevicesTestData.createWifiSlave(
        friendlyName: 'Hallway',
        hostName: 'Hallway',
        backhaul: BackhaulInfo(
            linkType: 'Wi-Fi', parentNodeId: DevicesTestData.masterMac),
      ),
    ],
  );

  FirmwareAutoUpdateUIModel fwup(FirmwareAutoUpdateStatus status, String raw) =>
      FirmwareUpdateTestData.autoUpdateModel(status: status, rawState: raw);

  Future<void> pumpTopology(
    WidgetTester tester, {
    required MeshNetwork network,
    FirmwareAutoUpdateUIModel? firmware,
    List<Override> extra = const [],
  }) async {
    tester.view.physicalSize = const Size(480, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(pageSurfaceHost(
      view: const UspTopologyView(),
      locale: const Locale('en'),
      overrides: [
        ...topologyViewOverrides(
          devicesData: DevicesData(meshNetwork: network),
          systemInfoData: topology_scene.testSystemInfoData,
        ),
        firmwareAutoUpdateDataProvider.overrideWith(() =>
            FixedFirmwareAutoUpdateNotifier(
                firmware ?? fwup(FirmwareAutoUpdateStatus.idle, '0'))),
        ...extra,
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

  Finder invitation() => find.bySemanticsIdentifier('topology-add-nodes');

  Future<void> tapAndWait(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  group('UspTopologyView - the router-only invitation (#2017, REQ-16)', () {
    testWidgets(
        'a network with only the router invites a node, and opens add '
        'nodes', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTopology(tester, network: routerOnly);

      expect(invitation(), findsOneWidget);
      await tapAndWait(tester, invitation());
      expect(find.text('add nodes page'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a network with a child node has no invitation',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTopology(tester, network: withChild);

      expect(invitation(), findsNothing);
      handle.dispose();
    });

    testWidgets(
        'no invitation before the router has listed its nodes, though none '
        'is drawn yet', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTopology(tester,
          network: MeshNetwork(master: DevicesTestData.createMaster()));

      expect(invitation(), findsNothing);
      handle.dispose();
    });

    testWidgets('no invitation under Remote Assistance', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTopology(tester, network: routerOnly, extra: [
        surfaceStrategyProvider.overrideWithValue(const RemoteSurface()),
      ]);

      expect(invitation(), findsNothing);
      handle.dispose();
    });

    testWidgets('no invitation on a router without the onboarding API',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTopology(tester, network: routerOnly, extra: [
        deviceCapabilitiesProvider
            .overrideWithValue(DeviceCapabilities(const {})),
      ]);

      expect(invitation(), findsNothing);
      handle.dispose();
    });

    testWidgets(
        'while the router updates its firmware, the invitation says why and '
        'opens nothing (REQ-17)', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTopology(tester,
          network: routerOnly,
          firmware: fwup(FirmwareAutoUpdateStatus.downloading, '3'));

      await tapAndWait(tester, invitation());
      expect(find.text('add nodes page'), findsNothing);
      expect(
          find.text('Your router is updating its firmware. Add nodes after '
              'it restarts.'),
          findsOneWidget);
      handle.dispose();
    });
  });

  group('UspTopologyView - one tap, one add nodes', () {
    testWidgets(
        'a second tap while the first is still reading the router opens add '
        'nodes once (#1445)', (tester) async {
      final handle = tester.ensureSemantics();
      final answer = Completer<bool>();
      await pumpTopology(tester, network: routerOnly, extra: [
        addNodesEntryGateProvider
            .overrideWith((ref) => _SlowGate(ref, answer.future)),
      ]);

      await tester.tap(invitation());
      await tester.pump();
      await tester.tap(invitation());
      await tester.pump();
      answer.complete(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('add nodes page', skipOffstage: false), findsOneWidget,
          reason: 'two pages would mean two pushes');
      handle.dispose();
    });
  });

  group('UspTopologyView - the controller menu goes through the same check',
      () {
    testWidgets(
        "the controller's Add nodes, while the router updates, says why and "
        'opens nothing (REQ-17)', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTopology(tester,
          network: withChild,
          firmware: fwup(FirmwareAutoUpdateStatus.rebooting, '5'));

      // The controller is the first node with a menu button.
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await settleIgnoringAnimations(tester);
      await tapAndWait(
          tester, find.bySemanticsIdentifier(kTopologyNodeAddNodesIdentifier));
      expect(find.text('add nodes page'), findsNothing);
      expect(
          find.text('Your router is updating its firmware. Add nodes after '
              'it restarts.'),
          findsOneWidget);
      handle.dispose();
    });
  });
}

/// A gate whose answer the test releases, so a tap can land while it reads.
class _SlowGate extends AddNodesEntryGate {
  _SlowGate(super.ref, this._answer);

  final Future<bool> _answer;

  @override
  Future<bool> mayOpen() => _answer;
}
