import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/topology/models/node_reset_cleanup_state.dart';
import 'package:privacy_gui/page/topology/providers/node_action_notifier.dart';
import 'package:privacy_gui/page/topology/services/usp_node_removal_service.dart';

/// The cleanup's timing (#2117). A provider so a test can shorten the waits,
/// as `addNodesTimingsProvider` does.
class NodeResetCleanupTimings {
  /// How often DataElements is read for the nodes that have left, and their
  /// records removed: #2117's 5 s.
  final Duration pollInterval;

  /// How long the cleanup waits for the reset nodes, from the end of the run:
  /// #2117's proposed 180 s. The bench measured 121 to 128 s from a powered-off
  /// node going silent to its leaving DataElements.
  final Duration waitLimit;

  /// How long a wired node's request to unplug its cable counts down, from
  /// its own reset call.
  final Duration unplugWindow;

  const NodeResetCleanupTimings({
    this.pollInterval = const Duration(seconds: 5),
    this.waitLimit = const Duration(seconds: 180),
    this.unplugWindow = const Duration(minutes: 1),
  });
}

final nodeResetCleanupTimingsProvider =
    Provider<NodeResetCleanupTimings>((ref) => const NodeResetCleanupTimings());

/// The cleanup after a node Factory Reset, for the app rather than a page.
///
/// Not autoDispose, the same shape as [nodeActionProvider] and
/// `addNodesOwnSessionsProvider`: the cleanup outlives the page that started
/// it, the detail page's return to the topology and the user's own Back
/// included. Its state is idle between cleanups, and goes back to idle when
/// the session ends (the app's connection reads logged out), which also stops
/// its waits.
final nodeResetCleanupProvider =
    NotifierProvider<NodeResetCleanupNotifier, ResetCleanupState>(
        NodeResetCleanupNotifier.new);

/// Resets a node and the nodes behind it, then removes each reset node's
/// record once it has left the mesh (#2117), so a reset node does not stay
/// on screen as an offline node for 24 h.
///
/// The firmware refuses the removal of a node DataElements still lists, so
/// unlike 1.x this cannot remove regardless of the wait: it reads DataElements
/// every [NodeResetCleanupTimings.pollInterval] and removes each node once it
/// is missing. One [NodeResetCleanupTimings.waitLimit] covers the group, from
/// the end of the run.
///
/// Which nodes are waited on: every node whose reset call returned, and the
/// node whose call failed with a 7022 or a timeout, because it may still
/// reset. A node refused with 7003 or 7002 was not sent the command; a node
/// gone already (7016) is an offline node; nodes the run never reached, and
/// nodes behind that cannot take the command, are left alone. Each of them is
/// named in the result.
///
/// A wired node is asked to unplug its uplink cable from its own reset call
/// on: left in, the node joins the mesh again by itself and never leaves
/// DataElements. Whether the cable is out is read from its Hosts row, which
/// goes inactive once it is; the minute itself is counted by the page.
class NodeResetCleanupNotifier extends Notifier<ResetCleanupState> {
  static const _tag = '[USP][ResetCleanup]';

  /// Bumped by every start and by every clear. A step compares it after each
  /// await and stops when it no longer matches, so a cleanup the session
  /// outlived never publishes.
  int _generation = 0;

  @override
  ResetCleanupState build() {
    ref.listen(appConnectionStateProvider, (_, next) {
      if (next == AppConnectionState.loggedOut) _clear();
    });
    return const ResetCleanupState();
  }

