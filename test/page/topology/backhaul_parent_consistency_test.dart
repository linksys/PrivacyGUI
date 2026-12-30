import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/generated/connected_devices.g.dart';
import 'package:privacy_gui/generated/data_elements_network.g.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/services/mesh_network_builder.dart';
import 'package:privacy_gui/page/_shared/services/mesh_topology_builder.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
import 'package:privacy_gui/page/topology/providers/node_detail_provider.dart';

import '../../mocks/test_data/data_elements_test_data.dart';
import '../../mocks/test_data/system_info_test_data.dart';

/// The three readers of "which node is this slave's backhaul parent" give one
/// answer (#1990): the topology graph, node actions
/// ([MeshNetwork.nodesBehind]) and node detail ([uspNodeDetailProvider]).
///
/// They used to resolve the parent each in its own way, and drifted apart
/// twice (#1441 fixed a hop in the graph only; #1443 had to be taught to each
/// of them separately). Now `MeshNetwork.backhaulParents` resolves it once and
/// all three read it, which this file pins from raw data: every network is
/// built from DataElements and Hosts through [MeshTopologyBuilder] and
/// [MeshNetworkBuilder], not from a hand-built model, so a reader that
/// re-derives the parent from the raw `BackhaulDeviceID` would show up here.
void main() {
  const controllerMac = 'AA:BB:CC:DD:EE:00';
  const agentA = 'AA:BB:CC:DD:EE:0A';
  const agentB = 'AA:BB:CC:DD:EE:0B';
  const offlineNode = 'AA:BB:CC:DD:EE:0D';

  MeshNode controller() =>
      DataElementsTestData.node(instance: '1', id: controllerMac);

  MeshNode agent(String instance, String id, {required String parent}) =>
      DataElementsTestData.node(
        instance: instance,
        id: id,
        linkType: 'Wi-Fi',
        parentDeviceId: parent,
      );

  /// The `Hosts` row firmware keeps for a node that has left DataElements,
  /// marked `X_LINKSYS_IsMeshNode` (#1443).
  ConnectedDevice offlineNodeRow(String mac) => ConnectedDevice(
        instancePath: 'Device.Hosts.Host.9.',
        macAddress: mac,
        ipAddress: '',
        hostName: 'Bedroom',
        isActive: false,
        interface_: '',
        ipv4Addresses: const [],
        ipv6Addresses: const [],
        linksysIsMeshNode: true,
      );

  MeshNetwork build(List<MeshNode> nodes,
      {List<ConnectedDevice> hosts = const []}) {
    final topology =
        MeshTopologyBuilder.build(DataElementsTestData.network(nodes));
    return MeshNetworkBuilder.build(
      connectedDevices: ConnectedDevices(items: hosts),
      wifiClientMap: const {},
      connectionDetailMap: const {},
      meshTopology: topology,
      gatewayName: 'Router',
    );
  }

  /// Each reader's answer for every slave of [network].
  ///
  /// The graph's answer is the slave node's `parentId`; node detail's is the
  /// node the page names as parent, or none. Both are reduced to one spelling:
  /// a slave's deviceId, `gateway` for the master, or null where node detail
  /// names no parent.
  Future<({Map<String, String> graph, Map<String, String?> detail})>
      readParents(MeshNetwork network) async {
    final graph = UspTopologyBuilder.buildFromMeshNetwork(
      meshNetwork: network,
      info: SystemInfoTestData.create(),
    );
    final container = ProviderContainer(overrides: [
      devicesDataProvider.overrideWith(
          () => _FakeDevicesNotifier(DevicesData(meshNetwork: network))),
    ]);
    addTearDown(container.dispose);
    await container.read(devicesDataProvider.future);

    String graphParent(SlaveNode slave) {
      final parentId = graph.nodes
          .singleWhere((n) => n.id == 'extender-${slave.deviceId}')
          .parentId!;
      return parentId == 'gateway'
          ? 'gateway'
          : parentId.substring('extender-'.length);
    }

    return (
      graph: {for (final s in network.slaves) s.deviceId: graphParent(s)},
      detail: {
        for (final s in network.slaves)
          s.deviceId: switch (
              container.read(uspNodeDetailProvider(s.deviceId)).parentNode) {
            null => null,
            final NodeEntity p when p.isMaster => 'gateway',
            final NodeEntity p => p.deviceId,
          },
      },
    );
  }

  /// The three readers agree on every slave of [network].
  ///
  /// The graph draws a slave whose parent is not known under the gateway,
  /// because a node has to be drawn somewhere, while node detail names no
  /// parent for it; so the graph's `gateway` agrees with either the master or
  /// none. Node actions agree when, for every online target, the slaves they
  /// list are exactly those whose chain of node-detail parents reaches the
  /// target, and they warn of missed nodes exactly when some other chain ends
  /// at an unknown parent rather than at the master.
  Future<void> expectReadersAgree(MeshNetwork network) async {
    final parents = await readParents(network);

    for (final slave in network.slaves) {
      final detail = parents.detail[slave.deviceId];
      expect(parents.graph[slave.deviceId], detail ?? 'gateway',
          reason: 'graph vs node detail for ${slave.deviceId}');
    }

    for (final target in network.onlineSlaves) {
      final expectedBehind = <String>{};
      var expectedMayMiss = false;
      for (final slave in network.onlineSlaves) {
        String? current = slave.deviceId;
        while (current != null &&
            current != 'gateway' &&
            current != target.deviceId) {
          current = parents.detail[current];
        }
        if (current == target.deviceId) expectedBehind.add(slave.deviceId);
        if (current == null) expectedMayMiss = true;
      }

      final behind = network.nodesBehind(target.deviceId);
      expect(behind.nodes.map((n) => n.deviceId).toSet(), expectedBehind,
          reason: 'node actions vs node detail, behind ${target.deviceId}');
      expect(behind.mayMissNodes, expectedMayMiss,
          reason: 'node actions vs node detail, may-miss for '
              '${target.deviceId}');
    }
  }

  test('a chain: every reader puts B under A and A under the controller',
      () async {
    final network = build([
      controller(),
      agent('2', agentA, parent: controllerMac),
      agent('3', agentB, parent: agentA),
    ]);

    final parents = await readParents(network);
    expect(parents.detail, {agentA: 'gateway', agentB: agentA});
    expect(network.nodesBehind(agentA).nodes.map((n) => n.deviceId),
        [agentB, agentA]);
    await expectReadersAgree(network);
  });

  // #1443: an offline extender is nobody's parent. A node still naming it
  // reports a stale parent, so where it sits is unknown.
  test('an offline extender named as a parent is nobody\'s parent', () async {
    final network = build(
      [
        controller(),
        agent('2', agentA, parent: controllerMac),
        agent('3', agentB, parent: offlineNode),
      ],
      hosts: [offlineNodeRow(offlineNode)],
    );
    expect(network.slaves.map((s) => s.deviceId), contains(offlineNode),
        reason: 'the offline node is listed, so a lookup can find it');

    final parents = await readParents(network);
    expect(parents.detail[agentB], isNull);
    expect(parents.graph[agentB], 'gateway');
    expect(network.nodesBehind(offlineNode).nodes, isEmpty);
    expect(network.nodesBehind(agentA).mayMissNodes, isTrue);
    await expectReadersAgree(network);
  });

  test('a parent that is not in the network is an unknown parent', () async {
    final network = build([
      controller(),
      agent('2', agentA, parent: controllerMac),
      agent('3', agentB, parent: '99:99:99:99:99:99'),
    ]);

    final parents = await readParents(network);
    expect(parents.detail[agentB], isNull);
    expect(parents.graph[agentB], 'gateway');
    expect(network.nodesBehind(agentA).mayMissNodes, isTrue);
    await expectReadersAgree(network);
  });

  // Firmware can report a cycle. It is cut at the member earliest in the
  // network's order (backhaul_parent_graph.dart), and every reader sees the
  // same cut: A loses its parent, B stays under A.
  test('a parent cycle is cut at the same node for every reader', () async {
    final network = build([
      controller(),
      agent('2', agentA, parent: agentB),
      agent('3', agentB, parent: agentA),
    ]);

    final parents = await readParents(network);
    expect(parents.detail, {agentA: null, agentB: agentA});
    expect(parents.graph, {agentA: 'gateway', agentB: agentA});
    expect(network.nodesBehind(agentA).nodes.map((n) => n.deviceId),
        [agentB, agentA]);
    expect(network.nodesBehind(agentB).mayMissNodes, isTrue);
    await expectReadersAgree(network);
  });

  // Node actions used to match a parent by case only, so a parent ID spelled
  // with other separators resolved in the graph and not in node actions.
  test('a parent ID spelled with other separators resolves everywhere',
      () async {
    final network = build([
      controller(),
      agent('2', agentA, parent: controllerMac.toLowerCase()),
      agent('3', agentB, parent: 'aa-bb-cc-dd-ee-0a'),
    ]);

    final parents = await readParents(network);
    expect(parents.detail, {agentA: 'gateway', agentB: agentA});
    final behind = network.nodesBehind(agentA);
    expect(behind.nodes.map((n) => n.deviceId), [agentB, agentA]);
    expect(behind.mayMissNodes, isFalse);
    await expectReadersAgree(network);
  });
}

class _FakeDevicesNotifier extends AsyncNotifier<DevicesData>
    implements DevicesDataNotifier {
  final DevicesData _data;
  _FakeDevicesNotifier(this._data);

  @override
  Future<DevicesData> build() async => _data;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
