import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/dashboard/models/live_ripple.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// What Live asks each item on its map to ripple (#2145): only what needs a
/// look, so that a ripple means something.
void main() {
  GraphNode node(String slot, {NodeState status = NodeState.active}) =>
      GraphNode(
          id: '$slot-$status', name: slot, styleSlot: slot, status: status);

  final router = node(TopologySlots.master);

  group('the router says whether the Internet is up', () {
    test('up is a calm green beat', () {
      final up = liveNodeRipple(router, internetUp: true)!;
      expect(up.tone, TopologyRippleTone.success);
    });

    test('up is as strong as a node\'s strongest signal: it sends Wi-Fi too',
        () {
      final up = liveNodeRipple(router, internetUp: true)!;
      final strongNode = liveNodeRipple(
        GraphNode(
          id: 'node',
          name: 'node',
          styleSlot: TopologySlots.slave,
          metadata: const {
            'backhaulLinkType': 'Wi-Fi',
            'backhaulSignalStrength': -50,
          },
        ),
        internetUp: true,
      )!;
      expect(up.intensity, greaterThanOrEqualTo(strongNode.intensity));
      expect(up.rate, greaterThanOrEqualTo(strongNode.rate));
    });

    test('down is red, stronger and faster than up', () {
      final up = liveNodeRipple(router, internetUp: true)!;
      final down = liveNodeRipple(router, internetUp: false)!;
      expect(down.tone, TopologyRippleTone.danger);
      expect(down.intensity, greaterThan(up.intensity));
      expect(down.rate, greaterThan(up.rate));
    });
  });

  group('a node ripples its backhaul\'s signal, in its line\'s tone', () {
    GraphNode meshNode(
            {String? link = 'Wi-Fi', int? rssi, bool online = true}) =>
        GraphNode(
          id: 'node-$link-$rssi-$online',
          name: 'node',
          styleSlot: TopologySlots.slave,
          status: online ? NodeState.active : NodeState.inactive,
          metadata: {
            'backhaulLinkType': link,
            'backhaulSignalStrength': rssi,
          },
        );

    TopologyRipple? of(GraphNode node) =>
        liveNodeRipple(node, internetUp: true);

    test('strong is green, good amber, weak red, as a device\'s is', () {
      expect(of(meshNode(rssi: -50))!.tone, TopologyRippleTone.success);
      expect(of(meshNode(rssi: -68))!.tone, TopologyRippleTone.warning);
      expect(of(meshNode(rssi: -75))!.tone, TopologyRippleTone.danger);
    });

    test('a wired backhaul, an unnamed one and no reading are still', () {
      expect(of(meshNode(link: 'Ethernet', rssi: -50)), isNull);
      expect(of(meshNode(link: null, rssi: -50)), isNull,
          reason: 'an unnamed medium draws a neutral line');
      expect(of(meshNode()), isNull);
    });

    test('an offline node is still, whatever its last reading', () {
      expect(of(meshNode(rssi: -50, online: false)), isNull);
    });
  });

  test('a device never ripples: it takes the signal, its node sends it', () {
    for (final rssi in [-50, -68, -75, null]) {
      for (final online in [true, false]) {
        final device = GraphNode(
          id: 'client-$rssi-$online',
          name: 'device',
          styleSlot: TopologySlots.device,
          status: online ? NodeState.active : NodeState.inactive,
          metadata: {
            'isWifi': true,
            if (rssi != null) 'signalStrength': rssi,
          },
        );
        expect(liveNodeRipple(device, internetUp: true), isNull,
            reason: '$rssi dBm, online: $online');
      }
    }
  });
}
