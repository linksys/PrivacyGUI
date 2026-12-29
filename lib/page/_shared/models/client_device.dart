import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:privacy_gui/framework/diagnostic_loggable.dart';
import 'package:privacy_gui/page/_shared/models/network_entity.dart';
import 'package:privacy_gui/page/_shared/models/wifi_connection_info.dart';
// Only for the shared disabled alpha; the model declares its own ConnectionType,
// so the barrel is narrowed to the one token it is imported for.
import 'package:ui_kit_library/ui_kit.dart' show AppStateTokens;

/// Connection type for client devices.
enum ConnectionType { wifi, wired }

/// Extension for connection type icons.
extension ConnectionTypeExt on ConnectionType {
  IconData get icon => switch (this) {
        ConnectionType.wifi => Icons.wifi,
        ConnectionType.wired => Icons.settings_ethernet,
      };
}

/// Network interface info for multi-interface devices.
///
/// When a device connects via multiple interfaces (e.g., WiFi + Ethernet),
/// the primary interface is stored in [ClientDevice] fields and additional
/// interfaces are stored in [ClientDevice.additionalInterfaces].
class ClientInterfaceInfo with EquatableMixin, DiagnosticNamed {
  /// MAC address of this interface.
  final String mac;

  /// IP address of this interface.
  final String ip;

  /// Connection type (WiFi or wired).
  final ConnectionType connectionType;

  /// Whether this interface is currently active.
  final bool isActive;

  /// Layer1Interface path (for port correlation).
  final String layer1Interface;

  /// WiFi connection details (null if wired).
  final WifiConnectionInfo? wifi;

  /// This interface's `Device.Hosts.Host.{i}.` row as last read (#1719). Null
  /// for an interface not built from a Hosts row. A rename of the device
  /// writes the row that carries [mac] when it saves (#1840), which this need
  /// not be any more.
  final String? hostInstancePath;

  /// Bytes this interface's Hosts row received through the router, from the
  /// device's side (`WANStats.BytesReceived`, #1927). Null when the row has
  /// no counter.
  final int? bytesReceived;

  /// Bytes this interface's Hosts row sent through the router
  /// (`WANStats.BytesSent`, #1927). Null when the row has no counter.
  final int? bytesSent;

  const ClientInterfaceInfo({
    required this.mac,
    required this.ip,
    required this.connectionType,
    required this.isActive,
    this.layer1Interface = '',
    this.wifi,
    this.hostInstancePath,
    this.bytesReceived,
    this.bytesSent,
  });

  /// Whether this is a WiFi interface.
  bool get isWifi => connectionType == ConnectionType.wifi;

  /// Signal strength in dBm (from WiFi info).
  int? get signalStrength => wifi?.signalStrength;

  /// WiFi band (2.4GHz, 5GHz, 6GHz).
  String? get band => wifi?.band;

  /// SSID name.
  String? get ssidName => wifi?.ssidName;

  @override
  List<Object?> get props => [
        mac,
        ip,
        connectionType,
        isActive,
        layer1Interface,
        wifi,
        hostInstancePath,
        bytesReceived,
        bytesSent,
      ];

  @override
  String get diagnosticName => 'ClientInterfaceInfo';

  @override
  Map<String, Object?> get namedProps => {
        'mac': mac,
        'ip': ip,
        'connectionType': connectionType,
        'isActive': isActive,
        'layer1Interface': layer1Interface,
        'wifi': wifi,
        'hostInstancePath': hostInstancePath,
        'bytesReceived': bytesReceived,
        'bytesSent': bytesSent,
      };
}

/// Client device connected to the mesh network.
///
/// Represents end-user devices (phones, laptops, etc.) that connect to
/// mesh nodes. Implements [NetworkEntity] for unified identity handling.
final class ClientDevice extends NetworkEntity with DiagnosticNamed {
  // ─── Identity ───
  /// MAC address (uppercase, normalized).
  final String mac;

  /// Hostname from Hosts table.
  final String hostName;

  /// User-friendly name (editable).
  final String? friendlyName;

  /// The name devidentd detected (`X_LINKSYS_DetectedName`, FWDEV#224),
  /// which no user edit changes, so every row of one device reads the same
  /// value. What a multi-interface device's rows are grouped by (#1719); not
  /// displayed. Null until devidentd names the row, and on firmware without
  /// the leaf.
  final String? detectedName;

  // ─── Status ───
  /// Whether the device is currently online.
  final bool isActive;

  // ─── Network ───
  /// IPv4 address.
  final String ip;

  /// IPv6 addresses.
  @override
  final List<String> ipv6Addresses;

  /// Layer1Interface path (for port correlation).
  final String layer1Interface;

  // ─── Connection ───
  /// Connection type (WiFi or wired).
  final ConnectionType connectionType;

