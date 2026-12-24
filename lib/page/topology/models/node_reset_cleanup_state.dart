import 'package:equatable/equatable.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';

/// Where the cleanup after a node Factory Reset is (#2117).
enum ResetCleanupPhase {
  /// No cleanup: none started, or the last one was dismissed.
  idle,

  /// The resets are going out, one node at a time, farthest first.
  resetting,

  /// The resets are done; waiting for each reset node to leave the mesh and
  /// removing its record once it has.
  waiting,

  /// Every node has its result, or the wait ran out.
  done,
}

/// Where one node of a cleanup is, and how it ended.
enum ResetCleanupNodeStatus {
  /// In the plan; its reset is not sent yet.
  pending,

  /// Its reset is on its way.
  resetting,

  /// Its reset was accepted, or may have been (its call failed with a 7022 or
  /// timed out); waiting for it to leave the mesh.
  leaving,

  /// It has left the mesh, and the removal of its record is being retried.
  removing,

  /// Its record is gone.
  removed,

  /// Its reset was accepted, and it was still in the mesh when the wait ran
  /// out.
  stillInMesh,

  /// Its reset call failed in a way that leaves it able to act (7022 or a
  /// timeout), and it was still in the mesh when the wait ran out.
  notConfirmed,

  /// It left the mesh, but the removal of its record never went through: it
  /// stays an offline node, which its own Remove clears later.
  notRemoved,

  /// It was not sent the command; [ResetCleanupNode.skip] says why.
  notReset;

  /// Whether this is a result rather than a step on the way to one.
  bool get isFinal => switch (this) {
        pending || resetting || leaving || removing => false,
        removed ||
        stillInMesh ||
        notConfirmed ||
        notRemoved ||
        notReset =>
          true,
      };
}

/// Why a node of a cleanup was not sent the reset.
enum ResetCleanupSkip {
  /// It does not list `FactoryReset` in `X_LINKSYS_SupportedOperations`, so
  /// the plan left it out. It loses its uplink while the node in front of it
  /// is reset, and may go offline if it finds no other path.
  cannotRun,

  /// The router refused to send it (7003, 7002), or the call failed in a way
  /// that says it was not sent.
  refused,

  /// It had left already (7016, or no longer listed): an offline node, which
  /// its own Remove clears.
  alreadyGone,

  /// The run stopped at a node before it and never reached it.
  notReached,
}

/// How a node of a cleanup reaches the mesh, by the confirmed plan.
enum ResetCleanupWiring {
  /// A Wi-Fi backhaul: nothing to unplug.
  wireless,

  /// `Backhaul.LinkType` `Ethernet`: asked to unplug its uplink cable.
  wired,

  /// No medium reported: asked to unplug it if it is connected by cable.
  unknown;

  /// The wiring of [node] as the plan has it.
  static ResetCleanupWiring of(SlaveNode node) => switch (node.backhaul) {
        final b when b.isEthernet => wired,
        final b when b.hasMedium => wireless,
        _ => unknown,
      };
}

/// One node of a cleanup.
class ResetCleanupNode extends Equatable {
  /// The node's ID: its DataElements ID, upper case, and the MAC its record
  /// is removed by.
  final String deviceId;

  /// The node's name as the plan showed it.
  final String name;

  /// The node's model, for the scene's picture of it; empty when unknown.
  final String model;

  final ResetCleanupWiring wiring;
  final ResetCleanupNodeStatus status;

  /// Why it was not reset; set on [ResetCleanupNodeStatus.notReset] only.
  final ResetCleanupSkip? skip;

  /// Its reset call failed with a 7022 or timed out, so it may still reset.
  final bool unconfirmed;

  /// When its own reset call returned, or failed with a 7022 or a timeout:
  /// where its minute to unplug the cable starts. Null until then.
  final DateTime? resetAt;

  /// Its Hosts row went inactive after its reset: the cable is out, or it has
  /// gone from the LAN, so the request to unplug it is cleared.
  final bool cableOut;

