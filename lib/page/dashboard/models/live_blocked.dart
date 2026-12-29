import 'package:privacy_gui/page/dashboard/models/live_filter.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:privacy_gui/page/topology/helpers/topology_tree_labels.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// [topology] with each Wi‑Fi device [filter] keeps off drawn as the map
/// draws an offline item, and marked [TopologyTreeLabels.isBlocked] so it is
/// named for why (#2180, decision 2): listed while MAC Filtering is on, left
/// off the list while Instant Privacy is.
///
/// Only a device on Wi‑Fi: the filter never keeps a wire off, and no mesh node
/// or router is ever in its list. A device shows here only while the router
/// keeps its Hosts row, about a day by the firmware's contract, so this marks
/// the blocked devices the map draws, not the whole list (decided
/// 2026-12-29).
///
/// With the filter off, or not read yet, [topology] comes back as it was.
GraphData liveWithBlocked(GraphData topology, MacFilterData? filter) {
  if (filter == null || filter.mode == MacFilterMode.disabled) return topology;
  return GraphData(
    nodes: [
      for (final node in topology.nodes)
        switch (liveNodeMac(node)) {
          final mac?
              when TopologySlots.isDevice(node) &&
                  node.metadata?['isWifi'] == true &&
                  isMacFilterBlocked(filter, mac) =>
            node.copyWith(
              status: NodeState.inactive,
              metadata: {
                ...?node.metadata,
                TopologyTreeLabels.blockedMetadataKey: true,
              },
            ),
          _ => node,
        },
    ],
    edges: topology.edges,
    lastUpdated: topology.lastUpdated,
  );
}