  /// WiFi connection details (null if wired).
  final WifiConnectionInfo? wifi;

  /// Parent mesh node ID this device is connected to.
  ///
  /// For an [isUnattributed] device this is the raw, unresolvable ID the router
  /// claimed (or null if it claimed none) — kept for logs and diagnostics, and
  /// not rendered anywhere. Read [parentNodeName] for what to show.
  final String? parentNodeId;

  final String? _parentNodeName;

  /// Parent mesh node display name (for UI).
  ///
  /// Always null when [isUnattributed]: an orphan has no parent to name. The
  /// invariant is enforced here rather than left to callers because several
  /// surfaces key off this name instead of the flag — the device card's
  /// parent-node badge, analytics grouping, the detail view — and a name left
  /// in place makes one device assert both "unattributed" and "on <node>",
  /// which is exactly the false attribution issue #1439 is about. Note
  /// [copyWith] cannot express the invariant on its own: it merges with
  /// `?? this`, so it can never null a field.
  String? get parentNodeName => isUnattributed ? null : _parentNodeName;

  /// Whether this device belongs to the network but its node is not known.
  ///
  /// True only in a network with a child node, so there is more than one node
  /// a client could belong to, and only for a device whose node genuinely
  /// cannot be told:
  /// - an *online Wi-Fi* client absent from the DataElements station map, or
  ///   a client whose parent ID matches no known node (#1439);
  /// - an online wired client two or more nodes list (FWDEV#208 rule 2);
  /// - an *offline* client (#2020): it was on one of the nodes, and firmware
  ///   keeps no record of which (`Hosts` names no node, online or not).
  /// Such a device must not be presented as if it were on the master.
  ///
  /// An online wired client that no node lists is not unattributed. It is
  /// absent from the station map by construction — DataElements lists
  /// associated Wi-Fi stations only — so a null parent ID says nothing about
  /// it, and flagging it would relabel every wired device in a mesh (#1439).
  ///
  /// The UI reads this flag directly rather than inferring orphan-hood from an
  /// empty [parentNodeName]. The device list marks an online one
  /// "Unattributed"; an offline one has no "via" at all, and its detail page
  /// says its node is unknown.
  final bool isUnattributed;

  // ─── Device Info ───
  /// Device manufacturer.
  final String? manufacturer;

  /// Device model name.
  final String? modelName;

  /// Device operating system.
  final String? operatingSystem;

  /// Device type the firmware detected, one of the devregex.json type strings
  /// (e.g. `Phone`, `Computer`).
  final String? deviceType;

  /// Device type the user chose; preferred over [deviceType] when set.
  final String? userDeviceType;

  /// Name the user gave this device (`X_LINKSYS_UserDeviceLocation`, #1691),
  /// which the detail page edits. Not [friendlyName]: that is the firmware's
  /// pick among several names and is what is displayed.
  final String? userDeviceName;

  /// Hosts `DeviceID` (a UUID). A LinksysWRT 1.0 leaf, absent on FL-WRT 2.0;
  /// nothing matches on it since #1688, which pairs nodes by `PhysAddress`.
  final String? hostsDeviceId;

  /// The primary interface's `Device.Hosts.Host.{i}.` row (#1691). Null for a
  /// client not built from a Hosts row.
  final String? hostInstancePath;

  /// Every `Device.Hosts.Host.{i}.` row of this client (#1719): the primary
  /// interface's, then each of [additionalInterfaces]'.
  ///
  /// These are the rows as last read. A rename does not write to them: rows
  /// renumber, so it writes the rows that carry [hostRowMacs] when it saves
  /// (#1840).
  List<String> get hostInstancePaths => [
        if (hostInstancePath != null) hostInstancePath!,
        for (final interface in additionalInterfaces)
          if (interface.hostInstancePath != null) interface.hostInstancePath!,
      ];

  /// The MAC of each of [hostInstancePaths]' rows, in the same order: the MACs
  /// a rename writes the name to (#1719, #1840).
  ///
  /// All of them, not only the primary. devidentd keeps the user's name per
  /// MAC, so a row left out keeps its old name, and the device shows it
  /// whenever that row is the only one present.
  ///
  /// A row with no MAC is left out: the rename finds rows by MAC, so it has
  /// no way to find that one.
  List<String> get hostRowMacs => [
        if (hostInstancePath != null && mac.isNotEmpty) mac,
        for (final interface in additionalInterfaces)
          if (interface.hostInstancePath != null && interface.mac.isNotEmpty)
            interface.mac,
      ];

  // ─── Data used (#1927) ───
  /// Bytes the primary interface's Hosts row received through the router,
  /// from the device's side (`WANStats.BytesReceived`). Null when the row has
  /// no counter. What the page shows is [totalBytesReceived].
  final int? bytesReceived;

