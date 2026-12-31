import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/card_density.dart';
import 'package:privacy_gui/page/_shared/models/card_form_choice.dart';
import 'package:privacy_gui/page/dashboard/models/live_card_column.dart';
import 'package:privacy_gui/page/dashboard/models/usp_widget_specs.dart';
import 'package:sliver_dashboard/sliver_dashboard.dart';

/// The cards the Live dashboard lists beside its map (#2145): Live's own
/// eight, whatever the user's grid holds, one under another at the width of
/// one column.
void main() {
  LayoutItem item(String id, {int x = 0, int y = 0, int w = 6, int h = 3}) =>
      LayoutItem(id: id, x: x, y: y, w: w, h: h);

  // Decided 2026-12-31: what the map cannot draw of the network's state, and
  // all of it, whether or not the grid holds the card.
  test('Live lists its eight cards, in its own order, whatever the grid holds',
      () {
    final column = liveCardColumn(
      [
        item('stats_panel'),
        item('device_info', y: 3),
        item('network_status', y: 6),
        item('topology', y: 9),
        item('port_forwarding', y: 12),
        item('wifi_networks', y: 15),
      ],
      slotCount: 12,
    );

    expect(column.map((slot) => slot.id), liveCardIds);
  });

  test('an empty grid still lists all eight', () {
    expect(liveCardColumn(const [], slotCount: 12).map((slot) => slot.id),
        liveCardIds);
  });

  test('the order is Live\'s, not the grid\'s', () {
    final column = liveCardColumn(
      [
        item('channel_finder'),
        item('wifi_networks', x: 6),
        item('network_status', y: 3),
      ],
      slotCount: 12,
    );

    expect(column.map((slot) => slot.id), liveCardIds);
    expect(liveCardIds.first, 'network_status', reason: 'outside in');
  });

  // The map is the topology and draws every device; a tap on the router opens
  // its details; the KPI tiles' figures are on the map. The settings are a
  // page away, in the menu.
  test('of every card there is, these eight', () {
    final column = liveCardColumn(
      [
        for (final (i, spec) in UspWidgetSpecs.all.indexed)
          item(spec.id, y: i * 3),
      ],
      slotCount: 12,
    );

    expect(column.map((slot) => slot.id), [
      'network_status',
      'network_health',
      'traffic_analysis',
      'wifi_networks',
      'wifi_performance',
      'channel_finder',
      'system_status',
      'device_analytics',
    ]);
  });

  // The column is one card wide, as a phone's grid is, so each card is as tall
  // as the phone grid makes it: rows of 120px with a 16px gap between them.
  test('a card the grid holds is as tall as the phone grid makes it', () {
    final column =
        liveCardColumn([item('network_status', h: 3)], slotCount: 12);

    expect(column.first.id, 'network_status');
    expect(column.first.height, 392); // 3 × 120 + 2 × 16
  });

  test('a card the grid does not hold is as tall as a new grid would make it',
      () {
    final fresh = liveCardColumn(
        UspWidgetSpecs.createLayoutForCards(liveCardIds),
        slotCount: 12);

    expect(liveCardColumn(const [], slotCount: 12), fresh);
  });

  test('a card the user shrank to its popup form stays one row tall', () {
    final popup = LayoutItem(
      id: 'wifi_networks',
      x: 0,
      y: 0,
      w: 6,
      h: 3,
      extra: const CardFormChoice(density: CardDensity.popup).writeInto(null),
    );

    final slot = liveCardColumn([popup], slotCount: 12)
        .singleWhere((slot) => slot.id == 'wifi_networks');

    expect(slot.height, 120);
    expect(slot.fitsContent, isFalse,
        reason:
            'a popup tile is one row by the user\'s choice, not by its content');
  });

  // Decided 2026-12-18: a card in the column is as tall as its content, so it
  // does not scroll inside a box the desktop grid sized for another width. A
  // ceiling still holds, and it is the tallest the card may be dragged on the
  // desktop grid.
  test(
      'a card is as tall as its content, up to its tallest on the desktop grid',
      () {
    final slot =
        liveCardColumn([item('network_status', h: 3)], slotCount: 12).first;

    expect(slot.fitsContent, isTrue);
    // network_status: 6 rows, 6 × 120 + 5 × 16
    expect(slot.maxHeight, 800);
  });

  // Most of their tabs are charts that fill the height they are given, so have
  // no height of their own to fit; and one height for every tab keeps a switch
  // of tab from moving the cards below.
  test('the five tabbed cards keep the height the grid gives them', () {
    final column = liveCardColumn([
      item('network_health', h: 4),
      item('wifi_performance', h: 4, y: 4),
      item('traffic_analysis', h: 5, y: 8),
      item('system_status', h: 5, y: 13),
      item('device_analytics', h: 5, y: 18),
    ], slotCount: 12);
    LiveCardSlot slot(String id) => column.singleWhere((s) => s.id == id);

    for (final id in const [
      'network_health',
      'wifi_performance',
      'traffic_analysis',
      'system_status',
      'device_analytics',
    ]) {
      expect(slot(id).fitsContent, isFalse, reason: id);
    }
    expect(slot('network_health').height, 528); // 4 × 120 + 3 × 16
    expect(slot('device_analytics').height, 664); // 5 × 120 + 4 × 16
  });

  test('a card this build does not know is not listed', () {
    // A package card: nothing says what it shows, so it is not one of the
    // cards the panel is for.
    final column =
        liveCardColumn([item('package:weather', h: 2)], slotCount: 12);

    expect(column.map((slot) => slot.id), liveCardIds);
  });
}
