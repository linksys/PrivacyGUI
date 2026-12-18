import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/add_nodes/views/add_nodes_entry.dart';
import 'package:privacy_gui/page/topology/helpers/topology_animation.dart';
import 'package:privacy_gui/page/topology/helpers/topology_node_content_builder.dart';
import 'package:privacy_gui/page/topology/helpers/topology_node_order.dart';
import 'package:privacy_gui/page/topology/views/topology_node_menus.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The map the Live dashboard is built around (#2145).
///
/// **The one place that changes when ui_kit's living view ships**
/// (linksys/privacyGUI-UI-kit#148): until then this draws the graph view the
/// topology page draws, and the path of a picked item is lit by
/// [TopologyController.highlight], which keeps the picked nodes at full
/// strength and recedes the rest.
///
/// It draws, and reports taps; what a tap opens is the dashboard's to decide,
/// so no `nodeDetailConfig` is given and every tap reaches [onNodeTap]. The
/// graph is handed in rather than read here, because the dashboard reads a
/// pick against the same graph the map draws.
class LiveDashboardMap extends ConsumerWidget {
  const LiveDashboardMap({
    super.key,
    required this.topology,
    required this.meshNetwork,
    required this.controller,
    required this.onNodeTap,
  });

  /// The graph to draw, or null while the router's devices are still loading.
  final GraphData? topology;

  /// The mesh [topology] was built from, which the node menus act on.
  final MeshNetwork? meshNetwork;

  /// Shared with the dashboard, which lights a picked item's path through it.
  final TopologyController controller;

  /// A node was tapped: its id.
  final ValueChanged<String> onNodeTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topology = this.topology;
    final meshNetwork = this.meshNetwork;
    if (topology == null || meshNetwork == null) {
      return const Center(child: AppLoader());
    }

    // The topology page's menus (#876, #2017), built by the same function.
    final nodeMenus = topologyNodeMenus(
      context,
      ref,
      topology: topology,
      meshNetwork: meshNetwork,
      openAddNodes: addNodesEntryOf(
        context,
        ref,
        open: () => context.pushNamed(RouteNamed.addNodes),
      ),
    );

    return withTopologyAnimation(
      context,
      AppTopology(
        topology: topology,
        viewMode: TopologyViewMode.graph,
        layoutMode: LayoutRecommendation.auto,
        // The topology page's rule: a device is drawn while there is room to
        // touch it and folded into its node's count below that, and pinch zoom
        // (`interactive`) is how a viewer opens a fold again.
        leafVisibility: LeafVisibility.adaptive,
        nodeRendererRegistry: NodeRendererRegistry.unified,
        enableAnimation: true,
        // Pan and zoom: Live has no drag-to-resize grid for the viewer to
        // fight with, which is the reason the dashboard card turns them off.
        interactive: true,
        controller: controller,
        nodeContentBuilder: TopologyNodeContentBuilder.build,
        nodeComparator: TopologyNodeOrder.compare,
        // The external node is the one node with nothing to show.
        nodeTapFilter: (node) => !node.isExternal,
        onNodeTap: onNodeTap,
        nodeMenuBuilder: nodeMenus.builder,
        onNodeMenuSelected: nodeMenus.onSelected,
      ),
    );
  }
}