  /// Starts the cleanup of [plan], the plan the user confirmed for a Factory
  /// Reset (`MeshNetwork.nodeActionPlan`), and returns once it has ended.
  ///
  /// One cleanup at a time: while one runs this does nothing, and the page
  /// does not offer a Factory Reset then. A result not yet dismissed is
  /// replaced: the user has moved on to the next reset, and the banner that
  /// named it would otherwise hide the new one.
  Future<void> start(NodeActionPlan plan) async {
    if (state.isRunning) return;
    final generation = ++_generation;
    bool live() => generation == _generation;

    state = ResetCleanupState(
      phase: ResetCleanupPhase.resetting,
      mayMissNodes: plan.mayMissNodes,
      nodes: [
        for (final node in plan.targets)
          _node(node, ResetCleanupNodeStatus.pending),
        for (final node in plan.skipped)
          _node(node, ResetCleanupNodeStatus.notReset,
              skip: ResetCleanupSkip.cannotRun),
      ],
    );

    // Whatever ends this early, the cleanup is not left running: every node
    // action, Add nodes included, waits on a running cleanup, and nothing
    // else would end it before the session does. Not a catch: an error this
    // does not expect still reaches the zone and is logged there.
    try {
      try {
        await ref.read(nodeActionProvider.notifier).run(
          NodeAction.factoryReset,
          plan,
          onSending: (id) {
            if (live()) {
              _update(
                  id,
                  (n) => n.copyWith(
                        status: ResetCleanupNodeStatus.resetting,
                      ));
            }
          },
          onSent: (id) {
            if (live()) {
              _update(
                  id,
                  (n) => n.copyWith(
                        status: ResetCleanupNodeStatus.leaving,
                        resetAt: clock.now(),
                      ));
            }
          },
        );
      } on NodeActionFailure catch (failure) {
        if (!live()) return;
        _update(
            failure.failedNodeId, (n) => _afterFailedCall(n, failure.cause));
        _markUnreached();
      } on ServiceError catch (e) {
        // Refused before any node was sent: the mode's guard, or a plan with
        // no target.
        if (!live()) return;
        logger.e('$_tag: the reset was not sent', error: e);
        _markUnreached(skip: ResetCleanupSkip.refused);
      }
      if (!live()) return;

      final timings = ref.read(nodeResetCleanupTimingsProvider);
      state = state.copyWith(
        phase: ResetCleanupPhase.waiting,
        deadline: clock.now().add(timings.waitLimit),
      );
      while (true) {
        await _round(live);
        if (!live()) return;
        if (_waited.isEmpty) break;
        if (!clock.now().isBefore(state.deadline!)) {
          _endWait();
          break;
        }
        await Future<void>.delayed(timings.pollInterval);
        if (!live()) return;
      }
      state = state.copyWith(phase: ResetCleanupPhase.done);
      // The topology drew the reset nodes as resetting until now; from here
      // it draws what the router says, which a removal changed. Not awaited:
      // the result does not wait on the devices.
      unawaited(ref.read(devicesDataProvider.notifier).refetch());
    } finally {
      if (live() && state.isRunning) _abandon();
    }
  }

  /// Back to idle once the result has been seen. A running cleanup is not
  /// dismissed: there is nothing to stop on the router, and the page shows
  /// it until it ends.
  void dismiss() {
    if (state.phase != ResetCleanupPhase.done) return;
    _clear();
  }

  void _clear() {
    _generation++;
    state = const ResetCleanupState();
  }

  /// Ends a cleanup that stopped on an error nothing here expected, with the
  /// result each node's last state says: a node never reached is not reset, a
  /// node whose call never returned is not confirmed, and a waited node ends
  /// as the wait running out would end it.
  void _abandon() {
    logger.e('$_tag: the cleanup stopped on an unexpected error');
    _markUnreached();
    state = state.copyWith(nodes: [
      for (final n in state.nodes)
        n.status == ResetCleanupNodeStatus.resetting
            ? n.copyWith(
                status: ResetCleanupNodeStatus.notConfirmed, unconfirmed: true)
            : n,
    ]);
    _endWait();
    state = state.copyWith(phase: ResetCleanupPhase.done);
    unawaited(ref.read(devicesDataProvider.notifier).refetch());
  }

  ResetCleanupNode _node(
    SlaveNode node,
    ResetCleanupNodeStatus status, {
    ResetCleanupSkip? skip,
  }) =>
      ResetCleanupNode(
        deviceId: node.deviceId.toUpperCase(),
        name: node.displayName,
        model: node.model,
        wiring: ResetCleanupWiring.of(node),
        status: status,
        skip: skip,
      );

  /// What a failed reset call leaves of [node].
  ///
  /// Two answers say the command was not sent: the router refusing to send
  /// it (7003: linksys-mesh-sync could not be called; 7002: the controller's
  /// own row), and the node no longer listed (7016, or gone from the fresh
  /// read before the call), a node that had left. Every other failure may
  /// have reached the agent: a 7022 or a timeout because linksys-mesh-sync
  /// sends the command once more within 20 s and a command that reached the
  /// agent runs even when its confirm is lost (FWDEV#202), and a lost
  /// connection or an answer this app cannot read because nothing in it says
  /// the command did not go out. Such a node is waited on, as #2117 asks for
  /// the first two, and its minute to unplug starts now; if it never leaves,
  /// it reads not confirmed.
  ResetCleanupNode _afterFailedCall(
          ResetCleanupNode node, ServiceError cause) =>
      switch (cause) {
        UspCompleteFailureError(code: 7003 || 7002) => node.copyWith(
            status: ResetCleanupNodeStatus.notReset,
            skip: ResetCleanupSkip.refused,
          ),
        ResourceNotFoundError() => node.copyWith(
            status: ResetCleanupNodeStatus.notReset,
            skip: ResetCleanupSkip.alreadyGone,
          ),
        _ => node.copyWith(
            status: ResetCleanupNodeStatus.leaving,
            unconfirmed: true,
            resetAt: clock.now(),
          ),
      };

  /// Every node the run did not get to, named as not reset.
  void _markUnreached({ResetCleanupSkip skip = ResetCleanupSkip.notReached}) {
    state = state.copyWith(nodes: [
      for (final n in state.nodes)
        n.status == ResetCleanupNodeStatus.pending
            ? n.copyWith(status: ResetCleanupNodeStatus.notReset, skip: skip)
            : n,
    ]);
  }

