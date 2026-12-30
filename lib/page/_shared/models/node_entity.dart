import 'package:privacy_gui/framework/diagnostic_loggable.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/network_entity.dart';

/// A command one mesh agent can run on itself (FWDEV#202).
///
/// The agent reports which it runs in `X_LINKSYS_SupportedOperations`; the
/// controller's own row reports none, because the router's reboot and reset
/// are whole-network commands instead (`router_restart_actions.dart`).
enum NodeAction {
  reboot('Reboot'),
  factoryReset('FactoryReset');

  /// The value firmware lists in `X_LINKSYS_SupportedOperations`.
  final String wireName;

  const NodeAction(this.wireName);

  /// Reads `X_LINKSYS_SupportedOperations`, a comma list. A value this enum
  /// does not name is dropped rather than guessed at: an action is offered
  /// only when firmware said it runs it.
  static Set<NodeAction> parse(String? supportedOperations) {
    final listed = {
      for (final value in (supportedOperations ?? '').split(',')) value.trim(),
    };
    return {
      for (final action in values)
        if (listed.contains(action.wireName)) action,
    };
  }
}

/// Sealed class for mesh network nodes (master or slave).
///
/// Use pattern matching to distinguish between [MasterNode] and [SlaveNode]:
/// ```dart
/// switch (node) {
///   case MasterNode m: print('Gateway: ${m.wanIpAddress}');
///   case SlaveNode s: print('Extender via ${s.backhaul.linkType}');
/// }
/// ```
sealed class NodeEntity extends NetworkEntity with DiagnosticNamed {
  // ─── Identity ───
  /// Device ID (MAC address, uppercase, normalized).
  String get deviceId;

  /// DataElements ID (may differ from deviceId for matching).
  String? get dataElementsId;

  /// User-friendly name.
  String? get friendlyName;

  /// Hostname from Hosts table.
  String? get hostName;

  // ─── Device Info ───
  /// Model name (e.g., "MR7500").
  String get model;

  /// Manufacturer name.
  String get manufacturer;

  /// Serial number.
  String get serialNumber;

  /// Firmware version.
  String get softwareVersion;

  // ─── Network ───
  /// LAN IP address.
  @override
  String? get ipAddress;

  /// LAN IPv6 addresses.
  @override
  List<String> get ipv6Addresses;

  // ─── DataElements internal ───
  /// DataElements instance path.
  String? get instancePath;

  // ─── Children ───
  /// Client devices connected to this node.
  List<ClientDevice> get connectedClients;

  // ─── NetworkEntity implementation ───
  @override
  String get id => deviceId;

  @override
  String get displayName {
    if (friendlyName != null && friendlyName!.isNotEmpty) return friendlyName!;
    if (hostName != null && hostName!.isNotEmpty) return hostName!;
    if (model.isNotEmpty) return model;
    return deviceId;
  }

  /// Node liveness. Deliberately left abstract: the master and a slave derive it
  /// from different facts, and a wrong inherited default is how #1430 shipped
  /// (`=> true` for every node) — see the overrides on [MasterNode] and
  /// [SlaveNode].
  ///
  /// Do **not** derive this from the Hosts row's `Device.Hosts.Host.{i}.Active`
  /// value. A node is online when DataElements lists it. On LinksysWRT 1.x
  /// firmware left `Active` at `0` for a node row whether the node was up or
  /// powered off (#1430). On FL-WRT 2.0 `Active` is right for an agent's row,
  /// but liveness still does not read it: a marked row DataElements does not
  /// list is an offline node whether `Active` is true or false
  /// (`MeshNetworkBuilder`, #1443), and `Active` only decides whether that node
  /// has a stamp to count its offline duration from.
  @override
  bool get isOnline;

  // ─── Computed ───
  /// Whether this is the master (gateway) node.
  bool get isMaster;

  /// Role label for UI display.
  String get roleLabel => isMaster ? 'Master' : 'Slave';

  /// Number of connected clients.
  int get connectedDeviceCount => connectedClients.length;
}

