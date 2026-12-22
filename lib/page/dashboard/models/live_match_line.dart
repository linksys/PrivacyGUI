import 'package:privacy_gui/core/utils/oui_lookup.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/utils/device_classifier.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_state.dart';
import 'package:ui_kit_library/ui_kit.dart';

// The lines Live writes under a marked item's name (#2145): what made it
// match, so the map says why the item is lit (Austin, 2026-12-22).
//
// Only a marked item carries one. A line under every name read as too much
// on a map; a line under the items a search or a filter lit answers the one
// question the light raises.

/// The field a search found [node] by, as the viewer sees it.
///
/// The fields are `TopologySearch`'s, in its order: the name, then the
/// subtitle as drawn ([renderedSubtitle]), then the MAC or device id. The name
/// gives no line, since it is already the line above; a subtitle gives only
/// the part of it that matched, so an address is not cut off by the band after
/// it.
String? liveSearchLine(
  GraphNode node,
  String query, {
  String? renderedSubtitle,
}) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return null;
  if (node.name.toLowerCase().contains(needle)) return null;
  final subtitle = renderedSubtitle ?? node.extra ?? '';
  for (final part in subtitle.split(' · ')) {
    if (part.toLowerCase().contains(needle)) return part.trim();
  }
  for (final key in const ['mac', 'deviceId']) {
    final value = node.metadata?[key];
    if (value is String && value.toLowerCase().contains(needle)) return value;
  }
  return null;
}

/// [device]'s value on each dimension [filter] sets, at most two, in the order
/// the filter lists its dimensions; null while none is set.
///
/// A dimension the device has no value on is left out rather than written
/// blank: the filter can still keep such a device — it keeps every device on
/// a node that cannot be attributed, for one.
String? liveFilterLine(
  ClientDevice device,
  DeviceFilterConfig filter, {
  required AppLocalizations l,
  required String Function(DeviceCategory category) categoryLabel,
}) {
  final rssi = device.signalStrength;
  final values = <String?>[
    if (filter.status != DeviceStatusFilter.all)
      device.isActive ? l.online : l.offline,
    if (filter.connections.isNotEmpty) device.isWifi ? l.wifi : l.ethernet,
    if (filter.nodeIds.isNotEmpty) device.parentNodeName,
    if (filter.deviceCategories.isNotEmpty)
      categoryLabel(DeviceClassifier.classifyClient(device)),
    if (filter.privateMac != PrivateMacFilter.all)
      OuiLookup.isRandomizedMac(device.mac) ? l.privateMac : l.publicMac,
    if (filter.signals.isNotEmpty || filter.includeUnknownSignal)
      rssi == null ? null : l.signalStrengthDbm(rssi.toString()),
    if (filter.ssidNames.isNotEmpty) device.ssidName,
    if (filter.bands.isNotEmpty) device.band,
  ];
  final kept = [
    for (final value in values)
      if (value != null && value.isNotEmpty) value,
  ];
  return kept.isEmpty ? null : kept.take(2).join(' · ');
}
