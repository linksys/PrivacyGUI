import 'package:equatable/equatable.dart';
import 'package:privacy_gui/framework/diagnostic_loggable.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';

/// Top-level container for mesh network topology.
///
/// Single Source of Truth (SSoT) for all network entities.
/// Contains one master node, zero or more slave nodes, and all client devices
/// organized by their parent node.
class MeshNetwork with EquatableMixin, DiagnosticNamed {
  /// The master (gateway) node.
  final MasterNode master;

  /// Slave (extender) nodes.
  final List<SlaveNode> slaves;

  /// Clients that belong to the network but to no node.
  ///
  /// Three populations share this bucket:
  /// - Transient: when Hosts data arrives before DataElements, clients have no
  ///   parentNodeId yet and land here until the topology shows up.
  /// - Online clients whose parent genuinely cannot be resolved on a mesh
  ///   (#1439). They stay here for as long as that is true, because
  ///   attributing them to the master would be a wrong answer rather than a
  ///   late one.
  /// - Offline clients on a network with a child node (#2020): nothing records
  ///   which node they were on.
  ///
  /// The last two carry [ClientDevice.isUnattributed]; read it to tell them
  /// from the first, and [ClientDevice.isActive] to tell them apart.
  final List<ClientDevice> unassignedClients;

  /// Whether DataElements has listed the nodes, so [slaves] is the whole
  /// answer about them.
  ///
  /// False on the first build before the mesh read returns, and after a first
  /// mesh read that failed: the controller is not listed either then, and every
  /// network looks like the router alone. `MeshNetworkBuilder` sets it; it is
  /// false by default, so a network built any other way claims to know nothing.
  final bool nodesKnown;

  MeshNetwork({
    required this.master,
    this.slaves = const [],
    this.unassignedClients = const [],
    this.nodesKnown = false,
  });

  // ─── Accessors ───

  /// All mesh nodes (master + slaves).
  List<NodeEntity> get allNodes => [master, ...slaves];

  /// All client devices across all nodes + unassigned.
  List<ClientDevice> get allClients => [
        ...master.connectedClients,
        ...slaves.expand((s) => s.connectedClients),
        ...unassignedClients,
      ];

  /// Total number of client devices.
  int get totalClientCount => allClients.length;

  /// Number of online client devices.
  int get onlineClientCount => allClients.where((c) => c.isOnline).length;

  /// Number of offline client devices.
  int get offlineClientCount => allClients.where((c) => !c.isOnline).length;

  /// The extenders that are online ([SlaveNode.isOnline]).
  ///
  /// [slaves] also holds offline extenders (#1443), which are listed but are
  /// not in the mesh. Whatever means "in the mesh" or "active" reads this
  /// list instead of [slaves].
  List<SlaveNode> get onlineSlaves => slaves.where((s) => s.isOnline).toList();

  /// Whether this is a mesh network: at least one extender is online.
  ///
  /// A router whose only extender is offline reads as a single router here:
  /// its Reboot and Factory Reset copy is the single-router one, and its
  /// clients are not resolved against extenders. This is also what
  /// `MeshTopologyBuilder`'s own `hasMesh` says, since DataElements lists
  /// online nodes only.
  bool get hasMesh => onlineSlaves.isNotEmpty;

  /// Whether the network is the router alone: no child node at all, online or
  /// not. Such a network is invited to add one (#2017, REQ-16); an offline
  /// child is still the user's node, so it does not make the network single.
  ///
  /// Only once the nodes are known ([nodesKnown]): before that, no child is
  /// listed because nothing is, which says nothing about the network.
  bool get isRouterOnly => nodesKnown && slaves.isEmpty;

  /// Total number of nodes: the master and every extender in [slaves],
  /// offline extenders (#1443) included, unlike [hasMesh].
  int get nodeCount => 1 + slaves.length;

  // ─── Lookups ───

