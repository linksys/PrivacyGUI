import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/models/node_restart_state.dart';
import 'package:privacy_gui/page/_shared/services/usp_mesh_contact_service.dart';

/// How a reboot is followed (#2021). A provider so a test can shorten the
/// waits, as `nodeResetCleanupTimingsProvider` does.
class NodeRestartTimings {
  /// How often the nodes' last contacts are read: the reset cleanup's 5 s.
  final Duration pollInterval;

  /// How long the nodes are waited for, from the reboot's acceptance.
  ///
  /// On the bench (2.0.5) a node was back in DataElements 317 and 319 s after
  /// a wired agent's reboot, and 227 s after a whole-network reboot with the
  /// agent on Wi-Fi. 8 minutes is about 1.5 times the longest, and leaves room
  /// for a Wi-Fi agent's own reboot, which was not measured.
  final Duration limit;

  /// How much later than the router's time before the reboot a node's last
  /// contact must read for the node to count as back.
  ///
  /// A node kept reporting for up to 4 s after its reboot was accepted, and
  /// the shortest outage measured was about 70 s, so 30 s is past the first
  /// and well short of the second.
  final Duration contactMargin;

  const NodeRestartTimings({
    this.pollInterval = const Duration(seconds: 5),
    this.limit = const Duration(minutes: 8),
    this.contactMargin = const Duration(seconds: 30),
  });
}

final nodeRestartTimingsProvider =
    Provider<NodeRestartTimings>((ref) => const NodeRestartTimings());

/// The follow-up of a reboot, for the app rather than a page.
///
/// Not autoDispose, the shape of `nodeResetCleanupProvider`: the follow-up is
/// started by a flow, outlives the spinner it starts under, and is shown by a
/// dialog that may outlive the page under it. Idle between reboots, and back
/// to idle when the session ends, which also stops its reads.
final nodeRestartProvider =
    NotifierProvider<NodeRestartNotifier, NodeRestartState>(
        NodeRestartNotifier.new);

/// Follows a reboot node by node (#2021): the router's whole-network reboot,
/// and an agent's reboot together with the agents behind it.
///
/// A node is back once DataElements lists it with a last contact at least
/// [NodeRestartTimings.contactMargin] later than the router's time read just
/// before the reboot was sent: the newest last contact in that read
/// (`UspMeshContactService`). Both times are the router's, so the browser's
/// clock never enters into it. The wait covers every node at
/// once and ends at [NodeRestartTimings.limit] from the reboot's acceptance;
/// a node not back by then is shown as not back.
///
/// The reads are made only while the app is connected: during a
/// whole-network reboot the controller is down, and the recovery the flow
/// started is what brings the connection back.
class NodeRestartNotifier extends Notifier<NodeRestartState> {
  static const _tag = '[USP][NodeRestart]';

  /// Bumped by every [prepare] and by every clear. The wait compares it after
  /// each await and stops when it no longer matches, so a follow-up that was
  /// replaced, closed or outlived by its session never publishes.
  int _generation = 0;

  /// Ends the wait between two reads early: completed when the app is
  /// connected again (see [build]).
  Completer<void>? _wake;

  @override
  NodeRestartState build() {
    ref.listen(appConnectionStateProvider, (previous, next) {
      if (next == AppConnectionState.loggedOut) {
        _clear();
      } else if (next == AppConnectionState.authenticated &&
          previous != AppConnectionState.authenticated) {
        // The router is back: read now rather than at the next tick, so the
        // dialog, which offers Close from this moment, shows the router back
        // with it instead of up to a poll interval later.
        final wake = _wake;
        if (wake != null && !wake.isCompleted) wake.complete();
      }
    });
    return const NodeRestartState();
  }

  /// Reads each of [nodes]' last contact, just before their reboot is sent,
  /// and returns whether the reboot can be followed.
  ///
  /// It cannot when the read fails, or when a node is not listed with a last
  /// contact: there is then nothing to tell its return by, and the flow shows
  /// what it showed before #2021 rather than a list it cannot keep true.
  ///
  /// A follow-up already under way is replaced: the user has moved on to
  /// the next reboot.
  Future<bool> prepare(List<NodeEntity> nodes) async {
    final generation = ++_generation;
    state = const NodeRestartState();
    if (nodes.isEmpty) return false;

    // Bounded: every USP GET goes through the bridge throttler, whose 15 s
    // per request ends a stalled read as a TimeoutError, so the reboot goes
    // out unfollowed rather than not at all. The read can also wait its turn
    // behind the two requests the throttler lets out at once.
    final MeshContacts read;
    try {
      read = await ref.read(uspMeshContactServiceProvider).lastContacts();
    } on ServiceError catch (e) {
      logger.w('$_tag: reading the last contacts failed; not followed',
          error: e);
      return false;
    }
    if (generation != _generation) return false;
    final contacts = read.lastContacts;
    // The controller's own time must be in the read: it is what makes the
    // newest time in it the router's clock now, the baseline below. Without
    // it the newest could be a node's, as old as that node's last contact.
    if (contacts[read.controllerId] == null) {
      logger.w('$_tag: the controller is not listed with a last contact; '
          'not followed');
      return false;
    }

    // The newest last contact in the read is the router's own clock now: the
    // controller restamps its own row every 2 s. Each node is compared with
    // that, not with its own value, which is older for a node that was out of
    // touch at the read (a Wi-Fi backhaul dropped for 20 to 30 s on the bench),
    // so that its next contact cannot pass for a return before it has gone.
    final ids = [
      for (final node in nodes)
        (node.dataElementsId ?? node.deviceId).toUpperCase(),
    ];
    for (final id in ids) {
      if (contacts[id] == null) {
        logger.w('$_tag: $id is not listed with a last contact; not followed');
        return false;
      }
    }
    final before = contacts.values
        .whereType<DateTime>()
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final followed = [
      for (final (i, node) in nodes.indexed)
        NodeRestartNode(
          deviceId: ids[i],
          name: node.displayName,
          contactBefore: before,
        ),
    ];
    state = NodeRestartState(phase: NodeRestartPhase.prepared, nodes: followed);
    return true;
  }