  const ResetCleanupNode({
    required this.deviceId,
    required this.name,
    this.model = '',
    required this.wiring,
    required this.status,
    this.skip,
    this.unconfirmed = false,
    this.resetAt,
    this.cableOut = false,
  });

  /// Whether the page asks to unplug this node's uplink cable: a node that
  /// may be wired, whose reset went out, while its cable is in and it has no
  /// result yet. How long it has left is the page's, from [resetAt].
  bool get asksForCable =>
      wiring != ResetCleanupWiring.wireless &&
      resetAt != null &&
      !cableOut &&
      !status.isFinal;

  ResetCleanupNode copyWith({
    ResetCleanupNodeStatus? status,
    ResetCleanupSkip? skip,
    bool? unconfirmed,
    DateTime? resetAt,
    bool? cableOut,
  }) =>
      ResetCleanupNode(
        deviceId: deviceId,
        name: name,
        model: model,
        wiring: wiring,
        status: status ?? this.status,
        skip: skip ?? this.skip,
        unconfirmed: unconfirmed ?? this.unconfirmed,
        resetAt: resetAt ?? this.resetAt,
        cableOut: cableOut ?? this.cableOut,
      );

  @override
  List<Object?> get props => [
        deviceId,
        name,
        model,
        wiring,
        status,
        skip,
        unconfirmed,
        resetAt,
        cableOut
      ];
}

/// The cleanup after a node Factory Reset (#2117): the nodes it reset, the
/// nodes behind them it could not, and where each one is.
class ResetCleanupState extends Equatable {
  final ResetCleanupPhase phase;

  /// The plan's nodes in its order, farthest first, then the nodes behind
  /// that could not take the command.
  final List<ResetCleanupNode> nodes;

  /// The plan warned that a node with no reported parent may be behind the
  /// picked one. The result cannot name it, as the plan does not list it.
  final bool mayMissNodes;

  /// When the wait runs out: 180 s after the last reset call returned or
  /// failed. Null before then.
  final DateTime? deadline;

  const ResetCleanupState({
    this.phase = ResetCleanupPhase.idle,
    this.nodes = const [],
    this.mayMissNodes = false,
    this.deadline,
  });

  /// Whether a cleanup runs: node actions on the topology and node details,
  /// Add nodes included, wait until it ends.
  bool get isRunning =>
      phase == ResetCleanupPhase.resetting ||
      phase == ResetCleanupPhase.waiting;

  /// The nodes the plan sends the reset to, farthest first: every node but
  /// the ones behind that cannot take the command.
  List<ResetCleanupNode> get targets => [
        for (final n in nodes)
          if (n.skip != ResetCleanupSkip.cannotRun) n,
      ];

  /// The nodes the reset was sent to, or may have been: the ones waited on.
  List<ResetCleanupNode> get reset => [
        for (final n in nodes)
          if (n.status != ResetCleanupNodeStatus.notReset) n,
      ];

  /// Whether [deviceId] is one of the nodes this cleanup reset and has not
  /// ended: the topology shows it as resetting, not as online or offline.
  bool isResetting(String deviceId) {
    if (!isRunning) return false;
    final wanted = deviceId.toUpperCase();
    return nodes.any((n) =>
        n.deviceId == wanted &&
        n.status != ResetCleanupNodeStatus.notReset &&
        !n.status.isFinal);
  }

  /// Whether every node the plan sends the reset to was removed. A target
  /// the run did not reset (refused, gone already, not reached) is a node
  /// that was not removed, so the heading cannot say they all were.
  bool get allRemoved =>
      targets.isNotEmpty &&
      targets.every((n) => n.status == ResetCleanupNodeStatus.removed);

  ResetCleanupState copyWith({
    ResetCleanupPhase? phase,
    List<ResetCleanupNode>? nodes,
    DateTime? deadline,
  }) =>
      ResetCleanupState(
        phase: phase ?? this.phase,
        nodes: nodes ?? this.nodes,
        mayMissNodes: mayMissNodes,
        deadline: deadline ?? this.deadline,
      );

  @override
  List<Object?> get props => [phase, nodes, mayMissNodes, deadline];
}
