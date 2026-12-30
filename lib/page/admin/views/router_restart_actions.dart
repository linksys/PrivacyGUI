import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/localizations/service_error_localizations.dart';
import 'package:privacy_gui/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/components/shortcuts/snack_bar.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/components/node_restart_dialog.dart';
import 'package:privacy_gui/page/_shared/helpers/recovery_dialog_helper.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/providers/node_restart_notifier.dart';
import 'package:privacy_gui/page/admin/models/network_action_models.dart';
import 'package:privacy_gui/page/admin/providers/usp_admin_notifier.dart';
import 'package:privacy_gui/page/admin/views/dialogs/confirm_action_dialog.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';

/// The router's own reboot and factory reset, confirmed and then waited out.
///
/// One flow for every place that offers them: the Administration page, the
/// router's node detail page and the topology's node menu (#876). Both act on
/// the whole network: `X_LINKSYS_RebootAll()` / `X_LINKSYS_FactoryResetAll()`
/// where the router has them (Architecture#195, #1777), and
/// `Device.Reboot()` / `Device.FactoryReset()` where it does not, on firmware
/// that still takes the mesh nodes down with the router and on a unit with the
/// mesh off. So with nodes attached the confirmation says the whole mesh goes,
/// and on a single router it says what it always said. A second copy of the
/// flow could only drift from this one.
///
/// [UspAdminNotifier] holds the operation guard, so Remote Assistance refuses
/// the factory reset here as it does on the Administration page.
///
/// The notifier is autoDispose and the node detail page does not watch it, so
/// the flow keeps it alive itself until the wait is over.
///
/// A reboot is followed node by node (#2021): the dialog lists the router and
/// every node the topology shows online, and stays up after the router is
/// back until each node is back too. Where that cannot be told (the devices
/// are not read yet, or the nodes' last contacts could not be read before the
/// command), it is the recovery dialog it was before. A factory reset ends
/// the session, so there is nothing to follow it with.
Future<void> confirmAndRebootRouter(BuildContext context, WidgetRef ref) async {
  final mesh = _hasMesh(ref);
  final confirmed = await showConfirmActionDialog(
    context,
    title: mesh ? loc(context).rebootParentTitle : loc(context).rebootRouter,
    message: mesh
        ? loc(context).rebootMeshMessage
        : loc(context).rebootRouterMessage,
    confirmLabel: loc(context).restart,
  );
  if (confirmed != true || !context.mounted) return;
  await _runRestart(
    context,
    ref,
    send: () => ref.read(uspAdminProvider.notifier).reboot(),
    wait: _RestartWait(
      trigger: RecoveryTrigger.operationalReboot,
      cooldown: const Duration(seconds: 60),
      healthOnly: false,
      title: loc(context).routerIsRebooting,
      message: loc(context).rebootWaitMessage,
      successMessage: loc(context).routerRebootComplete,
      followed: _onlineNodes(ref),
    ),
  );
}

/// See [confirmAndRebootRouter].
Future<void> confirmAndFactoryResetRouter(
    BuildContext context, WidgetRef ref) async {
  final mesh = _hasMesh(ref);
  final confirmed = await showConfirmActionDialog(
    context,
    title: mesh
        ? loc(context).factoryResetParentTitle
        : loc(context).resetToFactoryDefault,
    message: mesh
        ? loc(context).factoryResetMeshMessage
        : loc(context).factoryResetDesc,
    confirmLabel: loc(context).reset,
  );
  if (confirmed != true || !context.mounted) return;
  await _runRestart(
    context,
    ref,
    send: () => ref.read(uspAdminProvider.notifier).factoryReset(),
    wait: _RestartWait(
      trigger: RecoveryTrigger.operationalFactoryReset,
      cooldown: const Duration(seconds: 90),
      // The reset wipes the credential the session was opened with.
      healthOnly: true,
      title: loc(context).factoryResetInProgress,
      message: loc(context).factoryResetWaitMessage,
    ),
  );
}

/// What the wait for the router differs by between a reboot and a reset.
class _RestartWait {
  final RecoveryTrigger trigger;

  /// From the moment the router goes down until the probe starts.
  final Duration cooldown;

  /// The action wipes the credential the session was opened with: the probe
  /// checks only that the router answers, and the session does not outlive it.
  final bool healthOnly;
  final String title;
  final String message;
  final String? successMessage;

  /// The nodes the action takes down, followed one by one until each is back
  /// (#2021); null when the action is not followed.
  final List<NodeEntity>? followed;

