import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/models/wifi_connection_info.dart';
import 'package:privacy_gui/page/_shared/utils/device_classifier.dart';
import 'package:privacy_gui/page/dashboard/models/live_marks.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/test_data/scenes/topology_scene_data.dart';

/// The marks Live derives from the network (#2153): each a set of items on the
/// map, behind one chip, with nothing stored.
void main() {
  const routerId = 'AA:00:00:00:00:01';
  const goodNode = 'AA:00:00:00:01:01';
  const weakNode = 'AA:00:00:00:01:02';
  const offlineNode = 'AA:00:00:00:01:03';
  const wiredNode = 'AA:00:00:00:01:04';

  ClientDevice device(
    String mac, {
    bool online = true,
    bool wired = false,
    int? rssi = -50,
    String band = '5GHz',
    List<String>? mlo,
    String? type,
    String parent = routerId,
  }) =>
      ClientDevice(
        mac: mac,
        ip: '192.168.1.${mac.hashCode % 200 + 10}',
        hostName: 'Device $mac',
        isActive: online,
        connectionType: wired ? ConnectionType.wired : ConnectionType.wifi,
        wifi: wired
            ? null
            : WifiConnectionInfo(
                signalStrength: rssi, band: band, mloBands: mlo),
        parentNodeId: parent,
        userDeviceType: type,
      );

  SlaveNode node(
    String id, {
    bool online = true,
    String linkType = 'Wi-Fi',
    int? rssi = -50,
  }) =>
      SlaveNode(
        deviceId: id,
        dataElementsId: online ? '$id-de' : null,
        model: 'MX2000',
        connectedClients: const [],
        backhaul: BackhaulInfo(
            linkType: linkType, signalStrength: rssi, parentNodeId: routerId),
      );

  final clients = [
    device('BB:00:00:00:00:01', wired: true, type: '4'), // a wired TV
    device('BB:00:00:00:00:02', rssi: -88, band: '2.4GHz', type: '1'),
    device('BB:00:00:00:00:03', band: '5GHz', type: '1'),
    device('BB:00:00:00:00:04', band: '6GHz', type: '3'),
    device('BB:00:00:00:00:05', mlo: ['5GHz', '6GHz'], type: '3'),
    device('BB:00:00:00:00:06', online: false, rssi: -88, band: '2.4GHz', type: '2'),
    device('BB:00:00:00:00:07', rssi: 0, type: '1'), // `0` is "no reading", not weak
  ];
  final network = MeshNetwork(
    master: MasterNode(
        deviceId: routerId, model: 'MR7500', connectedClients: clients),
    slaves: [
      node(goodNode),
      node(weakNode, rssi: -88),
      node(offlineNode, online: false),
      node(wiredNode, linkType: 'Ethernet', rssi: null),
    ],
  );
  final topology = UspTopologyBuilder.buildFromMeshNetwork(
    meshNetwork: network,
    info: testSystemInfoData.model,
  );

  // The map's ids are read off the map, not spelled here.
  String deviceOnMap(String mac) =>
      topology.nodes.firstWhere((n) => n.metadata?['mac'] == mac).id;
  String nodeOnMap(String deviceId) =>
      topology.nodes.firstWhere((n) => n.metadata?['deviceId'] == deviceId).id;

  final marks = liveDerivedMarks(topology: topology, network: network);
  Set<String>? itemsOf(LiveMarkKind kind) =>
      marks.where((m) => m.kind == kind).singleOrNull?.itemIds;

  test('a node needs attention when it is offline or on a weak Wi-Fi backhaul',
      () {
    expect(itemsOf(LiveMarkKind.attention),
        {nodeOnMap(weakNode), nodeOnMap(offlineNode)});
  });

  test('the offline devices', () {
    expect(itemsOf(LiveMarkKind.offlineDevices),
        {deviceOnMap('BB:00:00:00:00:06')});
  });

  test('a weak signal is an online Wi-Fi device whose signal is poor', () {
    expect(itemsOf(LiveMarkKind.weakSignal), {deviceOnMap('BB:00:00:00:00:02')},
        reason: 'not the offline one, not the wired one, and not a `0` '
            'reading, which means no reading');
  });

  test('by connection, of the devices online now', () {
    expect(itemsOf(LiveMarkKind.wired), {deviceOnMap('BB:00:00:00:00:01')});
    expect(itemsOf(LiveMarkKind.band24), {deviceOnMap('BB:00:00:00:00:02')});
    expect(itemsOf(LiveMarkKind.band6), {deviceOnMap('BB:00:00:00:00:04')});
    expect(itemsOf(LiveMarkKind.mlo), {deviceOnMap('BB:00:00:00:00:05')});
    expect(
        itemsOf(LiveMarkKind.band5),
        {
          deviceOnMap('BB:00:00:00:00:03'),
          deviceOnMap('BB:00:00:00:00:07'),
        },
        reason: 'an MLO device is under MLO, not under one of its bands');
  });

  test('by device type: one mark per type on the network, most devices first',
      () {
    final types = marks.where((m) => m.kind == LiveMarkKind.deviceType);
    expect(types.first.category, DeviceCategory.phone);
    expect(types.first.itemIds, {
      deviceOnMap('BB:00:00:00:00:02'),
      deviceOnMap('BB:00:00:00:00:03'),
      deviceOnMap('BB:00:00:00:00:07'),
    });
    expect(types.map((m) => m.category), [
      DeviceCategory.phone, // 3
      DeviceCategory.computer, // 2
      DeviceCategory.tablet, // 1, before the TV by the type's own order
      DeviceCategory.tv, // 1
    ]);
  });

  test('marks come in a fixed order, and an empty one is left out', () {
    final quiet = MeshNetwork(
      master: MasterNode(
        deviceId: routerId,
        model: 'MR7500',
        connectedClients: [device('BB:00:00:00:00:03', type: '1')],
      ),
    );
    final quietMarks = liveDerivedMarks(
      topology: UspTopologyBuilder.buildFromMeshNetwork(
          meshNetwork: quiet, info: testSystemInfoData.model),
      network: quiet,
    );

    expect(quietMarks.map((m) => m.kind),
        [LiveMarkKind.band5, LiveMarkKind.deviceType]);
    expect(marks.map((m) => m.kind).toSet().toList(), [
      LiveMarkKind.attention,
      LiveMarkKind.offlineDevices,
      LiveMarkKind.weakSignal,
      LiveMarkKind.wired,
      LiveMarkKind.band24,
      LiveMarkKind.band5,
      LiveMarkKind.band6,
      LiveMarkKind.mlo,
      LiveMarkKind.deviceType,
    ]);
  });

  test('every mark names a set of items the map draws', () {
    final onMap = {for (final GraphNode n in topology.nodes) n.id};
    for (final mark in marks) {
      expect(onMap.containsAll(mark.itemIds), isTrue, reason: '${mark.id}');
      expect(mark.itemIds, isNotEmpty, reason: '${mark.id}');
    }
  });
}
