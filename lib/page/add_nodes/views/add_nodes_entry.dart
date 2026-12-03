import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/shortcuts/snack_bar.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/mode/surface_strategy_provider.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_entry_gate_provider.dart';

/// A screen's way into adding a node, or `null` where none is offered (#2017).
///
/// Every way in is built here, so they cannot differ: the Topology node menu,
/// the Menu page, the router-only invitations, and PnP's Your Network step.
/// Three answers, read apart because they change apart:
/// - whether this firmware has the onboarding API (resolved at login);
/// - whether this mode offers a way in at all (Remote Assistance does not);
/// - whether the router is updating its firmware, asked when the entry is
///   tapped ([AddNodesEntryGate]).
///
/// The entry stays enabled while the router updates: ui_kit's menu items can be
/// disabled but have no room for a reason, so a tap says why instead, and opens
/// nothing. [open] is what the screen does to show add nodes.
///
/// Called from `build`: it watches the capability and the surface.
VoidCallback? addNodesEntryOf(
  BuildContext context,
  WidgetRef ref, {
  required VoidCallback open,
}) {
  final onboards =
      ref.watch(deviceCapabilitiesProvider).has(DeviceCapability.bleOnboarding);
  if (!onboards) return null;
  return ref
      .watch(surfaceStrategyProvider)
      .addNodesEntry(() => unawaited(_openUnlessUpdating(context, ref, open)));
}

Future<void> _openUnlessUpdating(
    BuildContext context, WidgetRef ref, VoidCallback open) async {
  final mayOpen = await ref.read(addNodesEntryGateProvider).mayOpen();
  if (!context.mounted) return;
  if (mayOpen) {
    open();
  } else {
    showSimpleSnackBar(context, loc(context).addNodesRouterUpdating);
  }
}
