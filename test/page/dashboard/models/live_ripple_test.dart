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

  group('a device ripples its signal, in its line\'s tone', () {
    GraphNode device({int? rssi, bool wifi = true, bool online = true}) =>
        GraphNode(
          id: 'client-$rssi-$wifi-$online',
          name: 'device',
          styleSlot: TopologySlots.device,
          status: online ? NodeState.active : NodeState.inactive,
          metadata: {
            'isWifi': wifi,
            if (rssi != null) 'signalStrength': rssi,
          },
        );

    TopologyRipple? of(GraphNode node) =>
        liveNodeRipple(node, internetUp: true);

    test('strong is green, good amber, weak red, as the line and ring are', () {
      expect(of(device(rssi: -50))!.tone, TopologyRippleTone.success);
      expect(of(device(rssi: -68))!.tone, TopologyRippleTone.warning);
      expect(of(device(rssi: -75))!.tone, TopologyRippleTone.danger);
    });

    test('the better the signal, the stronger and faster the ripple', () {
      final strong = of(device(rssi: -50))!;
      final good = of(device(rssi: -68))!;
      final weak = of(device(rssi: -75))!;
      expect(strong.intensity, greaterThan(good.intensity));
      expect(good.intensity, greaterThan(weak.intensity));
      expect(strong.rate, greaterThan(good.rate));
      expect(good.rate, greaterThan(weak.rate));
    });

    test('a signal too weak to grade, or none at all, is still', () {
      expect(of(device(rssi: -85)), isNull, reason: 'its line is neutral');
      expect(of(device(rssi: 0)), isNull, reason: '0 is no reading');
      expect(of(device()), isNull, reason: 'no reading');
    });

    test('a wired device and an offline one are still', () {
      expect(of(device(wifi: false)), isNull);
      expect(of(device(rssi: -50, online: false)), isNull);
    });
  });
}
