import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/shortcuts/snack_bar.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/components/dashboard_card_template.dart';
import 'package:privacy_gui/page/_shared/mode/surface_strategy_provider.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_entry_gate_provider.dart';
import 'package:privacy_gui/page/topology/providers/node_reset_cleanup_notifier.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// A screen's way into adding a node, or `null` where none is offered (#2017).
///
/// Every way in is built here, so they cannot differ: the Topology node menu,
/// the Menu page, the router-only invitations, and PnP's Your Network step.
/// Four answers, read apart because they change apart:
/// - whether this firmware has the onboarding API (resolved at login);
/// - whether this mode offers a way in at all (Remote Assistance does not);
/// - whether a reset cleanup runs (#2117), asked when the entry is tapped: a
///   node it has just reset is an unconfigured node again, and a scan could
///   add it back to the mesh the cleanup is waiting for it to leave;
/// - whether the router is updating its firmware, asked when the entry is
///   tapped ([AddNodesEntryGate]).
///
/// The entry stays enabled while the router updates or a cleanup runs:
/// ui_kit's menu items can be disabled but have no room for a reason, so a tap
/// says why instead, and opens nothing. (The topology's node menu disables its
/// Add nodes item during a cleanup anyway, with every node action beside it.)
/// [open] is what the screen does to show add nodes.
///
/// Called from `build`: it watches the capability and the surface.
VoidCallback? addNodesEntryOf(
  BuildContext context,
  WidgetRef ref, {
  required VoidCallback open,
}) {
  final canOnboard =
      ref.watch(deviceCapabilitiesProvider).has(DeviceCapability.bleOnboarding);
  if (!canOnboard) return null;
  return ref
      .watch(surfaceStrategyProvider)
      .addNodesEntry(() => unawaited(_openUnlessUpdating(context, ref, open)));
}

/// The "⊕ Add nodes" text button every entry that is a button draws: the Menu
/// page's title row, the router-only invitations, and PnP's Your Network step.
/// [identifier] is spelled at each call site, where the E2E generator reads it.
///
/// [size] is small in a card's footer, beside its "View details": the label
/// is one line, and at the medium size French ("Ajoutez des bornes WiFi") does
/// not fit even a row of its own on the narrowest card.
Widget addNodesButton(
  BuildContext context, {
  required String identifier,
  required VoidCallback onTap,
  AppButtonSize size = AppButtonSize.medium,
}) =>
    AppButton.text(
      label: loc(context).addNodes,
      icon: AppIcon.font(Icons.add_circle_outline),
      identifier: identifier,
      size: size,
      onTap: onTap,
    );

/// Opens add nodes unless a reset cleanup runs or the router is updating, in
/// which case it says why.
/// A tap while an earlier one is still asking does nothing ([AddNodesEntryGate]
/// answers null).
///
/// The reason is shown, then the card's presentation is closed when the entry
/// is in one, as opening closes it: a snack bar belongs to the page under the
/// presentation, behind its barrier or its sheet.
Future<void> _openUnlessUpdating(
    BuildContext context, WidgetRef ref, VoidCallback open) async {
  if (ref.read(nodeResetCleanupProvider).isRunning) {
    showSimpleSnackBar(context, loc(context).addNodesResetCleanupRunning);
    closeCardPresentation(context);
    return;
  }
  final mayOpen = await ref.read(addNodesEntryGateProvider).mayOpen();
  if (mayOpen == null || !context.mounted) return;
  if (mayOpen) {
    open();
  } else {
    showSimpleSnackBar(context, loc(context).addNodesRouterUpdating);
    closeCardPresentation(context);
  }
}
