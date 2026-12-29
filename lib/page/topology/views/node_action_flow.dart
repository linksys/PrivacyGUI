import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/components/localizations/service_error_localizations.dart';
import 'package:privacy_gui/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/components/shortcuts/snack_bar.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/components/node_restart_dialog.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/providers/node_restart_notifier.dart';
import 'package:privacy_gui/page/admin/views/dialogs/confirm_action_dialog.dart';
import 'package:privacy_gui/page/admin/views/router_restart_actions.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/topology/providers/node_action_notifier.dart';
import 'package:privacy_gui/page/topology/providers/node_reset_cleanup_notifier.dart';
import 'package:privacy_gui/route/constants.dart';

/// Which node actions [node] offers (#876).
///
/// The router offers both: they are the Administration page's whole-network
/// reboot and reset (`router_restart_actions.dart`), and FWDEV#202 gives its
/// row no node commands. An agent offers what it reports in
/// `X_LINKSYS_SupportedOperations`.
Set<NodeAction> nodeActionsOf(NodeEntity node) => switch (node) {
      MasterNode() => NodeAction.values.toSet(),
      SlaveNode(:final actions) => actions,
    };

/// Confirms, then runs [action] on [node], wherever it was offered: the node
/// detail page's actions card and the topology's node menu (#876).
///
/// The router runs the Administration page's own flow. An agent runs a node
/// command on itself and every agent behind it: one [NodeActionPlan] is built
/// here and the same plan is sent, so the nodes the user agreed to are the
/// nodes that get the command. The confirmation names every node that receives
/// it, farthest first; the nodes behind that cannot run it, which go down
/// without receiving it; and, when a node with no reported parent may be
/// behind this one, that it may go down too.
///
/// [onSent] runs once an agent's reboot has been accepted. The detail page
/// leaves for the topology there, because the node leaves DataElements while
/// it restarts and empties that page; the topology stays where it is.
///
/// A reboot is followed node by node (#2021): the restart dialog lists every
/// node the plan takes down until each is back, and [onSent] then runs once
/// it has closed. Where that cannot be told (the nodes' last contacts could
/// not be read before the commands) it is the snackbar it was before.
///
/// An agent's Factory Reset starts the reset cleanup instead (#2117): the
/// cleanup sends the resets and removes each reset node once it has left the
/// mesh, and its page, pushed over this one, shows both, so there is no
/// spinner and no snackbar. [onSent] then runs once that page is left, so the
/// detail page, which the reset node leaves empty, goes on to the topology.
Future<void> confirmAndRunNodeAction(
  BuildContext context,
  WidgetRef ref,
  NodeEntity node,
  NodeAction action, {
  VoidCallback? onSent,
}) =>
    switch ((node, action)) {
      (MasterNode(), NodeAction.reboot) => confirmAndRebootRouter(context, ref),
      (MasterNode(), NodeAction.factoryReset) =>
        confirmAndFactoryResetRouter(context, ref),
      (SlaveNode(), _) =>
        _confirmAndRunAgentAction(context, ref, node, action, onSent: onSent),
    };

