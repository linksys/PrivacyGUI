import 'package:privacy_gui/core/utils/wifi.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/utils/mesh_backhaul_link.dart';

/// Whether a mesh node needs the user's attention (#2153): it is offline, or
/// its Wi‑Fi backhaul's signal is at the lowest level the backhaul indicator
/// shows ([NodeSignalLevel.poor]).
///
/// One rule for the map's alert state and for Live's "needs attention" chip,
/// so the two cannot disagree. The router has no backhaul and is never one.
/// A wired backhaul has no signal to be weak, and a `0` reading is no reading
/// ([getWifiSignalLevel] grades it [NodeSignalLevel.none]), so neither counts.
bool nodeNeedsAttention(NodeEntity node) {
  if (node is! SlaveNode) return false;
  if (!node.isOnline) return true;
  if (isMeshBackhaulEthernet(node.backhaul.linkType)) return false;
  return getWifiSignalLevel(node.backhaul.signalStrength) ==
      NodeSignalLevel.poor;
}
