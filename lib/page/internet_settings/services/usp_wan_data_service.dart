import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/usp/services/active_ipv4_connection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/utils/ipv6_address.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/core/usp/models/tr181_path.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/providers/wan_interface_path_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/generated/dns_client.g.dart';
import 'package:privacy_gui/generated/lan_network_info.g.dart';
import 'package:privacy_gui/generated/static_routing.g.dart';
import 'package:privacy_gui/generated/wan_ipv6addresses.g.dart';
import 'package:privacy_gui/generated/wan_status.g.dart';
import 'package:privacy_gui/page/_shared/models/wan_status_ui_model.dart';
import 'package:privacy_gui/page/internet_settings/models/usp_wan_connection_type.dart';

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

final uspWanDataServiceProvider = Provider<UspWanDataService>(
  (ref) {
    final usp = ref.watch(uspClientProvider);
    if (usp == null) {
      throw const ServiceNotInitializedError(
          detail: 'USP service not available');
    }
    return UspWanDataService(
      usp,
      autoIPoESupported:
          ref.watch(deviceCapabilitiesProvider).has(DeviceCapability.autoIPoE),
    );
  },
);

// ---------------------------------------------------------------------------
// Service
// ---------------------------------------------------------------------------

/// Stateless L1 Service for fetching WAN status data.
///
/// Owns codegen calls, gateway/IPv6 query, and WAN UI model building
/// for [wanDataProvider].
class UspWanDataService {
  /// The `addressingType` a bridged WAN reports, in the same display style as
  /// the other values (`DHCP`, `Static`, `PPPoE`, a tunnel type).
  static const bridgeAddressingType = 'Bridge';

  /// The `AddressingType` every PPP-based WAN reports — PPPoE, PPTP and L2TP
  /// alike — so it names no type on its own (#1702).
  static const pppAddressingType = 'IPCP';

  final UspClient _usp;
  final bool _autoIPoESupported;

  UspWanDataService(this._usp, {bool autoIPoESupported = false})
      : _autoIPoESupported = autoIPoESupported;

  /// Fetches WAN status + gateway + IPv6 addresses and returns a
  /// [WanStatusUIModel].
  ///
  /// The DNS servers are a separate read, [fetchDnsServers], which
  /// `wanDataProvider` merges in: Diagnostics also calls this method, reads
  /// `Device.DNS.Client.*` on its own, and on the Auto-IPoE path must read
  /// nothing but the connection object.
  Future<WanStatusUIModel> fetch() async {
    try {
      final active = await ActiveIpv4Connection.fetch(
        _usp,
        autoIPoESupported: _autoIPoESupported,
      );
      if (active != null) {
        return WanStatusUIModel(
          isUp: active.isUp,
          ipAddress: active.address,
          subnetMask: active.text('subnetMask'),
          addressingType: active.label,
          tunnel: tunnelKindOf(active.label),
          isDhcp: isDhcpLabel(active.label),
          mtu: active.mtu,
          gateway: active.gateway,
          ipv6Enabled: active.isTunnel || active.ipv6.isNotEmpty,
          ipv6Addresses: preferGlobalIpv6First(active.ipv6),
        );
      }

      // Bridge next (#1597), on firmware without the native connection object:
      // `Device.IP.Interface.{wan}.Enable == false` is the only bridge signal.
      // The WAN IPv4Address row describes the WAN the router has stepped out
      // of — kept on FW 2.0.3, gone on FW 2.0.2 — so the WAN-side fields below
      // would report a mode the router is not in.
      final bridged = await _fetchBridgedStatus();
      if (bridged != null) return bridged;

      // Typed futures, awaited after Future.wait: a record `.wait` would wrap a
      // failure in a ParallelWaitError, which mapUspErrorToServiceError cannot
      // read.
      final statusFuture = WanStatus.fetch(_usp);
      final extraFuture = _fetchGatewayAndIpv6Addresses();
      await Future.wait([statusFuture, extraFuture]);
      final wanStatus = await statusFuture;
      final extra = await extraFuture;

      // A WAN with no IPv4Address row (WAN down; FW 2.0.2 in bridge mode) is a
      // down WAN with no address, not a failed read (#1615).
      final ipv4 = wanStatus.ipv4Addresses.firstOrNull;
      final rawType = ipv4?.addressingType ?? '';
      final label = rawType == pppAddressingType
          ? await _fetchPppTypeLabel(wanStatus.instancePath)
          : rawType;
      return WanStatusUIModel(
        isUp: ipv4 != null && wanStatus.status.toLowerCase() == 'up',
        ipAddress: ipv4?.ipAddress ?? '',
        subnetMask: ipv4?.subnetMask ?? '',
        addressingType: label,
        tunnel: tunnelKindOf(label),
        isDhcp: isDhcpLabel(label),
        mtu: wanStatus.maxMtuSize,
        gateway: extra.gateway,
        ipv6Enabled: wanStatus.ipv6Enabled,
        ipv6Addresses: extra.ipv6Addresses,
      );
    } on ServiceError {
      rethrow;
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }
  }