Future<void> _confirmAndRunAgentAction(
  BuildContext context,
  WidgetRef ref,
  NodeEntity node,
  NodeAction action, {
  VoidCallback? onSent,
}) async {
  final network = ref.read(devicesDataProvider).valueOrNull?.meshNetwork;
  final plan = network?.nodeActionPlan(action, node.deviceId);
  if (plan == null || plan.targets.isEmpty) return;
  final l = loc(context);
  String nameOf(String id) => network?.findNode(id)?.displayName ?? id;
  String namesOf(List<SlaveNode> nodes) =>
      nodes.map((n) => n.displayName).join(', ');
  final names = namesOf(plan.targets);
  final single = plan.targets.length == 1;

  final message = [
    switch ((action, single)) {
      (NodeAction.reboot, true) => l.rebootNodeMessage(names),
      (NodeAction.reboot, false) => l.rebootNodesMessage(names),
      (NodeAction.factoryReset, true) => l.factoryResetNodeMessage(names),
      (NodeAction.factoryReset, false) => l.factoryResetNodesMessage(names),
    },
    if (plan.skipped.isNotEmpty)
      l.nodeActionSkippedNodes(namesOf(plan.skipped)),
    if (plan.mayMissNodes) l.nodeActionMayMissNodes,
  ].join('\n\n');
  final confirmed = await showConfirmActionDialog(
    context,
    title: switch ((action, single)) {
      (NodeAction.reboot, true) => l.rebootUnit,
      (NodeAction.reboot, false) => l.rebootChildTitle,
      (NodeAction.factoryReset, true) => l.resetToFactoryDefault,
      (NodeAction.factoryReset, false) => l.factoryResetChildTitle,
    },
    message: message,
    confirmLabel: switch (action) {
      NodeAction.reboot => l.restart,
      NodeAction.factoryReset => l.reset,
    },
  );
  if (confirmed != true || !context.mounted) return;

  if (action == NodeAction.factoryReset) {
    // Not awaited: the cleanup outlives the page, and its page follows it.
    unawaited(ref.read(nodeResetCleanupProvider.notifier).start(plan));
    await context.pushNamed(RouteNamed.nodeResetCleanup);
    // The push completes while the navigator is still popping the cleanup's
    // page, when it cannot take another navigation: so on the next frame.
    if (onSent != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) onSent();
      });
      WidgetsBinding.instance.scheduleFrame();
    }
    return;
  }

  // A reboot is followed node by node (#2021): every node the plan takes
  // down, the ones behind that cannot take the command included. Read
  // before the commands, as the follow-up needs each node's last contact
  // from before them.
  final tracker = ref.read(nodeRestartProvider.notifier);
  var followed = false;
  try {
    await doSomethingWithSpinner(context, () async {
      if (action == NodeAction.reboot) {
        followed = await tracker.prepare([...plan.targets, ...plan.skipped]);
      }
      return ref.read(nodeActionProvider.notifier).run(action, plan);
    }());
    if (!context.mounted) {
      if (followed) tracker.dismiss();
      return;
    }
    // Not awaited: the nodes leave DataElements on their own schedule, and the
    // topology picks the result up.
    ref.read(devicesDataProvider.notifier).refetch();
    if (followed) {
      unawaited(tracker.begin());
      final allBack = await showNodeRestartDialog(
        context,
        title: l.nodeRestartTitle(plan.targets.length + plan.skipped.length),
      );
      if (!context.mounted) return;
      // Not when the plan may miss nodes: one no read lists may be behind
      // the target, and "every node" would include it.
      if (allBack && !plan.mayMissNodes) {
        showSuccessSnackBar(context, l.nodeRestartAllBack);
      }
      // The detail page leaves only now: the dialog is over it until then,
      // and a page that leaves under a dialog can take the dialog with it.
      onSent?.call();
      return;
    }
    showSuccessSnackBar(
      context,
      switch (action) {
        NodeAction.reboot => l.nodeActionRebootSent,
        NodeAction.factoryReset => l.nodeActionResetSent,
      },
    );
    onSent?.call();
  } on NodeActionFailure catch (e) {
    if (followed) tracker.dismiss();
    if (!context.mounted) return;
    final failure = _nodeActionFailureText(context, e, nameOf);
    showFailedSnackBar(
      context,
      e.sentNodeIds.isEmpty
          ? failure
          : l.nodeActionFailedAfterSent(
              failure, e.sentNodeIds.map(nameOf).join(', ')),
    );
  } catch (e) {
    if (followed) tracker.dismiss();
    if (context.mounted) {
      showFailedSnackBar(context, localizeServiceError(context, e));
    }
  }
}

