import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/card_density.dart';
import 'package:privacy_gui/page/_shared/models/card_form_choice.dart';
import 'package:privacy_gui/page/dashboard/models/live_card_column.dart';
import 'package:sliver_dashboard/sliver_dashboard.dart';

/// The cards the Live dashboard lists beside its map (#2145): the cards in the
/// user's grid, one under another, at the width of one column.
void main() {
  LayoutItem item(String id, {int x = 0, int y = 0, int w = 6, int h = 3}) =>
      LayoutItem(id: id, x: x, y: y, w: w, h: h);

  test('the topology card is left out, because the map is the topology', () {
    final column = liveCardColumn(
      [item('device_info'), item('topology', y: 3), item('wifi_status', y: 6)],
      slotCount: 12,
    );

    expect(column.map((slot) => slot.id), ['device_info', 'wifi_status']);
  });

  test('cards come in the order the grid shows them: row by row, left first',
      () {
    // Stored in an order unlike the screen's, as a grid's items can be after a
    // drag.
    final column = liveCardColumn(
      [
        item('lan_info', x: 0, y: 3),
        item('wifi_status', x: 6, y: 0),
        item('device_info', x: 0, y: 0),
      ],
      slotCount: 12,
    );

    expect(
      column.map((slot) => slot.id),
      ['device_info', 'wifi_status', 'lan_info'],
    );
  });

  // The column is one card wide, as a phone's grid is, so each card is as tall
  // as the phone grid makes it: rows of 120px with a 16px gap between them.
  test('a card is as tall as the phone grid makes it', () {
    final column = liveCardColumn([item('device_info', h: 3)], slotCount: 12);

    expect(column.single.height, 392); // 3 × 120 + 2 × 16
  });

  test('a card the user shrank to its popup form stays one row tall', () {
    final popup = LayoutItem(
      id: 'wifi_status',
      x: 0,
      y: 0,
      w: 6,
      h: 3,
      extra: const CardFormChoice(density: CardDensity.popup).writeInto(null),
    );

    final column = liveCardColumn([popup], slotCount: 12);

    expect(column.single.height, 120);
  });
}
