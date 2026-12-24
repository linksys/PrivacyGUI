import 'package:privacy_gui/core/utils/wifi.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/utils/mesh_backhaul_link.dart';

/// Whether a mesh node needs the user's attention (#2153): it is offline, or
/// its Wi‑Fi backhaul's signal is at the lowest level the backhaul indicator
/// shows ([NodeSignalLevel.poor]).
///
/// What the map draws in its alert state, and what a node's spoken label
/// says. The router has no backhaul and is never one.
/// A wired backhaul has no signal to be weak, and a `0` reading is no reading
/// ([getWifiSignalLevel] grades it [NodeSignalLevel.none]), so neither counts.
bool nodeNeedsAttention(NodeEntity node) {
  if (node is! SlaveNode) return false;
  if (!node.isOnline) return true;
  if (isMeshBackhaulEthernet(node.backhaul.linkType)) return false;
  return getWifiSignalLevel(node.backhaul.signalStrength) ==
      NodeSignalLevel.poor;
}

/// How far above the grading's poor threshold ([rssiFair]) a node already in
/// alert has to climb before it leaves it, in dB.
const kAttentionReleaseMarginDb = 3;

/// The nodes of [nodes] that need attention now, by `deviceId`, given those
/// that did at the last reading ([previous]).
///
/// A node enters as [nodeNeedsAttention] says, and one already in leaves only
/// once its backhaul reads [kAttentionReleaseMarginDb] above the poor
/// threshold: a reading that hovers at -78 dBm would otherwise flip the
/// node's state, its tone, its spoken label and its ripple on every refresh
/// (review finding 8). A wired backhaul, and a reading that is not an RSSI —
/// none, 0 or an SNR — take the plain rule, with nothing to hold them.
Set<String> nextNodeAttention(
  Iterable<SlaveNode> nodes,
  Set<String> previous,
) =>
    {
      for (final node in nodes)
        if (previous.contains(node.deviceId)
            ? _stillNeedsAttention(node)
            : nodeNeedsAttention(node))
          node.deviceId,
    };

bool _stillNeedsAttention(SlaveNode node) {
  if (!node.isOnline) return true;
  if (isMeshBackhaulEthernet(node.backhaul.linkType)) return false;
  final rssi = node.backhaul.signalStrength;
  if (rssi == null || rssi >= 0) return nodeNeedsAttention(node);
  return rssi < rssiFair + kAttentionReleaseMarginDb;
}
