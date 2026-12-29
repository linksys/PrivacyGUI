import 'package:equatable/equatable.dart';
import 'package:privacy_gui/framework/diagnostic_loggable.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/utils/backhaul_parent_graph.dart';
import 'package:privacy_gui/page/_shared/utils/mesh_node_identity.dart';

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
  /// Every client here carries [ClientDevice.isUnattributed]. Two populations
  /// share the bucket:
  /// - Online clients whose parent genuinely cannot be resolved on a mesh
  ///   (#1439). They stay here for as long as that is true, because
  ///   attributing them to the master would be a wrong answer rather than a
  ///   late one.
  /// - Offline clients on a network with a child node, or before DataElements
  ///   has said whether it has one (#2020): nothing records which node they
  ///   were on.
  ///
  /// Read [ClientDevice.isActive] to tell them apart.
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

  // ─── Backhaul parents ───

  /// Each slave's backhaul parent, resolved once for this network (#1990).
  ///
  /// The one answer the topology graph, [nodesBehind] and node detail read, so
  /// they cannot disagree about which node a slave hangs from. A
  /// [BackhaulParent.extenderId] is the slave's `deviceId`, and its `parentId`
  /// is the parent slave's `deviceId`, or the master's for every outcome that
  /// attaches the slave to the gateway.
  ///
  /// Every slave is asked, offline extenders (#1443) included: an offline one
  /// reports no parent. Only an online slave can be a parent: a node still
  /// naming an offline extender reports a stale parent, which resolves as a
  /// [BackhaulParentOutcome.miss].
  ///
  /// Derived from [master] and [slaves] rather than passed in, so a network
  /// built by hand or by [copyWith] carries the answer for its own nodes.
  late final BackhaulParentGraph backhaulParents = resolveBackhaulParents(
    slaves: [
      for (final s in slaves)
        (extenderId: s.deviceId, parentDeviceId: s.backhaul.parentNodeId),
    ],
    extenderIdByNodeMac: {
      for (final s in onlineSlaves) ...{
        meshNodeMacKey(s.deviceId): s.deviceId,
        if (s.dataElementsId != null && s.dataElementsId!.isNotEmpty)
          meshNodeMacKey(s.dataElementsId!): s.deviceId,
      },
    },
    gatewayNodeMacs: {
      for (final id in [master.deviceId, master.dataElementsId])
        if (id != null && id.isNotEmpty) meshNodeMacKey(id),
    },
    gatewayId: master.deviceId,
  );

  late final Map<String, BackhaulParent> _backhaulParentBySlaveId = {
    for (final p in backhaulParents.parents) p.extenderId: p,
  };

  late final Map<String, SlaveNode> _onlineSlaveById = {
    for (final s in onlineSlaves) s.deviceId: s,
  };

  /// How [slave]'s backhaul parent resolved, or null when [slave] is not one
  /// of [slaves].
  BackhaulParent? backhaulParentOf(SlaveNode slave) =>
      _backhaulParentBySlaveId[slave.deviceId];

  /// The node [slave] hangs from on the backhaul, when that is known: the
  /// master or an online slave.
  ///
  /// Null when it is not known: firmware named no parent, the one it named is
  /// not an online node of this network, or the edge closed a cycle and was
  /// cut. The topology draws all three under the gateway because a node has to
  /// be drawn somewhere; a reader that names the parent, as node detail does,
  /// or follows the chain, as [nodesBehind] does, must not take that placement
  /// for a link.
  NodeEntity? backhaulParentNode(SlaveNode slave) {
    final parent = backhaulParentOf(slave);
    return switch (parent?.outcome) {
      BackhaulParentOutcome.gateway => master,
      BackhaulParentOutcome.extender => _onlineSlaveById[parent!.parentId],
      _ => null,
    };
  }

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
  /// The chain is [backhaulParentNode]'s, the one the topology draws (#1990).
  /// Only online slaves take part (#1443). An offline extender is not in the
  /// mesh: it reports no parent, so walking it would always raise
  /// [NodesBehind.mayMissNodes] and put a "may go down with it" warning on
  /// every node action while it is listed, and it cannot go down with
  /// anything. Nor is it anyone's parent: a node still naming it reports a
  /// stale parent, which is an unknown chain.
  ///
  /// The walk needs no visited set: [backhaulParents] is acyclic, because a
  /// cycle firmware reports is cut there, at the node the topology cuts it.
  NodesBehind nodesBehind(String deviceId) {
    final target = findNode(deviceId);
    if (target is! SlaveNode) return const NodesBehind([], mayMissNodes: false);

    final behind = <(int, SlaveNode)>[];
    var mayMissNodes = false;
    for (final slave in onlineSlaves) {
      var hops = 0;
      NodeEntity? current = slave;
      while (current is SlaveNode && current.deviceId != target.deviceId) {
        current = backhaulParentNode(current);
        hops++;
      }
      if (current is SlaveNode) {
        behind.add((hops, slave));
      } else if (current == null) {
        // A chain that ends anywhere but the master says nothing about where
        // this slave sits: no parent reported, a parent that is not an online
        // node, or the node where a cycle was cut.
        mayMissNodes = true;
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

  // ─── Statistics ───

  /// WiFi client count (online only).
  int get wifiClientCount =>
      allClients.where((c) => c.isOnline && c.isWifi).length;

  /// Wired client count (online only).
  int get wiredClientCount =>
      allClients.where((c) => c.isOnline && !c.isWifi).length;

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