/// Confirms, then removes the controller's record of [node], an offline node
/// whose record can be removed ([SlaveNode.canBeRemoved]), wherever it was
/// offered: the node detail page's actions card and the topology's node menu
/// (#2117).
///
/// The confirmation is 1.x's. Only the record goes: a node that is powered
/// on again with its mesh credentials rejoins and is listed again, as on 1.x.
///
/// [onRemoved] runs once the record is gone. The detail page leaves for the
/// topology there, since the node is no longer on it; the topology stays
/// where it is and drops the node on the refetch.
///
/// The two notifiers are read before the wait. A removal can take three
/// tries 5 s apart, and a page left meanwhile (the browser's Back) has a
/// `ref` that may no longer be used; the devices are refetched whether or not
/// the page is still there.
Future<void> confirmAndRemoveNode(
  BuildContext context,
  WidgetRef ref,
  SlaveNode node, {
  VoidCallback? onRemoved,
}) async {
  final l = loc(context);
  final name = node.displayName;
  final confirmed = await showConfirmActionDialog(
    context,
    title: l.removeNode,
    message: l.removeNodeMessage(name),
    confirmLabel: l.removeNode,
  );
  if (confirmed != true || !context.mounted) return;

  final actions = ref.read(nodeActionProvider.notifier);
  final devices = ref.read(devicesDataProvider.notifier);
  try {
    await doSomethingWithSpinner(context, actions.remove(node));
    // Not awaited, as after a node action: the topology picks the result up.
    devices.refetch();
    if (!context.mounted) return;
    showSuccessSnackBar(context, l.nodeActionRemoved);
    onRemoved?.call();
  } on ServiceError catch (e) {
    // A 7002 is the node back, and a removal whose answer was lost may have
    // gone through: either way the topology may already differ.
    devices.refetch();
    if (context.mounted) {
      showFailedSnackBar(context, _removeFailureText(context, e, name));
    }
  } catch (e) {
    // As in the node commands' flow: whatever is not a ServiceError still
    // gets a message rather than a closed spinner and nothing else.
    devices.refetch();
    if (context.mounted) {
      showFailedSnackBar(context, localizeServiceError(context, e));
    }
  }
}

/// What to say when removing [node]'s record failed (#2117).
///
/// 7002 is the node back in the mesh, or online again: the router refuses
/// the removal of a node it lists, and the node needs no removal any more.
/// 7022, once the notifier's own retries are spent, is the router still
/// unable to read the mesh state or to finish the removal, so it says to try
/// again later. Any other cause keeps its usual message:
/// * 7004, a MAC the router could not parse, is this app's fault, logged as
///   such by the notifier, and fails the same way on every try, so it must
///   not invite one;
/// * a `Status` the definition does not name is the router answering in
///   words this app does not know, which a later try need not change either.
String _removeFailureText(BuildContext context, ServiceError e, String node) {
  final l = loc(context);
  return switch (e) {
    UspCompleteFailureError(code: 7002) => l.nodeActionRemoveBackOnline(node),
    UspCompleteFailureError(code: 7022) => l.nodeActionRemoveFailed(node),
    final cause =>
      l.nodeActionFailed(node, localizeServiceError(context, cause)),
  };
}

/// What to say about the node a [NodeActionFailure] stopped at.
///
/// Two causes get the node's own sentence instead of the app-wide one.
///
/// A refusal (7022: the agent did not confirm, was unreachable, or does not
/// run the command) or a timeout is not final. linksys-mesh-sync sends the
/// command once more within 20 s, inside the firmware's 25 s cap, and a
/// command that reached the agent still runs when its confirm is lost
/// (FWDEV#202); a timeout stops the app waiting, not the command. So it says
/// the node may still act and does not invite an immediate retry, which could
/// reset it twice.
///
/// A node not found (7016, or no longer listed) has left the network.
///
/// The router refusing to send it (7003: the controller could not call
/// linksys-mesh-sync; 7002: the row was the controller's own) is named as a
/// refusal of that node's command (#876 item 6). Nothing was sent, so its
/// "try again" is safe.
///
/// Any other cause, a lost connection say, keeps its usual message.
String _nodeActionFailureText(BuildContext context, NodeActionFailure e,
    String Function(String id) nameOf) {
  final l = loc(context);
  final node = nameOf(e.failedNodeId);
  return switch (e.cause) {
    UspCompleteFailureError(code: 7022) ||
    TimeoutError() =>
      l.nodeActionNotConfirmed(node),
    ResourceNotFoundError() => l.nodeActionNodeGone(node),
    UspCompleteFailureError(code: 7003 || 7002) =>
      l.nodeActionFailed(node, l.errorCommandRefused),
    final cause =>
      l.nodeActionFailed(node, localizeServiceError(context, cause)),
  };
}