  /// Find a node by device ID (supports both deviceId and dataElementsId).
  NodeEntity? findNode(String id) {
    final normalized = id.toUpperCase();
    for (final node in allNodes) {
      if (node.deviceId.toUpperCase() == normalized) return node;
      if (node.dataElementsId?.toUpperCase() == normalized) return node;
    }
    return null;
  }

  /// The slave [deviceId] names and every slave behind it, farthest first.
  ///
  /// "Behind" is the backhaul parent chain: a slave is behind the target when
  /// walking `backhaul.parentNodeId` upward from it reaches the target. A node
  /// command acts on the node that receives it and not on the nodes behind it
  /// (FWDEV#202), and a node that restarts cuts off everything behind it, so
  /// a caller rebooting or resetting a slave sends one call per node in this
  /// order.
  ///
  /// Only online slaves take part (#1443). An offline extender is not in the
  /// mesh: it reports no parent, so walking it would always raise
  /// [NodesBehind.mayMissNodes] and put a "may go down with it" warning on
  /// every node action while it is listed, and it cannot go down with
  /// anything. Nor is it anyone's parent: a node still naming it reports a
  /// stale parent, which the walk reads as an unknown chain.
  NodesBehind nodesBehind(String deviceId) {
    final target = findNode(deviceId);
    if (target is! SlaveNode) return const NodesBehind([], mayMissNodes: false);

    final byId = {
      for (final s in onlineSlaves) ...{
        s.deviceId.toUpperCase(): s,
        if (s.dataElementsId != null) s.dataElementsId!.toUpperCase(): s,
      },
    };
    final targetId = target.deviceId.toUpperCase();

    final behind = <(int, SlaveNode)>[];
    var mayMissNodes = false;
    for (final slave in onlineSlaves) {
      final visited = <SlaveNode>{};
      SlaveNode? current = slave;
      while (true) {
        if (current!.deviceId.toUpperCase() == targetId) {
          behind.add((visited.length, slave));
          break;
        }
        final parent = current.backhaul.parentNodeId;
        // A chain that ends anywhere but the master says nothing about where
        // this slave sits: no parent reported, a parent not in the list, or a
        // cycle (firmware can report one; backhaul_parent_graph.dart breaks it
        // for the topology, but this walk runs on the raw parents).
        if (parent == null || !visited.add(current)) {
          mayMissNodes = true;
          break;
        }
        current = byId[parent.toUpperCase()];
        if (current == null) {
          if (findNode(parent) is! MasterNode) mayMissNodes = true;
          break;
        }
      }
    }
    behind.sort((x, y) => y.$1.compareTo(x.$1));
    return NodesBehind(
      [for (final (_, node) in behind) node],
      mayMissNodes: mayMissNodes,
    );
  }

  /// What sending [action] to the slave [deviceId] does: which nodes receive
  /// it, farthest first, and which go down with them without receiving it.
  ///
  /// A node behind the target that does not list [action] in its
  /// `X_LINKSYS_SupportedOperations` (third-party, older firmware) is not
  /// sent it. Sent first, as farthest-first would, it refuses with 7022 and
  /// the run stops before the target gets the command; it loses its uplink
  /// with the target either way. Empty when the target itself cannot run
  /// [action].
  ///
  /// One plan is built for the confirmation and the same plan is sent, so
  /// the nodes a user agreed to are the nodes that receive the command even
  /// if the topology refreshes in between.
  NodeActionPlan nodeActionPlan(NodeAction action, String deviceId) {
    final behind = nodesBehind(deviceId);
    final target = findNode(deviceId);
    if (target is! SlaveNode || !target.actions.contains(action)) {
      return NodeActionPlan(
          targets: const [], skipped: const [], mayMissNodes: false);
    }
    return NodeActionPlan(
      targets: [
        for (final n in behind.nodes)
          if (n.actions.contains(action)) n,
      ],
      skipped: [
        for (final n in behind.nodes)
          if (!n.actions.contains(action)) n,
      ],
      mayMissNodes: behind.mayMissNodes,
    );
  }

