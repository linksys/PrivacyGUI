import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/_shared/services/wifi_band_reader.dart';
import 'package:privacy_gui/constants/error_code.dart';
import 'package:privacy_gui/core/data/row_id.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/core/usp/models/tr181_path.dart';
import 'package:privacy_gui/core/utils/wifi_channel.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/generated/wi_fi_access_points.g.dart';
import 'package:privacy_gui/generated/wi_fi_radios.g.dart';
import 'package:privacy_gui/generated/wi_fi_ssids.g.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/services/empty_row.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_network_ui_model.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_quick_setup_network.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_settings_settings.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_settings_status.dart';
import 'package:privacy_gui/page/wifi_settings/helpers/wifi_channel_bonding.dart';
import 'package:privacy_gui/page/_shared/services/wifi_guest_detection.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_data_service.dart';

final uspWifiSettingsServiceProvider = Provider<UspWifiSettingsService>(
  (ref) => UspWifiSettingsService(ref.read(uspClientProvider)!),
);

/// What the router said about a WiFi write.
///
/// [unanswered] is the ordinary outcome on FL-WRT 2.0, not a fault: every WiFi
/// write reloads all the radios, and the reply often has nowhere to arrive (the
/// browser is on the WiFi being reloaded, or a Remote Assistance proxy outlasts
/// the wait). The caller then reads the router back ([UspWifiSettingsService
/// .isApplied]) before deciding — #1460's single DFS SET (a different service,
/// same shape) took 35.4 s and had succeeded when the app reported it failed.
enum WifiWriteOutcome { confirmed, unanswered }

/// A WiFi write that has been worked out but not yet sent.
///
/// A provider settles it without opening it (#2191): it asks whether there is
/// anything to send ([hasChanges]), how many networks it changes ([count]),
/// whether a lost reply can be checked by reading the router back
/// ([canReadBack]), and then sends it ([send]) and asks whether it landed
/// ([hasLanded]). What it writes stays here, below the service layer.
///
/// [params] are known **before** the write goes out, so a caller whose wait
/// runs out still has something to read back — reading back from the write's
/// own reply would read nothing exactly when the reply is lost. [count] is the
/// number of SSIDs a toggle matched, and 1 otherwise. [send] issues the one SET.
///
/// [proof] is the subset of [params] that can tell a landed write from the old
/// state: the values this save **changes** and the router reads back, which is
/// what [hasLanded] reads. It never holds a passphrase (TR-181 reads those back
/// empty) nor a value resent unchanged alongside a change — a password-only
/// save resends the current `ModeEnabled`, which reads back "matching" whether
/// or not the write arrived (CLOUD_GUARDIANS#215's exact case). Empty proof
/// means a lost reply cannot be confirmed by reading back, so it must not be
/// reported as a success.
class WifiWritePlan {
  const WifiWritePlan({
    required this.params,
    required Future<WifiWriteOutcome> Function() send,
    required Future<bool> Function() hasLanded,
    this.proof = const {},
    this.count = 1,
  })  : _send = send,
        _hasLanded = hasLanded;

  /// The TR-181 parameters the one SET writes. For the service that builds
  /// the plan, and for tests; a provider asks [hasChanges].
  @visibleForTesting
  final Map<String, dynamic> params;

  /// The part of [params] a read-back can prove. For the service that builds
  /// the plan, and for tests; a provider asks [canReadBack] and [hasLanded].
  @visibleForTesting
  final Map<String, dynamic> proof;

  /// How many networks the write changes: the SSIDs a toggle matched, and 1
  /// otherwise.
  final int count;

  final Future<WifiWriteOutcome> Function() _send;
  final Future<bool> Function() _hasLanded;

  /// Whether there is anything to send. Nothing is confirmed without a SET.
  bool get hasChanges => params.isNotEmpty;

  /// Whether a write whose reply is lost can be confirmed by reading the
  /// router back. When it cannot, an unanswered write is reported unconfirmed.
  bool get canReadBack => proof.isNotEmpty;

  /// Issues the one SET and says whether the router answered.
  Future<WifiWriteOutcome> send() => _send();

  /// Whether the router now carries what this write changes, read back from
  /// it. Throws [ServiceError] when the read itself fails, which the caller
  /// treats as "not yet".
  Future<bool> hasLanded() => _hasLanded();
}

/// One network's SSID as a save would leave it, for the guest/main clash check
/// ([UspWifiSettingsService.ssidConflictBeforeSave]).
typedef _SsidAfterSave = ({bool isGuest, String ssid, bool changed});

/// Stateless service for transforming raw USP WiFi data into [WifiNetworkUIModel] list.
///
/// Cross-references three TR-181 collections:
///   - Device.WiFi.SSID.{i}          (ssid, enable, advertisement)
///   - Device.WiFi.AccessPoint.{i}   (security mode, passphrase, MAC control)
///   - Device.WiFi.Radio.{i}         (band, channel, bandwidth)
///
/// Relationship:
///   SSID.lowerLayers  → Radio instance path
///   AccessPoint.ssidReference → SSID instance path
class UspWifiSettingsService {
  final UspClient _usp;

  UspWifiSettingsService(this._usp);

  /// Builds a list of [WifiNetworkUIModel], one per SSID instance.
  ///
  /// Ordering follows the SSID instance ID sort (numeric), which matches
  /// the band ordering (e.g. SSID.1=2.4GHz, SSID.2=5GHz, SSID.3=6GHz).
  /// [buildWifiNetworks] from the L1 Wi-Fi read's [context]. A provider hands
  /// the context over and never opens it; the codegen tables stay here (#2168).
  List<WifiNetworkUIModel> buildWifiNetworksFrom(WifiCodegenContext context) {
    final (:radios, :ssids, :accessPoints) = context.raw;
    return buildWifiNetworks(
        ssids: ssids, accessPoints: accessPoints, radios: radios);
  }

