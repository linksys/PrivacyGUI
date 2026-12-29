import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/dashboard/models/live_blocked.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:privacy_gui/page/topology/helpers/topology_tree_labels.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// Live's map with each Wi‑Fi device the MAC filter keeps off drawn as an
/// offline item, marked blocked (#2180, decision 2): listed while MAC
/// Filtering is on, left off the list while Instant Privacy is. A wire is never
/// kept off, and neither is a mesh node or the router.
void main() {
  const wifiMac = 'AA:BB:CC:DD:EE:02';
  const otherWifiMac = 'AA:BB:CC:DD:EE:03';
  const wiredMac = 'AA:BB:CC:DD:EE:01';

  GraphNode device(String mac, {bool wifi = true}) => GraphNode(
        id: 'client-$mac',
        name: mac,
        styleSlot: TopologySlots.device,
        status: NodeState.active,
        metadata: {'mac': mac, 'isWifi': wifi},
      );

  final router = GraphNode(
    id: 'gateway',
    name: 'router',
    styleSlot: TopologySlots.master,
    metadata: const {'mac': 'AA:00:00:00:00:01'},
  );
  final node = GraphNode(
    id: 'node',
    name: 'node',
    styleSlot: TopologySlots.slave,
    metadata: const {'mac': 'AA:00:00:00:01:01'},
  );
  final topology = GraphData(nodes: [
    router,
    node,
    device(wifiMac),
    device(otherWifiMac),
    device(wiredMac, wifi: false),
  ], edges: const []);

  Set<String> blockedIn(GraphData graph) => {
        for (final n in graph.nodes)
          if (TopologyTreeLabels.isBlocked(n)) n.id,
      };

  test('MAC Filtering blocks the Wi‑Fi devices it lists', () {
    final out = liveWithBlocked(
      topology,
      const MacFilterData(mode: MacFilterMode.deny, macs: [wifiMac]),
    );

    expect(blockedIn(out), {'client-$wifiMac'});
    final blocked = out.nodes.firstWhere((n) => n.id == 'client-$wifiMac');
    expect(blocked.status, NodeState.inactive,
        reason: 'drawn as the map draws an offline item');
    expect(blocked.metadata!['mac'], wifiMac,
        reason: 'the rest of what the map knows is kept');
    expect(out.nodes.firstWhere((n) => n.id == 'client-$otherWifiMac').status,
        NodeState.active);
  });

  test('Instant Privacy blocks the Wi‑Fi devices it leaves off its list', () {
    final out = liveWithBlocked(
      topology,
      const MacFilterData(mode: MacFilterMode.allow, macs: [wifiMac]),
    );

    expect(blockedIn(out), {'client-$otherWifiMac'},
        reason: 'not the wired device, the node or the router, which no '
            'allowed list holds either');
  });

  test('a wire is never blocked, even when MAC Filtering lists it', () {
    final out = liveWithBlocked(
      topology,
      const MacFilterData(mode: MacFilterMode.deny, macs: [wiredMac]),
    );

    expect(blockedIn(out), isEmpty);
  });

  test('MACs compare as the filter does, whatever their spelling', () {
    final out = liveWithBlocked(
      topology,
      const MacFilterData(
          mode: MacFilterMode.deny, macs: ['aa-bb-cc-dd-ee-02']),
    );

    expect(blockedIn(out), {'client-$wifiMac'});
  });

  test('with the filter off, or not read yet, the map is as it was', () {
    expect(
        liveWithBlocked(topology,
            const MacFilterData(mode: MacFilterMode.disabled, macs: [wifiMac])),
        same(topology));
    expect(liveWithBlocked(topology, null), same(topology));
  });
}