  /// The WAN status of a bridged router, or null when the WAN is not bridged.
  ///
  /// In bridge mode the router's address is the one br-lan takes from the
  /// upstream DHCP server, so the IP and subnet are read from the `Alias == lan`
  /// interface. MTU, gateway and IPv6 still come from the WAN, as they do in
  /// every other mode.
  ///
  /// The WAN `Enable` is read directly rather than through `WanSettings`: that
  /// model requires `Enable`, while here an absent `Enable` is not a bridge
  /// reading and must fall through to the normal read.
  Future<WanStatusUIModel?> _fetchBridgedStatus() async {
    final aliases = await _usp.get(['Device.IP.Interface.*.Alias']);
    final wanPath = interfacePathsByAlias(aliases)[wanInterfaceAlias];
    if (wanPath == null) return null;

    final wanState = await _usp.get([
      '${wanPath}Enable',
      '${wanPath}MaxMTUSize',
      '${wanPath}IPv6Enable',
    ]);
    // Same rule as the Internet Settings page (`WanSettings.enable` feeding
    // `wanConnectionTypeOf`): bridge is any present `Enable`
    // that is not true. An absent `Enable` is not a bridge reading, so the
    // normal path below reads the WAN and reports what it finds.
    if (!wanState.containsKey('${wanPath}Enable') ||
        _isTrue(wanState['${wanPath}Enable'])) {
      return null;
    }

    final lan = (await LanNetworkInfo.fetch(_usp)).ipv4Addresses.firstOrNull;
    final ipAddress = lan?.ipAddress ?? '';
    final extra = await _fetchGatewayAndIpv6Addresses();
    return WanStatusUIModel(
      isUp: ipAddress.isNotEmpty,
      ipAddress: ipAddress,
      subnetMask: lan?.subnetMask ?? '',
      addressingType: bridgeAddressingType,
      mtu: int.tryParse('${wanState['${wanPath}MaxMTUSize'] ?? ''}') ?? 0,
      gateway: extra.gateway,
      ipv6Enabled: _isTrue(wanState['${wanPath}IPv6Enable']),
      ipv6Addresses: extra.ipv6Addresses,
    );
  }

  /// The tunnel a WAN type [label] names (`MAP-E`, `DS-Lite`, `IPIP`, as
  /// Auto-IPoE's connection object reports them); any other is none.
  static WanTunnelKind tunnelKindOf(String label) => switch (label) {
        'MAP-E' => WanTunnelKind.mapE,
        'DS-Lite' => WanTunnelKind.dsLite,
        'IPIP' => WanTunnelKind.ipip,
        _ => WanTunnelKind.none,
      };

  /// Whether a WAN type [label] is DHCP, in any case.
  static bool isDhcpLabel(String label) => label.toLowerCase() == 'dhcp';

  /// The generated models' boolean parse, so both screens read `Enable` alike.
  static bool _isTrue(Object? v) => v == true || v == 'true' || v == '1';

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// Fetches the default gateway and the WAN IPv6 addresses.
  ///
  /// Each is read on its own and falls back to empty on its own, so a gateway
  /// that cannot be resolved does not take the IPv6 addresses with it.
  Future<({String gateway, List<String> ipv6Addresses})>
      _fetchGatewayAndIpv6Addresses() async {
    final gateway = _fetchGateway();
    final ipv6Addresses = _fetchIpv6Addresses();
    return (gateway: await gateway, ipv6Addresses: await ipv6Addresses);
  }

