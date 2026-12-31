import 'package:clock/clock.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/_shared/services/wifi_band_reader.dart';
import 'package:privacy_gui/core/data/row_id.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/models/data_elements_encodings.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/generated/wi_fi_access_points.g.dart';
import 'package:privacy_gui/generated/wi_fi_radios.g.dart';
import 'package:privacy_gui/generated/wi_fi_ssids.g.dart';
import 'package:privacy_gui/generated/wifi_clients.g.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/core/usp/models/tr181_path.dart';
import 'package:privacy_gui/core/utils/wifi_channel.dart';
import 'package:privacy_gui/page/_shared/services/empty_row.dart';
import 'package:privacy_gui/page/_shared/models/client_connection_detail.dart';
import 'package:privacy_gui/page/_shared/services/wifi_guest_detection.dart';
import 'package:privacy_gui/page/_shared/models/wifi_client_ui_model.dart';
import 'package:privacy_gui/page/_shared/models/wifi_radio_ui_model.dart';

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

final uspWifiDataServiceProvider = Provider<UspWifiDataService>(
  (ref) {
    final usp = ref.read(uspClientProvider);
    if (usp == null) {
      throw const ServiceNotInitializedError(
          detail: 'USP service not available');
    }
    return UspWifiDataService(usp);
  },
);

// ---------------------------------------------------------------------------
// Opaque codegen context (only WiFi-domain services can consume)
// ---------------------------------------------------------------------------

/// Opaque wrapper around raw WiFi codegen data.
///
/// External consumers hold this without accessing the inner codegen types.
/// Only WiFi-domain services ([UspWifiSettingsService])
/// consume it via the typed accessor.
class WifiCodegenContext extends Equatable {
  final WiFiRadios _radios;
  final WiFiSsids _ssids;
  final WiFiAccessPoints _accessPoints;

  const WifiCodegenContext(this._radios, this._ssids, this._accessPoints);

  static const empty = WifiCodegenContext(
    WiFiRadios(items: []),
    WiFiSsids(items: []),
    WiFiAccessPoints(items: []),
  );

  /// Destructure for WiFi-domain service consumption.
  ({WiFiRadios radios, WiFiSsids ssids, WiFiAccessPoints accessPoints})
      get raw => (radios: _radios, ssids: _ssids, accessPoints: _accessPoints);

  @override
  List<Object?> get props =>
      [_radios.items.length, _ssids.items.length, _accessPoints.items.length];
}

// ---------------------------------------------------------------------------
// Fetch result
// ---------------------------------------------------------------------------

/// Result of a WiFi data fetch, returned by [UspWifiDataService.fetch].
class WifiDataFetchResult {
  final WifiCodegenContext codegenContext;
  final Map<String, WifiClientUIModel> wifiClientMap;
  final Map<String, ClientConnectionDetail> connectionDetailMap;
  final List<WifiRadioUIModel> radioModels;

  const WifiDataFetchResult({
    required this.codegenContext,
    required this.wifiClientMap,
    required this.connectionDetailMap,
    required this.radioModels,
  });
}

// ---------------------------------------------------------------------------
// Service
// ---------------------------------------------------------------------------

/// Stateless L1 Service for fetching WiFi domain data.
///
/// Owns all codegen calls and error mapping for the WiFi data provider.
/// The provider delegates to this service instead of calling codegen directly.
class UspWifiDataService {
  final UspClient _usp;

  UspWifiDataService(this._usp);

