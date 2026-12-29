import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_rules.dart';
import 'package:privacy_gui/page/mac_filter/views/mac_filter_block_flow.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:privacy_gui/page/topology/views/topology_node_menus.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The map's menus on Live: the topology's on the mesh nodes, as [nodes]
/// builds them, and Block or Unblock on each Wi‑Fi device (#2180).
///
/// A device's item is [macFilterBlockOptionFor]'s against [filter], the filter
/// in force, or null while it is not read yet: then devices have no menu. A
/// wired device has none, nor any device without the feature ([supported]);
/// a full list shows why there is no Block, as an item that does nothing.
///
/// [context] is the map's owner's, kept by the flow past its dialog.
TopologyNodeMenus liveNodeMenus(
  BuildContext context,
  WidgetRef ref, {
  required TopologyNodeMenus nodes,
  required GraphData topology,
  required List<ClientDevice> devices,
  required MacFilterData? filter,
  required bool supported,
}) {
  ClientDevice? deviceOf(GraphNode node) {
    if (TopologySlots.isMeshNode(node)) return null;
    final mac = (node.metadata?['mac'] as String?)?.toUpperCase();
    if (mac == null) return null;
    return devices.firstWhereOrNull((d) => d.mac.toUpperCase() == mac);
  }

  MacFilterBlockOption? optionOf(ClientDevice device) => filter == null
      ? null
      : macFilterBlockOptionFor(
          mac: device.mac,
          wireless: device.connectionType == ConnectionType.wifi,
          filter: filter,
          supported: supported,
        );

  return (
    builder: (menuContext, node) {
      final device = deviceOf(node);
      if (device == null) return nodes.builder(menuContext, node);
      final option = optionOf(device);
      final l = loc(menuContext);
      return switch (option) {
        MacFilterBlockOption(action: MacFilterBlockAction.block) => [
            AppPopupMenuItem(
              value: MacFilterMenuValue.block,
              label: l.macFilterBlock,
              icon: Icons.block,
              isDestructive: true,
              identifier: 'dashboard-live-mac-block',
            ),
          ],
        MacFilterBlockOption(action: MacFilterBlockAction.unblock) => [
            AppPopupMenuItem(
              value: MacFilterMenuValue.unblock,
              label: l.macFilterUnblock,
              icon: Icons.check_circle_outline,
              identifier: 'dashboard-live-mac-unblock',
            ),
          ],
        MacFilterBlockOption(unavailable: MacFilterBlockUnavailable.listFull) =>
          [
            AppPopupMenuItem(
              value: MacFilterMenuValue.listFull,
              // Short: a menu item is one line. The MAC Filtering page's own
              // sentence for it was cut in every language (#2180, criterion 8).
              label: l.liveMacFilterListFull(MacFilterRules.maxAddresses),
              icon: Icons.block,
              enabled: false,
              identifier: 'dashboard-live-mac-full',
            ),
          ],
        _ => null,
      };
    },
    onSelected: (nodeId, value) {
      final action = switch (value) {
        MacFilterMenuValue.block => MacFilterBlockAction.block,
        MacFilterMenuValue.unblock => MacFilterBlockAction.unblock,
        _ => null,
      };
      if (action == null) {
        if (value != MacFilterMenuValue.listFull) {
          nodes.onSelected(nodeId, value);
        }
        return;
      }
      final node = topology.nodes.firstWhereOrNull((n) => n.id == nodeId);
      final device = node == null ? null : deviceOf(node);
      final inForce = filter;
      if (node == null || device == null || inForce == null) return;
      confirmAndApplyMacFilterBlock(
        context,
        ref,
        mac: device.mac,
        name: node.name,
        action: action,
        filter: inForce,
      );
    },
  );
}