  /// Bytes the primary interface's Hosts row sent through the router
  /// (`WANStats.BytesSent`). Null when the row has no counter. What the page
  /// shows is [totalBytesSent].
  final int? bytesSent;

  // ─── Multi-interface ───
  /// Additional network interfaces for this device.
  final List<ClientInterfaceInfo> additionalInterfaces;

  ClientDevice({
    required this.mac,
    required this.hostName,
    this.friendlyName,
    this.detectedName,
    required this.isActive,
    required this.ip,
    this.ipv6Addresses = const [],
    this.layer1Interface = '',
    required this.connectionType,
    this.wifi,
    this.parentNodeId,
    String? parentNodeName,
    this.isUnattributed = false,
    this.manufacturer,
    this.modelName,
    this.operatingSystem,
    this.deviceType,
    this.userDeviceType,
    this.userDeviceName,
    this.hostsDeviceId,
    this.hostInstancePath,
    this.bytesReceived,
    this.bytesSent,
    this.additionalInterfaces = const [],
  }) : _parentNodeName = parentNodeName;

  // ─── NetworkEntity implementation ───

  @override
  String get id => mac;

  @override
  String get displayName {
    if (friendlyName != null && friendlyName!.isNotEmpty) return friendlyName!;
    if (hostName.isNotEmpty) return hostName;
    return mac;
  }

  @override
  bool get isOnline => isActive;

  @override
  String? get ipAddress => ip.isNotEmpty ? ip : null;

  // ─── Computed getters ───

  /// Whether this is a WiFi device.
  bool get isWifi => connectionType == ConnectionType.wifi;

  /// Signal strength in dBm (from WiFi info).
  int? get signalStrength => wifi?.signalStrength;

  /// Signal quality (0.0–1.0).
  double get signalQuality => wifi?.signalQuality ?? 0;

  /// Signal level (0–3).
  int get signalLevel => wifi?.signalLevel ?? 0;

  /// WiFi band (2.4GHz, 5GHz, 6GHz).
  String? get band => wifi?.band;

  /// SSID name.
  String? get ssidName => wifi?.ssidName;

  /// Downlink rate in kbps.
  int? get downlinkRate => wifi?.downlinkRate;

  /// Uplink rate in kbps.
  int? get uplinkRate => wifi?.uplinkRate;

  /// Whether WiFi details should be displayed.
  bool get hasWifiData => wifi?.hasData ?? false;

  /// Whether this device has multiple network interfaces.
  bool get hasMultipleInterfaces => additionalInterfaces.isNotEmpty;

  /// All MAC addresses for this device (primary + additional).
  List<String> get allMacAddresses =>
      [mac, ...additionalInterfaces.map((i) => i.mac)];

  /// Total number of interfaces.
  int get interfaceCount => 1 + additionalInterfaces.length;

  /// Whether any interface is active.
  bool get hasAnyActiveInterface =>
      isActive || additionalInterfaces.any((i) => i.isActive);

  /// Total throughput in kbps (uplink + downlink).
  int get totalThroughput => (downlinkRate ?? 0) + (uplinkRate ?? 0);

  /// Bytes this device received through the router, over every interface:
  /// FL-WRT 2.0 counts per Hosts row, one row per MAC (#1927). Null when no
  /// row has a counter.
  int? get totalBytesReceived => _sumOrNull([
        bytesReceived,
        for (final interface in additionalInterfaces) interface.bytesReceived,
      ]);

  /// Bytes this device sent through the router, over every interface. Null
  /// when no row has a counter.
  int? get totalBytesSent => _sumOrNull([
        bytesSent,
        for (final interface in additionalInterfaces) interface.bytesSent,
      ]);

  /// Whether the router has a counter for this device (#1927). A device it
  /// has none for shows no Download / Upload rows, rather than reading 0 B.
  bool get hasDataUsed => totalBytesReceived != null || totalBytesSent != null;

  static int? _sumOrNull(List<int?> counters) {
    final present = counters.whereType<int>();
    return present.isEmpty ? null : present.reduce((a, b) => a + b);
  }

  /// Whether to display signal information (WiFi + online + has signal).
  bool get hasSignalDisplay => isWifi && isActive && signalStrength != null;

  /// Whether WiFi signal details should be shown in detail view.
  bool get shouldShowWifiDetails =>
      isWifi && isActive && (hasWifiData || signalStrength != null);

  /// Whether this device is interactive (can be tapped for detail).
  bool get isInteractive => isActive;

  /// Display opacity for list items (dimmed when offline).
  ///
  /// Stays a number, and stays a plain `Opacity` at the call site, because that
  /// is what ui_kit's own 2.42.0 migration note asks for — the model publishes a
  /// value and the tile consumes it. The consequence is worth knowing: under a
  /// non-Flat visual language an offline row keeps fading by 0.5 while a
  /// switched-off Wi-Fi row picks up that language's low-emphasis treatment. Which
  /// of the two an offline device should be is a design question (#1456 §5), not a
  /// mechanical swap.
  double get displayOpacity =>
      isActive ? 1.0 : AppStateTokens.disabledLabelAlpha;

