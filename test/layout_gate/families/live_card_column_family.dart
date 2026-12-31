/// The Live dashboard's card column (#2145): every card the column sizes by its
/// content, at the two widths the column is drawn at, in every locale. Since
/// 2026-12-31 the column lists eight cards, five of them tabbed, so three; and
/// each is drawn in Live's frame, open: its title row, then its body under the
/// ceiling, which is the body's (`LiveCardFrame`).
///
/// ## Why no other card family covers it
///
/// Every other family pumps a card into a box of a fixed height. The column gives
/// a card a ceiling instead — the tallest the desktop grid lets it be dragged —
/// and the card is as tall as its content (decided 2026-12-18). That is a second
/// path through `DashboardCardTemplate`: a shrink-wrapped column, a body that may
/// be shorter than the space it has, and a scroll region with no floor. A body that
/// cannot shrink-wrap — a chart that fills whatever it is given — either throws on
/// that path or stretches to the ceiling, and neither shows up in a box of fixed
/// height.
///
/// No card here has tabs: the column keeps every tabbed card at a fixed height,
/// because the first sweep of this family found that the second to fourth tabs
/// of `system_status` and `device_analytics` stretch to the ceiling. So there is
/// no tab axis, and the suite pins that none is needed.
///
/// What is not new is the width. Both widths here are at least as wide as the
/// narrowest the grid sweep realizes for the same cards, and that sweep measures
/// them in all 26 locales. This family is about height, and about the path.
///
/// ## Two widths
///
/// - `column`: [kLiveCardColumnWidth] less the pane's padding, 368px. The desktop
///   column and the tablet drawer are the same width, so one coordinate is both.
/// - `sheet`: the phone's bottom sheet, which is the screen's width less the same
///   padding, at the narrowest phone the product supports. 288px. The narrowest
///   card is where text wraps most, so it is where content is tallest.
///
/// ## Every locale
///
/// Unlike the forced-form sweep, which takes three locales because the strings
/// were already swept at its widths, the dimension added here is the height the
/// strings need. That is set by the strings, so all 26 are swept.
///
/// ## The premise
///
/// A card at its ceiling has more content than room, so something in it has to
/// scroll. A card at its ceiling with nothing to scroll did not size itself by its
/// content: it filled the space, which is what a chart card does, and it belongs
/// with the cards the column keeps at a fixed height. [onCardSettled] fails
/// it with that instruction, because no overflow would ever be reported for it.
///
/// ## No allowlist
///
/// The path did not exist before #2145, so there is no inherited debt to
/// grandfather. The verdict is the runner's zero tolerance.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/dashboard/models/display_mode.dart';
import 'package:privacy_gui/page/dashboard/models/live_card_column.dart';
import 'package:privacy_gui/page/dashboard/models/usp_layout_envelope.dart';
import 'package:privacy_gui/page/dashboard/models/usp_widget_specs.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_pane.dart';
import 'package:privacy_gui/page/_shared/components/dashboard_card_template.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_card_frame.dart';
import 'package:privacy_gui/page/dashboard/factories/usp_widget_factory.dart';
import 'package:sliver_dashboard/sliver_dashboard.dart' show LayoutItem;
import 'package:ui_kit_library/ui_kit.dart' show AppSpacing;

import '../../util/dashboard/dashboard_card_probe.dart';
import '../sweep.dart';
import 'card_sweep_cell.dart';

/// The cards the column sizes by their content, in the column's order.
///
/// Read off [liveCardColumn] for a grid holding every card, so the sweep and the
/// column cannot disagree about which cards fit.
final List<String> liveColumnFitCardIds = [
  for (final slot in liveCardColumn(
    [
      for (final (index, spec) in UspWidgetSpecs.all.indexed)
        LayoutItem(
          id: spec.id,
          x: 0,
          y: index,
          w: UspLayoutEnvelope.desktopSlotCount,
          h: spec.getConstraints(DisplayMode.normal).minHeightRows,
        ),
    ],
    slotCount: UspLayoutEnvelope.desktopSlotCount,
  ))
    if (slot.fitsContent) slot.id,
];

