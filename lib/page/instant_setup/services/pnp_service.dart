import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/_shared/services/wifi_band_reader.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/data/row_id.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/generated/data_elements_network.g.dart';
import 'package:privacy_gui/generated/data_elements_network_info.g.dart';
import 'package:privacy_gui/generated/system_info.g.dart';
import 'package:privacy_gui/generated/wan_status.g.dart';
import 'package:privacy_gui/generated/wi_fi_access_points.g.dart';
import 'package:privacy_gui/generated/wi_fi_ssids.g.dart';
import 'package:privacy_gui/page/_shared/services/empty_row.dart';
import 'package:privacy_gui/page/_shared/models/mesh_topology_info.dart';
import 'package:privacy_gui/page/_shared/services/mesh_topology_builder.dart';
import 'package:privacy_gui/page/_shared/services/wifi_guest_detection.dart';
import 'package:privacy_gui/generated/wi_fi_radios.g.dart';
import 'package:privacy_gui/framework/preservable.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_band.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_settings.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_write.dart';
import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_models.dart';
import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_snapshot.dart';
import 'package:privacy_gui/page/internet_settings/services/auto_ipoe_service.dart';

final pnpServiceProvider = Provider<PnpService>((ref) {
  final supportsAutoIPoE =
      ref.watch(deviceCapabilitiesProvider).has(DeviceCapability.autoIPoE);
  return PnpService(
    ref.watch(uspClientProvider)!,
    fetchAutoIPoE:
        supportsAutoIPoE ? ref.watch(autoIPoEServiceProvider).fetch : null,
  );
});

/// Result of factory-default detection.
class FactoryDefaultCheckResult {
  final String serialNumber;
  final String modelName;

  const FactoryDefaultCheckResult({
    required this.serialNumber,
    required this.modelName,
  });
}

/// What the router said about the WiFi write.
///
/// [unanswered] is the ordinary outcome on FLWRT 2.0, not a fault: a WiFi write
/// restarts the network the browser is connected through, so its response has
/// nowhere to arrive. Measured on 2.0.1 RC3 (#1490): the SET came back 161–288 s
/// later as a `9999` transport failure, while the new SSID was already
/// broadcasting.
enum PnpWifiWriteOutcome { confirmed, unanswered }

/// Stateless service encapsulating ALL USP operations for PnP.
///
/// This is the only class that imports codegen generated files.
/// The notifier and views interact exclusively through this service.
///
/// Note: Authentication is now handled by LoginLocalView before PnP starts.
/// This service assumes the user is already authenticated.
class PnpService {
  final UspClient _usp;
  final Future<AutoIPoESnapshot> Function()? _fetchAutoIPoE;

  /// Omitting [fetchAutoIPoE] keeps the ordinary WAN connection check.
  PnpService(this._usp, {Future<AutoIPoESnapshot> Function()? fetchAutoIPoE})
      : _fetchAutoIPoE = fetchAutoIPoE;

  /// Expose UspClient for UspInternetSettingsService instantiation.
  UspClient get usp => _usp;

  // ─── Factory Default Detection ───────────────────────────

  /// Fetch device info for PnP flow.
  /// Must be called AFTER successful login.
  ///
  /// Note: Factory default detection is now handled by the
  /// `/api/v1/setup/status` API endpoint. This method only
  /// fetches device metadata (serialNumber, modelName).
  Future<FactoryDefaultCheckResult> checkFactoryDefault() async {
    try {
      final info = await SystemInfo.fetch(_usp);
      return FactoryDefaultCheckResult(
        serialNumber: info.serialNumber,
        modelName: info.modelName,
      );
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }
  }

  // ─── Internet Check ──────────────────────────────────────

  /// Returns true if WAN is up with a valid IP address.
  ///
  /// A WAN with no IPv4 address returns false, not a throw: on FLWRT 2.0 a WAN
  /// with no connection has no `IPv4Address` row at all, and the notifier reads
  /// a throw as "router unreadable" rather than "no internet" (#1098).
  Future<bool> checkInternetConnected() async {
    try {
      final fetchAutoIPoE = _fetchAutoIPoE;
      if (fetchAutoIPoE != null) {
        try {
          final ipoe = await fetchAutoIPoE();
          if (ipoe.capabilities.isSupported && ipoe.runtime.isCurrentWANType) {
            return !ipoe.runtime.isBusy &&
                ipoe.runtime.isEnabled &&
                ipoe.runtime.applyState == AutoIPoEApplyState.active &&
                ipoe.runtime.connectivityVerified == true &&
                ipoe.runtime.hasVerifiedBackendConnectivity;
          }
        } on ResourceNotFoundError {/* Router without the optional adapter. */}
      }
      final wan = await WanStatus.fetch(_usp);
      final ipv4 = wan.ipv4Addresses.firstOrNull;
      return wan.status == 'Up' && (ipv4?.ipAddress.isNotEmpty ?? false);
    } on ServiceError {
      rethrow;
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }
  }

