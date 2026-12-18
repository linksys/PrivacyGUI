@Tags(['layout-gate', 'overflow'])
library;

import 'package:flutter_test/flutter_test.dart';

import '../../../layout_gate/families/live_card_column_family.dart';
import '../../../layout_gate/sweep.dart';
import '../../../util/app_test_fonts.dart';
import '../../../util/dashboard/dashboard_card_probe.dart';

/// The cards in the Live dashboard's column (#2145), each as tall as its content
/// up to the tallest the desktop grid allows it. What the family measures, and
/// why no other card sweep does, is in `live_card_column_family.dart`.
void main() {
  setUpAll(() async {
    await loadAppFonts();
  });

  test('sweeps every card the column sizes by its content', () {
    // Everything but the topology card and the five with tabs. A card joining
    // or leaving this list changes what is swept, so it is a diff here rather
    // than a silent change in the cell count.
    expect(liveColumnFitCardIds, [
      'stats_panel',
      'device_info',
      'network_status',
      'lan_info',
      'ethernet_ports',
      'connected_devices',
      'wifi_status',
      'wifi_networks',
      'time_settings',
      'dhcp_reservations',
      'port_forwarding',
      'firewall_overview',
      'channel_finder',
    ]);
  });

  test('none of which has tabs, so tab 0 is each card whole', () {
    // The family has no tab axis. A card that gains tabs while the column still
    // sizes it by its content would have tabs nobody measures; this is where
    // that fails, and the fix is the column's list of tabbed cards.
    expect(liveColumnFitCardIds.where((id) => tabCountFor(id) > 1), isEmpty);
  });

  // 13 cards at two widths in 26 locales.
  runOverflowSweep(family: LiveCardColumnFamily(), expectedCellCount: 676);
}