  /// The nodes still waited on.
  List<ResetCleanupNode> get _waited => [
        for (final n in state.nodes)
          if (n.status == ResetCleanupNodeStatus.leaving ||
              n.status == ResetCleanupNodeStatus.removing)
            n,
      ];

  /// One read of the mesh: removes each waited node that has left, and
  /// clears the cable request of each node whose Hosts row went inactive.
  ///
  /// A read that fails, or that lists no node at all, is no answer and is
  /// tried again next round, never read as every node gone. A removal that
  /// fails is tried again next round too, whatever the failure, except 7004:
  /// the MAC is the node's ID as this app built it, so a router that cannot
  /// parse it is an app bug, and trying again changes nothing. Wider than the
  /// 7002 and 7022 #2117 names, and on purpose: the node has left, so its
  /// record is what is left to clear, and a failure that persists ends as
  /// "reset but not removed" when the wait runs out, which its own Remove
  /// clears later. A failure that ends the session clears the cleanup with
  /// it.
  ///
  /// Not [NodeActionNotifier.remove]'s three tries of a 7022: that is one
  /// user's tap, answered at once; this is a wait with its own deadline.
  Future<void> _round(bool Function() live) async {
    final UspNodeRemovalService svc;
    try {
      svc = ref.read(uspNodeRemovalServiceProvider);
    } on ServiceError catch (e) {
      logger.e('$_tag: no USP client to read the mesh with', error: e);
      return;
    }

    Set<String>? listed;
    try {
      final ids = await svc.meshNodeIds();
      listed = ids.isEmpty ? null : ids;
    } on ServiceError catch (e) {
      logger.w('$_tag: reading the mesh failed; trying again', error: e);
    }
    if (!live()) return;
    if (listed != null) {
      for (final node in _waited) {
        if (listed.contains(node.deviceId)) {
          // Listed again after it had gone: it is in the mesh.
          if (node.status == ResetCleanupNodeStatus.removing) {
            _update(node.deviceId,
                (n) => n.copyWith(status: ResetCleanupNodeStatus.leaving));
          }
          continue;
        }
        await _remove(svc, node.deviceId, live);
        if (!live()) return;
      }
    }

    final asking = {
      for (final n in state.nodes)
        if (n.asksForCable) n.deviceId,
    };
    if (asking.isEmpty) return;
    try {
      final out = await svc.inactiveHosts(asking);
      if (!live()) return;
      for (final id in out) {
        _update(id, (n) => n.copyWith(cableOut: true));
      }
    } on ServiceError catch (e) {
      logger.w('$_tag: reading the hosts failed; trying again', error: e);
    }
  }

  /// Removes [deviceId]'s record. The result is written only while [live]:
  /// a removal still in flight when the session ended, or when a new cleanup
  /// started, says nothing about the cleanup that is running now.
  Future<void> _remove(
      UspNodeRemovalService svc, String deviceId, bool Function() live) async {
    try {
      await ref
          .read(uspMutationLockProvider)
          .withLock(() => svc.removeHost(deviceId));
      if (!live()) return;
      _update(
          deviceId, (n) => n.copyWith(status: ResetCleanupNodeStatus.removed));
    } on ServiceError catch (e) {
      if (!live()) return;
      if (e is UspCompleteFailureError && e.code == 7004) {
        logger.e(
            '$_tag: remove $deviceId refused as a malformed MAC (7004): '
            'an app bug, not a user error',
            error: e);
        _update(deviceId,
            (n) => n.copyWith(status: ResetCleanupNodeStatus.notRemoved));
        return;
      }
      logger.w('$_tag: remove $deviceId failed; trying again', error: e);
      _update(
          deviceId, (n) => n.copyWith(status: ResetCleanupNodeStatus.removing));
    }
  }

  /// The wait ran out: each node still waited on gets the result its last
  /// state says.
  void _endWait() {
    state = state.copyWith(nodes: [
      for (final n in state.nodes)
        switch (n.status) {
          ResetCleanupNodeStatus.leaving => n.copyWith(
              status: n.unconfirmed
                  ? ResetCleanupNodeStatus.notConfirmed
                  : ResetCleanupNodeStatus.stillInMesh,
            ),
          ResetCleanupNodeStatus.removing =>
            n.copyWith(status: ResetCleanupNodeStatus.notRemoved),
          _ => n,
        },
    ]);
  }

  void _update(
    String deviceId,
    ResetCleanupNode Function(ResetCleanupNode node) change,
  ) {
    final wanted = deviceId.toUpperCase();
    state = state.copyWith(nodes: [
      for (final n in state.nodes) n.deviceId == wanted ? change(n) : n,
    ]);
  }
}
