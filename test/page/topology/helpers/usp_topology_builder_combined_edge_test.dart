import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/models/wifi_connection_info.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/test_data/scenes/topology_scene_data.dart';

/// A device on a wire and on Wi-Fi at once is one edge of both kinds
/// (ui_kit 3.10.3, `EdgeKind.combined`, linksys/privacyGUI-UI-kit#181): its
/// looser part graded by the Wi-Fi interface's signal (#2145).
void main() {
  ClientInterfaceInfo extra(ConnectionType type,
          {int? rssi, bool active = true}) =>
      ClientInterfaceInfo(
        mac: 'AA:BB:CC:DD:EE:F1',
        ip: '192.168.1.150',
        connectionType: type,
        isActive: active,
        wifi: type == ConnectionType.wifi
            ? WifiConnectionInfo(signalStrength: rssi, band: '5GHz')
            : null,
      );

  ClientDevice device(ConnectionType primary,
          {int? rssi, List<ClientInterfaceInfo> also = const []}) =>
      ClientDevice(
        mac: 'AA:BB:CC:DD:EE:F0',
        ip: '192.168.1.149',
        hostName: 'Laptop',
        isActive: true,
        connectionType: primary,
        wifi: primary == ConnectionType.wifi
            ? WifiConnectionInfo(signalStrength: rssi, band: '5GHz')
            : null,
        additionalInterfaces: also,
      );

  GraphEdge edgeOf(ClientDevice client) =>
      UspTopologyBuilder.buildFromMeshNetwork(
        meshNetwork: MeshNetwork(
          master: MasterNode(
            deviceId: 'router',
            model: 'MR7500',
            connectedClients: [client],
          ),
        ),
        info: testSystemInfoData.model,
      ).edges.firstWhere((e) => e.targetId.startsWith('client-'));

  test('Wi-Fi and a wire at once is one combined edge, graded by the Wi-Fi',
      () {
    final edge = edgeOf(device(ConnectionType.wifi,
        rssi: -60, also: [extra(ConnectionType.wired)]));
    expect(edge.kind, EdgeKind.combined);
    expect(edge.strength, EdgeStrength.strong, reason: '-60 dBm is excellent');
  });

  test('wired first and Wi-Fi second: the second interface grades it', () {
    final edge = edgeOf(device(ConnectionType.wired,
        also: [extra(ConnectionType.wifi, rssi: -75)]));
    expect(edge.kind, EdgeKind.combined);
    expect(edge.strength, EdgeStrength.weak, reason: '-75 dBm is fair');
  });

  test('an interface that is not up does not make it combined', () {
    final edge = edgeOf(device(ConnectionType.wifi,
        rssi: -60, also: [extra(ConnectionType.wired, active: false)]));
    expect(edge.kind, EdgeKind.indirect);
  });

  test('two Wi-Fi interfaces are both looser: not combined', () {
    final edge = edgeOf(device(ConnectionType.wifi,
        rssi: -60, also: [extra(ConnectionType.wifi, rssi: -70)]));
    expect(edge.kind, EdgeKind.indirect);
  });

  test('one interface keeps its own kind', () {
    expect(edgeOf(device(ConnectionType.wired)).kind, EdgeKind.direct);
    expect(
        edgeOf(device(ConnectionType.wifi, rssi: -60)).kind, EdgeKind.indirect);
  });
}
