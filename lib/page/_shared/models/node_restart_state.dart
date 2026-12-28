import 'package:equatable/equatable.dart';

/// Where the follow-up of a reboot is (#2021).
enum NodeRestartPhase {
  /// No reboot followed: none started, its read before the command failed,
  /// or its dialog was closed.
  idle,

  /// Each node's last contact was read; the reboot is on its way out.
  prepared,

  /// The reboot was accepted; waiting for each node to be back.
  running,

  /// Every node is back, or the limit ran out.
  done,
}

/// Where one node of a followed reboot is.
enum NodeRestartNodeStatus {
  /// Not back yet, and the limit has not run out.
  restarting,

  /// DataElements lists it again with a last contact after its restart.
  back,

  /// The limit ran out before it was back.
  notBack,
}

/// One node of a followed reboot.
class NodeRestartNode extends Equatable {
  /// The node's DataElements ID, upper case.
  final String deviceId;

  /// The node's name as the confirmation showed it.
  final String name;

  /// The router's time just before the reboot was sent: the newest
  /// `MultiAPDevice.LastContactTime` in that read. What this node's later last
  /// contacts are compared with.
  final DateTime contactBefore;

  final NodeRestartNodeStatus status;

  const NodeRestartNode({
    required this.deviceId,
    required this.name,
    required this.contactBefore,
    this.status = NodeRestartNodeStatus.restarting,
  });

  NodeRestartNode copyWith({NodeRestartNodeStatus? status}) => NodeRestartNode(
        deviceId: deviceId,
        name: name,
        contactBefore: contactBefore,
        status: status ?? this.status,
      );

  @override
  List<Object?> get props => [deviceId, name, contactBefore, status];
}

/// A reboot followed node by node (#2021): the nodes it takes down, and
/// whether each one is back.
class NodeRestartState extends Equatable {
  final NodeRestartPhase phase;

  /// The nodes in the order the confirmation named them.
  final List<NodeRestartNode> nodes;

  /// When the wait runs out. Null until the reboot is accepted.
  final DateTime? deadline;

  const NodeRestartState({
    this.phase = NodeRestartPhase.idle,
    this.nodes = const [],
    this.deadline,
  });

  /// The nodes not back yet, while the limit has not run out.
  List<NodeRestartNode> get restarting => [
        for (final n in nodes)
          if (n.status == NodeRestartNodeStatus.restarting) n,
      ];

  /// Whether the follow-up ended with every node back.
  bool get allBack =>
      phase == NodeRestartPhase.done &&
      nodes.isNotEmpty &&
      nodes.every((n) => n.status == NodeRestartNodeStatus.back);

  NodeRestartState copyWith({
    NodeRestartPhase? phase,
    List<NodeRestartNode>? nodes,
    DateTime? deadline,
  }) =>
      NodeRestartState(
        phase: phase ?? this.phase,
        nodes: nodes ?? this.nodes,
        deadline: deadline ?? this.deadline,
      );

  @override
  List<Object?> get props => [phase, nodes, deadline];
}
