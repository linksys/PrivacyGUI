import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/core/utils/oui_lookup.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/generated/connected_devices.g.dart';
import 'package:privacy_gui/generated/data_elements_network.g.dart';
import 'package:privacy_gui/generated/mac_filter_network.g.dart';
import 'package:privacy_gui/generated/mac_filter_network_operations.g.dart';
import 'package:privacy_gui/page/_shared/services/mesh_topology_builder.dart';
import 'package:privacy_gui/page/_shared/utils/mesh_node_identity.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_device_ui_model.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_fetch_result.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_rules.dart';
import 'package:privacy_gui/page/mac_filter/services/usp_mac_filter_data_service.dart';
import 'package:privacy_gui/validator_rules/lan_host_ipv4.dart';

final uspMacFilterServiceProvider = Provider<UspMacFilterService>(
  (ref) => UspMacFilterService(ref.read(uspClientProvider)!),
);

/// The one service both the MAC Filter page and Instant Privacy write through.
///
/// Read via [MacFilterNetwork.fetch] (the mode leaf plus a comma-joined list,
/// parsed by [MacFilterData.fromWire]);
/// write via [MacFilterNetworkOperations.setMacFilter], which takes the list as
/// the JSON array the firmware requires. Instant Privacy drives it in
/// [MacFilterMode.allow]; the MAC Filter page can also select [MacFilterMode.deny].
///
/// **Validation is client-side.** The firmware answers an over-limit or
/// malformed list with only a generic 7012 and silently de-duplicates
/// (linksys/PrivacyGUI#1612), so this service normalizes, de-duplicates, checks
/// the 64-address limit and rejects a malformed MAC *before* calling —
/// surfacing an [InvalidInputError] the UI can act on.
class UspMacFilterService {
  UspMacFilterService(this._usp);

  final UspClient _usp;

  /// Fetches everything the page needs: the mode + list, and the online
  /// **wireless** clients — Instant Privacy's pre-fill and both pages' Add picker.
  ///
  /// Wireless only because the filter only ever applies to Wi-Fi (fronthaul
  /// BSSes, linksys/FWDEV#194): a wired client is neither blocked nor admitted by
  /// it, so pre-filling one would promise protection the list does not give.
  ///
  /// Mesh nodes are excluded, as they are never user-filterable clients: a node
  /// offered here could be put on a Deny list, or left off an Allow list, and
  /// locked out of its own network (PRODUCT_MANAGEMENT#124 REQ-10a). A node is
  /// recognised by the one rule in `mesh_node_identity.dart` — its `Hosts`
  /// PhysAddress is a DataElements node ID — because FL-WRT 2.0 has no
  /// `DeviceRole` to exclude it by (#1688 item 3). The same test excludes the
  /// nodes' backhaul stations (#1839): while an agent rejoins, its backhaul
  /// station has a `Hosts` row that looks like any Wi-Fi client.
  Future<MacFilterFetchResult> fetchAll() async {
    try {
      final results = await Future.wait([
        MacFilterNetwork.fetch(_usp),
        ConnectedDevices.fetch(_usp),
        _fetchNodeMacs(),
      ]);
      final network = results[0] as MacFilterNetwork;
      final devices = results[1] as ConnectedDevices;
      final nodeMacs = results[2] as Set<String>;

      final filter =
          MacFilterData.fromWire(network.macFilterMode, network.macFilterList);

      final connected = devices.items
          .where((d) =>
              !isMeshNodeHost(d.macAddress, nodeMacs) &&
              d.isActive &&
              _isWireless(d) &&
              d.macAddress.isNotEmpty)
          .map((d) => MacFilterDeviceUIModel(
                mac: MacFilterRules.normalizeMac(d.macAddress),
                displayName: d.hostName.isNotEmpty ? d.hostName : d.macAddress,
                isPrivateMac: OuiLookup.isRandomizedMac(d.macAddress),
                ipAddress: hostIpv4OrEmpty(d.ipAddress),
              ))
          .toList();

      return MacFilterFetchResult(
        mode: filter.mode,
        macs: filter.macs,
        connectedDevices: connected,
      );
    } on ServiceError {
      rethrow;
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }
  }

  /// The node MACs DataElements reports, for excluding the nodes' own `Hosts`
  /// rows from [fetchAll]'s device list.
  ///
  /// A node's MACs here are its ID and its backhaul stations
  /// (`MeshTopologyBuilder.backhaulStationsOf`, #1839). An agent's backhaul
  /// station has a `Hosts` row while the agent rejoins, and offering it would
  /// let a user put a node's own interface on the block list.
  ///
  /// **Never fails the page.** The node list only narrows the device picker, so
  /// a DataElements read that faults (a router without the subtree, a
  /// transport error) yields an empty set and the page still opens — the cost
  /// is that a node may then be offered, which is the behaviour before this
  /// read existed. The fault is logged, not rethrown.
  Future<Set<String>> _fetchNodeMacs() async {
    try {
      final network = await DataElementsNetwork.fetch(_usp);
      return meshNodeMacSet([
        ...network.items.map((n) => n.id),
        ...MeshTopologyBuilder.backhaulStationsOf(network),
      ]);
    } catch (e) {
      logger.w('[USP][MacFilter]: node list unavailable, no node excluded: $e');
      return const {};
    }
  }