  // ─── Wizard Fetch ────────────────────────────────────────

  /// Fetch current WiFi SSIDs + Access Points and return structured results.
  ///
  /// Separates main vs guest SSIDs via the canonical alias rule: an SSID whose
  /// `Alias` ends with `-guest` is a guest network (see wifi_guest_detection).
  ///
  /// Supports both unified mode (all bands share SSID) and split mode
  /// (each band has different SSID, e.g. Du ISP routers).
  Future<PnpWizardData> fetchWizardData() async {
    try {
      return _wizardDataFrom(await Future.wait([
        WiFiSsids.fetch(_usp),
        WiFiAccessPoints.fetch(_usp),
        WiFiRadios.fetch(_usp),
      ]));
    } on ServiceError {
      rethrow;
    } catch (e) {
      // A fault in the read or in reading its answer: either way the wizard
      // cannot start, and the notifier is handed a ServiceError (§13.3).
      throw mapUspErrorToServiceError(e);
    }
  }

  /// [fetchWizardData]'s answer, read into the wizard's two networks.
  PnpWizardData _wizardDataFrom(List<Object> results) {
    // A row with every value blank is none of these (usp-codegen 0.17 dropped
    // it), so it is never a band and never written to.
    final ssids = WiFiSsids(
        items: (results[0] as WiFiSsids)
            .items
            .where((s) => !isEmptyWiFiSsid(s))
            .toList());
    final aps = WiFiAccessPoints(
        items: (results[1] as WiFiAccessPoints)
            .items
            .where((a) => !isEmptyWiFiAccessPoint(a))
            .toList());
    final radios = WiFiRadios(
        items: (results[2] as WiFiRadios)
            .items
            .where((r) => !isEmptyWiFiRadio(r))
            .toList());

    // Helper: find AP for a given SSID
    WiFiAccessPoint? apForSsid(WiFiSsid ssid) {
      for (final ap in aps.items) {
        final ref = ap.ssidReference.endsWith('.')
            ? ap.ssidReference
            : '${ap.ssidReference}.';
        if (ref == ssid.instancePath) return ap;
      }
      return null;
    }

    // Helper: find Radio for a given SSID (via LowerLayers)
    WiFiRadio? radioForSsid(WiFiSsid ssid) {
      final radioPath = ssid.lowerLayers.endsWith('.')
          ? ssid.lowerLayers
          : '${ssid.lowerLayers}.';
      return radios.items.where((r) => r.instancePath == radioPath).firstOrNull;
    }

    // Separate main vs guest SSIDs via the canonical alias rule (see
    // wifi_guest_detection). Single source of truth shared across the app.
    final mainSsids = <WiFiSsid>[];
    final guestSsids = <WiFiSsid>[];

    for (final ssid in ssids.items) {
      if (isGuestSsid(ssid)) {
        guestSsids.add(ssid);
      } else {
        mainSsids.add(ssid);
      }
    }

    // Diagnostic: multiple SSIDs but none matched the `-guest` alias rule
    // usually means firmware did not provision guest aliases (see
    // wifi_guest_detection). Guest/main split degrades silently otherwise.
    if (guestSsids.isEmpty && ssids.items.length > 1) {
      logger.w('[PnP] No SSID matched the "-guest" alias rule; '
          'guest network will be treated as main. Aliases: '
          '${ssids.items.map((s) => s.alias ?? "null").toList()}');
    }

    // Primary SSID = first enabled main SSID
    if (mainSsids.isEmpty) {
      logger.e('[PnP] No main WiFi SSIDs found on router');
      throw mapUspErrorToServiceError(
          StateError('No main WiFi SSIDs found on router'));
    }
    final primarySsid = mainSsids.firstWhere(
      (s) => s.enable,
      orElse: () => mainSsids.first,
    );
    final primaryAp = apForSsid(primarySsid);

    // Main network paths (all main bands) — for unified mode
    final ssidPaths = <String>[];
    final apPaths = <String>[];
    for (final ssid in mainSsids) {
      ssidPaths.add(ssid.instancePath);
      final ap = apForSsid(ssid);
      if (ap != null) apPaths.add(ap.instancePath);
    }

    // Build per-band list for split mode detection and UI
    final mainBands = mainSsids.map((ssid) {
      final ap = apForSsid(ssid);
      final radio = radioForSsid(ssid);
      final freq = radio?.operatingFrequencyBand ?? '';
      return PnpWifiBand(
        bandName: _bandName(freq),
        frequency: freq,
        ssid: ssid.ssid,
        password: ap?.keyPassphrase ?? '',
        ssidRowId: uspRowId(ssid.instancePath),
        accessPointRowId: uspRowIdOrNull(ap?.instancePath),
      );
    }).toList()
      ..sort(
          (a, b) => _bandOrder(a.frequency).compareTo(_bandOrder(b.frequency)));

    // Guest network — for unified mode
    final guestSsid = guestSsids.isNotEmpty ? guestSsids.first : null;
    final guestAp = guestSsid != null ? apForSsid(guestSsid) : null;
    final guestSsidPaths = <String>[];
    final guestApPaths = <String>[];
    for (final ssid in guestSsids) {
      guestSsidPaths.add(ssid.instancePath);
      final ap = apForSsid(ssid);
      if (ap != null) guestApPaths.add(ap.instancePath);
    }

    // Build per-band list for guest split mode
    final guestBands = guestSsids.map((ssid) {
      final ap = apForSsid(ssid);
      final radio = radioForSsid(ssid);
      final freq = radio?.operatingFrequencyBand ?? '';
      return PnpWifiBand(
        bandName: _bandName(freq),
        frequency: freq,
        ssid: ssid.ssid,
        password: ap?.keyPassphrase ?? '',
        ssidRowId: uspRowId(ssid.instancePath),
        accessPointRowId: uspRowIdOrNull(ap?.instancePath),
      );
    }).toList()
      ..sort(
          (a, b) => _bandOrder(a.frequency).compareTo(_bandOrder(b.frequency)));

    return PnpWizardData(
      main: PnpMainWifiSettings(
        ssid: primarySsid.ssid,
        password: primaryAp?.keyPassphrase ?? '',
        ssidRows: [for (final path in ssidPaths) uspRowId(path)],
        accessPointRows: [for (final path in apPaths) uspRowId(path)],
        bands: mainBands,
        splitMode: _namesDiffer(mainBands),
      ),
      // No guest SSID, no guest step (#1511 P4's inclusion condition).
      guest: guestSsid == null
          ? null
          : PnpGuestWifiSettings(
              enabled: guestSsid.enable,
              ssid: guestSsid.ssid,
              password: guestAp?.keyPassphrase ?? '',
              ssidRows: [for (final path in guestSsidPaths) uspRowId(path)],
              accessPointRows: [
                for (final path in guestApPaths) uspRowId(path),
              ],
              bands: guestBands,
              splitMode: _namesDiffer(guestBands),
            ),
    );
  }

