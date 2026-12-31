import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_topo_api.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_topo_items.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../../mocks/test_data/scenes/cards_scene_data.dart';

/// Between the nodes Live's map draws and the items its components name them
/// by (#2145).
void main() {
  GraphNode node(String id, String slot, {Map<String, dynamic>? metadata}) =>
      GraphNode(id: id, name: id, styleSlot: slot, metadata: metadata);

  group('liveTopoItemOf', () {
    test('names the router, a mesh node by its device id, a device by its MAC',
        () {
      expect(liveTopoItemOf(node('gateway', TopologySlots.master)),
          const LiveTopoItem.router());
      expect(
          liveTopoItemOf(node('extender-x', TopologySlots.slave,
              metadata: {'deviceId': 'ab:cd'})),
          LiveTopoItem.node('AB:CD'));
      expect(
          liveTopoItemOf(node('client-x', TopologySlots.device,
              metadata: {'mac': 'aa:bb:cc:dd:ee:03'})),
          LiveTopoItem.device('AA:BB:CC:DD:EE:03'));
    });

    test('cannot name an external node, nor one without what names it', () {
      expect(
          liveTopoItemOf(const GraphNode(
              id: 'internet', name: 'Internet', external: true)),
          isNull);
      expect(liveTopoItemOf(node('extender-x', TopologySlots.slave)), isNull);
      expect(liveTopoItemOf(node('client-x', TopologySlots.device)), isNull);
    });

    test('every node the builder draws for the fixture is named', () {
      final topology = UspTopologyBuilder.buildFromMeshNetwork(
        meshNetwork: testMeshNetwork,
        info: testSystemInfo,
      );

      expect([
        for (final n in topology.nodes)
          if (liveTopoItemOf(n) == null) n.id
      ], isEmpty);
    });
  });

  test('liveTopoIdsOf finds the map\'s ids for the items named', () {
    final topology = GraphData(nodes: [
      node('gateway', TopologySlots.master),
      node('client-3', TopologySlots.device,
          metadata: {'mac': 'AA:BB:CC:DD:EE:03'}),
      node('client-4', TopologySlots.device,
          metadata: {'mac': 'AA:BB:CC:DD:EE:04'}),
    ], edges: const []);

    expect(
        liveTopoIdsOf(topology, {
          const LiveTopoItem.router(),
          LiveTopoItem.device('aa:bb:cc:dd:ee:04'),
          LiveTopoItem.device('00:00:00:00:00:00'),
        }),
        {'gateway', 'client-4'},
        reason: 'an item not on the map is skipped');
  });
}
