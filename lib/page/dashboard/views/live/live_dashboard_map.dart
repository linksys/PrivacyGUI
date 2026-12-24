import 'package:flutter/material.dart';
import 'package:privacy_gui/page/dashboard/models/live_ripple.dart';
import 'package:privacy_gui/page/topology/helpers/topology_animation.dart';
import 'package:privacy_gui/page/topology/helpers/topology_node_content_builder.dart';
import 'package:privacy_gui/page/topology/helpers/topology_node_order.dart';
import 'package:privacy_gui/page/topology/helpers/topology_spoken_label.dart';
import 'package:privacy_gui/page/topology/views/topology_node_menus.dart';
import 'package:privacy_gui/page/topology/helpers/node_identifier.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The map the Live dashboard is built around (#2145): ui_kit's living view
/// (`TopologyViewMode.living`, ui_kit 3.8.0, linksys/privacyGUI-UI-kit#148;
/// each item named under its disc, a marked one with why under its name, and
/// a ripple where one is due, since 3.10.0).
///
/// The view settles the graph, lets it breathe, runs light down each link at
/// the flow the topology builder states, and lights a locked item's path
/// itself. What it reports is the lock: a tap or Enter locks an item, Escape or
/// a tap on the empty map releases it, and each change reaches
/// [onSelectionChanged] — the only callback the dashboard takes for a pick.
/// `onNodeTap` is not given, because the view fires it on every tap as well,
/// and a pick would then be handled twice.
///
/// It draws; what a lock opens is the dashboard's to decide, and the view reads
/// no `nodeDetailConfig`. Under reduced motion, and while it is out of sight,
/// it settles once and schedules nothing.
class LiveDashboardMap extends StatelessWidget {
  const LiveDashboardMap({
    super.key,
    required this.topology,
    required this.nodeMenus,
    required this.controller,
    required this.onSelectionChanged,
    required this.internetUp,
    required this.routerSignal,
    required this.lineOf,
    this.framingInsets = EdgeInsets.zero,
  });

  /// The graph to draw, or null while the router's devices are still loading.
  final GraphData? topology;

  /// The topology page's node menus (#876, #2017), or null with no graph.
  ///
  /// Built by the dashboard and handed in, not built here: the confirmation
  /// they run keeps the context they were built with, and this map is built
  /// again under another parent each time the window crosses a width class,
  /// so its own context would be gone by the time a confirmed action ran.
  final TopologyNodeMenus? nodeMenus;

  /// Shared with the dashboard, which locks and releases items through it.
  final TopologyController controller;

  /// The view locked an item (its id), or released one (null).
  final ValueChanged<String?> onSelectionChanged;

  /// Whether the router reaches the Internet, which its ripple says
  /// ([liveNodeRipple]).
  final bool internetUp;

  /// What the router's stations read, as one figure ([liveRouterSignal]), or
  /// null with none to read: graded into its ripple while the Internet is up.
  final int? routerSignal;

  /// The line under an item's name: why a search or a filter lit it, and
  /// nothing for an item they did not.
  final String? Function(GraphNode node) lineOf;

  /// The part of the map a panel of the dashboard's covers, which the view
  /// keeps a locked path clear of: the tablet drawer's 400px on the right.
  final EdgeInsets framingInsets;

  @override
  Widget build(BuildContext context) {
    final topology = this.topology;
    final nodeMenus = this.nodeMenus;
    if (topology == null || nodeMenus == null) {
      return const Center(child: AppLoader());
    }

    return withTopologyAnimation(
      context,
      AppTopology(
        topology: topology,
        viewMode: TopologyViewMode.living,
        // The topology page's rule: a device is drawn while there is room to
        // touch it and folded into its node's count below that, and pinch zoom
        // (`interactive`) or a tap on the count is how a viewer opens a fold.
        leafVisibility: LeafVisibility.adaptive,
        enableAnimation: true,
        // Pan and zoom: Live has no drag-to-resize grid for the viewer to
        // fight with, which is the reason the dashboard card turns them off.
        interactive: true,
        controller: controller,
        nodeContentBuilder: TopologyNodeContentBuilder.build,
        nodeComparator: TopologyNodeOrder.compare,
        // The external node is the one node with nothing to show.
        nodeTapFilter: (node) => !node.isExternal,
        onSelectionChanged: onSelectionChanged,
        framingInsets: framingInsets,
        semanticLabelBuilder: (node) => topologySpokenLabel(context, node),
        // A line only under what is marked, saying why: under every name, the
        // tree's subtitle read as too much on a map (Austin, 2026-12-22).
        nodeSubtitleBuilder: lineOf,
        // Lines at least 90 px, where the kit's own floor for Flat is 1.4
        // times the root's radius, about 45 px: with a few items the map read
        // as crowded round the router (Austin, 2026-12-22). Live's alone; the
        // topology page and card keep the kit's.
        livingConfig: const TopologyLivingConfig(minEdgeLength: 90),
        nodeRippleBuilder: (node) => liveNodeRipple(node,
            internetUp: internetUp, routerSignal: routerSignal),
        nodeMenuBuilder: nodeMenus.builder,
        onNodeMenuSelected: nodeMenus.onSelected,
        // Each item's menu button by its item's own identifier, for a test
        // and E2E to open one item's menu (#2180).
        nodeMenuIdentifierBuilder: (node) => switch (node.identifier) {
          final identifier? => topologyNodeMenuIdentifier(identifier),
          null => null,
        },
      ),
    );
  }
}