  /// Fetches all WiFi data in parallel and returns a [WifiDataFetchResult].
  ///
  /// Calls codegen fetch methods for radios, SSIDs, access points, and clients.
  /// Builds enrichment maps (connection detail, radio UI models) from the
  /// raw codegen data before returning.
  Future<WifiDataFetchResult> fetch() async {
    final List<Object> results;
    try {
      results = await Future.wait([
        WiFiRadios.fetch(_usp),
        WiFiSsids.fetch(_usp),
        WiFiAccessPoints.fetch(_usp),
        _fetchWifiClients(),
        _readUtilizationByRadioMacOrNone(),
      ]);
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }

    // A row with every value blank is none of these (usp-codegen 0.17 dropped
    // it), so it is gone before the empty-table check below and every map.
    final radios = WiFiRadios(
        items: (results[0] as WiFiRadios)
            .items
            .where((r) => !isEmptyWiFiRadio(r))
            .toList());
    final ssids = WiFiSsids(
        items: (results[1] as WiFiSsids)
            .items
            .where((s) => !isEmptyWiFiSsid(s))
            .toList());
    final accessPoints = WiFiAccessPoints(
        items: (results[2] as WiFiAccessPoints)
            .items
            .where((a) => !isEmptyWiFiAccessPoint(a))
            .toList());
    final rawWifiClientMap = results[3] as Map<String, WifiClient>;
    final utilizationByMac = results[4] as Map<String, int?>;

    // A router always has radios, every radio carries SSIDs, and every SSID
    // has an access point. A table with no rows is the router answering while
    // its radios reload — FW 2.0.2 returns exactly that, even after the
    // recovery probe has passed (bench 2026-10-07: 4 SSIDs and 0 APs 3 s
    // after one save's recovery; all three tables empty 1 s after another's,
    // cached as "no networks" and opened on 8 s later). A failed read, so the
    // orchestrator's provider retry reads it again instead of the page
    // rendering a router with no WiFi.
    if (radios.items.isEmpty ||
        ssids.items.isEmpty ||
        accessPoints.items.isEmpty) {
      throw NetworkError(
          detail: 'WiFi read returned an empty table '
              '(${radios.items.length} radios, ${ssids.items.length} SSIDs, '
              '${accessPoints.items.length} APs)');
    }

    // Cross-reference AP → SSID → Radio to get band + SSID name per client
    final connectionDetailMap = _buildConnectionDetailMap(
      wifiClientMap: rawWifiClientMap,
      accessPoints: accessPoints,
      ssids: ssids,
      radios: radios,
    );

    // Convert raw codegen → UI model at the service boundary
    final wifiClientMap = _toWifiClientUIModels(rawWifiClientMap);

    // Build radio UI models
    final radioModels = _buildWifiRadioUIModels(
      radios: radios,
      ssids: ssids,
      accessPoints: accessPoints,
      utilizationByMac: utilizationByMac,
    );

    return WifiDataFetchResult(
      codegenContext: WifiCodegenContext(radios, ssids, accessPoints),
      wifiClientMap: wifiClientMap,
      connectionDetailMap: connectionDetailMap,
      radioModels: radioModels,
    );
  }

  // ---------------------------------------------------------------------------
  // WiFi Radio UI Models
  // ---------------------------------------------------------------------------