  List<WifiNetworkUIModel> buildWifiNetworks({
    required WiFiSsids ssids,
    required WiFiAccessPoints accessPoints,
    required WiFiRadios radios,
  }) {
    // Build lookup maps with normalized trailing-dot paths
    final apBySsidRef = <String, WiFiAccessPoint>{};
    for (final ap in accessPoints.items) {
      final key = ensureTrailingDot(ap.ssidReference);
      if (key.isNotEmpty) apBySsidRef[key] = ap;
    }

    final radioByPath = <String, WiFiRadio>{};
    for (final r in radios.items) {
      radioByPath[ensureTrailingDot(r.instancePath)] = r;
    }

    logger.d('[USP][WiFi]: Building networks: '
        '${ssids.items.length} SSIDs, '
        '${accessPoints.items.length} APs, '
        '${radios.items.length} radios');

    final networks = <WifiNetworkUIModel>[];
    for (final ssid in ssids.items) {
      final ssidPath = ensureTrailingDot(ssid.instancePath);

      // Find matching AccessPoint via ssidReference
      final ap = apBySsidRef[ssidPath];

      // Find matching Radio via SSID.lowerLayers
      final radioPath = ensureTrailingDot(ssid.lowerLayers);
      final radio = radioByPath[radioPath];

      logger.d('[USP][WiFi]: SSID ${ssid.ssid}: '
          'AP=${ap?.instancePath ?? "none"}, '
          'radio=${radio?.operatingFrequencyBand ?? "none"}, '
          'alias=${ssid.alias ?? "none"}');

      // Guest detection via the canonical alias rule (see wifi_guest_detection).
      final isGuest = isGuestSsid(ssid);

      // Parse Security.ModesSupported comma-separated string into a list.
      // e.g. "None, WPA2-Personal, WPA3-Personal" → ['None', 'WPA2-Personal', 'WPA3-Personal']
      final supportedModes = _parseModesSupported(ap?.modesSupported ?? '');

      final band = normalizeWifiBand(radio?.operatingFrequencyBand ?? '');
      // DFS (IEEE 802.11h) channels must not appear when DFS is disabled. The
      // firmware leaves them in PossibleChannels regardless, so filter here —
      // before computing per-bandwidth lists — so both the dropdown and the
      // "N channels available" counts stay consistent.
      final dfsEnabled = radio?.ieee80211hEnabled ?? false;
      final possibleChannels = filterDfsChannels(
        parsePossibleChannels(radio?.possibleChannels ?? ''),
        band: band,
        dfsEnabled: dfsEnabled,
      );
      final supportedBandwidths = _parseSupportedBandwidths(
          radio?.supportedOperatingChannelBandwidths ?? '');

      final channelsPerBw = computeChannelsPerBandwidth(
        band: wifiBandOf(radio?.operatingFrequencyBand ?? ''),
        possibleChannels: possibleChannels,
        supportedBandwidths: supportedBandwidths,
      );

      networks.add(WifiNetworkUIModel(
        ssidRowId: uspRowId(ssid.instancePath),
        accessPointRowId: uspRowIdOrNull(ap?.instancePath),
        radioRowId: uspRowIdOrNull(radio?.instancePath),
        ssid: ssid.ssid,
        enabled: ssid.enable,
        ssidAdvertisementEnabled: ap?.ssidAdvertisementEnabled ?? true,
        supportedSecurityModes: supportedModes,
        securityMode: ap?.securityModeEnabled ?? '',
        openSecurityModes: wifiOpenSecurityModes,
        keyPassphrase: ap?.keyPassphrase ?? '',
        isGuest: isGuest,
        band: band,
        wifiBand: wifiBandOf(radio?.operatingFrequencyBand ?? ''),
        channel: radio?.channel ?? 0,
        channelBandwidth:
            settableBandwidth(radio?.operatingChannelBandwidth ?? ''),
        autoChannelEnable: radio?.autoChannelEnable ?? true,
        possibleChannels: possibleChannels,
        operatingStandards: radio?.operatingStandards ?? '',
        supportedStandards: radio?.supportedStandards ?? '',
        supportedBandwidths: {
          for (final bw in supportedBandwidths) settableBandwidth(bw),
        }.toList(),
        availableChannelsPerBandwidth: channelsPerBw,
      ));
    }

    return networks;
  }

  /// Builds [WifiQuickSetupNetwork] aggregates from the network list.
  ///
  /// Returns a record of (main, guest, isQuickSetup):
  ///   - `main`         — all non-guest networks combined; null if none exist.
  ///   - `guest`        — all guest networks combined; null if none exist.
  ///   - `isQuickSetup` — true when all main networks share the same `ssid`
  ///                      and `enabled` state. Mirrors the old JNAP logic but
  ///                      excludes `securityMode` since 6 GHz is forced to WPA3
  ///                      and would almost always differ from 2.4/5 GHz.
  ({
    WifiQuickSetupNetwork? main,
    WifiQuickSetupNetwork? guest,
    bool isQuickSetup
  }) buildQuickSetupNetworks(List<WifiNetworkUIModel> networks) {
    final mainNetworks = networks.where((n) => !n.isGuest).toList();
    final guestNetworks = networks.where((n) => n.isGuest).toList();

    // Quick Setup requires all networks (main AND guest) to share the same
    // enabled state and SSID within their group. If any group is inconsistent,
    // the aggregated view would be misleading — fall back to Advanced mode.
    bool isConsistent(List<WifiNetworkUIModel> nets) {
      if (nets.isEmpty) return true;
      final first = nets.first;
      return nets.every(
        (n) => n.enabled == first.enabled && n.ssid == first.ssid,
      );
    }

    final isQuickSetup =
        isConsistent(mainNetworks) && isConsistent(guestNetworks);

    return (
      main: mainNetworks.isEmpty
          ? null
          : _buildAggregate(mainNetworks, isGuest: false),
      guest: guestNetworks.isEmpty
          ? null
          : _buildAggregate(guestNetworks, isGuest: true),
      isQuickSetup: isQuickSetup,
    );
  }

