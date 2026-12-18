import 'package:sliver_dashboard/sliver_dashboard.dart';

import 'card_grid_geometry.dart';
import 'usp_layout_envelope.dart';
import 'usp_widget_specs.dart';

/// One card in the Live dashboard's column (#2145): which card, and how many
/// pixels tall to draw it.
typedef LiveCardSlot = ({String id, double height});

/// The cards the Live dashboard lists beside its map, from the grid the user
/// arranged: [layout] is that grid, [slotCount] columns wide.
///
/// The column is one card wide, as the phone grid is, so a card is as tall as
/// the phone grid makes it. That is the height of the form the user picked for
/// it — a card shrunk to its popup form stays one row — and it comes from the
/// same scale the grid itself applies on the way down to a phone, so the two
/// cannot disagree.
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
      if (item.id != _topologyCardId)
        (id: item.id, height: dashboardRowsToHeight(item.h)),
  ];
}

/// The map is the topology, so its card would only repeat it.
const _topologyCardId = 'topology';