  /// Builds [WifiRadioUIModel] list from raw codegen collections.
  ///
  /// Cross-references three TR-181 collections:
  ///   Radio → (via SSID.lowerLayers) ← SSID ← (via AP.ssidReference) ← AP
  ///
  /// Guest detection: Per-radio instance ordering. Within each radio group,
  /// the lowest-index SSID is Main; all subsequent are Guest.
  ///
  /// Each radio's channel utilization comes from outside those three, from
  /// DataElements ([utilizationByMac], read by [_readUtilizationByRadioMac]),
  /// and is matched to the radio by [_utilizationByRadioPath].
  List<WifiRadioUIModel> _buildWifiRadioUIModels({
    required WiFiRadios radios,
    required WiFiSsids ssids,
    required WiFiAccessPoints accessPoints,
    required Map<String, int?> utilizationByMac,
  }) {
    final ssidByPath = {
      for (final s in ssids.items) ensureTrailingDot(s.instancePath): s,
    };

    final utilizationByRadioPath =
        _utilizationByRadioPath(ssids, utilizationByMac);

    // Determine guest SSIDs via the canonical alias rule (see
    // wifi_guest_detection). Single source of truth shared across the app.
    final guestSsidPaths = <String>{
      for (final ssid in ssids.items)
        if (isGuestSsid(ssid)) ensureTrailingDot(ssid.instancePath),
    };
    logger.t('[USP][WiFi] Total guest SSID paths: ${guestSsidPaths.length}');
    // Diagnostic: multiple SSIDs but none matched the `-guest` alias rule
    // usually means firmware did not provision guest aliases (see
    // wifi_guest_detection). Guest/main grouping degrades silently otherwise.
    if (guestSsidPaths.isEmpty && ssids.items.length > 1) {
      logger.w('[USP][WiFi] No SSID matched the "-guest" alias rule; '
          'guest networks will be treated as main. Aliases: '
          '${ssids.items.map((s) => s.alias ?? "null").toList()}');
    }

    // Group APs by radio: AP.ssidReference → SSID.lowerLayers → Radio
    final apsByRadioPath =
        <String, List<({WiFiAccessPoint ap, WiFiSsid ssid})>>{};
    for (final ap in accessPoints.items) {
      final ssid = ssidByPath[ensureTrailingDot(ap.ssidReference)];
      if (ssid == null) continue;
      final radioPath = ensureTrailingDot(ssid.lowerLayers);
      apsByRadioPath.putIfAbsent(radioPath, () => []).add((ap: ap, ssid: ssid));
    }

    // `ChannelLastChange` is an age at the read, so it is turned into a time
    // once, against one clock reading for every radio (#2010).
    final readAt = clock.now();

    return radios.items.map((radio) {
      final radioAps =
          apsByRadioPath[ensureTrailingDot(radio.instancePath)] ?? [];
      final apModels = radioAps.map((a) {
        final isGuest =
            guestSsidPaths.contains(ensureTrailingDot(a.ssid.instancePath));
        // Per-network enabled state = SSID.Enable. The Dashboard toggle mutates
        // both SSID.Enable and AccessPoint.Enable together, so either would do;
        // we read SSID.Enable as the single source of truth for the UI.
        return WifiAccessPointUIModel(
          enable: a.ssid.enable,
          ssidName: a.ssid.ssid.isNotEmpty ? a.ssid.ssid : a.ap.ssidReference,
          securityMode: a.ap.securityModeEnabled,
          encryptionMode: a.ap.encryptionMode,
          isGuest: isGuest,
          accessPointRowId: uspRowId(a.ap.instancePath),
          ssidRowId: uspRowId(a.ssid.instancePath),
        );
      }).toList();
      return WifiRadioUIModel(
        rowId: uspRowId(radio.instancePath),
        band: normalizeWifiBand(radio.operatingFrequencyBand),
        wifiBand: wifiBandOf(radio.operatingFrequencyBand),
        enable: radio.enable,
        transmitPower: radio.transmitPower,
        maxBitRate: radio.maxBitRate,
        channel: radio.channel,
        channelInUse: parseChannelInUse(radio.channelsInUse),
        autoChannelEnable: radio.autoChannelEnable,
        channelBandwidth: radio.operatingChannelBandwidth,
        supportedStandards: radio.supportedStandards,
        utilizationShare: utilizationShareOf(
            utilizationByRadioPath[ensureTrailingDot(radio.instancePath)]),
        possibleChannels: parsePossibleChannels(radio.possibleChannels),
        isDfsEnabled: radio.ieee80211hEnabled,
        accessPoints: apModels,
        autoChannelCheckTime: _checkTimeOrNull(radio.autoChannelCheckTime),
        autoChannelCheckResult:
            AutoChannelCheckResult.fromWire(radio.autoChannelCheckResult),
        channelSelectionReason:
            ChannelSelectionReason.fromWire(radio.channelLastSelectionReason),
        channelLastChangedAt: switch (radio.channelLastChange) {
          final seconds? => readAt.subtract(Duration(seconds: seconds)),
          null => null,
        },
      );
    }).toList();
  }

  /// A scheduled check time, or null for FL-WRT 2.0's "no check yet",
  /// `0001-01-01T00:00:00Z` (linksys/usp_framework#133).
  static DateTime? _checkTimeOrNull(DateTime? time) =>
      time == null || time.year <= 1 ? null : time;

  // ---------------------------------------------------------------------------
  // Channel utilization (DataElements)
  // ---------------------------------------------------------------------------

  static const _dataElementsRadio =
      'Device.WiFi.DataElements.Network.Device.*.Radio.*.';