  /// Split mode: more than one band, and not every band carries the same name.
  bool _namesDiffer(List<PnpWifiBand> bands) =>
      bands.length > 1 && bands.any((b) => b.ssid != bands.first.ssid);

  // ─── Wizard Save ─────────────────────────────────────────

  /// Save the whole WiFi form — guest and main — **in one SET**.
  ///
  /// One, because any WiFi write restarts every radio, main network included.
  /// Measured on FLWRT 2.0.2 (bench, 2026-10-05): a guest-only SET (turning guest
  /// off, or on) set off `bbf.config.wifi.reload`, the main 2.4/5 GHz VAPs were
  /// reconfigured ~14 s later, and the browser on the main network was dropped.
  /// So a save split into several SETs only ever has its first one on a live
  /// connection: the rest go out over a network that is restarting, and stall
  /// until the browser gives up — which is #1000, #1490 and #1491 alike. Sent
  /// together, the router applies everything and restarts once.
  ///
  /// **`allowPartial: true`, and it has to be.** The OBUSPA broker refuses an
  /// atomic SET that spans more than one USP Service with 7005, and this one
  /// does — bench-measured, the first try of this fix was refused that way and
  /// nothing was written. `wifidmd` registers both tables, so the second service
  /// is not visible from its registration; `_saveIpv6Settings` in
  /// `usp_internet_settings_service.dart` hit the same wall. A per-leaf failure
  /// the router does report still throws.
  ///
  /// **No ordering inside it.** The former split mode wrote `AccessPoint.Enable`
  /// before the passphrase ("enable first, then configure"), a rule that arrived
  /// without a reason in the 2.6.0 squash. One SET gives the router all of it at
  /// once; whether the guest passphrase takes is what the bench run of this
  /// change checks.
  ///
  /// `Enable` is written on both the SSID and the AccessPoint rows because
  /// `SSID.Enable` alone does not stop the AP broadcasting (#972).
  ///
  /// The params are built by hand because `WiFiSsids.update` and
  /// `WiFiAccessPoints.update` each send their own SET.
  ///
  /// Returns [PnpWifiWriteOutcome.unanswered] when the response was lost to the
  /// restart — the ordinary outcome when the browser is on the WiFi it changed.
  /// A refusal from the router throws, because a router that answered applied
  /// nothing. An unanswered write reaches here **thrown** by `UspClient`
  /// (#1666), and the message says it was not answered (see
  /// [isUnansweredTransportFailure]): read from the text, not the type,
  /// because a 401 is thrown the same way and must still fail.
  ///
  /// **Takes no lock: the caller holds `mutationGateProvider`**
  /// (`PnpNotifier._writeWifi`), and turns the lock's timeout into
  /// [PnpWifiWriteOutcome.unanswered] — a write that outlasts the answer window
  /// is read back later, not failed. Troubleshooting's ISP save is the opposite
  /// shape (`InternetTroubleshootingService.saveIspSettings` takes the lock
  /// itself); the lock is not re-entrant, so neither may be wrapped in another
  /// `withLock`.
  Future<PnpWifiWriteOutcome> saveWifi(PnpWifiWrite write) async {
    final params = {
      if (write.guest case final guest?) ..._guestParams(guest),
      ..._mainParams(write.main),
    };
    if (params.isEmpty) return PnpWifiWriteOutcome.confirmed;

    try {
      final result = await _usp.set(params, allowPartial: true);
      final parsed = UspResultParser.parseSetResult(result);
      _throwIfParsedNotSuccess(parsed, 'WiFi update');
      return PnpWifiWriteOutcome.confirmed;
    } catch (e) {
      if (e is ServiceError) rethrow;
      if (isUnansweredTransportFailure(e.toString())) {
        logger.i('[PnP] WiFi write unanswered — the network restarted under '
            'the request');
        return PnpWifiWriteOutcome.unanswered;
      }
      throw mapUspErrorToServiceError(e);
    }
  }