  /// The default route's gateway on the WAN interface, or '' when there is
  /// none or it cannot be read.
  Future<String> _fetchGateway() async {
    try {
      final routingFuture = StaticRouting.fetch(_usp);
      final wanPathFuture = resolveWanInterfacePath(_usp);
      await Future.wait([routingFuture, wanPathFuture]);
      final routing = await routingFuture;
      final wanPath = await wanPathFuture;

      // Find the default route (dest 0.0.0.0) on the resolved WAN interface,
      // on any router. The route's Interface value may or may not carry a
      // trailing dot, so both sides are compared dot-terminated — a bare
      // `contains('Interface.2')` would also match Interface.20 / .21.
      //
      // Of several, the lowest `ForwardingMetric` is the one in use: on PPTP /
      // L2TP the underlay's default route is listed on the WAN too, with a
      // higher metric, and may come first (linksys/FWDEV#212, #1702). A tie
      // keeps the first listed.
      final wanIface = ensureTrailingDot(wanPath);
      final routes = routing.items.expand((router) => router.forwardings);
      StaticRoute? best;
      for (final route in routes) {
        if (route.destIpAddress == '0.0.0.0' &&
            ensureTrailingDot(route.interface_) == wanIface &&
            (best == null || route.forwardingMetric < best.forwardingMetric)) {
          best = route;
        }
      }
      return best?.gatewayIpAddress ?? '';
    } catch (e) {
      logger.w('[USP][WanData]: Gateway fetch failed: $e');
      return '';
    }
  }

  /// The WAN IPv6 addresses, global first, or empty when they cannot be read.
  Future<List<String>> _fetchIpv6Addresses() async {
    try {
      final ipv6 = await WanIpv6Addresses.fetch(_usp);
      // TR-181 returns IPv6 addresses in instance order, which frequently puts
      // the link-local (fe80::/10) address first. The WAN widget shows a single
      // representative address (ipv6Addresses.first), which must prefer the
      // globally routable one. We keep every address (including link-local) and
      // only reorder so global unicast wins; the UI marks a link-local address
      // with a scope badge rather than hiding it, so a WAN with no global/ULA
      // prefix still shows its link-local address instead of nothing.
      // See linksys/PrivacyGUI#1128.
      return preferGlobalIpv6First(ipv6.items
          .map((addr) => addr.ipAddress)
          .where((ip) => ip.isNotEmpty)
          .toList());
    } catch (e) {
      logger.w('[USP][WanData]: IPv6 address fetch failed: $e');
      return const <String>[];
    }
  }

  /// The IPv4 DNS servers the WAN is using, or empty when there are none or
  /// they cannot be read (#1702). Never throws.
  ///
  /// The in-use resolvers are the enabled `Device.DNS.Client.Server.*` rows on
  /// the WAN interface (linksys/FWDEV#212). `IPv4Address.{i}.X_LINKSYS_DNSServers`
  /// is not read: it is the Static form's configured list, not the list in
  /// use. On PPTP / L2TP the rows on the WAN are the tunnel's, as on 1.0. The
  /// same table is read with and without Auto-IPoE: the connection object
  /// carries no resolver list.
  ///
  /// A failed read hides the row and never fails the card.
  Future<List<String>> fetchDnsServers() async {
    try {
      final dnsFuture = DnsClient.fetch(_usp);
      final wanPathFuture = resolveWanInterfacePath(_usp);
      await Future.wait([dnsFuture, wanPathFuture]);
      return wanDnsServers((await dnsFuture).servers, await wanPathFuture);
    } catch (e) {
      logger.w('[USP][WanData]: DNS server fetch failed: $e');
      return const <String>[];
    }
  }

  /// The addresses of [servers] that are enabled, on [wanPath] and IPv4, in
  /// table order.
  ///
  /// `Interface` is compared dot-terminated on both sides, as the gateway is,
  /// so a server on `Interface.20` does not match a WAN on `Interface.2`.
  static List<String> wanDnsServers(List<DnsServer> servers, String wanPath) {
    final wanIface = ensureTrailingDot(wanPath);
    return [
      for (final server in servers)
        if (server.enabled &&
            ensureTrailingDot(server.interface_) == wanIface &&
            _isIpv4(server.address))
          server.address,
    ];
  }

  static final _ipv4 = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$');

  /// Whether [value] is a dotted-quad IPv4 address.
  static bool _isIpv4(String value) {
    final match = _ipv4.firstMatch(value);
    if (match == null) return false;
    for (var i = 1; i <= 4; i++) {
      if (int.parse(match.group(i)!) > 255) return false;
    }
    return true;
  }