/// Master (gateway) mesh node.
///
/// The primary router that connects to the internet via WAN.
final class MasterNode extends NodeEntity {
  @override
  final String deviceId;
  @override
  final String? dataElementsId;
  @override
  final String? friendlyName;
  @override
  final String? hostName;
  @override
  final String model;
  @override
  final String manufacturer;
  @override
  final String serialNumber;
  @override
  final String softwareVersion;
  @override
  final String? ipAddress;
  @override
  final List<String> ipv6Addresses;
  @override
  final String? instancePath;
  @override
  final List<ClientDevice> connectedClients;

  /// WAN IPv4 address.
  final String? wanIpAddress;

  /// WAN IPv6 address.
  final String? wanIpv6Address;

  /// Hosts DeviceID (UUID) — used by Remote Assistance / Guardian API calls.
  final String? hostsDeviceId;

  /// The name the user gave the router (`DeviceInfo.X_LINKSYS_UserDeviceLocation`,
  /// #1691), which the node detail page edits. Null when unset.
  final String? userDeviceLocation;

  MasterNode({
    required this.deviceId,
    this.dataElementsId,
    this.friendlyName,
    this.hostName,
    required this.model,
    this.manufacturer = '',
    this.serialNumber = '',
    this.softwareVersion = '',
    this.ipAddress,
    this.ipv6Addresses = const [],
    this.instancePath,
    this.connectedClients = const [],
    this.wanIpAddress,
    this.wanIpv6Address,
    this.hostsDeviceId,
    this.userDeviceLocation,
  });

  @override
  bool get isMaster => true;

  /// The master is the data source itself — it is online whenever the topology
  /// is being rendered at all, independent of any DataElements agent match
  /// (#1430, AC1).
  @override
  bool get isOnline => true;

  /// Returns a copy with the given fields replaced.
  ///
  /// A nullable field cannot be *cleared* through this method: every parameter
  /// merges with `?? this.field`, so passing `null` (or omitting it) both keep
  /// the current value — `copyWith(dataElementsId: null)` is indistinguishable
  /// from `copyWith()`. This is deliberate: no caller needs to null a field on
  /// a node, and the merge form keeps the builder call sites (which only ever
  /// set values) terse. To clear a field, construct a new [MasterNode]
  /// directly. Pinned by node_entity_test.dart. (Same idiom as
  /// ClientDevice.copyWith.)
  MasterNode copyWith({
    String? deviceId,
    String? dataElementsId,
    String? friendlyName,
    String? hostName,
    String? model,
    String? manufacturer,
    String? serialNumber,
    String? softwareVersion,
    String? ipAddress,
    List<String>? ipv6Addresses,
    String? instancePath,
    List<ClientDevice>? connectedClients,
    String? wanIpAddress,
    String? wanIpv6Address,
    String? hostsDeviceId,
    String? userDeviceLocation,
  }) {
    return MasterNode(
      deviceId: deviceId ?? this.deviceId,
      dataElementsId: dataElementsId ?? this.dataElementsId,
      friendlyName: friendlyName ?? this.friendlyName,
      hostName: hostName ?? this.hostName,
      model: model ?? this.model,
      manufacturer: manufacturer ?? this.manufacturer,
      serialNumber: serialNumber ?? this.serialNumber,
      softwareVersion: softwareVersion ?? this.softwareVersion,
      ipAddress: ipAddress ?? this.ipAddress,
      ipv6Addresses: ipv6Addresses ?? this.ipv6Addresses,
      instancePath: instancePath ?? this.instancePath,
      connectedClients: connectedClients ?? this.connectedClients,
      wanIpAddress: wanIpAddress ?? this.wanIpAddress,
      wanIpv6Address: wanIpv6Address ?? this.wanIpv6Address,
      hostsDeviceId: hostsDeviceId ?? this.hostsDeviceId,
      userDeviceLocation: userDeviceLocation ?? this.userDeviceLocation,
    );
  }

  @override
  List<Object?> get props => [
        deviceId,
        dataElementsId,
        friendlyName,
        hostName,
        model,
        manufacturer,
        serialNumber,
        softwareVersion,
        ipAddress,
        ipv6Addresses,
        instancePath,
        connectedClients,
        wanIpAddress,
        wanIpv6Address,
        hostsDeviceId,
        userDeviceLocation,
      ];

