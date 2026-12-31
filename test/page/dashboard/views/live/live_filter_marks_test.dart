import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_filter_marks.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_topo_api.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_state.dart';

import '../../../../mocks/live_topo_api_fake.dart';
import '../../../../mocks/test_data/scenes/cards_scene_data.dart';

/// The device list's filter as a component of Live's map (#2153, #2145).
/// The fixture's devices: 01 and 05 wired, the rest on Wi‑Fi, 06 offline.
void main() {
  late FakeLiveTopoApi map;
  late LiveFilterMarks marks;
  final devices = testMeshNetwork.master.connectedClients;

  setUp(() {
    map = FakeLiveTopoApi();
    marks = LiveFilterMarks(map);
  });

  test('holds one standing highlight from the start, lighting nothing', () {
    final lit = map.held.single;
    expect(lit.layer, LiveTopoLayer.standing);
    expect(lit.items, isEmpty);
  });

  test('lights the devices the filter keeps, with their lines, in its place',
      () {
    marks.show(
      devices: devices,
      filter: const DeviceFilterConfig(connections: {ConnectionType.wired}),
      lineOf: (device) => 'Wired ${device.mac.substring(15)}',
    );

    final lit = map.held.single;
    expect(lit.items, {
      LiveTopoItem.device('AA:BB:CC:DD:EE:01'),
      LiveTopoItem.device('AA:BB:CC:DD:EE:05'),
    });
    expect(lit.lines, {
      LiveTopoItem.device('AA:BB:CC:DD:EE:01'): 'Wired 01',
      LiveTopoItem.device('AA:BB:CC:DD:EE:05'): 'Wired 05',
    });
    expect(map.highlights, hasLength(1), reason: 'updated, not taken again');
  });

  test('with no dimension set it lights nothing', () {
    marks.show(
      devices: devices,
      filter: const DeviceFilterConfig(),
      lineOf: (_) => 'never',
    );

    expect(map.held.single.items, isEmpty);
  });

  test('gone, it lets go of its highlight', () {
    final lit = map.held.single;
    marks.dispose();
    expect(lit.released, isTrue);
  });
}
