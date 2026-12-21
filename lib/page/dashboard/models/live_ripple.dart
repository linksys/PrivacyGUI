import 'package:privacy_gui/page/_shared/utils/mesh_backhaul_link.dart';
import 'package:privacy_gui/page/topology/helpers/topology_edge_strength.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The ripple Live asks of an item on its map (#2145), through the living
/// view's `nodeRippleBuilder` (ui_kit 3.10.0, linksys/privacyGUI-UI-kit#172).
///
/// A ripple says what it means, never a colour or a size: the visual language
/// turns the tone into its own green, amber or red, and the three numbers into
/// its own strength, reach and period.
///
/// - **The router says whether the Internet is up.** Up is a slow green beat,
///   in place of the theme's own ripple there; down is red, stronger and
///   faster.
/// - **A device on Wi‑Fi, and a node on a Wi‑Fi backhaul, ripple their
///   signal**, as the graph view's nodes do (Austin, 2026-12-22): the better
///   the signal, the stronger and faster. The tone is the line's, from the
///   same [edgeStrengthFromRssi] the builder gives that line, so the ripple
///   always agrees with the line and the state ring round the disc: strong
///   green, good amber, weak red.
/// - **What has no signal to show is still**: anything offline (Austin,
///   2026-12-22: an offline item does not ripple), a wire, a backhaul whose
///   medium firmware did not name (its line is drawn neutral), and a reading
///   too weak to grade or absent.
TopologyRipple? liveNodeRipple(GraphNode node, {required bool internetUp}) {
  switch (node.styleSlot) {
    case TopologySlots.master:
      return internetUp ? _internetUp : _internetDown;
    case TopologySlots.slave:
      if (node.status == NodeState.inactive) return null;
      final link = node.metadata?['backhaulLinkType'] as String?;
      if (!hasNamedMeshBackhaulMedium(link) || isMeshBackhaulEthernet(link)) {
        return null;
      }
      return _signalRipple(node.metadata?['backhaulSignalStrength'] as int?);
    case TopologySlots.device:
      if (node.status == NodeState.inactive) return null;
      if (node.metadata?['isWifi'] != true) return null;
      return _signalRipple(node.metadata?['signalStrength'] as int?);
    default:
      return null;
  }
}

/// A Wi‑Fi link's signal as a ripple, graded as its line is.
TopologyRipple? _signalRipple(int? rssi) =>
    switch (edgeStrengthFromRssi(rssi)) {
      EdgeStrength.strong => _signalStrong,
      EdgeStrength.good => _signalGood,
      EdgeStrength.weak => _signalWeak,
      EdgeStrength.unknown || null => null,
    };

const _internetUp = TopologyRipple(
  tone: TopologyRippleTone.success,
  intensity: 0.35,
  reach: 0.4,
  rate: 0.2,
);

const _internetDown = TopologyRipple(
  tone: TopologyRippleTone.danger,
  intensity: 1,
  reach: 0.8,
  rate: 0.85,
);

const _signalStrong = TopologyRipple(
  tone: TopologyRippleTone.success,
  intensity: 0.8,
  reach: 0.5,
  rate: 0.7,
);

const _signalGood = TopologyRipple(
  tone: TopologyRippleTone.warning,
  intensity: 0.5,
  reach: 0.4,
  rate: 0.45,
);

const _signalWeak = TopologyRipple(
  tone: TopologyRippleTone.danger,
  intensity: 0.3,
  reach: 0.3,
  rate: 0.2,
);
