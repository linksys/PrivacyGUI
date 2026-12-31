import 'dart:math' as math;

import 'package:privacy_gui/page/_shared/models/card_density.dart';
import 'package:privacy_gui/page/_shared/models/card_form_choice.dart';
import 'package:sliver_dashboard/sliver_dashboard.dart';

import 'card_grid_geometry.dart';
import 'display_mode.dart';
import 'usp_layout_envelope.dart';
import 'usp_widget_specs.dart';

/// One card in the Live dashboard's column (#2145): which card, and how tall.
///
/// A card that [fitsContent] is drawn at its own height, up to [maxHeight], and
/// scrolls inside only past that. One that does not is drawn [height] tall,
/// the height the desktop grid scales down to the phone's width.
typedef LiveCardSlot = ({
  String id,
  double height,
  bool fitsContent,
  double maxHeight,
});

/// The cards the Live dashboard lists beside its map: every card of
/// [liveCardIds], in that order, whether or not the grid the user arranged
/// holds it (decided 2026-12-31). [layout] is that grid, [slotCount] columns
/// wide; Live hands it the desktop grid at every width, so the column is the
/// same however it was opened (decided 2026-12-18).
///
/// A card the grid holds keeps the grid's say over it: its height, and the
/// popup form the user may have shrunk it to. One it does not hold is at its
/// spec's preferred size, as a new grid would place it.
///
/// A card is as tall as its content (decided 2026-12-18), so it does not
/// scroll inside a box the desktop grid sized for another width. The ceiling
/// is the tallest the card may be dragged on the desktop grid.
///
/// Two kinds of card keep a fixed [LiveCardSlot.height] instead, the height
/// the desktop grid scales down to the phone's width:
/// - the tabbed cards in [_tabbedCards]: most of their tabs are charts that
///   fill the height they are given, so have none of their own, and one height
///   for every tab keeps a switch of tab from moving the cards below;
/// - a card the user shrank to its popup form, which is one row by their
///   choice.
///
/// A size the user set on the phone grid itself is not read: it belongs to
/// that grid, and reading it would make the column depend on which grid was
/// last on screen.
List<LiveCardSlot> liveCardColumn(
  List<LayoutItem> layout, {
  required int slotCount,
}) {
  LayoutItem? onPhone(List<LayoutItem> items, int fromCols, String id) =>
      UspWidgetSpecs.scaleLayout(
        items,
        fromCols,
        UspLayoutEnvelope.mobileSlotCount,
      ).where((item) => item.id == id).firstOrNull;
  final held = {for (final item in layout) item.id};
  // The ones the grid does not hold, at their preferred size on a desktop.
  final placed = UspWidgetSpecs.createLayoutForCards([
    for (final id in liveCardIds)
      if (!held.contains(id)) id
  ]);
  return [
    for (final id in liveCardIds)
      if (held.contains(id)
              ? onPhone(layout, slotCount, id)
              : onPhone(placed, UspLayoutEnvelope.desktopSlotCount, id)
          case final item?)
        _slotFor(item),
  ];
}

LiveCardSlot _slotFor(LayoutItem item) {
  final height = dashboardRowsToHeight(item.h);
  // Every id in [liveCardIds] is a registered card.
  final spec = UspWidgetSpecs.getById(item.id)!;
  final popup =
      CardFormChoice.readFrom(item.extra)?.density == CardDensity.popup;
  if (popup || _tabbedCards.contains(item.id)) {
    return (id: item.id, height: height, fitsContent: false, maxHeight: height);
  }
  final tallest = dashboardRowsToHeight(
      spec.getConstraints(DisplayMode.normal).maxHeightRows);
  return (
    id: item.id,
    height: height,
    fitsContent: true,
    maxHeight: math.max(tallest, height),
  );
}

/// The cards with tabs.
///
/// Pinned by `dashboard_card_live_column_overflow_test.dart`, which lays every
/// other card out at its own height in the column: a card added to the
/// dashboard that cannot do that fails there until it is listed here, and one
/// that gains tabs fails its inventory.
const _tabbedCards = {
  'network_health',
  'wifi_performance',
  'traffic_analysis',
  'system_status',
  'device_analytics',
};

/// The cards Live lists beside its map, in this order: what the map cannot
/// draw of the network's state as it changes (Austin, 2026-12-31). Outside
/// in, now before then: the Internet, the link's health and its traffic; the
/// Wi‑Fi networks, their bands and their channels; the router; the last day.
///
/// Left out, because the map already shows it or a tap on the map does: the
/// topology, which the map is; the connected devices, every one of which the
/// map draws; the KPI tiles, whose figures the map shows; the router's
/// details, which a tap on the router opens. Left out, and a page away in the
/// menu: the settings — the LAN, its ports, the radios' settings, time, DHCP
/// reservations, port forwarding and the firewall — and the package cards.
const liveCardIds = [
  'network_status',
  'network_health',
  'traffic_analysis',
  'wifi_networks',
  'wifi_performance',
  'channel_finder',
  'system_status',
  'device_analytics',
];

/// The tabs Live shows of a tabbed card, by index, where it shows only some
/// (Austin, 2026-12-31): the device analytics' trend and activity, the last
/// day, since the map already draws the devices' distribution and their
/// signal.
const liveCardTabs = <String, List<int>>{
  'device_analytics': [2, 3],
};
