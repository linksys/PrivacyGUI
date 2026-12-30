import 'package:equatable/equatable.dart';
import 'package:privacy_gui/page/internet_settings/models/ppp_connection_trigger.dart';
import 'package:privacy_gui/page/internet_settings/models/usp_wan_connection_type.dart';

/// Unified editable form model that merges WAN IPv4 + IPv6 settings.
///
/// Supports immutable updates via [copyWith]. Dirty checking is performed by
/// comparing two instances (Equatable). Constructed by the service layer via
/// [UspInternetSettingsService.buildForm].
class UspInternetSettingsForm extends Equatable {
  // === Core ===
  final UspWanConnectionType connectionType;

  // === IPv4 Static Fields ===
  final String staticIpAddress;
  final String subnetMask;
  final String defaultGateway;
  final String dnsServer1;
  final String dnsServer2;
  final String dnsServer3;

  // === PPPoE / PPTP / L2TP Fields ===
  final String pppUsername;
  final String pppPassword;
  final String pppoeServiceName;
  final PppConnectionTrigger connectionTrigger;

  /// On Demand idle time in minutes, as 1.0 shows it. TR-181
  /// `IdleDisconnectTime` holds seconds; the service converts.
  final int idleDisconnectTime;

  /// Keep Alive "reconnect after" interval in seconds (`LCPEcho`).
  final int lcpEchoInterval;
  final String serverAddress; // PPTP/L2TP VPN server IPv4 address

  // === PPTP static underlay (1.0 useStaticSettings) ===
  /// Whether the WAN port under the PPTP tunnel takes a static address
  /// (`X_LINKSYS_UnderlayAddressingType = "Static"`) instead of DHCP. Kept
  /// apart from the Static WAN fields: on PPTP those hold the tunnel address.
  final bool underlayStatic;
  final String underlayIpAddress;
  final String underlaySubnetMask;
  final String underlayGateway;
  final String underlayDns1;
  final String underlayDns2;
  final String underlayDns3;

  // === VLAN ===
  final bool vlanEnabled;
  final int vlanId;

  /// TR-181 `VLANPriority`: 0–7, or [kVlanPriorityNone] for none.
  final int vlanPriority;

  // === MTU ===
  /// Effective MTU in bytes. Always a real value the device reported or the
  /// user typed — never a sentinel. `0` only occurs before the first fetch.
  final int mtu;

  /// Whether the device picks the MTU itself (`X_LINKSYS_MTUMode = "Auto"`).
  ///
  /// When true, [mtu] still holds the effective value for display, but the app
  /// must not write `MaxMTUSize`. False also covers firmware that lacks the
  /// vendor extension — see `InternetSettingsStatus.mtuModeSupported`.
  final bool mtuAuto;

  // === MAC Clone ===
  final String wanMacAddress;

  // === IPv6 ===
  final bool ipv6Enabled;
  final bool dhcpv6Enabled;
  final bool ipv6rdEnabled;
  final String ipv6rdPrefix;
  final int ipv6rdIpv4MaskLength;
  final String ipv6rdBorderRelay;

  const UspInternetSettingsForm({
    required this.connectionType,
    this.staticIpAddress = '',
    this.subnetMask = '',
    this.defaultGateway = '',
    this.dnsServer1 = '',
    this.dnsServer2 = '',
    this.dnsServer3 = '',
    this.pppUsername = '',
    this.pppPassword = '',
    this.pppoeServiceName = '',
    this.connectionTrigger = PppConnectionTrigger.alwaysOn,
    this.idleDisconnectTime = 0,
    this.lcpEchoInterval = kPppKeepAliveDefaultSeconds,
    this.serverAddress = '',
    this.underlayStatic = false,
    this.underlayIpAddress = '',
    this.underlaySubnetMask = '',
    this.underlayGateway = '',
    this.underlayDns1 = '',
    this.underlayDns2 = '',
    this.underlayDns3 = '',
    this.vlanEnabled = false,
    this.vlanId = 0,
    this.vlanPriority = kVlanPriorityNone,
    this.mtu = 0,
    this.mtuAuto = false,
    this.wanMacAddress = '',
    this.ipv6Enabled = false,
    this.dhcpv6Enabled = false,
    this.ipv6rdEnabled = false,
    this.ipv6rdPrefix = '',
    this.ipv6rdIpv4MaskLength = 0,
    this.ipv6rdBorderRelay = '',
  });