  @override
  String get diagnosticName => 'MasterNode';

  @override
  Map<String, Object?> get namedProps => {
        'deviceId': deviceId,
        'dataElementsId': dataElementsId,
        'friendlyName': friendlyName,
        'hostName': hostName,
        'model': model,
        'manufacturer': manufacturer,
        'serialNumber': serialNumber,
        'softwareVersion': softwareVersion,
        'ipAddress': ipAddress,
        'ipv6Addresses': ipv6Addresses,
        'instancePath': instancePath,
        'connectedClients': connectedClients,
        'wanIpAddress': wanIpAddress,
        'wanIpv6Address': wanIpv6Address,
        'hostsDeviceId': hostsDeviceId,
        'userDeviceLocation': userDeviceLocation,
      };
}

/// Slave (extender) mesh node.
///
/// Extends the network via WiFi or Ethernet backhaul to the parent node.
final class SlaveNode extends NodeEntity {
  @override
  final String deviceId;
  @override
  final String? dataElementsId;
  @override
  final String? friendlyName;
  @override
  final String? hostName;
  @override
  final String model;
  @override
  final String manufacturer;
  @override
  final String serialNumber;
  @override
  final String softwareVersion;
  @override
  final String? ipAddress;
  @override
  final List<String> ipv6Addresses;
  @override
  final String? instancePath;
  @override
  final List<ClientDevice> connectedClients;

  /// Backhaul connection info to parent node.
  final BackhaulInfo backhaul;

  /// Whether DataElements liveness information was available for this node's
  /// network at all.
  ///
  /// A **whole-network** fact, not a per-node one: every slave produced by one
  /// build receives the same value. It answers "did the DataElements subtree
  /// answer at all", never "was this row found in it" — that second question is
  /// [dataElementsId], and it is only a verdict when this is `true`.
  ///
  /// `false` means the subtree carried nothing: the router does not implement
  /// it, the fetch failed (every error is swallowed into
  /// `MeshTopologyInfo.empty`, see `UspDevicesDataService.fetchMeshTopology`),
  /// or the first build pass ran before the background fetch returned. Nothing
  /// is known about any node there, so [isOnline] must not read the absent match
  /// as a verdict.
  ///
  /// `true` does not claim the set is *complete*. A slave absent from a
  /// non-empty set is judged offline, and that is intended — it is the
  /// powered-off extender #1430 exists to catch.
  ///
  /// **Where the offline shape comes from.** `MeshNetworkBuilder` builds each
  /// online slave from a DataElements agent (#1688), so it has a
  /// [dataElementsId]. It builds the offline shape from a `Hosts` row that
  /// firmware marks `X_LINKSYS_IsMeshNode` and that matches no DataElements
  /// agent, active or not (#1443). That node has no [dataElementsId] and is
  /// passed `livenessKnown: true`, so it reads offline.
  ///
  /// Defaults to `true` so that every construction site keeps AC1's rule
  /// unchanged; defaulting to `false` would not be a default but a rule change,
  /// making every node built anywhere else online unconditionally. The cost is
  /// that the default is the *unsafe* direction: a site with no topology to match
  /// against, such as `MeshTopologyBuilder`, silently reproduces the offline
  /// verdict with no analyzer signal. Making it `required` is #1466.
  final bool livenessKnown;

  /// This agent's `Device.Hosts.Host.{i}.` row — the one whose `PhysAddress`
  /// is its DataElements ID — where a rename writes
  /// `X_LINKSYS_UserDeviceLocation` (#1688 item 4). Null when no row matched:
  /// there is nothing to write to, so the agent cannot be renamed. Also null on
  /// an offline extender (#1443): renaming a node that is not on the network
  /// buys nothing, so it is offered no rename.
  ///
  /// The rename itself writes the row that carries [deviceId] when it saves,
  /// not this one: rows renumber while a node rejoins (#1840).
  final String? hostInstancePath;

