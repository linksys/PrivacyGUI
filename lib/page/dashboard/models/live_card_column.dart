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

/// The cards the Live dashboard lists beside its map, from the grid the user
/// arranged: [layout] is that grid, [slotCount] columns wide. Live hands it the
/// desktop grid at every width, so the column is the same however it was
/// opened (decided 2026-12-18).
///
/// A card is as tall as its content (decided 2026-12-18), so it does not
/// scroll inside a box the desktop grid sized for another width. The ceiling
/// is the tallest the card may be dragged on the desktop grid, because some
/// content has no end of its own — the DHCP reservations are one row per
/// reservation.
///
/// Three kinds of card keep a fixed [LiveCardSlot.height] instead, the height
/// the desktop grid scales down to the phone's width:
/// - the tabbed cards in [_tabbedCards]: most of their tabs are charts that
///   fill the height they are given, so have none of their own, and one height
///   for every tab keeps a switch of tab from moving the cards below;
/// - a card the user shrank to its popup form, which is one row by their
///   choice;
/// - a card this build has no spec for — a package card — which nothing says
///   can fit.
///
/// A size the user set on the phone grid itself is not read: it belongs to
/// that grid, and reading it would make the column depend on which grid was
/// last on screen.
List<LiveCardSlot> liveCardColumn(
  List<LayoutItem> layout, {
  required int slotCount,
}) {
  // The order the grid shows them in, top row first and left first within a
  // row, which is not necessarily the order the grid stores them in.
  final inGridOrder = [...layout]
    ..sort((a, b) => a.y != b.y ? a.y.compareTo(b.y) : a.x.compareTo(b.x));
  final onPhone = UspWidgetSpecs.scaleLayout(
    inGridOrder,
    slotCount,
    UspLayoutEnvelope.mobileSlotCount,
  );
  return [
    for (final item in onPhone)
      if (item.id != _topologyCardId) _slotFor(item),
  ];
}

LiveCardSlot _slotFor(LayoutItem item) {
  final height = dashboardRowsToHeight(item.h);
  final spec = UspWidgetSpecs.getById(item.id);
  final popup =
      CardFormChoice.readFrom(item.extra)?.density == CardDensity.popup;
  if (spec == null || popup || _tabbedCards.contains(item.id)) {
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

/// The map is the topology, so its card would only repeat it.
const _topologyCardId = 'topology';
