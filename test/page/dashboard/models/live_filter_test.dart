import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/dashboard/models/live_filter.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_state.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/test_data/scenes/cards_scene_data.dart';

/// What the device list's filter marks on Live's map (#2153). The fixture's
/// six devices: Desktop-PC (01) and Gaming-Console (05) wired, iPhone-15 (02)
/// and MacBook-Air (03) on 5 GHz, Smart-Speaker (04) on 2.4 GHz, and
/// Old-Tablet (06) offline.
void main() {
  final topology = UspTopologyBuilder.buildFromMeshNetwork(
    meshNetwork: testMeshNetwork,
    info: testSystemInfo,
  );

  /// The map's items for the fixture's devices ending in [suffixes].
  Set<String> itemsOf(GraphData topology, List<String> suffixes) => {
        for (final node in topology.nodes)
          if (suffixes.any((s) =>
              (node.metadata?['mac'] as String?)?.toUpperCase() ==
              'AA:BB:CC:DD:EE:$s'))
            node.id,
      };

  Set<String> marked(DeviceFilterConfig filter,
          {List<ClientDevice>? devices}) =>
      liveFilterItems(
        topology: topology,
        devices: devices ?? testMeshNetwork.allClients,
        filter: filter,
      );

  test('an unset filter marks nothing, though it keeps every device', () {
    expect(marked(const DeviceFilterConfig()), isEmpty);
  });

  test('a filter marks exactly the devices it keeps', () {
    expect(
      marked(const DeviceFilterConfig(connections: {ConnectionType.wired})),
      itemsOf(topology, ['01', '05']),
    );
    expect(
      marked(const DeviceFilterConfig(bands: {'5GHz'})),
      itemsOf(topology, ['02', '03']),
    );
    expect(itemsOf(topology, ['01', '05']), hasLength(2),
        reason: 'the premise: both wired devices are on the map');
  });

  test('the status alone is a filter', () {
    final offline =
        marked(const DeviceFilterConfig(status: DeviceStatusFilter.offline));
    expect(offline, itemsOf(topology, ['06']));
    expect(offline, hasLength(1),
        reason: 'the premise: the offline device is on the map');
  });

  test('the search typed on the device list does not narrow the map', () {
    expect(
      marked(const DeviceFilterConfig(
        connections: {ConnectionType.wired},
        searchQuery: 'Desktop',
      )),
      itemsOf(topology, ['01', '05']),
    );
    expect(marked(const DeviceFilterConfig(searchQuery: 'Desktop')), isEmpty,
        reason: 'a search alone sets no dimension');
  });

  test('a device the map does not draw is not marked', () {
    final elsewhere = ClientDevice(
      mac: 'AA:BB:CC:DD:EE:99',
      ip: '192.168.1.199',
      hostName: 'Not-On-The-Map',
      isActive: true,
      connectionType: ConnectionType.wired,
    );
    expect(
      marked(const DeviceFilterConfig(connections: {ConnectionType.wired}),
          devices: [...testMeshNetwork.allClients, elsewhere]),
      itemsOf(topology, ['01', '05']),
    );
  });
}