  /// Whether the router now carries what [write] asked for.
  ///
  /// Read once the router answers again, for a write whose own answer never
  /// arrived. It compares what the router reads back: main and guest SSID names,
  /// and the guest `Enable` on both the SSID and the AccessPoint row. The
  /// passphrases are not compared — they went out in the same SET as the rest,
  /// so the rest landing means they did. A save with nothing readable to compare
  /// reads as applied.
  Future<bool> isWifiApplied(PnpWifiWrite write) async {
    final expectedSsid = <String, String>{};
    final expectedSsidEnable = <String, bool>{};
    final expectedApEnable = <String, bool>{};

    /// The SSID names a write that renamed a network expects back: per band
    /// in split mode, every path in unified mode.
    void expectNames({
      required bool split,
      required String ssid,
      required String ssidWas,
      required List<RowId> rows,
      required List<PnpWifiBand> bands,
      required List<PnpWifiBand> bandsWas,
    }) {
      if (split) {
        for (final band in bands) {
          if (band.ssid != bandAsRead(bandsWas, band).ssid) {
            expectedSsid[band.ssidRowId.serviceValue] = band.ssid;
          }
        }
      } else if (ssid != ssidWas) {
        for (final row in rows) {
          expectedSsid[row.serviceValue] = ssid;
        }
      }
    }

    final main = write.main;
    expectNames(
      split: main.current.splitMode,
      ssid: main.current.ssid,
      ssidWas: main.original.ssid,
      rows: main.current.ssidRows,
      bands: main.current.bands,
      bandsWas: main.original.bands,
    );
    if (write.guest case final guest?) {
      final now = guest.current;
      expectNames(
        split: now.splitMode,
        ssid: now.ssid,
        ssidWas: guest.original.ssid,
        rows: now.ssidRows,
        bands: now.bands,
        bandsWas: guest.original.bands,
      );
      if (now.enabled != guest.original.enabled) {
        final ssidRows =
            now.splitMode ? now.bands.map((b) => b.ssidRowId) : now.ssidRows;
        final apRows = now.splitMode
            ? now.bands.map((b) => b.accessPointRowId).nonNulls
            : now.accessPointRows;
        for (final row in ssidRows) {
          expectedSsidEnable[row.serviceValue] = now.enabled;
        }
        for (final row in apRows) {
          expectedApEnable[row.serviceValue] = now.enabled;
        }
      }
    }
    if (expectedSsid.isEmpty &&
        expectedSsidEnable.isEmpty &&
        expectedApEnable.isEmpty) {
      return true;
    }

    final List<Object> results;
    try {
      results = await Future.wait([
        WiFiSsids.fetch(_usp),
        if (expectedApEnable.isNotEmpty) WiFiAccessPoints.fetch(_usp),
      ]);
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }
    // A blank row is one the router has not filled in (usp-codegen 0.17
    // dropped it), so it reads as missing, never as the written value.
    final ssids = {
      for (final s in (results[0] as WiFiSsids).items)
        if (!isEmptyWiFiSsid(s)) s.instancePath: s,
    };
    final aps = expectedApEnable.isEmpty
        ? const <String, WiFiAccessPoint>{}
        : {
            for (final a in (results[1] as WiFiAccessPoints).items)
              if (!isEmptyWiFiAccessPoint(a)) a.instancePath: a,
          };

    return expectedSsid.entries.every((e) => ssids[e.key]?.ssid == e.value) &&
        expectedSsidEnable.entries
            .every((e) => ssids[e.key]?.enable == e.value) &&
        expectedApEnable.entries.every((e) => aps[e.key]?.enable == e.value);
  }