  /// The name the user gave this agent: its Hosts row's
  /// `X_LINKSYS_UserDeviceLocation`, which `X_LINKSYS_FriendlyName` reads back
  /// (#1688 item 4). Null when unset, which is what the rename dialog clears to.
  final String? userDeviceName;

  /// The commands this agent reports it runs, from its DataElements row's
  /// `X_LINKSYS_SupportedOperations` (#876). Empty on firmware without the
  /// leaf and on an agent that reports none; an action is offered only when
  /// it is listed here.
  final Set<NodeAction> actions;

  /// When this node went offline: its `Hosts` row's `ActiveLastChange`. Set
  /// only on the offline shape (#1443), and only when that row is inactive.
  /// Null on an online node; on an offline node whose row is active again
  /// (back on the LAN, not yet back in DataElements), where the stamp is when
  /// it came back rather than when it left; and on a row with no usable stamp.
  /// The UI shows each null as unknown rather than as zero.
  ///
  /// On FL-WRT 2.0 the stamp is written once, when the row turns inactive
  /// (about 40 s after the agent's last contact), and is not refreshed after
  /// that. A duration computed from it is therefore a little short, unless the
  /// stamp itself is wrong: one written before NTP set the router's clock
  /// makes it long (see `kMaxOfflineDuration`).
  final DateTime? offlineSince;

  /// Whether this node's `Hosts` row reads `Active`. Set only on the offline
  /// shape (#1443), from the row it is built from; null on a node built from
  /// a DataElements agent.
  ///
  /// The row goes inactive about 40 s after the agent's last contact, so an
  /// offline node whose row is still active is either just gone or back on
  /// the LAN and not yet back in DataElements — as after a wireless join,
  /// when the controller can drop the agent from DataElements for about 36 s
  /// (FWDEV#323). [canBeRemoved] waits for the inactive row.
  final bool? hostRowActive;

  SlaveNode({
    required this.deviceId,
    this.dataElementsId,
    this.friendlyName,
    this.hostName,
    required this.model,
    this.manufacturer = '',
    this.serialNumber = '',
    this.softwareVersion = '',
    this.ipAddress,
    this.ipv6Addresses = const [],
    this.instancePath,
    this.connectedClients = const [],
    required this.backhaul,
    this.livenessKnown = true,
    this.hostInstancePath,
    this.userDeviceName,
    this.actions = const {},
    this.offlineSince,
    this.hostRowActive,
  });

  @override
  bool get isMaster => false;

  /// A slave is online when it matched a DataElements agent. A powered-off node
  /// leaves `DataElements.Network.Device.` while its `Device.Hosts.Host` row
  /// persists, so an unmatched node row is the offline shape (#1430, AC1). On
  /// FL-WRT 2.0 the agent leaves DataElements about 130 s after its last
  /// contact; see [livenessKnown] for where the shape is built.
  ///
  /// The match is only a verdict when there was something to match against. With
  /// [livenessKnown] false the absent match says nothing, and asserting offline
  /// there would render a healthy mesh offline, with an offline duration, for
  /// the whole session on any firmware or transport state that does not deliver
  /// DataElements.
  @override
  bool get isOnline => !livenessKnown || dataElementsId != null;

  /// Whether the controller's record of this node can be removed (#2117,
  /// FWDEV#322): an offline node whose `Hosts` row is inactive.
  ///
  /// The definition's offline node is "a ConnectedDevices row that is
  /// inactive, has linksysIsMeshNode true, and whose MAC no DataElements
  /// Device lists". The offline shape already meets the last two conditions;
  /// this adds the first, so a node in the short gaps [hostRowActive]
  /// describes is not offered a removal it does not need. The controller
  /// refuses a node DataElements still lists (7002) in any case.
  bool get canBeRemoved => !isOnline && hostRowActive == false;

  /// Whether backhaul is Ethernet.
  bool get isEthernetBackhaul => backhaul.isEthernet;

  /// Whether backhaul info is available.
  bool get hasBackhaul => backhaul.hasInfo;