  /// Re-reads only each radio's channel utilization, as a share of airtime
  /// ([utilizationShareOf]) keyed by the radio's [WifiRadioUIModel.rowId], for
  /// the Channels tab's refresh (#1295).
  /// [context] supplies the SSIDs the readings are matched through.
  ///
  /// Throws [ServiceError] when the read fails, unlike [fetch], so the caller
  /// can keep the readings it has instead of replacing them with unknown ones.
  /// A read that comes back with no DataElements radio at all counts as
  /// failed too: a path the router does not answer reads as absent rather
  /// than as an error (#1212), and DataElements may come back empty while
  /// prplMesh restarts (inferred, not measured) — the same reasoning as an
  /// empty Wi-Fi table in [fetch]. Radios that are there but report no usable
  /// value are a reading, not a failure: each of them is unknown.
  Future<Map<RowId, double>> fetchUtilizationByRadio(
      WifiCodegenContext context) async {
    final Map<String, int?> byMac;
    try {
      byMac = await _readUtilizationByRadioMac();
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }
    if (byMac.isEmpty) {
      throw const NetworkError(
          detail: 'DataElements utilization read returned no radio');
    }
    return {
      for (final MapEntry(key: path, value: utilization)
          in _utilizationByRadioPath(context.raw.ssids, byMac).entries)
        uspRowId(path): utilizationShareOf(utilization)!,
    };
  }

  /// Each DataElements radio's `Utilization`, keyed in upper case by every MAC
  /// that names the radio: its `ID`, and the `BSSID` of each BSS on it (#1295,
  /// #1911). A radio that is there but has no usable value maps to null, so an
  /// empty map means no radio came back at all.
  ///
  /// The BSSIDs are what a `Device.WiFi.SSID` row can be matched by. A radio's
  /// `ID` is its own identifier, and it is not always the BSSID of any SSID on
  /// it: on FW 2.0.4.26111304 the 2.4 GHz radio's `ID` is `72:…:03` while its
  /// main SSID's BSSID is `74:…:03`, which only its `BSS.1.BSSID` carries
  /// (bench 2026-11-23). The `ID` stays a key for a firmware whose radios
  /// report no BSS rows.
  ///
  /// Three leaves rather than `DataElementsNetwork.fetch`, which reads every
  /// station of every node to get one number per radio. A value that is
  /// missing, empty, not a number or outside TR-181's 0–255 is no reading
  /// (null), rather than shown as 0, over 100 % or negative.
  Future<Map<String, int?>> _readUtilizationByRadioMac() async {
    final response = await _usp.get([
      '${_dataElementsRadio}ID',
      '${_dataElementsRadio}Utilization',
      '${_dataElementsRadio}BSS.*.BSSID',
    ]);
    int? utilizationOf(String radioPath) {
      final utilization =
          int.tryParse('${response['${radioPath}Utilization'] ?? ''}');
      return utilization != null && utilization >= 0 && utilization <= 255
          ? utilization
          : null;
    }

    final result = <String, int?>{};
    for (final MapEntry(:key, :value) in response.entries) {
      final match = _radioMacKey.firstMatch(key);
      if (match == null) continue;
      final mac = '$value'.trim().toUpperCase();
      if (mac.isEmpty) continue;
      result.putIfAbsent(mac, () => utilizationOf(match.group(1)!));
    }
    return result;
  }

  /// A DataElements radio's `ID`, or the `BSSID` of a BSS on it. Group 1 is
  /// the radio's path, with its trailing dot.
  static final _radioMacKey =
      RegExp(r'^(.*\.Radio\.\d+\.)(?:ID|BSS\.\d+\.BSSID)$');

  /// [_readUtilizationByRadioMac] for [fetch], where it never throws.
  /// Utilization is the one reading on the Channels tab that does not come
  /// from `Device.WiFi.`, and a failed read of it must not take the radios,
  /// networks and clients down with it: a fault leaves every radio's
  /// utilization unknown and the rest of [fetch] as it was.
  Future<Map<String, int?>> _readUtilizationByRadioMacOrNone() async {
    try {
      return await _readUtilizationByRadioMac();
    } catch (e) {
      logger.w('[USP][WiFi] DataElements radio utilization read failed, so it '
          'is unknown on every radio: $e');
      return const {};
    }
  }

