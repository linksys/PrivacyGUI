import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/card_density.dart';
import 'package:privacy_gui/page/_shared/models/card_form_choice.dart';
import 'package:privacy_gui/page/dashboard/models/live_card_column.dart';
import 'package:privacy_gui/page/dashboard/models/usp_widget_specs.dart';
import 'package:sliver_dashboard/sliver_dashboard.dart';

/// The cards the Live dashboard lists beside its map (#2145): the cards in the
/// user's grid, one under another, at the width of one column.
void main() {
  LayoutItem item(String id, {int x = 0, int y = 0, int w = 6, int h = 3}) =>
      LayoutItem(id: id, x: x, y: y, w: w, h: h);

  // Decided 2026-12-21: the panel is about what the whole network is doing
  // and what can be done to it. A card that shows a setting or an inventory is
  // still a page away, in the menu, and the topology card is the map itself.
  test('the panel lists what the network is doing, and leaves the rest', () {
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

    expect(column.map((slot) => slot.id),
        ['device_info', 'network_status', 'wifi_networks']);
  });

  test('of every card there is, these nine', () {
    final column = liveCardColumn(
      [
        for (final (i, spec) in UspWidgetSpecs.all.indexed)
          item(spec.id, y: i * 3),
      ],
      slotCount: 12,
    );

    // Which cards, not their order: the order is the grid's, pinned above.
    expect(
        column.map((slot) => slot.id),
        unorderedEquals([
          'device_info',
          'network_status',
          'system_status',
          'wifi_networks',
          'device_analytics',
          'network_health',
          'wifi_performance',
          'traffic_analysis',
          'channel_finder',
        ]));
  });

  test('cards come in the order the grid shows them: row by row, left first',
      () {
    // Stored in an order unlike the screen's, as a grid's items can be after a
    // drag.
    final column = liveCardColumn(
      [
        item('network_status', x: 0, y: 3),
        item('wifi_networks', x: 6, y: 0),
        item('channel_finder', x: 0, y: 0),
      ],
      slotCount: 12,
    );

    expect(
      column.map((slot) => slot.id),
      ['channel_finder', 'wifi_networks', 'network_status'],
    );
  });

  // Decided 2026-12-21: the router's details are the master's main facts, so
  // they head the panel wherever the grid has them. The connected devices are
  // left out: the map draws every one of them.
  test('the router\'s details come first, wherever the grid has them', () {
    final column = liveCardColumn(
      [
        item('network_status'),
        item('wifi_networks', x: 6),
        item('connected_devices', y: 3),
        item('device_info', y: 6),
      ],
      slotCount: 12,
    );

    expect(column.map((slot) => slot.id),
        ['device_info', 'network_status', 'wifi_networks']);
  });

  // The column is one card wide, as a phone's grid is, so each card is as tall
  // as the phone grid makes it: rows of 120px with a 16px gap between them.
  test('a card is as tall as the phone grid makes it', () {
    final column =
        liveCardColumn([item('network_status', h: 3)], slotCount: 12);

    expect(column.single.height, 392); // 3 × 120 + 2 × 16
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

    final column = liveCardColumn([popup], slotCount: 12);

    expect(column.single.height, 120);
    expect(column.single.fitsContent, isFalse,
        reason:
            'a popup tile is one row by the user\'s choice, not by its content');
  });

  // Decided 2026-12-18: a card in the column is as tall as its content, so it
  // does not scroll inside a box the desktop grid sized for another width. A
  // ceiling still holds — a list such as the DHCP reservations has no end of its
  // own — and it is the tallest the card may be dragged on the desktop grid.
  test(
      'a card is as tall as its content, up to its tallest on the desktop grid',
      () {
    final column =
        liveCardColumn([item('network_status', h: 3)], slotCount: 12);

    expect(column.single.fitsContent, isTrue);
    // network_status: 6 rows, 6 × 120 + 5 × 16
    expect(column.single.maxHeight, 800);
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

    expect(column.map((slot) => slot.fitsContent), everyElement(isFalse));
    expect(column.first.height, 528); // 4 × 120 + 3 × 16
    expect(column.last.height, 664); // 5 × 120 + 4 × 16
  });

  test('a card this build does not know is left out', () {
    // A package card: nothing says what it shows, so it is not one of the
    // cards the panel is for.
    final column =
        liveCardColumn([item('package:weather', h: 2)], slotCount: 12);

    expect(column, isEmpty);
  });
}
