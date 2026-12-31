import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/core/usp/models/tr181_path.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/generated/ethernet_interfaces.g.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/services/empty_row.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/ethernet_port_ui_model.dart';

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

final uspEthernetDataServiceProvider = Provider<UspEthernetDataService>(
  (ref) {
    final usp = ref.read(uspClientProvider);
    if (usp == null) {
      throw const ServiceNotInitializedError(
          detail: 'USP service not available');
    }
    return UspEthernetDataService(usp);
  },
);

// ---------------------------------------------------------------------------
// Fetch result
// ---------------------------------------------------------------------------

/// Result of an Ethernet data fetch.
class EthernetDataFetchResult {
  final List<EthernetPortUIModel> portModels;

  const EthernetDataFetchResult({required this.portModels});
}

// ---------------------------------------------------------------------------
// Service
// ---------------------------------------------------------------------------

/// Stateless L1 Service for fetching Ethernet interface data.
///
/// Owns codegen calls, bridge port map query, and port UI model building
/// for [ethernetDataProvider].
class UspEthernetDataService {
  final UspClient _usp;

  UspEthernetDataService(this._usp);

  /// Fetches Ethernet interfaces + bridge port map, builds port UI models.
  ///
  /// [routerClients] are the clients whose parent node is the router itself
  /// (`MeshNetwork.master.connectedClients`); only these go on a router port
  /// on a router with one interface per port. Null means the caller has no
  /// node data (the device list is not loaded yet), and every client in
  /// [deviceModels] is taken as the router's.
  Future<EthernetDataFetchResult> fetch({
    required List<ClientDevice> deviceModels,
    List<ClientDevice>? routerClients,
  }) async {
    final List<Object> results;
    try {
      results = await Future.wait([
        EthernetInterfaces.fetch(_usp),
        _fetchBridgePortMap(),
      ]);
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }

    // A port with every value blank is no port (usp-codegen 0.17 dropped it).
    final ethernetInterfaces = EthernetInterfaces(
        items: (results[0] as EthernetInterfaces)
            .items
            .where((i) => !isEmptyEthernetInterface(i))
            .toList());
    final bridgePortMap = results[1] as Map<String, String>;

    final portModels = _buildEthernetPortUIModels(
      ethernetInterfaces: ethernetInterfaces,
      deviceModels: deviceModels,
      routerClients: routerClients ?? deviceModels,
      bridgePortMap: bridgePortMap,
    );

    return EthernetDataFetchResult(portModels: portModels);
  }

  // ---------------------------------------------------------------------------
  // Bridge port → Ethernet interface mapping
  // ---------------------------------------------------------------------------

  Future<Map<String, String>> _fetchBridgePortMap() async {
    try {
      final resp = await _usp.get([
        'Device.Bridging.Bridge.*.Port.*.LowerLayers',
      ]).timeout(const Duration(seconds: 20));
      final map = <String, String>{};
      for (final entry in resp.entries) {
        if (!entry.key.endsWith('.LowerLayers')) continue;
        final lowerLayers = entry.value?.toString() ?? '';
        if (lowerLayers.isEmpty) continue;
        final bridgePortPath = entry.key.substring(
          0,
          entry.key.length - 'LowerLayers'.length,
        );
        for (final layer in lowerLayers.split(',')) {
          final trimmed = layer.trim();
          if (trimmed.startsWith('Device.Ethernet.Interface.')) {
            final normalized = trimmed.endsWith('.') ? trimmed : '$trimmed.';
            map[bridgePortPath] = normalized;
            break;
          }
        }
      }
      return map;
    } catch (e) {
      logger.w('[USP][Ethernet]: Bridge port map fetch failed: $e');
      return {};
    }
  }

  // ---------------------------------------------------------------------------
  // Ethernet Port UI Models
  // ---------------------------------------------------------------------------