  /// The main network's part of the one SET: what [main] changed since it was
  /// read, and nothing else.
  Map<String, dynamic> _mainParams(Preservable<PnpMainWifiSettings> main) {
    final params = <String, dynamic>{};
    final was = main.original;
    final now = main.current;
    if (now.splitMode) {
      for (final band in now.bands) {
        final before = bandAsRead(was.bands, band);
        final ssid = band.ssidRowId.serviceValue;
        final ap = band.accessPointRowId?.serviceValue;
        if (band.ssid != before.ssid) {
          params['${ssid}SSID'] = band.ssid;
        }
        if (band.password != before.password && ap != null) {
          params['${ap}Security.KeyPassphrase'] = band.password;
        }
      }
    } else {
      if (now.ssid != was.ssid) {
        for (final row in now.ssidRows) {
          params['${row.serviceValue}SSID'] = now.ssid;
        }
      }
      if (now.password != was.password) {
        for (final row in now.accessPointRows) {
          params['${row.serviceValue}Security.KeyPassphrase'] = now.password;
        }
      }
    }
    return params;
  }

  /// The guest network's part of the one SET.
  ///
  /// `Enable` goes on both the SSID and the AccessPoint row because
  /// `SSID.Enable` alone does not stop the AP broadcasting (#972). In unified
  /// mode a rename or an on/off writes the name and `Enable` on every guest
  /// SSID together, as it always has.
  Map<String, dynamic> _guestParams(Preservable<PnpGuestWifiSettings> guest) {
    final params = <String, dynamic>{};
    if (!guest.isDirty) return params;
    final was = guest.original;
    final now = guest.current;
    final enabledChanged = now.enabled != was.enabled;

    if (now.splitMode) {
      for (final band in now.bands) {
        final before = bandAsRead(was.bands, band);
        final ssid = band.ssidRowId.serviceValue;
        final ap = band.accessPointRowId?.serviceValue;
        if (band.ssid != before.ssid) {
          params['${ssid}SSID'] = band.ssid;
        }
        if (enabledChanged) {
          params['${ssid}Enable'] = now.enabled;
          if (ap != null) {
            params['${ap}Enable'] = now.enabled;
          }
        }
        if (band.password != before.password && ap != null) {
          params['${ap}Security.KeyPassphrase'] = band.password;
        }
      }
      return params;
    }

    if (now.ssidRows.isEmpty) return params;
    if (now.ssid != was.ssid || enabledChanged) {
      for (final row in now.ssidRows) {
        params['${row.serviceValue}SSID'] = now.ssid;
        params['${row.serviceValue}Enable'] = now.enabled;
      }
    }
    if (enabledChanged) {
      for (final row in now.accessPointRows) {
        params['${row.serviceValue}Enable'] = now.enabled;
      }
    }
    if (now.password != was.password) {
      for (final row in now.accessPointRows) {
        params['${row.serviceValue}Security.KeyPassphrase'] = now.password;
      }
    }
    return params;
  }

