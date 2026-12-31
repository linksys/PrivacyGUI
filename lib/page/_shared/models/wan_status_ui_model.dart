import 'package:equatable/equatable.dart';
import 'package:privacy_gui/framework/diagnostic_loggable.dart';

/// The tunnel the WAN runs over, as the app names it: what the forwarding
/// notice and Diagnostics decide by (#2189). A tunnel the app does not name
/// reads as [none].
enum WanTunnelKind { none, mapE, dsLite, ipip }

/// Presentation Layer Model for WAN interface status.
///
/// Naming follows constitution Section 3.3.4 (class name ends with `UIModel`).
/// Implements [Equatable] per Article XI.
class WanStatusUIModel extends Equatable with DiagnosticLoggable {
  final bool isUp;
  final String ipAddress;
  final String subnetMask;
  final String addressingType;
  final int mtu;
  final String gateway;
  final bool ipv6Enabled;
  final List<String> ipv6Addresses;

  /// The IPv4 DNS servers the WAN is using, from `Device.DNS.Client.Server.*`
  /// (#1702). Empty when there are none or they could not be read; the card
  /// then hides its DNS row.
  final List<String> dnsServers;

  /// The tunnel the WAN runs over, set by the service (#2189). Not part of
  /// equality or the log: it follows [addressingType], what to show.
  final WanTunnelKind tunnel;

  /// Whether the WAN takes its address by DHCP, so a lease can be renewed;
  /// set by the service (#2189). Not part of equality or the log: it follows
  /// [addressingType].
  final bool isDhcp;

  const WanStatusUIModel({
    required this.isUp,
    required this.ipAddress,
    required this.subnetMask,
    required this.addressingType,
    required this.mtu,
    this.gateway = '',
    this.ipv6Enabled = false,
    this.ipv6Addresses = const [],
    this.dnsServers = const [],
    this.tunnel = WanTunnelKind.none,
    this.isDhcp = false,
  });

  @override
  String get diagnosticName => 'WanStatusUIModel';

  /// This model with [dnsServers] replaced.
  WanStatusUIModel withDnsServers(List<String> dnsServers) => WanStatusUIModel(
        isUp: isUp,
        ipAddress: ipAddress,
        subnetMask: subnetMask,
        addressingType: addressingType,
        mtu: mtu,
        gateway: gateway,
        ipv6Enabled: ipv6Enabled,
        ipv6Addresses: ipv6Addresses,
        dnsServers: dnsServers,
        tunnel: tunnel,
        isDhcp: isDhcp,
      );

  @override
  Map<String, Object?> get namedProps => {
        'isUp': isUp,
        'ipAddress': ipAddress,
        'subnetMask': subnetMask,
        'addressingType': addressingType,
        'mtu': mtu,
        'gateway': gateway,
        'ipv6Enabled': ipv6Enabled,
        'ipv6Addresses': ipv6Addresses,
        'dnsServers': dnsServers,
      };
}