  /// [utilizationByMac] re-keyed by `Device.WiFi.Radio` instance path.
  ///
  /// An SSID's `BSSID` is one of the MACs its DataElements radio is keyed by
  /// (a BSS on it, or the radio's `ID`), and the SSID's `LowerLayers` names its
  /// `Device.WiFi.Radio` row. Matched through that, not by instance number: FW
  /// 2.0.4 numbers the two tables in opposite orders (#1295). A radio no
  /// DataElements radio matches — a satellite's, or one DataElements does not
  /// report — is left out, so it reads as unknown, and so is one whose reading
  /// is null.
  static Map<String, int> _utilizationByRadioPath(
      WiFiSsids ssids, Map<String, int?> utilizationByMac) {
    final result = <String, int>{};
    for (final ssid in ssids.items) {
      final utilization = utilizationByMac[ssid.bssid.trim().toUpperCase()];
      if (utilization == null) continue;
      result.putIfAbsent(
          ensureTrailingDot(ssid.lowerLayers), () => utilization);
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // WiFi Clients
  // ---------------------------------------------------------------------------

  /// Fetches WiFi clients and returns a map keyed by uppercase MAC.
  ///
  /// If the selective-get wildcard paths return empty (possible USP agent
  /// limitation), falls back to a broader parent-path fetch and manual parse.
  Future<Map<String, WifiClient>> _fetchWifiClients() async {
    final result = await WifiClients.fetch(_usp);
    // A row with every value blank is no client (usp-codegen 0.17 dropped it),
    // so a table of only those still takes the fallback below.
    final clients = result.items.where((c) => !isEmptyWifiClient(c)).toList();

    if (clients.isNotEmpty) {
      return {
        for (final c in clients)
          if (c.macAddress.isNotEmpty) c.macAddress.toUpperCase(): c,
      };
    }

    try {
      return await _fetchWifiClientsFallback();
    } catch (e) {
      logger.w('[WiFi] Fallback fetch failed: $e');
      return {};
    }
  }

  Future<Map<String, WifiClient>> _fetchWifiClientsFallback() async {
    final response = await _usp.get(
      ['Device.WiFi.AccessPoint.*.AssociatedDevice.'],
      priority: RequestPriority.low,
    );
    logger.d(
        '[USP][Dashboard]WifiClients fallback response: ${response.length} keys');
    if (response.isEmpty) return {};

    const basePath = 'Device.WiFi.AccessPoint.';
    final apIds = <String>{};
    for (final key in response.keys) {
      if (key.startsWith(basePath)) {
        final rest = key.substring(basePath.length);
        final dot = rest.indexOf('.');
        if (dot > 0) apIds.add(rest.substring(0, dot));
      }
    }

    final result = <String, WifiClient>{};
    for (final apId in apIds) {
      final childBase = '$basePath$apId.AssociatedDevice.';
      final childIds = <String>{};
      for (final key in response.keys) {
        if (key.startsWith(childBase)) {
          final rest = key.substring(childBase.length);
          final dot = rest.indexOf('.');
          if (dot > 0) childIds.add(rest.substring(0, dot));
        }
      }

      for (final devId in childIds) {
        final cp = '$childBase$devId.';
        final mac = (response['${cp}MACAddress'] ?? '').toString();
        if (mac.isEmpty) continue;

        final wc = WifiClient(
          instancePath: cp,
          parentPath: '$basePath$apId.',
          macAddress: mac,
          signalStrength:
              int.tryParse(response['${cp}SignalStrength']?.toString() ?? '') ??
                  0,
          noise: int.tryParse(response['${cp}Noise']?.toString() ?? '') ?? 0,
          lastDataDownlinkRate: int.tryParse(
                  response['${cp}LastDataDownlinkRate']?.toString() ?? '') ??
              0,
          lastDataUplinkRate: int.tryParse(
                  response['${cp}LastDataUplinkRate']?.toString() ?? '') ??
              0,
          active: response['${cp}Active'] == true ||
              response['${cp}Active'] == 'true' ||
              response['${cp}Active'] == '1',
        );

        result[mac.toUpperCase()] = wc;
      }
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // Connection Detail Map
  // ---------------------------------------------------------------------------

  /// Builds a lookup map: uppercase MAC → [ClientConnectionDetail].
  ///
  /// Cross-references:
  ///   WifiClient.parentPath → AccessPoint.ssidReference → SSID.ssid
  ///                         → SSID.lowerLayers → Radio.operatingFrequencyBand
  Map<String, ClientConnectionDetail> _buildConnectionDetailMap({
    required Map<String, WifiClient> wifiClientMap,
    required WiFiAccessPoints accessPoints,
    required WiFiSsids ssids,
    required WiFiRadios radios,
  }) {
    final apByPath = {
      for (final ap in accessPoints.items)
        ensureTrailingDot(ap.instancePath): ap,
    };
    final ssidByPath = {
      for (final s in ssids.items) ensureTrailingDot(s.instancePath): s,
    };
    final bandByRadioPath = {
      for (final r in radios.items)
        ensureTrailingDot(r.instancePath):
            normalizeWifiBand(r.operatingFrequencyBand),
    };

    final result = <String, ClientConnectionDetail>{};
    for (final entry in wifiClientMap.entries) {
      final mac = entry.key;
      final client = entry.value;

      final ap = apByPath[ensureTrailingDot(client.parentPath)];
      if (ap == null) {
        logger.d(
            '[USP][Dashboard]Connection detail: no AP for parentPath=${client.parentPath}');
        continue;
      }

      final ssid = ssidByPath[ensureTrailingDot(ap.ssidReference)];
      final ssidName = ssid?.ssid ?? '';

      final band = ssid != null
          ? (bandByRadioPath[ensureTrailingDot(ssid.lowerLayers)] ?? '')
          : '';

      result[mac] = ClientConnectionDetail(band: band, ssidName: ssidName);
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // WiFi Client UI Model conversion
  // ---------------------------------------------------------------------------

  /// Converts raw codegen [WifiClient] map to [WifiClientUIModel] map.
  Map<String, WifiClientUIModel> _toWifiClientUIModels(
      Map<String, WifiClient> raw) {
    return raw.map((mac, c) => MapEntry(
          mac,
          WifiClientUIModel(
            macAddress: c.macAddress,
            signalStrength: c.signalStrength,
            noise: c.noise,
            downlinkKbps: c.lastDataDownlinkRate,
            uplinkKbps: c.lastDataUplinkRate,
            active: c.active,
          ),
        ));
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// Builds a BSSID → band mapping from WiFi SSID and Radio data.
  ///
  /// Used by [MeshTopologyBuilder] to determine band for clients on slave nodes
  /// (via DataElements BSS.BSSID → this map → band).
  ///
  /// The mapping is: SSID.BSSID + SSID.LowerLayers → Radio.OperatingFrequencyBand
  /// [buildBssidToBandMap] from the L1 Wi-Fi read's [context], for a caller
  /// that holds the context but must not open it (#2168).
  static Map<String, String> buildBssidToBandMapFrom(
          WifiCodegenContext context) =>
      buildBssidToBandMap(ssids: context.raw.ssids, radios: context.raw.radios);

  static Map<String, String> buildBssidToBandMap({
    required WiFiSsids ssids,
    required WiFiRadios radios,
  }) {
    // Build Radio path → band lookup
    final bandByRadioPath = <String, String>{};
    for (final radio in radios.items) {
      final path = ensureTrailingDot(radio.instancePath);
      bandByRadioPath[path] = normalizeWifiBand(radio.operatingFrequencyBand);
    }

    // Build BSSID → band mapping via SSID.LowerLayers → Radio
    final result = <String, String>{};
    for (final ssid in ssids.items) {
      final bssid = ssid.bssid.trim().toUpperCase();
      if (bssid.isEmpty) continue;

      final radioPath = ensureTrailingDot(ssid.lowerLayers);
      final band = bandByRadioPath[radioPath];
      if (band != null && band.isNotEmpty) {
        result[bssid] = band;
      }
    }
    return result;
  }
}