  /// Find a client device by MAC address.
  ClientDevice? findClient(String mac) {
    final normalized = mac.toUpperCase();
    for (final client in allClients) {
      if (client.mac.toUpperCase() == normalized) return client;
      // Also check additional interfaces
      for (final iface in client.additionalInterfaces) {
        if (iface.mac.toUpperCase() == normalized) return client;
      }
    }
    return null;
  }

  /// Find the parent node for a client device.
  ///
  /// Returns null for an [ClientDevice.isUnattributed] client: its parent could
  /// not be resolved, so there is no node to name, and answering `master` here
  /// would reintroduce the false attribution the builder now avoids (issue
  /// #1439). A null [ClientDevice.parentNodeId] on a client that is *not*
  /// flagged still means the gateway — that is the ordinary non-mesh case.
  NodeEntity? findParentNode(ClientDevice client) {
    if (client.isUnattributed) return null;
    if (client.parentNodeId == null) return master;
    return findNode(client.parentNodeId!);
  }

  /// Get all clients connected to a specific node.
  List<ClientDevice> clientsForNode(String nodeId) {
    final node = findNode(nodeId);
    return node?.connectedClients ?? [];
  }

  // ─── Statistics ───

  /// WiFi client count (online only).
  int get wifiClientCount =>
      allClients.where((c) => c.isOnline && c.isWifi).length;

  /// Wired client count (online only).
  int get wiredClientCount =>
      allClients.where((c) => c.isOnline && !c.isWifi).length;

  /// Clients grouped by parent node ID.
  Map<String, List<ClientDevice>> get clientsByNode {
    final result = <String, List<ClientDevice>>{};
    result[master.deviceId] = master.connectedClients;
    for (final slave in slaves) {
      result[slave.deviceId] = slave.connectedClients;
    }
    if (unassignedClients.isNotEmpty) {
      result['_unassigned'] = unassignedClients;
    }
    return result;
  }

  // ─── Copy ───

  MeshNetwork copyWith({
    MasterNode? master,
    List<SlaveNode>? slaves,
    List<ClientDevice>? unassignedClients,
    bool? nodesKnown,
  }) {
    return MeshNetwork(
      master: master ?? this.master,
      slaves: slaves ?? this.slaves,
      unassignedClients: unassignedClients ?? this.unassignedClients,
      nodesKnown: nodesKnown ?? this.nodesKnown,
    );
  }

  @override
  List<Object?> get props => [master, slaves, unassignedClients, nodesKnown];

  @override
  String get diagnosticName => 'MeshNetwork';

  @override
  Map<String, Object?> get namedProps => {
        'master': master,
        'slaves': slaves,
        'unassignedClients': unassignedClients,
        'nodesKnown': nodesKnown,
      };
}

/// The answer to [MeshNetwork.nodesBehind].
class NodesBehind extends Equatable {
  /// The target and every slave behind it, farthest first; the target is last.
  /// Empty when the id names no slave.
  final List<SlaveNode> nodes;

  /// Whether a slave may sit behind the target without being in [nodes].
  final bool mayMissNodes;

  const NodesBehind(this.nodes, {required this.mayMissNodes});

  @override
  List<Object?> get props => [nodes, mayMissNodes];
}

/// The answer to [MeshNetwork.nodeActionPlan].
class NodeActionPlan extends Equatable {
  /// The nodes that receive the command, farthest first; the target is last.
  /// Empty when the target cannot run it.
  final List<SlaveNode> targets;

  /// Nodes behind the target that do not run the command. They are not sent
  /// it, and they lose their uplink while the target restarts.
  final List<SlaveNode> skipped;

  /// Whether a node may sit behind the target without being listed: a node
  /// with no reported parent, a departed parent or a parent cycle.
  final bool mayMissNodes;

  const NodeActionPlan({
    required this.targets,
    required this.skipped,
    required this.mayMissNodes,
  });

  @override
  List<Object?> get props => [targets, skipped, mayMissNodes];
}