  /// Creates a copy with optional field overrides.
  ClientDevice copyWith({
    String? mac,
    String? hostName,
    String? friendlyName,
    String? detectedName,
    bool? isActive,
    String? ip,
    List<String>? ipv6Addresses,
    String? layer1Interface,
    ConnectionType? connectionType,
    WifiConnectionInfo? wifi,
    String? parentNodeId,
    String? parentNodeName,
    bool? isUnattributed,
    String? manufacturer,
    String? modelName,
    String? operatingSystem,
    String? deviceType,
    String? userDeviceType,
    String? userDeviceName,
    String? hostsDeviceId,
    String? hostInstancePath,
    int? bytesReceived,
    int? bytesSent,
    List<ClientInterfaceInfo>? additionalInterfaces,
  }) {
    return ClientDevice(
      mac: mac ?? this.mac,
      hostName: hostName ?? this.hostName,
      friendlyName: friendlyName ?? this.friendlyName,
      detectedName: detectedName ?? this.detectedName,
      isActive: isActive ?? this.isActive,
      ip: ip ?? this.ip,
      ipv6Addresses: ipv6Addresses ?? this.ipv6Addresses,
      layer1Interface: layer1Interface ?? this.layer1Interface,
      connectionType: connectionType ?? this.connectionType,
      wifi: wifi ?? this.wifi,
      parentNodeId: parentNodeId ?? this.parentNodeId,
      // Carries the raw field, not the getter: a copy keeps whatever name the
      // router claimed, and [parentNodeName] goes on hiding it while the
      // device is unattributed.
      parentNodeName: parentNodeName ?? _parentNodeName,
      isUnattributed: isUnattributed ?? this.isUnattributed,
      manufacturer: manufacturer ?? this.manufacturer,
      modelName: modelName ?? this.modelName,
      operatingSystem: operatingSystem ?? this.operatingSystem,
      deviceType: deviceType ?? this.deviceType,
      userDeviceType: userDeviceType ?? this.userDeviceType,
      userDeviceName: userDeviceName ?? this.userDeviceName,
      hostsDeviceId: hostsDeviceId ?? this.hostsDeviceId,
      hostInstancePath: hostInstancePath ?? this.hostInstancePath,
      bytesReceived: bytesReceived ?? this.bytesReceived,
      bytesSent: bytesSent ?? this.bytesSent,
      additionalInterfaces: additionalInterfaces ?? this.additionalInterfaces,
    );
  }

  @override
  List<Object?> get props => [
        mac,
        hostName,
        friendlyName,
        detectedName,
        isActive,
        ip,
        ipv6Addresses,
        layer1Interface,
        connectionType,
        wifi,
        parentNodeId,
        parentNodeName,
        isUnattributed,
        manufacturer,
        modelName,
        operatingSystem,
        deviceType,
        userDeviceType,
        userDeviceName,
        hostsDeviceId,
        hostInstancePath,
        bytesReceived,
        bytesSent,
        additionalInterfaces,
      ];

  @override
  String get diagnosticName => 'ClientDevice';

  @override
  Map<String, Object?> get namedProps => {
        'mac': mac,
        'hostName': hostName,
        'friendlyName': friendlyName,
        'detectedName': detectedName,
        'isActive': isActive,
        'ip': ip,
        'ipv6Addresses': ipv6Addresses,
        'layer1Interface': layer1Interface,
        'connectionType': connectionType,
        'wifi': wifi,
        'parentNodeId': parentNodeId,
        'parentNodeName': parentNodeName,
        'isUnattributed': isUnattributed,
        'manufacturer': manufacturer,
        'modelName': modelName,
        'operatingSystem': operatingSystem,
        'deviceType': deviceType,
        'userDeviceType': userDeviceType,
        'userDeviceName': userDeviceName,
        'hostsDeviceId': hostsDeviceId,
        'hostInstancePath': hostInstancePath,
        'bytesReceived': bytesReceived,
        'bytesSent': bytesSent,
        'additionalInterfaces': additionalInterfaces,
      };
}

/// Extension methods for List<ClientDevice>.
extension ClientDeviceListExt on List<ClientDevice> {
  /// Returns only online devices.
  List<ClientDevice> get online => where((d) => d.isOnline).toList();

  /// Returns only offline devices.
  List<ClientDevice> get offline => where((d) => !d.isOnline).toList();

  /// Returns only WiFi devices.
  List<ClientDevice> get wifiDevices => where((d) => d.isWifi).toList();

  /// Returns only wired devices.
  List<ClientDevice> get wiredDevices => where((d) => !d.isWifi).toList();
}