  // ─── Mesh ──────────────────────────────────────────────

  /// Fetch mesh node list via DataElements (returns empty if non-mesh).
  ///
  /// Reads `ControllerID` beside the node table, as
  /// `UspDevicesDataService.fetchMeshTopology` does, so an agent whose backhaul
  /// is not filled in yet is listed as a slave here too rather than as a second
  /// master (#1688 review).
  Future<MeshTopologyInfo> fetchMeshTopology() async {
    try {
      final results = await Future.wait([
        DataElementsNetwork.fetch(_usp),
        _fetchControllerId(),
      ]);
      // A node with every value blank is no node (usp-codegen 0.17 dropped it).
      final network = DataElementsNetwork(
          items: (results[0] as DataElementsNetwork)
              .items
              .where((n) => !isEmptyMeshNode(n))
              .toList());
      final controllerId = results[1] as String?;
      if (network.items.isEmpty) {
        logger.d('[PnP] DataElements empty — not a mesh or unsupported');
        return MeshTopologyInfo.empty;
      }
      return _buildTopologyInfo(network, controllerId);
    } catch (e) {
      // `w`, not `d` — see the same distinction in
      // `UspDevicesDataService.fetchMeshTopology`. An empty subtree is a
      // legitimate single-router answer; a fault is the question going
      // unanswered, and logging both at `d` is what hid #1555's schema mismatch
      // for a whole firmware generation.
      logger.w('[PnP] DataElements fetch faulted, treating the network as '
          'non-mesh: $e');
      return MeshTopologyInfo.empty;
    }
  }

  /// `Device.WiFi.DataElements.Network.ControllerID`, or null when the read
  /// faults. Isolated so a fault here costs only the ControllerID rule — the
  /// builder falls back to telling the controller apart by backhaul — and
  /// never the node list.
  Future<String?> _fetchControllerId() async {
    try {
      return (await DataElementsNetworkInfo.fetch(_usp)).controllerId;
    } catch (e) {
      logger.w('[PnP] DataElements ControllerID unavailable, the controller is '
          'told apart by backhaul: $e');
      return null;
    }
  }

  MeshTopologyInfo _buildTopologyInfo(
      DataElementsNetwork network, String? controllerId) {
    // PnP doesn't need backhaul stats — only node discovery for mesh setup
    final result = MeshTopologyBuilder.build(network,
        includeBackhaulStats: false, controllerId: controllerId);
    logger.d('[PnP] Mesh nodes: ${result.nodes.length}, '
        'client→node mappings: ${result.clientToNodeMap.length}');
    return result;
  }

  // ─── Reconnect ───────────────────────────────────────────

  /// Check if the router is back by fetching SystemInfo.
  /// Returns serial number on success, throws on failure.
  Future<String> checkRouterIsBack() async {
    try {
      final info = await SystemInfo.fetch(_usp);
      return info.serialNumber;
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }
  }

  /// Throws [WritePartlyRefusedError] or [WriteRefusedError] if [parsed]
  /// is not a complete success. [label] prefixes the error summary.
  void _throwIfParsedNotSuccess(UspSetResult parsed, String label) {
    switch (parsed) {
      case UspSuccess():
        return;
      case UspPartialSuccess(failures: final f):
        throw WritePartlyRefusedError(
          summary: '$label partial failure: ${f.first.errorMessage}',
          refusals: writeRefusalsOf(f),
        );
      case UspFailure(errors: final e):
        throw WriteRefusedError(
          summary: '$label failed: ${e.first.errorMessage}',
          refusals: writeRefusalsOf(e),
        );
    }
  }
}

/// How the wizard names a band: the app's name for it, or what the router
/// reported when the app does not name it (#2189).
String _bandName(String operatingFrequencyBand) =>
    wifiBandOf(operatingFrequencyBand).label ?? operatingFrequencyBand;

/// Where a band is listed: 2.4, 5, 6 GHz, then any other.
int _bandOrder(String operatingFrequencyBand) =>
    wifiBandOf(operatingFrequencyBand).index;
