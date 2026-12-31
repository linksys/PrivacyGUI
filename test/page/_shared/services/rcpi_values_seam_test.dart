import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/generated/data_elements_network.g.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/services/mesh_topology_builder.dart';

import '../../../mocks/test_data/data_elements_test_data.dart';

/// RCPI as DataElements reports it: the measured range 0–220, the reserved
/// 221–254 and "not available" 255, and an absent reading.
const _rcpi = <int?>[
  null,
  0,
  1,
  2,
  3,
  108,
  110,
  180,
  219,
  220,
  221,
  222,
  254,
  255
];

/// What a station's and a backhaul's RCPI become once the mesh topology
/// builder has read them: each client's signal in dBm (or none), and each
/// satellite's backhaul signal. Real [MeshTopologyBuilder] over DataElements
/// rows (#2220).
///
/// Pinned on `f164885a9`, before the RCPI conversion moves out of
/// `lib/core/utils/` into the connection layer.
void main() {
  test('a client station\'s RCPI and a satellite backhaul\'s RCPI', () {
    final out = <String>[];
    for (final rcpi in _rcpi) {
      final network = DataElementsNetwork(items: [
        DataElementsTestData.node(
          instance: '1',
          id: 'AA:BB:CC:DD:EE:01',
          model: 'M60',
          manufacturer: 'Linksys',
          serialNumber: 'SN1',
          softwareVersion: '2.0.4',
          bssList: [
            DataElementsTestData.bss(
              'Device.WiFi.DataElements.Network.Device.1.',
              bssid: 'AA:BB:CC:DD:EE:01',
              ssid: 'Home',
              // A station row always carries a reading: null stands for 0.
              stations: [(mac: '11:22:33:44:55:01', rcpi: rcpi ?? 0)],
            ),
          ],
        ),
        DataElementsTestData.node(
          instance: '2',
          id: 'AA:BB:CC:DD:EE:02',
          model: 'M60',
          manufacturer: 'Linksys',
          serialNumber: 'SN2',
          softwareVersion: '2.0.4',
          linkType: 'Wi-Fi',
          parentDeviceId: 'AA:BB:CC:DD:EE:01',
          backhaulStaMac: 'AA:BB:CC:DD:EE:02',
          rcpi: rcpi,
          uplinkRate: 500000,
          downlinkRate: 600000,
          statsTimeStamp: DateTime.parse('2026-12-31T10:00:00Z'),
          bssList: const [],
        ),
      ]);
      final result = MeshTopologyBuilder.build(network);
      final slave = result.nodes.whereType<SlaveNode>().single;
      out.add('$rcpi: client '
          '${result.clientSignalMap['11:22:33:44:55:01'] ?? 'none'}, '
          'backhaul ${slave.backhaul.signalStrength ?? 'none'} '
          '(hasInfo ${slave.backhaul.hasInfo})');
    }
    expect(out, _expected);
  });
}

// Read from a run on the base (f164885a9).
const _expected = <String>[
  'null: client none, backhaul none (hasInfo true)',
  '0: client none, backhaul none (hasInfo true)',
  '1: client -110, backhaul -110 (hasInfo true)',
  '2: client -109, backhaul -109 (hasInfo true)',
  '3: client -109, backhaul -109 (hasInfo true)',
  '108: client -56, backhaul -56 (hasInfo true)',
  '110: client -55, backhaul -55 (hasInfo true)',
  '180: client -20, backhaul -20 (hasInfo true)',
  '219: client -1, backhaul -1 (hasInfo true)',
  '220: client 0, backhaul 0 (hasInfo true)',
  '221: client none, backhaul none (hasInfo true)',
  '222: client none, backhaul none (hasInfo true)',
  '254: client none, backhaul none (hasInfo true)',
  '255: client none, backhaul none (hasInfo true)',
];
