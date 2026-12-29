import 'package:privacy_gui/core/utils/wifi.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/utils/mesh_backhaul_link.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The ripple Live asks of an item on its map (#2145), through the living
/// view's `nodeRippleBuilder` (ui_kit 3.10.0, linksys/privacyGUI-UI-kit#172).
///
/// A ripple says what it means, never a colour or a size: the visual language
/// turns the tone into its own green or red, and the three numbers into its
/// own strength, reach and period.
///
/// **A signal is graded by the app's one RSSI grading** (Austin, 2026-12-22:
/// no grading of Live's own): [getWifiSignalLevel], and toned as that
/// grading's own colours are (`NodeSignalLevel.resolveColor`) — excellent and
/// good green, fair and poor red. The better the grade, the stronger and
/// faster the ripple.
///
/// - **The router: the Internet first, then its stations' signal.** Down is
///   red, the strongest and fastest. Up is graded by [liveRouterSignal], the
///   median of what its stations read, as a node's backhaul is; with no
///   station to grade, it beats as an excellent signal: the router sends
///   Wi‑Fi too.
/// - **A node on a Wi‑Fi backhaul ripples its backhaul's grade.**
/// - **A device never ripples**: a ripple is a signal sent, and a device takes
///   the signal its node sends.
/// - **What has no signal to show is still**: anything offline, a wired
///   backhaul, one whose medium firmware did not name (its line is drawn
///   neutral), and no reading.
TopologyRipple? liveNodeRipple(
  GraphNode node, {
  required bool internetUp,
  int? routerSignal,
}) {
  switch (node.styleSlot) {
    case TopologySlots.master:
      if (!internetUp) return _internetDown;
      return routerSignal == null
          ? _byLevel[NodeSignalLevel.excellent]
          : _signalRipple(routerSignal);
    case TopologySlots.slave:
      if (node.status == NodeState.inactive) return null;
      final link = node.metadata?['backhaulLinkType'] as String?;
      if (!hasNamedMeshBackhaulMedium(link) || isMeshBackhaulEthernet(link)) {
        return null;
      }
      return _signalRipple(node.metadata?['backhaulSignalStrength'] as int?);
    default:
      return null;
  }
}

/// The router's signal: the median of what its online Wi‑Fi stations read,
/// so that one far device does not grade the router, as a mean lets one
/// near device hide the rest. Null with none to read.
///
/// Only RSSI counts: a reading of 0 is no reading, and a positive one is an
/// SNR, on another scale (see [getWifiSignalLevel]).
int? liveRouterSignal(Iterable<ClientDevice> stations) {
  final readings = [
    for (final station in stations)
      if (station.isActive && station.isWifi)
        if (station.signalStrength case final rssi? when rssi < 0) rssi,
  ]..sort();
  if (readings.isEmpty) return null;
  final middle = readings.length ~/ 2;
  return readings.length.isOdd
      ? readings[middle]
      : ((readings[middle - 1] + readings[middle]) / 2).round();
}

/// A Wi‑Fi reading as a ripple, by the app's one grading.
TopologyRipple? _signalRipple(int? rssi) =>
    rssi == null ? null : _byLevel[getWifiSignalLevel(rssi)];

/// One ripple per grade the grading gives a Wi‑Fi reading; `wired` and
/// `none` are not grades of a signal, so they have none.
const _byLevel = {
  NodeSignalLevel.excellent: TopologyRipple(
    tone: TopologyRippleTone.success,
    intensity: 0.8,
    reach: 0.5,
    rate: 0.7,
  ),
  NodeSignalLevel.good: TopologyRipple(
    tone: TopologyRippleTone.success,
    intensity: 0.6,
    reach: 0.45,
    rate: 0.55,
  ),
  NodeSignalLevel.fair: TopologyRipple(
    tone: TopologyRippleTone.danger,
    intensity: 0.45,
    reach: 0.4,
    rate: 0.4,
  ),
  NodeSignalLevel.poor: TopologyRipple(
    tone: TopologyRippleTone.danger,
    intensity: 0.3,
    reach: 0.3,
    rate: 0.25,
  ),
};

const _internetDown = TopologyRipple(
  tone: TopologyRippleTone.danger,
  intensity: 1,
  reach: 0.8,
  rate: 0.85,
);