  /// Builds UI models for ethernet ports.
  ///
  /// Uses [bridgePortMap] to classify WAN vs LAN — the `Upstream` flag on
  /// `EthernetInterface` is unreliable (M60TB reports it inverted).
  /// An Ethernet Interface referenced by any bridge port is a LAN interface;
  /// one not referenced by any bridge is WAN.
  ///
  /// The LAN side comes in two shapes, told apart by how many Ethernet
  /// interfaces the bridges hold:
  ///  * one interface per LAN port (M61 / M62: lan1–lan3, #2110) — each port
  ///    is a row with its own `Status` and `CurrentBitRate`;
  ///  * one interface for the whole switch (M60: 3 LAN ports → 1 eth1) — no
  ///    per-port data, so each active wired device is shown as its own LAN
  ///    port entry.
  List<EthernetPortUIModel> _buildEthernetPortUIModels({
    required EthernetInterfaces ethernetInterfaces,
    required List<ClientDevice> deviceModels,
    required List<ClientDevice> routerClients,
    Map<String, String> bridgePortMap = const {},
  }) {
    final result = <EthernetPortUIModel>[];

    final bridgeMemberPaths =
        bridgePortMap.values.map(ensureTrailingDot).toSet();

    final lanInterfaces = <EthernetInterface>[];
    for (final iface in ethernetInterfaces.items) {
      final path = ensureTrailingDot(iface.instancePath);
      if (bridgeMemberPaths.contains(path)) {
        lanInterfaces.add(iface);
      } else {
        final isUp = iface.status.toLowerCase() == 'up';
        result.add(EthernetPortUIModel(
          name: iface.name,
          label: 'WAN',
          isWan: true,
          isUp: isUp,
          rowId: uspRowId(iface.instancePath),
          currentBitRate: iface.currentBitRate,
        ));
      }
    }

    // Collect wired connections from client devices.
    // A device may have multiple interfaces (WiFi + Ethernet); check both
    // the primary interface and additionalInterfaces for Ethernet.
    List<_WiredConnection> wiredOf(List<ClientDevice> devices) {
      final wiredConnections = <_WiredConnection>[];
      for (final d in devices) {
        // Check primary interface
        if (d.isActive && !d.isWifi) {
          wiredConnections.add((
            displayName: d.displayName,
            mac: d.mac,
            ip: d.ip,
            layer1: d.layer1Interface,
          ));
        }
        // Check additional interfaces for Ethernet connections
        for (final iface in d.additionalInterfaces) {
          if (iface.isActive && !iface.isWifi) {
            wiredConnections.add((
              displayName: d.displayName,
              mac: iface.mac,
              ip: iface.ip,
              layer1: iface.layer1Interface,
            ));
          }
        }
      }

      return wiredConnections;
    }

    WiredDeviceInfo wired(_WiredConnection conn) => WiredDeviceInfo(
          hostName: conn.displayName,
          macAddress: conn.mac,
          ipAddress: conn.ip,
        );

    if (lanInterfaces.length > 1) {
      // A host is placed on a port only when its Layer1Interface names that
      // port; with it blank (FL-WRT 2.0.5) no port lists its hosts. And only a
      // host whose parent node is the router: one behind a cabled agent reads
      // the router port the agent is plugged into (firmware, #2110).
      // The parent node comes from wired attribution: a wired client that no
      // node's neighbour table lists stays on the master
      // (`MeshNetworkBuilder`), so one behind a cabled agent that the agent
      // does not list still lands on that router port.
      final wiredConnections = wiredOf(routerClients);
      for (var i = 0; i < lanInterfaces.length; i++) {
        final iface = lanInterfaces[i];
        final path = ensureTrailingDot(iface.instancePath);
        final isUp = iface.status.toLowerCase() == 'up';
        result.add(EthernetPortUIModel(
          name: iface.name,
          label: 'LAN ${i + 1}',
          isWan: false,
          isUp: isUp,
          rowId: uspRowId(iface.instancePath),
          currentBitRate: iface.currentBitRate,
          // A port whose link is down has nothing on it, even while Hosts
          // still reads a host there as active.
          connectedDevices: [
            if (isUp)
              for (final conn in wiredConnections)
                if (ensureTrailingDot(conn.layer1) == path) wired(conn),
          ],
        ));
      }
    } else if (lanInterfaces.isNotEmpty) {
      // One interface for the whole switch (M60): as before, every active
      // wired host of the network, whatever node it is on.
      final wiredConnections = wiredOf(deviceModels);
      final lanAggregate = lanInterfaces.single;
      final lanBitRate = lanAggregate.currentBitRate;

      if (wiredConnections.isEmpty) {
        // No wired devices → show single LAN port as disconnected.
        // Note: lanAggregate.status reflects switch-chip link state, not
        // whether a device is plugged in, so we use isUp=false here.
        result.add(EthernetPortUIModel(
          name: lanAggregate.name,
          label: 'LAN',
          isWan: false,
          isUp: false,
          rowId: uspRowId(lanAggregate.instancePath),
          currentBitRate: lanBitRate,
        ));
      } else {
        for (var i = 0; i < wiredConnections.length; i++) {
          result.add(EthernetPortUIModel(
            name: lanAggregate.name,
            label: 'LAN ${i + 1}',
            isWan: false,
            isUp: true,
            rowId: uspRowId(lanAggregate.instancePath),
            currentBitRate: lanBitRate,
            connectedDevices: [wired(wiredConnections[i])],
          ));
        }
      }
    }

    return result;
  }
}

/// One active wired interface of a client, and the Ethernet interface its host
/// row names as `Layer1Interface` ("" when the router leaves it blank).
typedef _WiredConnection = ({
  String displayName,
  String mac,
  String ip,
  String layer1,
});
