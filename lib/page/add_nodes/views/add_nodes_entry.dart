import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/shortcuts/snack_bar.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/mode/surface_strategy_provider.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_entry_gate_provider.dart';
import 'package:ui_kit_library/ui_kit.dart';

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
Widget addNodesButton(
  BuildContext context, {
  required String identifier,
  required VoidCallback onTap,
}) =>
    AppButton.text(
      label: loc(context).addNodes,
      icon: AppIcon.font(Icons.add_circle_outline),
      identifier: identifier,
      onTap: onTap,
    );

/// Whether a tap is already reading the router. One at a time, app-wide: each
/// tap waits on a USP read before it opens anything, so without this a double
/// tap would read twice and push add nodes twice — what `NavTapGuard` stops
/// for the detail links (#1445), here across the wait.
bool _opening = false;

Future<void> _openUnlessUpdating(
    BuildContext context, WidgetRef ref, VoidCallback open) async {
  if (_opening) return;
  _opening = true;
  try {
    final mayOpen = await ref.read(addNodesEntryGateProvider).mayOpen();
    if (!context.mounted) return;
    if (mayOpen) {
      open();
    } else {
      showSimpleSnackBar(context, loc(context).addNodesRouterUpdating);
    }
  } finally {
    _opening = false;
  }
}