  /// The PPP type an `IPCP` WAN on [wanPath] runs — `PPPoE`, `PPTP` or `L2TP`
  /// — as the Internet Settings page names it (#1702).
  ///
  /// `IPCP` is reported for all three; the PPP row's `LowerLayers` tells them
  /// apart (`GRE.Tunnel` = PPTP, `L2TPv2.Tunnel` = L2TP, anything else =
  /// PPPoE), which is [wanConnectionTypeOf]'s own rule. The PPP
  /// row is the one the WAN's `LowerLayers` names, or the only row.
  ///
  /// Only the `LowerLayers` leaves are read, in one GET. The generated
  /// `PppInterface` model would also pull the PPP credentials (`Username`,
  /// `Password`) over the wire, which this read has no use for.
  ///
  /// When the PPP row cannot be read the raw `IPCP` is kept, as before: a type
  /// guessed as PPPoE would be wrong on PPTP / L2TP, and the card must not fail.
  Future<String> _fetchPppTypeLabel(String wanPath) async {
    try {
      final wanLowerPath = '${wanPath}LowerLayers';
      final response = await _usp.get([wanLowerPath, pppLowerLayersPath]);
      final lowerLayers = wanPppLowerLayers(
        pppLowerLayersByRow(response),
        '${response[wanLowerPath] ?? ''}',
      );
      if (lowerLayers == null) return pppAddressingType;
      return wanConnectionTypeOf(
        addressingType: pppAddressingType,
        interfaceEnabled: true,
        lowerLayers: lowerLayers,
      ).label;
    } catch (e) {
      logger.w('[USP][WanData]: PPP type fetch failed: $e');
      return pppAddressingType;
    }
  }

  /// The one PPP leaf the type read needs, for every row.
  static const pppLowerLayersPath = 'Device.PPP.Interface.*.LowerLayers';

  static final _pppLowerLayersKey =
      RegExp(r'^(Device\.PPP\.Interface\.\d+\.)LowerLayers$');

  /// `Device.PPP.Interface.{i}.` (dot-terminated) → its `LowerLayers`, in
  /// response order, from a GET of [pppLowerLayersPath].
  static Map<String, String> pppLowerLayersByRow(
      Map<String, dynamic> response) {
    final rows = <String, String>{};
    for (final entry in response.entries) {
      final row = _pppLowerLayersKey.firstMatch(entry.key)?.group(1);
      if (row != null) rows[row] = '${entry.value ?? ''}';
    }
    return rows;
  }

  /// The `LowerLayers` of the PPP row the WAN runs on: the row
  /// [wanLowerLayers] names, or the only row. Null when there are no rows, or
  /// several and the WAN names none of them. The same rule the Internet
  /// Settings page reads its PPP row by.
  static String? wanPppLowerLayers(
      Map<String, String> rows, String wanLowerLayers) {
    final named = rows[ensureTrailingDot(wanLowerLayers)];
    if (named != null) return named;
    return rows.length == 1 ? rows.values.single : null;
  }
}

/// The WAN's connection type, read from the WAN interface's admin state, its
/// `AddressingType` and the PPP row's `LowerLayers`. Here, below the service
/// layer, so that nothing above it reads those values (#2189); both the
/// Internet Settings read and the dashboard's PPP type use it.
///
/// [interfaceEnabled] is `Device.IP.Interface.{wan}.Enable` and is the single
/// source of truth for bridge mode: the firmware's set handler for that one
/// parameter is what folds the WAN device into `br-lan` and runs
/// `bridge-mode-apply.sh enter|exit`, so `false` means bridge and nothing
/// else does.
///
/// [addressingType] then distinguishes the non-bridge modes:
/// - `Static` → static IP
/// - `IPCP`   → PPP-based (PPPoE / PPTP / L2TP, disambiguated by [lowerLayers])
/// - `DHCP`   → DHCP
/// - anything unrecognised, empty included → DHCP (safe fallback). An empty
///   value does NOT mean bridge: on this firmware writing
///   `AddressingType=""` never entered bridge mode — that set handler only
///   writes a uci option and never invokes the bridge script.
///
/// [lowerLayers] disambiguates PPP-based protocols by checking the tunnel
/// reference in `PPP.Interface.LowerLayers` (GRE → PPTP, L2TPv2 → L2TP).
UspWanConnectionType wanConnectionTypeOf({
  required String addressingType,
  required bool interfaceEnabled,
  String lowerLayers = '',
}) {
  if (!interfaceEnabled) return UspWanConnectionType.bridge;
  switch (addressingType) {
    case 'Static':
      return UspWanConnectionType.staticIp;
    case 'IPCP':
      if (lowerLayers.contains('GRE.Tunnel')) {
        return UspWanConnectionType.pptp;
      }
      if (lowerLayers.contains('L2TPv2.Tunnel')) {
        return UspWanConnectionType.l2tp;
      }
      return UspWanConnectionType.pppoe;
    case 'DHCP':
      return UspWanConnectionType.dhcp;
    default:
      // Unrecognised (or transiently empty) value on an enabled interface:
      // fall back to DHCP rather than inventing a mode.
      return UspWanConnectionType.dhcp;
  }
}