  /// Sets mode and list atomically. The list is normalized and de-duplicated,
  /// then validated (syntax and count) before the write. An empty `Allow` list
  /// is sent as-is (#1735): Instant Privacy can be turned on with no client
  /// online. Throws [InvalidInputError] on a validation failure and never calls
  /// the firmware in that case.
  Future<void> setMacFilter(MacFilterMode mode, List<String> macs) async {
    final normalized = _normalizeAndDedupe(macs);

    for (final mac in normalized) {
      if (!MacFilterRules.validateMac(mac)) {
        throw InvalidInputError(detail: 'Invalid MAC address: $mac');
      }
    }
    if (normalized.length > MacFilterRules.maxAddresses) {
      throw InvalidInputError(
          detail:
              'At most ${MacFilterRules.maxAddresses} addresses (${normalized.length} given)');
    }

    try {
      await MacFilterNetworkOperations.setMacFilter(
        _usp,
        mode: mode.wire,
        // Disabled clears the list; the generated wrapper omits the arg on null.
        macAddressList: mode == MacFilterMode.disabled ? null : normalized,
      );
    } on ServiceError {
      rethrow;
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }
  }

  /// Block or Unblock the device with [mac] (#2180), and the filter as it is
  /// now.
  ///
  /// It writes at once, after Live's confirmation rather than a page's Save,
  /// so it reads the router's filter first and edits what it reads: an edit
  /// made elsewhere since the caller last read the list is kept; the read goes
  /// past the GET cache (`UspMacFilterDataService.fetch`). What the
  /// action does in each mode is [macFilterAfter]'s. An action the router
  /// already reflects writes nothing.
  ///
  /// The caller has `macFilterDataProvider` read again, as the pages' Save
  /// does.
  Future<MacFilterData> applyBlock(
      String mac, MacFilterBlockAction action) async {
    // Fresh: the GET cache answers a read for 5 s, and a write must edit what
    // the router holds, not what it held then.
    final current = await UspMacFilterDataService(_usp).fetch(fresh: true);
    final after = macFilterAfter(current, action, mac);
    if (after == current) return current;
    await setMacFilter(after.mode, after.macs);
    return after;
  }

  /// Sets Instant Privacy [on] or off against the filter the router holds
  /// now, as [applyBlock] does a Block: the protection popup on Live writes at
  /// once, after a confirmation, rather than on a page's Save (#2180). On, the
  /// Wi‑Fi devices online now, [onlineWifiMacs], become the allowed list, over
  /// a MAC Filtering list in force; off, from Instant Privacy, the filter is
  /// off ([macFilterWithInstantPrivacy]). A switch the router already
  /// reflects writes nothing. Returns the filter as it is now; a failed read
  /// is a [ServiceError], and nothing is written.
  Future<MacFilterData> applyInstantPrivacy({
    required bool on,
    required List<String> onlineWifiMacs,
  }) async {
    final current = await UspMacFilterDataService(_usp).fetch(fresh: true);
    final after = macFilterWithInstantPrivacy(current,
        on: on, onlineWifiMacs: onlineWifiMacs);
    if (after == current) return current;
    await setMacFilter(after.mode, after.macs);
    return after;
  }

  /// Wi-Fi by where the host is attached: `Device.WiFi.Radio.N` on the bench,
  /// where every wired client is `Device.Ethernet.Interface.1`. `InterfaceType`
  /// (`Wi-Fi`) backs it up when the link path is absent. Same reading as
  /// `mesh_network_builder.dart`'s `isWifi`.
  static bool _isWireless(ConnectedDevice d) {
    final type = d.interfaceType?.toLowerCase() ?? '';
    return d.interface_.toLowerCase().contains('wifi') ||
        type.contains('wi-fi') ||
        type.contains('wifi');
  }

  /// Normalize every entry and drop duplicates, order-preserving.
  static List<String> _normalizeAndDedupe(List<String> macs) {
    final seen = <String>{};
    final out = <String>[];
    for (final mac in macs) {
      // Normalize only well-formed entries; a malformed one is passed through
      // unchanged so the syntax check below can reject it with its raw text.
      final value = MacFilterRules.canonicalMac(mac) ?? mac.trim();
      if (value.isEmpty || !seen.add(value.toUpperCase())) continue;
      out.add(value);
    }
    return out;
  }
}
