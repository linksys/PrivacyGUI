import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/mode/operation_guard.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/framework/mode/disruption_class.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/topology/services/usp_node_action_service.dart';
import 'package:privacy_gui/page/topology/services/usp_node_removal_service.dart';

final nodeActionProvider =
    NotifierProvider<NodeActionNotifier, void>(NodeActionNotifier.new);

/// Told a node's ID as its call goes out, or as it returns
/// ([NodeActionNotifier.run]).
typedef NodeCallObserver = void Function(String deviceId);

/// How [NodeActionNotifier.remove] retries a removal the router could not
/// finish (#2117). A provider so a test can shorten the wait, as
/// `addNodesTimingsProvider` does.
class NodeRemovalTimings {
  /// The wait between two tries. The interval #2117 gives for the removals
  /// after a Factory Reset.
  final Duration retryInterval;

  /// How many times a removal is sent at most, the first included.
  final int attempts;

  const NodeRemovalTimings({
    this.retryInterval = const Duration(seconds: 5),
    this.attempts = 3,
  });
}

final nodeRemovalTimingsProvider =
    Provider<NodeRemovalTimings>((ref) => const NodeRemovalTimings());

/// Reboots or factory-resets one mesh agent and the agents behind it (#876),
/// and removes the record of an offline node (#2117).
///
/// The controller is not handled here: its row refuses a node command (7002),
/// and its reboot and reset are the Administration page's, which act on the
/// whole network — `X_LINKSYS_RebootAll()` / `X_LINKSYS_FactoryResetAll()`
/// where the router has them (Architecture#195), `Device.Reboot()` /
/// `Device.FactoryReset()` on firmware where those take every child with them
/// (FWDEV#202). See `router_restart_actions.dart`.
class NodeActionNotifier extends Notifier<void> {
  @override
  void build() {}

  /// Sends [action] to every node [plan] targets, in its order (farthest
  /// first), and returns the nodes it was sent to.
  ///
  /// The plan is the one the user confirmed ([MeshNetwork.nodeActionPlan]),
  /// not one rebuilt here: a topology refreshed between the dialog and the
  /// tap must not change which nodes go down. Farthest first because a node
  /// that restarts cuts off everything behind it.
  ///
  /// Both actions are `transientRestart`, so every mode allows them, Remote
  /// Assistance included (decided 2026-10-20). A node's factory reset leaves
  /// the controller's admin credential alone, so the session survives it,
  /// unlike the controller's own factory reset (`credentialLoss`).
  ///
  /// Each call takes the mutation lock on its own. One call can take the
  /// firmware's 25 s and the lock times out at 30 s, so one lock around the
  /// whole sequence would time out at the second node.
  ///
  /// Stops at the first failure and throws [NodeActionFailure], which names
  /// the node that failed and the nodes already sent. Throws
  /// [ResourceNotFoundError] without sending anything when the plan has no
  /// target.
  ///
  /// [onSending] runs as each node's call goes out and [onSent] as it returns,
  /// with the node's ID: the reset cleanup (#2117) shows which node is being
  /// reset, and counts a wired node's minute to unplug from its own call.
  Future<List<String>> run(
    NodeAction action,
    NodeActionPlan plan, {
    NodeCallObserver? onSending,
    NodeCallObserver? onSent,
  }) async {
    ref.read(operationGuardProvider).enforce(DisruptionClass.transientRestart,
        operation: 'node ${action.name}');

    final targets = plan.targets;
    if (targets.isEmpty) {
      throw const ResourceNotFoundError(detail: 'no mesh agent to send to');
    }

    final UspNodeActionService svc = ref.read(uspNodeActionServiceProvider);
    final lock = ref.read(uspMutationLockProvider);
    final sent = <String>[];
    for (final node in targets) {
      onSending?.call(node.deviceId);
      try {
        await lock.withLock(() => svc.run(action, node.deviceId));
      } on ServiceError catch (e) {
        // The lock's timeout included: it is a `TimeoutError` (#1831).
        logger.e(
            '[USP][NodeAction]: ${action.name} ${node.deviceId} failed '
            'after ${sent.length} sent',
            error: e);
        throw NodeActionFailure(
          cause: e,
          failedNodeId: node.deviceId,
          sentNodeIds: List.unmodifiable(sent),
        );
      }
      sent.add(node.deviceId);
      onSent?.call(node.deviceId);
    }
    return sent;
  }