  /// Follows the prepared nodes once their reboot was accepted, and returns
  /// when every one is back, the limit has run out, or the follow-up was
  /// closed. Does nothing unless [prepare] said yes and nothing replaced it.
  Future<void> begin() async {
    if (state.phase != NodeRestartPhase.prepared) return;
    final generation = _generation;
    bool live() => generation == _generation;

    final timings = ref.read(nodeRestartTimingsProvider);
    state = state.copyWith(
      phase: NodeRestartPhase.running,
      deadline: clock.now().add(timings.limit),
    );
    while (true) {
      await _pause(timings.pollInterval);
      if (!live()) return;
      final connected = await _round(live, timings.contactMargin);
      if (!live()) return;
      if (state.restarting.isEmpty) break;
      // The limit is judged only while the app is connected. With the router
      // away nothing can be told about any node, and the dialog goes on
      // waiting with the recovery, offering the way out of the session; the
      // first round once the router is back reads before it judges, so a
      // node back by then is not called not back.
      if (connected && !clock.now().isBefore(state.deadline!)) {
        state = state.copyWith(nodes: [
          for (final n in state.nodes)
            n.status == NodeRestartNodeStatus.restarting
                ? n.copyWith(status: NodeRestartNodeStatus.notBack)
                : n,
        ]);
        break;
      }
    }
    state = state.copyWith(phase: NodeRestartPhase.done);
  }

  /// Which follow-up is current: changes with every [prepare] and every
  /// clear. A dialog notes it when it opens, so that ending its follow-up as
  /// it goes cannot end a newer one ([dismiss]).
  int get followUp => _generation;

  /// Ends the follow-up, wherever it is: its dialog was closed, or the reboot
  /// it prepared for was not sent. Nothing is sent to the router, and the
  /// reboot itself goes on.
  ///
  /// With [followUp], only when that one is still current: a dialog's late
  /// teardown must not end a follow-up a newer reboot has prepared.
  void dismiss({int? followUp}) {
    if (followUp != null && followUp != _generation) return;
    _clear();
  }

  void _clear() {
    _generation++;
    state = const NodeRestartState();
  }

  /// Waits [interval], or until the app is connected again, whichever comes
  /// first. The timer is cancelled on a wake, so no wait outlives the round
  /// it was for.
  Future<void> _pause(Duration interval) {
    final wake = Completer<void>();
    _wake = wake;
    final timer = Timer(interval, () {
      if (!wake.isCompleted) wake.complete();
    });
    return wake.future.whenComplete(timer.cancel);
  }

  /// One read of the last contacts, while the app is connected. A read that
  /// fails is no answer and is tried again next round, never read as a node
  /// being back or gone.
  ///
  /// Returns whether the app was connected, read or not: the limit is judged
  /// on a connected round, so a read that keeps failing still ends the wait.
  Future<bool> _round(bool Function() live, Duration margin) async {
    if (ref.read(appConnectionStateProvider) !=
        AppConnectionState.authenticated) {
      return false;
    }
    final Map<String, DateTime?> contacts;
    try {
      contacts = (await ref.read(uspMeshContactServiceProvider).lastContacts())
          .lastContacts;
    } on ServiceError catch (e) {
      logger.w('$_tag: reading the last contacts failed; trying again',
          error: e);
      return true;
    }
    if (!live()) return true;
    state = state.copyWith(nodes: [
      for (final n in state.nodes)
        n.status == NodeRestartNodeStatus.restarting &&
                _isBack(contacts[n.deviceId], n, margin)
            ? n.copyWith(status: NodeRestartNodeStatus.back)
            : n,
    ]);
    return true;
  }

  static bool _isBack(DateTime? now, NodeRestartNode node, Duration margin) =>
      now != null && !now.isBefore(node.contactBefore.add(margin));
}