  /// Returns a copy with the given fields replaced.
  ///
  /// A nullable field cannot be *cleared* through this method: every parameter
  /// merges with `?? this.field`, so passing `null` (or omitting it) both keep
  /// the current value — `copyWith(dataElementsId: null)` is indistinguishable
  /// from `copyWith()`. This is deliberate: no caller needs to null a field on
  /// a node, and the merge form keeps the builder call sites (which only ever
  /// set values) terse. To clear a field, construct a new [SlaveNode]
  /// directly. Pinned by node_entity_test.dart. (Same idiom as
  /// ClientDevice.copyWith.)
  SlaveNode copyWith({
    String? deviceId,
    String? dataElementsId,
    String? friendlyName,
    String? hostName,
    String? model,
    String? manufacturer,
    String? serialNumber,
    String? softwareVersion,
    String? ipAddress,
    List<String>? ipv6Addresses,
    String? instancePath,
    List<ClientDevice>? connectedClients,
    BackhaulInfo? backhaul,
    bool? livenessKnown,
    String? hostInstancePath,
    String? userDeviceName,
    Set<NodeAction>? actions,
    DateTime? offlineSince,
    bool? hostRowActive,
  }) {
    return SlaveNode(
      deviceId: deviceId ?? this.deviceId,
      dataElementsId: dataElementsId ?? this.dataElementsId,
      friendlyName: friendlyName ?? this.friendlyName,
      hostName: hostName ?? this.hostName,
      model: model ?? this.model,
      manufacturer: manufacturer ?? this.manufacturer,
      serialNumber: serialNumber ?? this.serialNumber,
      softwareVersion: softwareVersion ?? this.softwareVersion,
      ipAddress: ipAddress ?? this.ipAddress,
      ipv6Addresses: ipv6Addresses ?? this.ipv6Addresses,
      instancePath: instancePath ?? this.instancePath,
      connectedClients: connectedClients ?? this.connectedClients,
      backhaul: backhaul ?? this.backhaul,
      livenessKnown: livenessKnown ?? this.livenessKnown,
      hostInstancePath: hostInstancePath ?? this.hostInstancePath,
      userDeviceName: userDeviceName ?? this.userDeviceName,
      actions: actions ?? this.actions,
      offlineSince: offlineSince ?? this.offlineSince,
      hostRowActive: hostRowActive ?? this.hostRowActive,
    );
  }

  @override
  List<Object?> get props => [
        deviceId,
        dataElementsId,
        friendlyName,
        hostName,
        model,
        manufacturer,
        serialNumber,
        softwareVersion,
        ipAddress,
        ipv6Addresses,
        instancePath,
        connectedClients,
        backhaul,
        livenessKnown,
        hostInstancePath,
        userDeviceName,
        actions,
        offlineSince,
        hostRowActive,
      ];

  @override
  String get diagnosticName => 'SlaveNode';

  @override
  Map<String, Object?> get namedProps => {
        'deviceId': deviceId,
        'dataElementsId': dataElementsId,
        'friendlyName': friendlyName,
        'hostName': hostName,
        'model': model,
        'manufacturer': manufacturer,
        'serialNumber': serialNumber,
        'softwareVersion': softwareVersion,
        'ipAddress': ipAddress,
        'ipv6Addresses': ipv6Addresses,
        'instancePath': instancePath,
        'connectedClients': connectedClients,
        'backhaul': backhaul,
        'livenessKnown': livenessKnown,
        'hostInstancePath': hostInstancePath,
        'userDeviceName': userDeviceName,
        'actions': actions,
        'offlineSince': offlineSince,
        'hostRowActive': hostRowActive,
      };
}

/// Extension methods for List<NodeEntity>.
extension NodeEntityListExt on List<NodeEntity> {
  /// Returns the master (gateway) node, or null if not found.
  MasterNode? get master {
    for (final n in this) {
      if (n is MasterNode) return n;
    }
    return null;
  }

  /// Returns all slave (extender) nodes.
  List<SlaveNode> get slaves => whereType<SlaveNode>().toList();

  /// Whether this topology has mesh extenders.
  bool get hasMesh => any((n) => n is SlaveNode);
}