  const _RestartWait({
    required this.trigger,
    required this.cooldown,
    required this.healthOnly,
    required this.title,
    required this.message,
    this.successMessage,
    this.followed,
  });
}

Future<void> _runRestart(
  BuildContext context,
  WidgetRef ref, {
  required Future<RouterRestartStart> Function() send,
  required _RestartWait wait,
}) async {
  final keepAlive = ref.listenManual(uspAdminProvider, (_, __) {});
  final tracker = ref.read(nodeRestartProvider.notifier);
  var followed = false;
  try {
    final start = await doSomethingWithSpinner(context, () async {
      // Read before the command: once it is accepted the nodes are going.
      final nodes = wait.followed;
      followed = nodes != null && await tracker.prepare(nodes);
      return send();
    }());
    if (start == null || !context.mounted) {
      if (followed) tracker.dismiss();
      return;
    }
    switch (start) {
      case RouterRestartStart.router:
        // It goes down soon after it replies, so the countdown starts here.
        if (followed) {
          await _followRouterReboot(context, ref, wait);
        } else {
          await showRecoveryDialog(
            context,
            ref,
            trigger: wait.trigger,
            cooldown: wait.cooldown,
            healthOnly: wait.healthOnly,
            title: wait.title,
            message: wait.message,
            successMessage: wait.successMessage,
          );
        }
      case RouterRestartStart.network:
        await _waitOutNetworkAction(context, ref, wait, followed: followed);
      case RouterRestartStart.alreadyRunning:
        // Started from somewhere else — another browser, or the other side of
        // a Remote Assistance session. The connection drops when it gets to
        // the controller, and the app's own recovery covers that.
        if (followed) tracker.dismiss();
        showSimpleSnackBar(context, loc(context).networkRestartAlreadyRunning);
    }
  } catch (e) {
    if (followed) tracker.dismiss();
    if (context.mounted) {
      showFailedSnackBar(context, localizeServiceError(context, e));
    }
  } finally {
    keepAlive.close();
  }
}

/// Follows `Device.Reboot()` node by node (#2021): the router goes down soon
/// after it replies, so recovery is entered here, with the usual countdown,
/// and the dialog stays up after the router is back until every node is.
///
/// A mode whose path to the router does not go down needs no wait, and gets
/// what `showRecoveryDialog` gives it: the success message at once. Nothing
/// is followed then, so no row can read back for a node no wait saw go down.
Future<void> _followRouterReboot(
    BuildContext context, WidgetRef ref, _RestartWait wait) async {
  final tracker = ref.read(nodeRestartProvider.notifier);
  final waiting = ref.read(appConnectionStateProvider.notifier).enterWaiting(
        context: RecoveryContext(
          trigger: wait.trigger,
          cooldown: wait.cooldown,
          healthOnly: wait.healthOnly,
        ),
      );
  if (!waiting) {
    tracker.dismiss();
    if (wait.successMessage != null) {
      showSuccessSnackBar(context, wait.successMessage!);
    }
    return;
  }
  unawaited(tracker.begin());
  final allBack = await showNodeRestartDialog(
    context,
    title: wait.title,
    routerWaitMessage: wait.message,
  );
  if (allBack && context.mounted && wait.successMessage != null) {
    showSuccessSnackBar(context, wait.successMessage!);
  }
}

