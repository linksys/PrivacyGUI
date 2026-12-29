import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/topology/helpers/topology_node_menu.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:privacy_gui/page/topology/providers/node_reset_cleanup_notifier.dart';
import 'package:privacy_gui/page/topology/views/node_action_flow.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The node menus a topology view hands `AppTopology`: what each mesh node's
/// menu holds, and what choosing an item does.
///
/// One place for both views that draw the mesh: the topology page and the Live
/// dashboard's map (#2145). Each node gets Add nodes on the controller, its
/// own Reboot and Factory Reset (#876), and Remove node on an offline node
/// whose record can be removed (#2117); an item runs the same confirmation
/// flow wherever it was chosen. While a reset cleanup runs, every item is
/// there but waits (#2117), on both views.
typedef TopologyNodeMenus = ({
  NodeMenuBuilder builder,
  void Function(String nodeId, String value) onSelected,
});

/// The menus for [topology], drawn from [meshNetwork].
///
/// [openAddNodes] is the way into add nodes the view built with
/// `addNodesEntryOf` (#2017), or null where this firmware or this mode offers
/// none; the item is offered only when it is not. Called from `build`.
///
/// [context] is kept by `onSelected` and used after its first `await`, by the
/// confirmation flow, so it has to be the view's own — one that outlives the
/// menu — and not a menu item's or a dialog's.
TopologyNodeMenus topologyNodeMenus(
  BuildContext context,
  WidgetRef ref, {
  required GraphData topology,
  required MeshNetwork meshNetwork,
  required VoidCallback? openAddNodes,
}) {
  final cleanupRunning =
      ref.watch(nodeResetCleanupProvider.select((s) => s.isRunning));
  return (
    builder: (context, node) => topologyNodeMenu(
          node,
          canAddNodes: openAddNodes != null,
          addNodesLabel: loc(context).addNodes,
          nodeActions: switch (meshNodeOf(node, meshNetwork)) {
            final mesh? => nodeActionsOf(mesh),
            null => const {},
          },
          rebootLabel: loc(context).reboot,
          factoryResetLabel: loc(context).factoryReset,
          canRemove: switch (meshNodeOf(node, meshNetwork)) {
            SlaveNode(:final canBeRemoved) => canBeRemoved,
            _ => false,
          },
          removeLabel: loc(context).removeNode,
          enabled: !cleanupRunning,
        ),
    onSelected: (nodeId, value) {
      if (value == kTopologyMenuAddNodes) {
        openAddNodes?.call();
        return;
      }
      final graphNode = topology.nodes.where((n) => n.id == nodeId).firstOrNull;
      final mesh =
          graphNode == null ? null : meshNodeOf(graphNode, meshNetwork);
      // The topology stays where it is once the record is gone: the refetch
      // drops the node from it (#2117).
      if (value == kTopologyMenuRemove) {
        if (mesh case final SlaveNode slave when slave.canBeRemoved) {
          confirmAndRemoveNode(context, ref, slave);
        }
        return;
      }
      final action = topologyMenuNodeAction(value);
      if (action == null || mesh == null) return;
      // The topology stays where it is once a command is sent: the nodes drop
      // off it as they leave DataElements.
      confirmAndRunNodeAction(context, ref, mesh, action);
    },
  );
}

/// The mesh node a topology [node] draws, in the [meshNetwork] the graph was
/// built from: its `deviceId` is the node's own (`UspTopologyBuilder`).
NodeEntity? meshNodeOf(GraphNode node, MeshNetwork meshNetwork) {
  final deviceId = node.metadata?['deviceId'] as String?;
  if (deviceId == null || !TopologySlots.isMeshNode(node)) return null;
  return meshNetwork.findNode(deviceId);
}
