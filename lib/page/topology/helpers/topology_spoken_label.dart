import 'package:flutter/widgets.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/topology/helpers/topology_slots.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// What a screen reader says for [node] on the living map: its name, what it
/// is, and whether it is online — "Desktop-PC, Device, Online" (#2145).
///
/// `AppTopology.semanticLabelBuilder` in the living view, which speaks no word
/// it is not given. Plain words rather than the tree's slot labels: those are
/// drawn in capitals, which a screen reader may spell out. A part with nothing
/// to say — the external node's kind — is left out rather than spoken empty.
/// A node in alert needs attention, and says so (#2153).
String topologySpokenLabel(BuildContext context, GraphNode node) {
  final kind = node.isExternal
      ? null
      : switch (TopologySlots.of(node)) {
          NodeStyleSlot.primary => loc(context).router,
          NodeStyleSlot.secondary => loc(context).node,
          NodeStyleSlot.leaf => loc(context).topologyDevice,
          // A slot this app never assigns, as the tree's labels read it.
          NodeStyleSlot.tertiary || null => null,
        };
  final state = switch (node.status) {
    NodeState.active => loc(context).online,
    NodeState.inactive => loc(context).offline,
    NodeState.alert => loc(context).topologyNeedsAttention,
  };
  return [
    node.name,
    if (kind != null) kind,
    state,
  ].join(', ');
}