/// The two widths the column draws a card at. See the library header.
final List<CardWidthCase> liveColumnWidthCases = [
  CardWidthCase(
    // The narrowest screen that shows the column beside the map.
    screenWidth: 906,
    cardWidth: kLiveCardColumnWidth - 2 * AppSpacing.lg,
    columnSpan: UspLayoutEnvelope.mobileSlotCount,
    label: 'column',
  ),
  CardWidthCase(
    screenWidth: kMinSupportedScreenWidth,
    cardWidth: kMinSupportedScreenWidth - 2 * AppSpacing.lg,
    columnSpan: UspLayoutEnvelope.mobileSlotCount,
    label: 'sheet',
  ),
];

class LiveCardColumnFamily extends CardOverflowFamily {
  LiveCardColumnFamily();

  @override
  String get name => 'card.live_column';

  @override
  List<String> get axisNames => const ['card', 'width', 'px'];

  @override
  Iterable<OverflowSweepCell> enumerateCells() => cells;

  late final List<CardSweepCell> cells = [
    for (final id in liveColumnFitCardIds)
      for (final wc in liveColumnWidthCases)
        for (final locale in AppLocalizations.supportedLocales)
          CardSweepCell(
            axes: {'card': id, 'width': wc.label, 'px': wc.widthKey},
            locale: locale,
            cardId: id,
            widthCase: wc,
            // The body's ceiling, and room above it for the frame's title row
            // and below it for the card's footer: the column limits the body.
            rows: _ceilingRows(id) + _frameRows,
            rowsAreCeiling: true,
            // As Live draws it: the grid's card in Live's frame, open.
            cardOverride: DashboardCardFrameScope(
              frame: LiveCardFrame(
                slot: _slotOf(id),
                open: true,
                onToggle: () {},
                tabs: liveCardTabs[id],
              ),
              child:
                  UspWidgetFactory().buildWidget(id, cardWidth: wc.cardWidth)!,
            ),
            // Read by [onCardSettled] for the card's own box.
            repaintKey: GlobalKey(),
          ),
  ];

  @override
  Future<void> onCardSettled(WidgetTester tester, CardSweepCell cell) async {
    // The body, which is what the column gives a ceiling to.
    final card = find.byKey(ValueKey('live-card-body-${cell.cardId}'));
    final height = tester.getSize(card).height;
    final ceiling = _slotOf(cell.cardId).maxHeight;
    if (height < ceiling - 0.5) return;
    final scrolls = tester
        .stateList<ScrollableState>(
            find.descendant(of: card, matching: find.byType(Scrollable)))
        .any((s) =>
            s.position.axis == Axis.vertical && s.position.maxScrollExtent > 0);
    if (scrolls) return;
    fail('"${cell.cardId}" ${cell.widthLabel} in ${cell.tag} is as tall as its '
        'ceiling (${ceiling.toStringAsFixed(0)}px) and nothing in it scrolls, '
        'so it filled the space instead of sizing itself by its content. If its '
        'body fills whatever it is given, as a chart does, the column has to '
        'keep it at a fixed height: see `_tabbedCards` in '
        'lib/page/dashboard/models/live_card_column.dart.');
  }
}

/// The ceiling in grid rows: the tallest the desktop grid lets the card be.
///
/// [liveCardColumn] states it in pixels, and the cell takes rows; the throw is
/// what keeps the two from describing different ceilings.
/// Rows for the frame around a body: its title row above, and a footer below.
const _frameRows = 2;

/// The column's slot for [id], as [liveCardColumn] gives it from a grid holding
/// every card.
LiveCardSlot _slotOf(String id) => liveCardColumn(
      [
        for (final (index, spec) in UspWidgetSpecs.all.indexed)
          LayoutItem(
            id: spec.id,
            x: 0,
            y: index,
            w: UspLayoutEnvelope.desktopSlotCount,
            h: spec.getConstraints(DisplayMode.normal).minHeightRows,
          ),
      ],
      slotCount: UspLayoutEnvelope.desktopSlotCount,
    ).singleWhere((slot) => slot.id == id);

int _ceilingRows(String id) {
  final rows = UspWidgetSpecs.getById(id)!
      .getConstraints(DisplayMode.normal)
      .maxHeightRows;
  final slot = liveCardColumn(
    [LayoutItem(id: id, x: 0, y: 0, w: 12, h: 1)],
    slotCount: UspLayoutEnvelope.desktopSlotCount,
  ).singleWhere((slot) => slot.id == id);
  if (dashboardCardHeight(rows) != slot.maxHeight) {
    throw StateError('the column gives "$id" a ${slot.maxHeight}px ceiling, '
        'which is not the ${dashboardCardHeight(rows)}px of its $rows rows');
  }
  return rows;
}