  WifiQuickSetupNetwork _buildAggregate(
    List<WifiNetworkUIModel> networks, {
    required bool isGuest,
  }) {
    final first = networks.first;

    // The modes a save can write on every band, in the first network's order.
    // A band takes the mode Quick Setup writes on it, which on 6 GHz is WPA3
    // for a WPA2 / WPA3 choice (#2086); elsewhere it is the choice itself, so
    // on a dual-band group this is the intersection of what each band offers.
    final orderedModes = first.supportedSecurityModes
        .where((mode) => networks.every((n) => n.supportedSecurityModes
            .contains(quickSetupModeOnBand(band: n.band, selectedMode: mode))))
        .toList();

    // The mode shown is the choice whose save leaves every band as it is now,
    // so it is never one band's mode passed off as everyone's (#2086). The
    // first network's mode is tried first; with none that fits, the bands
    // differ and no mode is shown.
    bool fitsEveryBand(String mode) => networks.every((n) =>
        quickSetupModeOnBand(band: n.band, selectedMode: mode) ==
        n.securityMode);
    final securityMode = [first.securityMode, ...orderedModes]
            .where(fitsEveryBand)
            .firstOrNull ??
        '';

    // Likewise the name: one the bands share, or none when they differ.
    final ssid = networks.every((n) => n.ssid == first.ssid) ? first.ssid : '';

    // What the Quick Setup card notes for a mode: the bands a save writes
    // the group's security on that do not take the mode itself, each with
    // what it takes instead (#2086), worked out here so the card reads no
    // mode token (#2189).
    String? writtenElsewhere(String mode) {
      if (mode.isEmpty) return null;
      final notes = {
        for (final n in networks)
          if (n.accessPointRowId != null)
            if (quickSetupModeOnBand(band: n.band, selectedMode: mode)
                case final written when written != mode)
              '${n.bandDisplayName}: $written',
      };
      return notes.isEmpty ? null : notes.join(', ');
    }

    return WifiQuickSetupNetwork(
      isGuest: isGuest,
      ssid: ssid,
      securityMode: securityMode,
      keyPassphrase: first.keyPassphrase,
      supportedSecurityModes: orderedModes,
      ssidRows: networks.map((n) => n.ssidRowId).toList(),
      apRows: networks
          .where((n) => n.accessPointRowId != null)
          .map((n) => n.accessPointRowId!)
          .toList(),
      openSecurityModes: wifiOpenSecurityModes,
      writtenOnOtherBands: {
        for (final mode in {securityMode, ...orderedModes})
          if (writtenElsewhere(mode) case final note?) mode: note,
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Guest / main SSID clash (#2058)
  // ---------------------------------------------------------------------------

  /// The guest/main SSID clash the pending edits would save, or null (#2058).
  ///
  /// LinksysWRT 1.0 refuses a guest SSID equal to any band's main SSID, and a
  /// main SSID equal to any guest SSID (`ErrorGuestSSIDConflict`). FL-WRT
  /// refuses it across bands only while guest has never been turned on, and
  /// within a band always (bench 2026-12-07, FW 2.0.5.26120404,
  /// LinksysWRT#707). So the app checks it itself, before anything is sent.
  ///
  /// Only an SSID this save changes is checked, so a clash already on the
  /// router never blocks an unrelated save. It is compared with every SSID of
  /// the other kind as the save leaves them, enabled or not, exactly
  /// (case-sensitive, as 1.0). Main SSIDs equal to each other, and guest SSIDs
  /// equal to each other, stay allowed.
  ///
  /// The clash is an [InvalidInputError] whose `field` is
  /// [errorGuestSSIDConflict], as is the router's own refusal of one
  /// ([_ssidClashRefusals]), so the page shows one message for both.
  ///
  /// Static: it reads no router, so asking needs no USP client.
  static InvalidInputError? ssidConflictBeforeSave({
    required WifiSettingsSettings original,
    required WifiSettingsSettings current,
  }) =>
      _clashIn(current.quickSetupEnabled
          ? _ssidsAfterQuickSetup(original, current)
          : _ssidsAfterAdvanced(original.networks, current.networks));

  /// Every network's SSID as a per-network save leaves it, and whether the
  /// save changes it.
  static List<_SsidAfterSave> _ssidsAfterAdvanced(
    List<WifiNetworkUIModel> original,
    List<WifiNetworkUIModel> current,
  ) {
    final before = {for (final n in original) n.ssidRowId: n.ssid};
    return [
      for (final n in current)
        (
          isGuest: n.isGuest,
          ssid: n.ssid,
          changed: before[n.ssidRowId] != n.ssid,
        ),
    ];
  }

  /// Every network's SSID as a Quick Setup save leaves it.
  ///
  /// A group the save renames or turns on or off has its name written on all
  /// of its networks, as [saveQuickSetup] writes the SSID layer on either
  /// change. A group whose networks have their own names has no name until the
  /// user gives it one, and a toggle alone leaves those names (#2086). A
  /// network counts as changed when it ends with a name other than its own;
  /// the other group's networks keep theirs.
  static List<_SsidAfterSave> _ssidsAfterQuickSetup(
    WifiSettingsSettings original,
    WifiSettingsSettings current,
  ) {
    String? writes(
            WifiQuickSetupSettings? pending, WifiQuickSetupSettings? orig) =>
        pending != null &&
                pending.ssid.isNotEmpty &&
                (orig == null ||
                    pending.ssid != orig.ssid ||
                    pending.enabled != orig.enabled)
            ? pending.ssid
            : null;
    final main = writes(current.quickSetupMain, original.quickSetupMain);
    final guest = writes(current.quickSetupGuest, original.quickSetupGuest);
    return [
      for (final n in current.networks)
        if ((n.isGuest ? guest : main) case final written?)
          (isGuest: n.isGuest, ssid: written, changed: written != n.ssid)
        else
          (isGuest: n.isGuest, ssid: n.ssid, changed: false),
    ];
  }

  static InvalidInputError? _clashIn(List<_SsidAfterSave> ssids) {
    for (final s in ssids) {
      if (!s.changed || s.ssid.isEmpty) continue;
      if (ssids.any((o) => o.isGuest != s.isGuest && o.ssid == s.ssid)) {
        return const InvalidInputError(
          field: errorGuestSSIDConflict,
          detail: 'a guest SSID would equal a main SSID',
        );
      }
    }
    return null;
  }

  /// How FL-WRT's SSID setter refuses a write that would give a guest and a
  /// main network one SSID: the start of the refused leaf's message, under USP
  /// 7002. Read with [refusalNameIn].
  ///
  /// - `ErrorGuestSSIDConflict`, 1.0's name: linksys/feed_usp#104's wifidmd
  ///   check (LinksysWRT#707). It runs before the others, so on firmware with
  ///   it every guest/main clash answers this.
  /// - Without it (bench 2026-12-07, FW 2.0.5.26120404, through the app's own
  ///   usp-client): the same-radio duplicate, and wifidmd's EasyMesh-vs-
  ///   standalone checks, which fire only while guest has never been on.
  static const _ssidClashRefusals = [
    errorGuestSSIDConflict,
    'An instance with ssid (',
    "Can't assign because an easymesh node is present with SSID (",
    "Can't assign because an standalone AP is present with SSID (",
  ];

  /// How wifidmd's backhaul-AP refusal ends ([_ssidClashIn]).
  static const _backhaulRefusalEnd = ') is configured as backhaul AP.';

  /// [failures] as the guest/main SSID clash ([ssidConflictBeforeSave]), when
  /// the router refused the write for that; null for any other refusal.
  ///
  /// The pre-save check normally keeps such a write from being sent. This is
  /// for a clash the page could not see, such as a name another client
  /// changed after the page loaded. Under `allowPartial` the router may have
  /// applied the save's other leaves. The SSID, which is what the user is told
  /// about, did not land.
  ///
  /// The same-radio duplicate's start is shared by wifidmd's backhaul-AP
  /// refusal, `An instance with ssid (%s) is configured as backhaul AP.`
  /// (`src/wifi.c`, upstream 5a761150), also USP 7002 and not a guest/main
  /// clash. It is left out before the match (PR #2065 review).
  static InvalidInputError? _ssidClashIn(List<UspErrorDetail> failures) {
    final refusal = refusalNameIn([
      for (final f in failures)
        if (!f.errorMessage.endsWith(_backhaulRefusalEnd)) f,
    ], _ssidClashRefusals);
    if (refusal == null) return null;
    return InvalidInputError(
      field: errorGuestSSIDConflict,
      code: refusal.detail.errorCode,
      detail: refusal.detail.errorMessage,
    );
  }

  // ---------------------------------------------------------------------------
  // Save — Quick Setup
  // ---------------------------------------------------------------------------

  /// Plans a Quick Setup save: **one** SET, sent by the plan's `send`.
  ///
  /// Writes are gated by field-level diff against [original] so that firmware
  /// only receives the parameters the user actually changed:
  ///   - SSID params only when ssid name or enabled flag changed.
  ///   - AP params only when password, securityMode or enabled changed.
  ///
  /// This prevents `KeyPassphrase (Invalid value)` errors from firmware when
  /// the user toggles Guest enable without (re-)entering a passphrase.
  ///
  /// One SET because every WiFi SET reloads all radios: written one row at a
  /// time, each write waited ~25 s for a reload and the next landed mid-reload,
  /// so a name change stuck and the password did not (#1499, CLOUD_GUARDIANS
  /// #215). See [_writeOnce].
  WifiWritePlan saveQuickSetup({
    required WifiSettingsSettings original,
    required WifiSettingsSettings current,
    required WifiSettingsStatus status,
  }) {
    if (_clashIn(_ssidsAfterQuickSetup(original, current)) case final clash?) {
      throw clash;
    }
    final params = <String, dynamic>{};
    final proof = <String, dynamic>{};
    final groups = [
      (
        pending: current.quickSetupMain,
        orig: original.quickSetupMain,
        isGuest: false,
      ),
      (
        pending: current.quickSetupGuest,
        orig: original.quickSetupGuest,
        isGuest: true,
      ),
    ];

    for (final group in groups) {
      final pending = group.pending;
      if (pending == null) continue;
      final orig = group.orig;

      final aggregate = group.isGuest
          ? status.quickSetupGuestAggregate
          : status.quickSetupMainAggregate;
      if (aggregate == null) continue;

      // ── SSID layer — only when ssid name or enabled changed ────────────
      final ssidChanged = orig == null || orig.ssid != pending.ssid;
      final enabledChanged = orig == null || orig.enabled != pending.enabled;
      if (aggregate.ssidRows.isNotEmpty && (ssidChanged || enabledChanged)) {
        if (ssidChanged) {
          if (pending.ssid.isEmpty) {
            throw InvalidInputError(detail: 'SSID name cannot be empty');
          }
          if (pending.ssid.length > 32) {
            throw InvalidInputError(
                detail: 'SSID name cannot exceed 32 characters');
          }
        }
        for (final row in aggregate.ssidRows) {
          final p = row.serviceValue;
          // No name means the bands have their own, and keep them (#2086).
          if (pending.ssid.isNotEmpty) params['${p}SSID'] = pending.ssid;
          params['${p}Enable'] = pending.enabled;
          if (ssidChanged) proof['${p}SSID'] = pending.ssid;
          if (enabledChanged) proof['${p}Enable'] = pending.enabled;
        }
      }

      // ── AP layer — when password, securityMode, or enabled changed ─────
      // enabled is mirrored onto AccessPoint.Enable alongside SSID.Enable
      // because SSID.Enable alone does not stop broadcasting on this
      // firmware (see #972).
      final passwordChanged = orig == null || orig.password != pending.password;
      final modeChanged =
          orig == null || orig.securityMode != pending.securityMode;
      if (aggregate.apRows.isNotEmpty &&
          (passwordChanged || modeChanged || enabledChanged)) {
        // Build a band lookup: AccessPoint → band string.
        // Used to apply the 6 GHz security override (Wi-Fi 6E mandates WPA3).
        final bandByAp = <RowId, String>{
          for (final n in current.networks)
            if (n.accessPointRowId != null) n.accessPointRowId!: n.band,
        };
        // Each row's mode as the router holds it now, so a coerced 6 GHz
        // mode that equals it is not mistaken for a change it can prove.
        final modeByAp = <RowId, String>{
          for (final n in original.networks)
            if (n.accessPointRowId != null) n.accessPointRowId!: n.securityMode,
        };

        // Whether the security layer (mode + passphrase) needs writing.
        // When only `enabled` changed we mirror AccessPoint.Enable without
        // re-sending security params, so an enable toggle never mutates the
        // security mode (e.g. the 6 GHz WPA3 override).
        final securityChanged = passwordChanged || modeChanged;
        for (final row in aggregate.apRows) {
          final p = row.serviceValue;
          final band = bandByAp[row] ?? '';
          // A mode left as it was is each band's own, which is not one mode
          // when the bands differ (#2086).
          final securityMode = (modeChanged ? null : modeByAp[row]) ??
              quickSetupModeOnBand(
                band: band,
                selectedMode: pending.securityMode,
              );
          if (enabledChanged) {
            params['${p}Enable'] = pending.enabled;
            proof['${p}Enable'] = pending.enabled;
          }
          if (securityChanged) {
            params['${p}Security.ModeEnabled'] = securityMode;
            if (modeByAp[row] != securityMode) {
              proof['${p}Security.ModeEnabled'] = securityMode;
            }
            // Omit an empty passphrase so firmware does not reject it: an
            // open mode needs none, and a switch between WPA modes keeps
            // the router's own (#1720).
            if (pending.password.isNotEmpty) {
              params['${p}Security.KeyPassphrase'] = pending.password;
            }
          }
        }
      }
    }
    return _plan(params, 'WiFi Quick Setup update', proof: proof);
  }

  // ---------------------------------------------------------------------------
  // Save — Advanced
  // ---------------------------------------------------------------------------

  /// Plans an Advanced save (per-network): **one** SET, sent by `send`.
  ///
  /// One SET across every network and layer, for the reason in [_writeOnce].
  /// Its outcome can still be [WifiWriteOutcome.unanswered] — the reply lost to
  /// the reload it caused — so the caller asks [WifiWritePlan.hasLanded]
  /// instead of reporting a failure.
  ///
  /// Validation runs while the plan is built, so a bad value throws before any
  /// SET goes out.
  WifiWritePlan saveAdvanced({
    required List<WifiNetworkUIModel> original,
    required List<WifiNetworkUIModel> current,
  }) {
    if (_clashIn(_ssidsAfterAdvanced(original, current)) case final clash?) {
      throw clash;
    }
    final params = <String, dynamic>{};
    final proof = <String, dynamic>{};
    for (var i = 0; i < current.length; i++) {
      final curr = current[i];
      final orig = original.length > i ? original[i] : null;

      // Skip unchanged networks.
      if (orig != null && orig == curr) continue;

      // ── SSID layer ─────────────────────────────────────────────────────
      if (orig == null ||
          orig.enabled != curr.enabled ||
          orig.ssid != curr.ssid) {
        final ssid = curr.ssidRowId.serviceValue;
        params['${ssid}Enable'] = curr.enabled;
        params['${ssid}SSID'] = curr.ssid;
        if (orig == null || orig.enabled != curr.enabled) {
          proof['${ssid}Enable'] = curr.enabled;
        }
        if (orig == null || orig.ssid != curr.ssid) {
          proof['${ssid}SSID'] = curr.ssid;
        }
      }

      // ── AccessPoint layer ───────────────────────────────────────────────
      // Mirror the enabled flag onto AccessPoint.Enable alongside SSID.Enable:
      // on this firmware SSID.Enable alone does not stop the AP broadcasting,
      // so the enable state must be written to both layers (see #972).
      //
      // Each field is gated on its own diff so a pure enable toggle sends
      // only AccessPoint.Enable and never re-writes the security mode or the
      // advertisement flag (mirrors saveQuickSetup's AP gating).
      final ap = curr.accessPointRowId?.serviceValue;
      final enabledChanged = orig == null || orig.enabled != curr.enabled;
      final securityChanged = orig == null ||
          orig.keyPassphrase != curr.keyPassphrase ||
          orig.securityMode != curr.securityMode;
      final broadcastChanged = orig == null ||
          orig.ssidAdvertisementEnabled != curr.ssidAdvertisementEnabled;
      if (ap != null &&
          (enabledChanged || securityChanged || broadcastChanged)) {
        // Apply the 6 GHz security override (Wi-Fi 6E mandates WPA3), the
        // same way saveQuickSetup does, so both save paths write a
        // firmware-valid mode on 6 GHz. Skip the override for enable-only
        // toggles (securityChanged false) so the mode is never re-written.
        final securityMode = securityChanged && curr.securityMode.isNotEmpty
            ? quickSetupModeOnBand(
                band: curr.band,
                selectedMode: curr.securityMode,
              )
            : null;
        if (enabledChanged) {
          params['${ap}Enable'] = curr.enabled;
          proof['${ap}Enable'] = curr.enabled;
        }
        if (securityMode != null) {
          params['${ap}Security.ModeEnabled'] = securityMode;
          // A password-only change resends the current mode: it proves
          // nothing (CLOUD_GUARDIANS#215).
          if (orig?.securityMode != securityMode) {
            proof['${ap}Security.ModeEnabled'] = securityMode;
          }
        }
        if (securityChanged && curr.keyPassphrase.isNotEmpty) {
          params['${ap}Security.KeyPassphrase'] = curr.keyPassphrase;
        }
        if (broadcastChanged) {
          params['${ap}SSIDAdvertisementEnabled'] =
              curr.ssidAdvertisementEnabled;
          proof['${ap}SSIDAdvertisementEnabled'] =
              curr.ssidAdvertisementEnabled;
        }
      }

      // ── Radio layer ─────────────────────────────────────────────────────
      final radio = curr.radioRowId?.serviceValue;
      if (radio != null &&
          (orig == null ||
              orig.operatingStandards != curr.operatingStandards ||
              orig.channelBandwidth != curr.channelBandwidth ||
              orig.channel != curr.channel ||
              orig.autoChannelEnable != curr.autoChannelEnable)) {
        if (curr.operatingStandards.isNotEmpty) {
          params['${radio}OperatingStandards'] = curr.operatingStandards;
          if (orig?.operatingStandards != curr.operatingStandards) {
            proof['${radio}OperatingStandards'] = curr.operatingStandards;
          }
        }
        if (curr.channelBandwidth.isNotEmpty) {
          params['${radio}OperatingChannelBandwidth'] = curr.channelBandwidth;
          if (orig?.channelBandwidth != curr.channelBandwidth) {
            proof['${radio}OperatingChannelBandwidth'] = curr.channelBandwidth;
          }
        }
        params['${radio}AutoChannelEnable'] = curr.autoChannelEnable;
        if (orig?.autoChannelEnable != curr.autoChannelEnable) {
          proof['${radio}AutoChannelEnable'] = curr.autoChannelEnable;
        }
        // Only a manual channel is ours to prove; on auto the firmware picks.
        if (!curr.autoChannelEnable) {
          params['${radio}Channel'] = curr.channel;
          if (orig?.channel != curr.channel) {
            proof['${radio}Channel'] = curr.channel;
          }
        }
      }
    }
    return _plan(params, 'WiFi Advanced update', proof: proof);
  }

  // ---------------------------------------------------------------------------
  // Mutations — WiFi Radio quick actions (from Dashboard cards)
  // ---------------------------------------------------------------------------

  /// Plans a WiFi radio's channel and auto-channel change.
  ///
  /// Already one SET, but a channel change reloads the radio like any other
  /// WiFi write, so its reply can be lost the same way: the outcome is returned
  /// for the caller to read back rather than reporting a failure at 30 s.
  ///
  /// On auto channel the proof is `AutoChannelEnable` alone: the dialog sends
  /// the radio's current channel with it, and the firmware then picks another,
  /// so a landed write would never read that channel back.
  WifiWritePlan updateRadioChannel(
    RowId radio, {
    required int channel,
    required bool autoChannel,
  }) {
    final path = radio.serviceValue;
    return _plan(
        {
          '${path}Channel': channel,
          '${path}AutoChannelEnable': autoChannel,
        },
        'Update radio channel',
        allowPartial: false,
        proof: {
          if (!autoChannel) '${path}Channel': channel,
          '${path}AutoChannelEnable': autoChannel,
        });
  }

  /// Toggles all networks with a given SSID name on or off across all bands.
  ///
  /// Finds all SSID instances matching [ssidName] and toggles both their
  /// SSID.Enable and the matching AccessPoint.Enable. Writing both layers is
  /// required because SSID.Enable alone does not stop the AP broadcasting on
  /// this firmware (see #972). The AccessPoint match is resolved via
  /// AccessPoint.SSIDReference → SSID.instancePath.
  ///
  /// Both layers go out in **one** SET, for the reason in [_writeOnce].
  ///
  /// Returns the plan; its [WifiWritePlan.count] is the number of SSIDs
  /// matched, 0 (and no SET) when none was.
  /// [toggleSsidsByName] on the L1 Wi-Fi read's [context] (#2168).
  WifiWritePlan toggleSsidsByNameIn(
          WifiCodegenContext context, String ssidName, bool enable) =>
      toggleSsidsByName(
          context.raw.ssids, context.raw.accessPoints, ssidName, enable);

  WifiWritePlan toggleSsidsByName(
    WiFiSsids ssids,
    WiFiAccessPoints accessPoints,
    String ssidName,
    bool enable,
  ) {
    final ssidPaths = ssids.items
        .where((s) => s.ssid == ssidName)
        .map((s) => s.instancePath)
        .toList();

    if (ssidPaths.isEmpty) {
      return _plan(const {}, 'Toggle SSIDs', proof: const {}, count: 0);
    }

    // Resolve AccessPoint paths whose SSIDReference points at a matched SSID.
    final matchedSsidPathSet = ssidPaths.map(ensureTrailingDot).toSet();
    final apPaths = accessPoints.items
        .where((ap) =>
            matchedSsidPathSet.contains(ensureTrailingDot(ap.ssidReference)))
        .map((ap) => ap.instancePath)
        .toList();

    final params = <String, dynamic>{
      for (final p in ssidPaths) '${p}Enable': enable,
      for (final p in apPaths) '${p}Enable': enable,
    };
    // Every Enable written is the change, so all of it is proof.
    return _plan(params, 'Toggle SSIDs',
        proof: params, count: ssidPaths.length);
  }

  WifiWritePlan _plan(
    Map<String, dynamic> params,
    String label, {
    required Map<String, dynamic> proof,
    bool allowPartial = true,
    int count = 1,
  }) =>
      WifiWritePlan(
        params: params,
        proof: proof,
        count: count,
        send: () => _writeOnce(params, label, allowPartial: allowPartial),
        hasLanded: () => isApplied(proof),
      );

  /// Sends [params] as **one** SET and says whether the router answered.
  ///
  /// **One SET.** Every WiFi SET reloads all the radios on FL-WRT 2.0 (#1000,
  /// bench 2.0.2), so a save split into several SETs only ever had a live
  /// connection under the first. One SET means one reload: on the bench the new
  /// SSIDs were on the air in 15 s, against 40 s for two SETs.
  ///
  /// **[allowPartial] is true for a SET that spans tables, and has to be.** The
  /// OBUSPA broker refuses an atomic SET across more than one USP Service with
  /// 7005; SSID, AccessPoint and Radio rows together do (the same wall
  /// `PnpService.saveWifi` and `_saveIpv6Settings` hit). A Radio-only write is
  /// one service, so it stays atomic and cannot half-apply. A per-leaf failure
  /// the router does report still throws.
  ///
  /// Returns [WifiWriteOutcome.unanswered] when the request never got an
  /// answer ([isUnansweredWifiWrite]) — the reply was lost to the reload.
  /// `UspClient` throws that write (#1666), and its message says so; read from
  /// the text, not the type, because a 401 is thrown the same way and must
  /// still fail. A refusal throws: a router that answered applied nothing.
  /// Nothing to write is [WifiWriteOutcome.confirmed] with no SET at all.
  Future<WifiWriteOutcome> _writeOnce(
    Map<String, dynamic> params,
    String label, {
    required bool allowPartial,
  }) async {
    if (params.isEmpty) return WifiWriteOutcome.confirmed;
    try {
      final result = await _usp.set(params, allowPartial: allowPartial);
      final parsed = UspResultParser.parseSetResult(result);
      _throwIfParsedNotSuccess(parsed, label);
      return WifiWriteOutcome.confirmed;
    } catch (e) {
      if (e is ServiceError) rethrow;
      if (isUnansweredWifiWrite(e.toString())) {
        logger.i('[USP][WiFi]: $label unanswered — the WiFi reloaded under '
            'the request');
        return WifiWriteOutcome.unanswered;
      }
      throw mapUspErrorToServiceError(e);
    }
  }

  /// Whether the router now carries the values in [written] — a plan's
  /// [WifiWritePlan.proof], for a write whose own answer never arrived.
  ///
  /// Read back through the generated models rather than the raw leaves, because
  /// they already normalise the firmware's `true` / `"true"` / `"1"` into one
  /// `bool`; a raw compare would call a landed write "not yet".
  ///
  /// **Passphrases are not compared.** TR-181 reads `KeyPassphrase` back empty,
  /// and they went out in the same SET as everything else, so the rest landing
  /// means they did — the rule `PnpService.isWifiApplied` follows.
  ///
  /// **Fails closed.** Nothing comparable reads as NOT applied: with no changed
  /// value to look at, a "yes" would be a guess, and #215's false success was
  /// exactly that guess.
  ///
  /// Throws [ServiceError] when the read itself fails; the caller treats that
  /// as "not yet" while the radios settle.
  Future<bool> isApplied(Map<String, dynamic> written) async {
    bool wants(String table) => written.keys.any((k) =>
        k.startsWith('Device.WiFi.$table.') && !k.endsWith('KeyPassphrase'));
    final needSsids = wants('SSID');
    final needAps = wants('AccessPoint');
    final needRadios = wants('Radio');
    if (!needSsids && !needAps && !needRadios) return false;

    final WiFiSsids? ssids;
    final WiFiAccessPoints? aps;
    final WiFiRadios? radios;
    try {
      ssids = needSsids ? await WiFiSsids.fetch(_usp) : null;
      aps = needAps ? await WiFiAccessPoints.fetch(_usp) : null;
      radios = needRadios ? await WiFiRadios.fetch(_usp) : null;
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }

    // A row with every value blank is a row the router has not filled in yet
    // (usp-codegen 0.17 dropped it), so it reads as missing below.
    final readBack = <String, Object?>{
      for (final s in (ssids?.items ?? const <WiFiSsid>[])
          .where((s) => !isEmptyWiFiSsid(s))) ...{
        '${s.instancePath}SSID': s.ssid,
        '${s.instancePath}Enable': s.enable,
      },
      for (final a in (aps?.items ?? const <WiFiAccessPoint>[])
          .where((a) => !isEmptyWiFiAccessPoint(a))) ...{
        '${a.instancePath}Enable': a.enable,
        '${a.instancePath}Security.ModeEnabled': a.securityModeEnabled,
        '${a.instancePath}SSIDAdvertisementEnabled': a.ssidAdvertisementEnabled,
      },
      for (final r in (radios?.items ?? const <WiFiRadio>[])
          .where((r) => !isEmptyWiFiRadio(r))) ...{
        '${r.instancePath}Channel': r.channel,
        // Read as the page reads it, and as it is written: `320MHz-1` /
        // `320MHz-2` are the width `320MHz` (#2111).
        '${r.instancePath}OperatingChannelBandwidth':
            settableBandwidth(r.operatingChannelBandwidth),
        '${r.instancePath}OperatingStandards': r.operatingStandards,
        '${r.instancePath}AutoChannelEnable': r.autoChannelEnable,
      },
    };

    final compared =
        written.entries.where((e) => !e.key.endsWith('KeyPassphrase'));
    // A row it wrote is missing: the router answered without its tables. FW
    // 2.0.2 answers a WiFi GET with no rows at all while the radios reload
    // (bench 2026-10-07: `{}` in ~18 ms, every read from 30 s to 60 s after a
    // rename). That is the router not there yet, not the router holding the
    // old values, so it is a failed read — the caller retries, and never takes
    // it as a refusal.
    final missing = compared.where((e) => !readBack.containsKey(e.key));
    if (missing.isNotEmpty) {
      throw NetworkError(
          detail: 'WiFi read-back had no row for ${missing.first.key}');
    }
    return compared.every((e) => readBack[e.key] == e.value);
  }

  /// Throws the appropriate [ServiceError] when [parsed] is not a complete
  /// success: a guest/main SSID clash the router refused ([_ssidClashIn]), or
  /// the batch error. [label] prefixes the error summary.
  void _throwIfParsedNotSuccess(UspSetResult parsed, String label) {
    switch (parsed) {
      case UspSuccess():
        return;
      case UspPartialSuccess(failures: final f):
        throw _ssidClashIn(f) ??
            WritePartlyRefusedError(
              summary: '$label partial failure: ${f.first.errorMessage}',
              refusals: writeRefusalsOf(f),
            );
      case UspFailure(errors: final e):
        throw _ssidClashIn(e) ??
            WriteRefusedError(
              summary: '$label failed: ${e.first.errorMessage}',
              refusals: writeRefusalsOf(e),
            );
    }
  }
}

/// Parses a comma-separated TR-181 Security.ModesSupported string into a trimmed list.
/// e.g. "None, WPA2-Personal, WPA3-Personal" → ['None', 'WPA2-Personal', 'WPA3-Personal']
///
/// Enterprise modes are dropped (#1046). They authenticate against a RADIUS
/// server, and the app has no UI for its address, port or secret, so a user
/// who picked one would be left with a mode the app cannot finish setting up.
/// FW 2.0 lists them on the guest AccessPoints but not on the main ones, so
/// this leaves guest offering the same modes as main.
///
/// This excludes Enterprise rather than allowing a fixed set, so a future
/// non-Enterprise mode the firmware adds still reaches the picker.
List<String> _parseModesSupported(String raw) {
  if (raw.isEmpty) return [];
  return raw
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty && !s.contains('Enterprise'))
      .toList();
}

/// Parses a TR-181 SupportedOperatingChannelBandwidths string.
/// e.g. "Auto,20MHz,40MHz,80MHz" → ['Auto', '20MHz', '40MHz', '80MHz']
List<String> _parseSupportedBandwidths(String raw) {
  if (raw.isEmpty) return [];
  return raw
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
}

/// The security modes that need no passphrase: TR-181's `None`, and `OWE`,
/// the token the firmware takes for Enhanced Open. Only the service reads mode
/// tokens; the page models are handed this set and ask it (#2189).
const wifiOpenSecurityModes = {'None', _enhancedOpen};

const _enhancedOpen = 'OWE';

/// How a Quick Setup security choice lands on each band.
///
/// Quick Setup applies one security mode to a whole group of networks (main or
/// guest). 6 GHz (Wi-Fi 6E) takes only WPA3 or Enhanced Open, so a 6 GHz band
/// is saved with the nearest of those, as 1.x does (`simpleModeSecurityType`):
///   - an open choice (None / Enhanced Open) → `OWE`
///   - any other choice                      → `WPA3-Personal`
///
/// `OWE` is the TR-181 token firmware accepts for Enhanced Open. Every other
/// band is saved with the choice itself.
///
/// The security mode a Quick Setup save writes on a [band] network for the
/// [selectedMode] the user chose.
String quickSetupModeOnBand({
  required String band,
  required String selectedMode,
}) {
  if (!band.contains('6')) return selectedMode;
  return {...wifiOpenSecurityModes, ''}.contains(selectedMode)
      ? _enhancedOpen
      : 'WPA3-Personal';
}
