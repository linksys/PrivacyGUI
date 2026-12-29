import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/topology/helpers/topology_spoken_label.dart';
import 'package:privacy_gui/page/topology/helpers/topology_tree_labels.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/test_data/scenes/topology_scene_data.dart';

/// A node that needs attention is drawn in alert on the map (#2153): the kit
/// gives the alert state its own tone in every visual language, the way the
/// reference map marked such a node. An offline node stays offline.
void main() {
  const routerId = 'AA:00:00:00:00:01';

  SlaveNode node(String id,
          {bool online = true, String linkType = 'Wi-Fi', int? rssi = -50}) =>
      SlaveNode(
        deviceId: id,
        dataElementsId: online ? '$id-de' : null,
        model: 'MX2000',
        connectedClients: const [],
        backhaul: BackhaulInfo(
            linkType: linkType, signalStrength: rssi, parentNodeId: routerId),
      );

  final topology = UspTopologyBuilder.buildFromMeshNetwork(
    meshNetwork: MeshNetwork(
      master: MasterNode(deviceId: routerId, model: 'MR7500'),
      slaves: [
        node('AA:00:00:00:01:01'),
        node('AA:00:00:00:01:02', rssi: -88),
        node('AA:00:00:00:01:03', online: false),
        node('AA:00:00:00:01:04', linkType: 'Ethernet', rssi: null),
      ],
    ),
    info: testSystemInfoData.model,
  );
  GraphNode nodeOf(String deviceId) =>
      topology.nodes.firstWhere((n) => n.metadata?['deviceId'] == deviceId);

  test('a stated set of nodes in attention decides the alert', () {
    final held = UspTopologyBuilder.buildFromMeshNetwork(
      meshNetwork: MeshNetwork(
        master: MasterNode(deviceId: routerId, model: 'MR7500'),
        slaves: [
          node('AA:00:00:00:02:01', rssi: -77),
          node('AA:00:00:00:02:02', rssi: -88),
        ],
      ),
      info: testSystemInfoData.model,
      attention: const {'AA:00:00:00:02:01'},
    );
    NodeState statusOf(String id) =>
        held.nodes.firstWhere((n) => n.metadata?['deviceId'] == id).status;
    expect(statusOf('AA:00:00:00:02:01'), NodeState.alert,
        reason: 'held in attention above the threshold');
    expect(statusOf('AA:00:00:00:02:02'), NodeState.active,
        reason: 'the set, not the reading, decides');
  });

  test('a node on a weak Wi-Fi backhaul is in alert', () {
    expect(nodeOf('AA:00:00:00:01:02').status, NodeState.alert);
  });

  test('an offline node stays offline, rather than in alert', () {
    expect(nodeOf('AA:00:00:00:01:03').status, NodeState.inactive);
  });

  test('a node on a good or a wired backhaul, and the router, are active', () {
    expect(nodeOf('AA:00:00:00:01:01').status, NodeState.active);
    expect(nodeOf('AA:00:00:00:01:04').status, NodeState.active);
    expect(nodeOf(routerId).status, NodeState.active);
  });

  Future<BuildContext> englishContext(WidgetTester tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (c) {
        context = c;
        return const SizedBox();
      }),
    ));
    return context;
  }

  testWidgets('a screen reader says a node needs attention', (tester) async {
    final context = await englishContext(tester);
    final weak = nodeOf('AA:00:00:00:01:02');

    expect(topologySpokenLabel(context, weak),
        '${weak.name}, Node, Needs attention');
  });

  testWidgets('and so does the topology tree', (tester) async {
    final context = await englishContext(tester);

    expect(TopologyTreeLabels.status(context, nodeOf('AA:00:00:00:01:02')),
        'Needs attention');
  });
}