  /// Removes the controller's record of [node], an offline node
  /// ([SlaveNode.canBeRemoved]), so it leaves the topology and the device
  /// list (#2117).
  ///
  /// Each call takes the mutation lock on its own. Not an [OperationGuard]
  /// seam: the command deletes a `Device.Hosts` record and restarts nothing,
  /// so no mode has a reason to refuse it, Remote Assistance included. The
  /// waiver and its evidence are in `destructive_operation_roster_test.dart`.
  ///
  /// A 7022 is sent again, [NodeRemovalTimings.attempts] times at most and
  /// [NodeRemovalTimings.retryInterval] apart, outside the lock: #2117 has
  /// the UI retry it, since it is the router unable to read the mesh state,
  /// as just after a controller boot, or to finish the removal. Nothing else
  /// is retried. A 7002 is the node back in the mesh, which waiting does not
  /// undo here.
  ///
  /// Throws the [ServiceError] of the last try. The one a caller tells apart
  /// is [UspCompleteFailureError] 7002.
  Future<void> remove(SlaveNode node) async {
    final timings = ref.read(nodeRemovalTimingsProvider);
    for (var attempt = 1;; attempt++) {
      try {
        // Read in the try, not hoisted above the loop: without a USP client
        // the provider throws ServiceNotInitializedError, which is logged and
        // rethrown here like any other ServiceError.
        final UspNodeRemovalService svc =
            ref.read(uspNodeRemovalServiceProvider);
        await ref
            .read(uspMutationLockProvider)
            .withLock(() => svc.removeHost(node.deviceId));
        return;
      } on ServiceError catch (e) {
        final retry = e is UspCompleteFailureError &&
            e.code == 7022 &&
            attempt < timings.attempts;
        if (e is UspCompleteFailureError && e.code == 7004) {
          // #2117: not a user's mistake. The MAC is the node's ID as this
          // app built it, so a router that cannot parse it is an app bug.
          logger.e(
              '[USP][NodeAction]: remove ${node.deviceId} refused as a '
              'malformed MAC (7004): an app bug, not a user error',
              error: e);
        } else {
          logger.e(
              '[USP][NodeAction]: remove ${node.deviceId} failed '
              '(try $attempt of ${timings.attempts})',
              error: e);
        }
        if (!retry) rethrow;
      }
      await Future<void>.delayed(timings.retryInterval);
    }
  }
}

/// A node action that stopped partway (#876).
///
/// Not a [ServiceError] subtype, so named `…Failure` (constitution §3.3.5
/// keeps `…Error` for those), as `FirmwareValidationFailure` is: it carries
/// one, [cause], and adds which node it happened on and which nodes had
/// already accepted, which a single error type cannot say. The page localizes
/// [cause] as usual and names the nodes around it.
class NodeActionFailure implements Exception {
  /// Why the call to [failedNodeId] failed.
  final ServiceError cause;

  /// The node whose call failed. It may still act: a 7022 or a timeout is
  /// not final, because linksys-mesh-sync sends the command once more within
  /// 20 s, and a command that reached the agent runs even if its confirm is
  /// lost.
  final String failedNodeId;

  /// The nodes that accepted before it, in the order they were sent.
  final List<String> sentNodeIds;

  const NodeActionFailure({
    required this.cause,
    required this.failedNodeId,
    required this.sentNodeIds,
  });

  @override
  String toString() => 'NodeActionFailure($failedNodeId after $sentNodeIds: '
      '$cause)';
}
