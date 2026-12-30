import 'package:flutter/material.dart';
import 'package:privacy_gui/core/utils/wifi.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/models/wifi_connection_info.dart';
import 'package:privacy_gui/page/_shared/utils/mesh_backhaul_link.dart';
import 'package:ui_kit_library/ui_kit.dart';

// Re-export core wifi utilities for convenience
// Note: formatSpeed is in NetworkUtils, not here
export 'package:privacy_gui/core/utils/wifi.dart'
    show
        rcpiToRssi,
        rssiToRcpi,
        getWifiSignalLevel,
        NodeSignalLevel,
        signalThresholdRSSI,
        rssiExcellent,
        rssiGood,
        rssiFair,
        SignalTier,
        getSignalTier,
        computeSNR,
        normalizeSNR,
        RadioClientSample,
        RadioClientStats,
        aggregateRadioClientStats;

/// UI utilities for WiFi signal display.
class WiFiUtils {
  static IconData getWifiSignalIconData(
      BuildContext context, int? signalStrength) {
    switch (getWifiSignalLevel(signalStrength)) {
      case NodeSignalLevel.excellent:
        return AppFontIcons.signalWifi4Bar;
      case NodeSignalLevel.good:
        return AppFontIcons.networkWifi3Bar;
      case NodeSignalLevel.fair:
        return AppFontIcons.networkWifi2Bar;
      case NodeSignalLevel.poor:
        return AppFontIcons.networkWifi1Bar;
      case NodeSignalLevel.none:
        return AppFontIcons.signalWifi0Bar;
      case NodeSignalLevel.wired:
        return AppFontIcons.ethernet;
    }
  }
}

/// UI extensions for [NodeSignalLevel].
extension NodeSignalLevelExt on NodeSignalLevel {
  String resolveLabel(BuildContext context) {
    return switch (this) {
      NodeSignalLevel.excellent => loc(context).excellent,
      NodeSignalLevel.good => loc(context).good,
      NodeSignalLevel.poor => loc(context).poor,
      NodeSignalLevel.fair => loc(context).fair,
      NodeSignalLevel.wired => loc(context).wired,
      NodeSignalLevel.none => '',
    };
  }

  Color? resolveColor(BuildContext context) {
    final appColorScheme = Theme.of(context).extension<AppColorScheme>();
    return switch (this) {
      NodeSignalLevel.excellent =>
        appColorScheme?.semanticSuccess ?? Colors.green,
      NodeSignalLevel.good => appColorScheme?.semanticSuccess ?? Colors.green,
      NodeSignalLevel.poor => Theme.of(context).colorScheme.error,
      NodeSignalLevel.fair => Theme.of(context).colorScheme.error,
      NodeSignalLevel.wired => Theme.of(context).colorScheme.onSurface,
      NodeSignalLevel.none => Colors.black,
    };
  }
}

// ─── SignalTier UI helpers ──────────────────────────────────────────────────

/// UI extensions for [SignalTier] (performance analytics).
extension SignalTierExt on SignalTier {
  /// Localized tier label for display in the View layer.
  String resolveLabel(BuildContext context) => switch (this) {
        SignalTier.excellent => loc(context).excellent,
        SignalTier.good => loc(context).good,
        SignalTier.fair => loc(context).fair,
        SignalTier.weak => loc(context).weak,
      };

  /// Tier-appropriate color from the current color scheme.
  Color resolveColor(ColorScheme cs) => switch (this) {
        SignalTier.excellent => cs.primary,
        SignalTier.good => cs.tertiary,
        SignalTier.fair => Colors.orange,
        SignalTier.weak => cs.error,
      };
}

/// Bar color based on RSSI value.
Color rssiColor(int rssi, ColorScheme cs) =>
    getSignalTier(rssi).resolveColor(cs);

/// The band line of a Wi-Fi client: `MLO (2.4GHz + 5GHz)` for a client on
/// MLO, its band otherwise, null when neither is known (#1686 item 2).
///
/// A display label only, shared by the device list and the device detail
/// page. It never replaces [WifiConnectionInfo.band], which the device
/// filter, the analytics band split and the PDF group by.
String? wifiBandLabel(BuildContext context, WifiConnectionInfo? wifi) {
  final mloBands = wifi?.mloBands;
  if (mloBands != null && mloBands.isNotEmpty) {
    return loc(context).mloBands(mloBands.join(' + '));
  }
  return wifi?.band;
}

/// A mesh backhaul's medium in the viewer's language (#2019): `Ethernet` for a
/// wired link, `WiFi` for any other medium firmware names, and null when it
/// names none.
///
/// The one rule for every screen that names a backhaul medium — node detail,
/// the topology's tree row and popup, and the diagnostics tiles — so none of
/// them prints firmware's `LinkType` string or a word the others do not. The
/// caller decides what null shows: `unknown` where the tile must say
/// something, nothing where a row can be left out.
String? meshBackhaulMediumLabel(BuildContext context, String? linkType) {
  if (!hasNamedMeshBackhaulMedium(linkType)) return null;
  return isMeshBackhaulEthernet(linkType)
      ? loc(context).ethernet
      : loc(context).wifi;
}

/// Localizes device/firmware WiFi values that are plain UI words, for DISPLAY
/// only. The original value is still used as the stored value / map key by
/// callers; technical tokens (WPA2-Personal, 20MHz, 802.11..., channel numbers)
/// are returned unchanged.
String wifiDisplayValue(BuildContext context, String value) {
  switch (value) {
    case 'Auto':
      return loc(context).auto;
    case 'None':
      return loc(context).none;
    case 'Mixed':
      return loc(context).mixed;
    case 'OWE':
      // Firmware reports Enhanced Open as the TR-181 token 'OWE'. Show the
      // Wi-Fi standard label instead of the raw token; like WPA2/WPA3-Personal
      // it is a technical term and is not localized.
      return 'Enhanced Open';
    default:
      return value;
  }
}
