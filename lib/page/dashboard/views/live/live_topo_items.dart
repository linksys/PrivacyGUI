import 'package:flutter/widgets.dart';
import 'package:privacy_gui/page/dashboard/models/live_filter.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_topo_api.dart';
import 'package:privacy_gui/page/topology/helpers/node_identifier.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:privacy_gui/page/topology/helpers/topology_subtitle.dart';
import 'package:ui_kit_library/ui_kit.dart';

// Between the nodes Live's map draws and the items its components name them
// by ([LiveTopoItem]), for Live's side of [LiveTopoApi]. The map's own ids stay
// on this side.

/// What a component knows [node] by, or null for one it cannot name. By the
/// slot the builder stated (`UspTopologyBuilder`): the router, a mesh node by
/// its device id, a device by its MAC.
LiveTopoItem? liveTopoItemOf(GraphNode node) {
  if (node.isExternal) return null;
  return switch (node.styleSlot) {
    TopologySlots.master => const LiveTopoItem.router(),
    TopologySlots.slave => switch (node.metadata?['deviceId']) {
        final String id when id.trim().isNotEmpty => LiveTopoItem.node(id),
        _ => null,
      },
    _ => switch (liveNodeMac(node)) {
        final mac? => LiveTopoItem.device(mac),
        null => null,
      },
  };
}

/// The ids of the nodes in [topology] that [items] name.
Set<String> liveTopoIdsOf(GraphData topology, Set<LiveTopoItem> items) => {
      for (final node in topology.nodes)
        if (liveTopoItemOf(node) case final item? when items.contains(item))
          node.id,
    };

/// [node] as the map draws it, or null for one a component cannot name.
/// [subtitle] is the line the map draws beside its name, worked out here
/// when not given.
LiveTopoEntry? liveTopoEntryOf(
  BuildContext context,
  GraphNode node, {
  String? subtitle,
}) {
  final item = liveTopoItemOf(node);
  if (item == null) return null;
  return LiveTopoEntry(
    item: item,
    name: node.name,
    subtitle: subtitle ?? TopologySubtitle.build(context, node),
    key: topologyNodeIdentifierKey(node.identifier, node.id),
  );
}