  UspInternetSettingsForm copyWith({
    UspWanConnectionType? connectionType,
    String? staticIpAddress,
    String? subnetMask,
    String? defaultGateway,
    String? dnsServer1,
    String? dnsServer2,
    String? dnsServer3,
    String? pppUsername,
    String? pppPassword,
    String? pppoeServiceName,
    PppConnectionTrigger? connectionTrigger,
    int? idleDisconnectTime,
    int? lcpEchoInterval,
    String? serverAddress,
    bool? underlayStatic,
    String? underlayIpAddress,
    String? underlaySubnetMask,
    String? underlayGateway,
    String? underlayDns1,
    String? underlayDns2,
    String? underlayDns3,
    bool? vlanEnabled,
    int? vlanId,
    int? vlanPriority,
    int? mtu,
    bool? mtuAuto,
    String? wanMacAddress,
    bool? ipv6Enabled,
    bool? dhcpv6Enabled,
    bool? ipv6rdEnabled,
    String? ipv6rdPrefix,
    int? ipv6rdIpv4MaskLength,
    String? ipv6rdBorderRelay,
  }) {
    return UspInternetSettingsForm(
      connectionType: connectionType ?? this.connectionType,
      staticIpAddress: staticIpAddress ?? this.staticIpAddress,
      subnetMask: subnetMask ?? this.subnetMask,
      defaultGateway: defaultGateway ?? this.defaultGateway,
      dnsServer1: dnsServer1 ?? this.dnsServer1,
      dnsServer2: dnsServer2 ?? this.dnsServer2,
      dnsServer3: dnsServer3 ?? this.dnsServer3,
      pppUsername: pppUsername ?? this.pppUsername,
      pppPassword: pppPassword ?? this.pppPassword,
      pppoeServiceName: pppoeServiceName ?? this.pppoeServiceName,
      connectionTrigger: connectionTrigger ?? this.connectionTrigger,
      idleDisconnectTime: idleDisconnectTime ?? this.idleDisconnectTime,
      lcpEchoInterval: lcpEchoInterval ?? this.lcpEchoInterval,
      serverAddress: serverAddress ?? this.serverAddress,
      underlayStatic: underlayStatic ?? this.underlayStatic,
      underlayIpAddress: underlayIpAddress ?? this.underlayIpAddress,
      underlaySubnetMask: underlaySubnetMask ?? this.underlaySubnetMask,
      underlayGateway: underlayGateway ?? this.underlayGateway,
      underlayDns1: underlayDns1 ?? this.underlayDns1,
      underlayDns2: underlayDns2 ?? this.underlayDns2,
      underlayDns3: underlayDns3 ?? this.underlayDns3,
      vlanEnabled: vlanEnabled ?? this.vlanEnabled,
      vlanId: vlanId ?? this.vlanId,
      vlanPriority: vlanPriority ?? this.vlanPriority,
      mtu: mtu ?? this.mtu,
      mtuAuto: mtuAuto ?? this.mtuAuto,
      wanMacAddress: wanMacAddress ?? this.wanMacAddress,
      ipv6Enabled: ipv6Enabled ?? this.ipv6Enabled,
      dhcpv6Enabled: dhcpv6Enabled ?? this.dhcpv6Enabled,
      ipv6rdEnabled: ipv6rdEnabled ?? this.ipv6rdEnabled,
      ipv6rdPrefix: ipv6rdPrefix ?? this.ipv6rdPrefix,
      ipv6rdIpv4MaskLength: ipv6rdIpv4MaskLength ?? this.ipv6rdIpv4MaskLength,
      ipv6rdBorderRelay: ipv6rdBorderRelay ?? this.ipv6rdBorderRelay,
    );
  }

  @override
  List<Object?> get props => [
        connectionType,
        staticIpAddress,
        subnetMask,
        defaultGateway,
        dnsServer1,
        dnsServer2,
        dnsServer3,
        pppUsername,
        pppPassword,
        pppoeServiceName,
        connectionTrigger,
        idleDisconnectTime,
        lcpEchoInterval,
        serverAddress,
        underlayStatic,
        underlayIpAddress,
        underlaySubnetMask,
        underlayGateway,
        underlayDns1,
        underlayDns2,
        underlayDns3,
        vlanEnabled,
        vlanId,
        vlanPriority,
        mtu,
        mtuAuto,
        wanMacAddress,
        ipv6Enabled,
        dhcpv6Enabled,
        ipv6rdEnabled,
        ipv6rdPrefix,
        ipv6rdIpv4MaskLength,
        ipv6rdBorderRelay,
      ];
}