/// Waits out a whole-network reboot or reset: the controller goes down last,
/// after every agent, so the countdown starts when its turn comes rather than
/// at the reply.
///
/// Recovery is entered at once, with the cooldown as a ceiling, so the app is
/// already waiting when an agent — maybe the one this browser reaches the
/// router through — goes down, and the shell puts up no "Connection lost" of
/// its own. The status is read meanwhile, and the ceiling is replaced once it
/// settles: by the usual countdown when the controller is going down, or when
/// the status can no longer be read. When it failed, the controller is still
/// up, and the app leaves recovery with the session as it was — not through
/// the probe, which after a factory reset reads a router that answers as one
/// that was reset and ends the session. A reboot not settled by the limit
/// leaves the same way. Otherwise the ceiling is the time limit the probe
/// falls back to.
///
/// When the nodes are [followed] (#2021), the dialog is the restart dialog,
/// which stays up after the controller is back until every node is, and the
/// success message waits for that. The follow-up goes on only once the
/// controller is seen to go: it ends, and with it the dialog, when the action
/// failed, was not settled by the limit, or stopped being waited for. A node
/// tells it is back by a last contact later than before the command, and a
/// node that never went down reads that too, so following an action not seen
/// to take anything down would show every row back on no evidence.
Future<void> _waitOutNetworkAction(
    BuildContext context, WidgetRef ref, _RestartWait wait,
    {required bool followed}) async {
  final connection = ref.read(appConnectionStateProvider.notifier);
  final tracker = ref.read(nodeRestartProvider.notifier);
  final waiting = connection.enterWaiting(
    context: RecoveryContext(
      trigger: wait.trigger,
      cooldown: UspAdminNotifier.networkActionLimit + wait.cooldown,
      healthOnly: wait.healthOnly,
    ),
  );
  if (!waiting) {
    // This mode's path to the router does not go down; see
    // `showRecoveryDialog`, which answers the same way. Nothing reads the
    // network status then, so nothing could say the action failed: it is not
    // followed either.
    if (followed) tracker.dismiss();
    if (wait.successMessage != null) {
      showSuccessSnackBar(context, wait.successMessage!);
    }
    return;
  }

  final Future<bool> dialog;
  if (followed) {
    unawaited(tracker.begin());
    dialog = showNodeRestartDialog(
      context,
      title: wait.title,
      routerWaitMessage: wait.message,
    );
  } else {
    dialog = showRecoveryDialog(
      context,
      ref,
      trigger: wait.trigger,
      skipEnterWaiting: true,
      title: wait.title,
      message: wait.message,
    ).then((_) => true);
  }
  final outcome =
      await ref.read(uspAdminProvider.notifier).awaitNetworkAction();
  switch (outcome) {
    case NetworkActionOutcome.controllerGoingDown:
    case NetworkActionOutcome.unreachable:
      connection.restartCooldown(wait.cooldown);
    case NetworkActionOutcome.failed:
      connection.leaveWaiting();
    case NetworkActionOutcome.timedOut:
      // Not settled is not "will not go down". A reboot can leave recovery:
      // if the controller restarts later, the natural recovery brings the same
      // session back. A reset cannot — the natural recovery would then retry a
      // credential the reset wiped, for good — so it stays waiting and the
      // ceiling's health-only probe ends it.
      if (!wait.healthOnly) connection.leaveWaiting();
    case NetworkActionOutcome.abandoned:
      break;
  }
  if (followed) {
    switch (outcome) {
      case NetworkActionOutcome.controllerGoingDown:
      case NetworkActionOutcome.unreachable:
        break;
      // Nothing was seen to go down, so nothing is followed.
      case NetworkActionOutcome.failed:
      case NetworkActionOutcome.timedOut:
      case NetworkActionOutcome.abandoned:
        tracker.dismiss();
    }
  }
  // Every node back, for a followed action; the recovery over, otherwise.
  final allBack = await dialog;

  if (!context.mounted ||
      ref.read(appConnectionStateProvider) !=
          AppConnectionState.authenticated) {
    return;
  }
  switch (outcome) {
    case NetworkActionOutcome.failed:
      showFailedSnackBar(context, loc(context).errorCommandRefused);
    case NetworkActionOutcome.controllerGoingDown:
    case NetworkActionOutcome.unreachable:
      if (allBack && wait.successMessage != null) {
        showSuccessSnackBar(context, wait.successMessage!);
      }
    // Nothing was seen to restart, so nothing is claimed.
    case NetworkActionOutcome.timedOut:
    case NetworkActionOutcome.abandoned:
      break;
  }
}

/// Whether the call may take mesh nodes down with the router. Only a router
/// read as having none gets the single-router copy. Until the devices are
/// read (the Administration page offers its buttons without them) the answer
/// is yes: on a destructive action the copy may overstate what goes down,
/// not understate it.
bool _hasMesh(WidgetRef ref) =>
    ref.read(devicesDataProvider).valueOrNull?.meshNetwork.hasMesh ?? true;

/// The nodes a reboot of the router takes down, as the topology shows them:
/// the router and every node online. Null until DataElements has listed the
/// nodes, when the reboot is not followed: a list of the router alone would
/// claim the network is back while nodes no read named are still down.
///
/// An offline node is not in the mesh, so the reboot does not take it down
/// and "every node back" does not need it. That is why this flow has no
/// counterpart of an agent plan's `mayMissNodes`: a whole-network reboot
/// reaches every node DataElements lists, wherever it sits.
List<NodeEntity>? _onlineNodes(WidgetRef ref) {
  final network = ref.read(devicesDataProvider).valueOrNull?.meshNetwork;
  if (network == null || !network.nodesKnown) return null;
  return [
    network.master,
    for (final node in network.slaves)
      if (node.isOnline) node,
  ];
}
