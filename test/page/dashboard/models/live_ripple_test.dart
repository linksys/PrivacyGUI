import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/wifi_connection_info.dart';
import 'package:privacy_gui/page/dashboard/models/live_ripple.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// What Live asks each item on its map to ripple (#2145). A signal is graded
/// by the app's one RSSI grading, `getWifiSignalLevel`, and toned as that
/// grading's own colours are: excellent and good green, fair and poor red.
void main() {
  // One reading in each of the grading's levels: -65, -71 and -78 are its
  // thresholds.
  const excellent = -50, good = -68, fair = -75, poor = -85;

  GraphNode meshNode({String? link = 'Wi-Fi', int? rssi, bool online = true}) =>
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

  final router = GraphNode(
    id: 'gateway',
    name: 'router',
    styleSlot: TopologySlots.master,
  );

  TopologyRipple? ofNode(GraphNode node) =>
      liveNodeRipple(node, internetUp: true);

  group('a node ripples its backhaul\'s grade', () {
    test('excellent and good are green, fair and poor red', () {
      expect(
          ofNode(meshNode(rssi: excellent))!.tone, TopologyRippleTone.success);
      expect(ofNode(meshNode(rssi: good))!.tone, TopologyRippleTone.success);
      expect(ofNode(meshNode(rssi: fair))!.tone, TopologyRippleTone.danger);
      expect(ofNode(meshNode(rssi: poor))!.tone, TopologyRippleTone.danger);
    });

    test('the better the grade, the stronger and faster', () {
      final ripples = [
        for (final rssi in [excellent, good, fair, poor])
          ofNode(meshNode(rssi: rssi))!,
      ];
      for (var i = 1; i < ripples.length; i++) {
        expect(ripples[i - 1].intensity, greaterThan(ripples[i].intensity));
        expect(ripples[i - 1].rate, greaterThan(ripples[i].rate));
      }
    });

    test('a wired backhaul, an unnamed one and no reading are still', () {
      expect(ofNode(meshNode(link: 'Ethernet', rssi: excellent)), isNull);
      expect(ofNode(meshNode(link: null, rssi: excellent)), isNull,
          reason: 'an unnamed medium draws a neutral line');
      expect(ofNode(meshNode()), isNull);
      expect(ofNode(meshNode(rssi: 0)), isNull, reason: '0 is no reading');
    });

    test('an offline node is still, whatever its last reading', () {
      expect(ofNode(meshNode(rssi: excellent, online: false)), isNull);
    });
  });

  group('the router: the Internet first, then its stations\' signal', () {
    test('down is red, the strongest and fastest, whatever the signal', () {
      final down =
          liveNodeRipple(router, internetUp: false, routerSignal: excellent)!;
      expect(down.tone, TopologyRippleTone.danger);
      for (final rssi in [excellent, good, fair, poor]) {
        final node = ofNode(meshNode(rssi: rssi))!;
        expect(down.intensity, greaterThan(node.intensity));
        expect(down.rate, greaterThan(node.rate));
      }
    });

    test('up is graded by its stations\' signal, as a node\'s backhaul is', () {
      for (final rssi in [excellent, good, fair, poor]) {
        expect(
          liveNodeRipple(router, internetUp: true, routerSignal: rssi),
          ofNode(meshNode(rssi: rssi)),
          reason: '$rssi dBm',
        );
      }
    });

    test('up with no station to grade beats as an excellent signal', () {
      expect(liveNodeRipple(router, internetUp: true),
          ofNode(meshNode(rssi: excellent)));
    });
  });

  group('the router\'s signal is its stations\' median', () {
    ClientDevice station(int? rssi, {bool online = true, bool wifi = true}) =>
        ClientDevice(
          mac: 'AA:BB:CC:00:00:${(rssi ?? 0).abs()}',
          ip: '192.168.1.2',
          hostName: 'station',
          isActive: online,
          connectionType: wifi ? ConnectionType.wifi : ConnectionType.wired,
          wifi: wifi ? WifiConnectionInfo(signalStrength: rssi) : null,
        );

    test('the middle reading, so one far device does not grade the router', () {
      expect(liveRouterSignal([station(-45), station(-55), station(-88)]), -55);
    });

    test('an even count takes the mean of the middle two', () {
      expect(liveRouterSignal([station(-50), station(-60)]), -55);
    });

    test('offline, wired, 0 and positive readings are left out', () {
      expect(
        liveRouterSignal([
          station(-60),
          station(-40, online: false),
          station(null, wifi: false),
          station(0),
          station(30),
        ]),
        -60,
      );
    });

    test('no station is no signal', () {
      expect(liveRouterSignal(const []), isNull);
      expect(liveRouterSignal([station(-50, online: false)]), isNull);
    });
  });

  test('a device never ripples: it takes the signal, its node sends it', () {
    for (final rssi in [excellent, good, fair, poor, null]) {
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
