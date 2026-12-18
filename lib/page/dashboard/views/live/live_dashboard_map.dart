import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/admin/providers/system_info_data_provider.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/topology/helpers/topology_animation.dart';
import 'package:privacy_gui/page/topology/helpers/topology_node_content_builder.dart';
import 'package:privacy_gui/page/topology/helpers/topology_node_order.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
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
/// so no `nodeDetailConfig` is given and every tap reaches [onNodeTap].
class LiveDashboardMap extends ConsumerWidget {
  const LiveDashboardMap({
    super.key,
    required this.controller,
    required this.onNodeTap,
  });

  /// Shared with the dashboard, which lights a picked item's path through it.
  final TopologyController controller;

  /// A node was tapped: the graph it was drawn from, and its id.
  final void Function(GraphData topology, String nodeId) onNodeTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meshNetwork = ref.watch(devicesDataProvider).valueOrNull?.meshNetwork;
    final info = ref.watch(systemInfoDataProvider).valueOrNull?.model;
    if (meshNetwork == null || info == null) {
      return const Center(child: AppLoader());
    }

    final topology = UspTopologyBuilder.buildFromMeshNetwork(
      meshNetwork: meshNetwork,
      info: info,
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
        onNodeTap: (nodeId) => onNodeTap(topology, nodeId),
      ),
    );
  }
}
