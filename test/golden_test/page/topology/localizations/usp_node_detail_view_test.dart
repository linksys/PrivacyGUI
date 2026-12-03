import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:ui_kit_library/ui_kit.dart';
import 'package:privacy_gui/page/local_network/providers/lan_data_provider.dart';
import 'package:privacy_gui/page/topology/views/usp_node_detail_view.dart';

import '../../../golden_framework/golden_runner.dart';
import '../../../golden_framework/golden_test_config.dart';
import '../../../../mocks/provider_overrides/mock_dhcp.dart';
import '../../../../mocks/provider_overrides/mock_node_light.dart';
import '../../../../mocks/provider_overrides/mock_topology.dart';
import '../../../../mocks/test_data/scenes/node_light_scene_data.dart';
import '../../../../mocks/test_data/scenes/topology_scene_data.dart';

void main() {
  runViewGoldenTests(
    GoldenTestConfig(
      viewName: 'node_detail',
      view: () => const UspNodeDetailView(deviceId: '11:22:33:44:55:66'),
      shell: ShellType.custom,
      // This page is taller than the 800px default at every width, so the
      // default was cropping it — silently, because both sides of a golden
      // comparison get cropped identically. Content extent measured across all
      // 7 states x 26 locales x 480/1080/1280: 1045px at phone480
      // (`slave_offline`, `vi` — 245px below the fold, and `en` is 1036px),
      // 838px at screen1080, 895px at desktop1280. Only `not_found` fits in 800
      // at every width.
      //
      // #1465's two-chip header is what made this visible, not what caused it.
      // Its wrapped chip pair adds ~28px at desktop1280 in the ten
      // long-translation locales, which was finally enough to carry the diff
      // past `diffThreshold` and file #1482; subtract those 28px and three
      // states are still over the fold, and phone480's 245px is untouched by it.
      //
      // 1200 rather than the measured 1045 because that is what the sibling
      // `usp_device_detail_view_test.dart` uses, and what `detail_view_probe.dart`
      // calls "the height the device-detail goldens use" — the two detail pages
      // are worth photographing on one canvas.
      height: 1200,
      states: {
        'master_with_devices': (overrides) => overrides.addAll(
              nodeDetailOverrides(masterNodeWithDevices),
            ),
        'slave_offline': (overrides) => overrides.addAll(
              nodeDetailOverrides(slaveNodeOffline),
            ),
        // The offline extender FL-WRT 2.0 produces (#1443): how long it has been
        // offline under the badge, its upstream node unknown, and the address
        // placeholder in the Network card. `slave_offline` above has no stamp,
        // so it photographs "Offline duration unknown".
        'slave_offline_from_hosts': (overrides) => overrides.addAll(
              nodeDetailOverrides(slaveNodeOfflineForGolden),
            ),
        // LAN IPv6 global address — rendered without a scope badge.
        'global_ipv6': (overrides) => overrides.addAll(
              nodeDetailOverrides(slaveNodeGlobalIpv6),
            ),
        // LAN IPv6 link-local only — leading icon swapped for a scope badge.
        'link_local_ipv6': (overrides) => overrides.addAll(
              nodeDetailOverrides(slaveNodeLinkLocalIpv6),
            ),
        // Backhaul reporting a PHY rate and a last-contact time, the pair the
        // card's bottom row is built for (`usp_node_detail_view.dart:516`) — no
        // other state here sets either field, which is why #1302's report never
        // saw that row. Visual coverage only: the overflow itself is gated by
        // `test/page/topology/views/usp_node_detail_backhaul_overflow_test.dart`,
        // which sweeps 320/1241/1280 — none of them widths this suite renders
        // by default.
        //
        // And this state is why the `height` above is not cosmetic. Measured on
        // the old 800px surface, the last-contact tile's own rect: it ended at
        // 785-793px at phone480 and screen1080, just inside the frame, but at
        // desktop1280 it ended at 825px with only its caption line above the
        // fold — and after #1465's wrap the caption went under too (`ru`: caption
        // top 817.5px). The row this state exists to photograph had stopped being
        // in the photograph, in the widest layout, in ten locales.
        'slave_backhaul_timing': (overrides) => overrides.addAll(
              nodeDetailOverrides(slaveNodeWithBackhaulTiming),
            ),
        'empty_devices': (overrides) => overrides.addAll(
              nodeDetailOverrides(masterNodeEmptyDevices),
            ),
        // The router's LAN rows, which come from the LAN interface (#1722): one
        // IPv4 and one routable IPv6. Only one IPv6 row fits, as
        // `routerLanData` explains: the tallest locales would be cropped at
        // phone480 with two.
        'master_lan_addresses': (overrides) => overrides.addAll([
              ...nodeDetailOverrides(masterNodeEmptyDevices),
              lanDataProvider
                  .overrideWith(() => FixedLanDataNotifier(routerLanData)),
            ]),
        'not_found': (overrides) => overrides.addAll(
              nodeDetailOverrides(nodeNotFoundState),
            ),
        // The router after the user named it (#1691): the location is the name.
        'master_named': (overrides) => overrides.addAll(
              nodeDetailOverrides(masterNodeNamed),
            ),
        // Blink (#1899). The router's actions card with Blink above Reboot and
        // Factory Reset; then the start in flight (Blink busy), the 20 s
        // countdown with Stop, and the stop in flight (Stop busy).
        'master_blink_idle': (overrides) => overrides.addAll([
              ...nodeDetailOverrides(masterNodeEmptyDevices),
              ...nodeLightOverrides(nodeLightsWithRows),
            ]),
        'master_blink_starting': (overrides) => overrides.addAll([
              ...nodeDetailOverrides(masterNodeEmptyDevices),
              ...nodeLightOverrides(nodeLightsWithRows,
                  blink: routerBlinkStarting),
            ]),
        'master_blinking': (overrides) => overrides.addAll([
              ...nodeDetailOverrides(masterNodeEmptyDevices),
              ...nodeLightOverrides(nodeLightsWithRows, blink: routerBlinking),
            ]),
        'master_blink_stopping': (overrides) => overrides.addAll([
              ...nodeDetailOverrides(masterNodeEmptyDevices),
              ...nodeLightOverrides(nodeLightsWithRows,
                  blink: routerBlinkStopping),
            ]),
        // An agent with no node action of its own: the actions card holds
        // Blink alone, which no other state shows.
        'slave_blink_only': (overrides) => overrides.addAll([
              ...nodeDetailOverrides(agentNodeWithoutActions),
              ...nodeLightOverrides(nodeLightsWithRows),
            ]),
        // The router's node light card (#1900): night mode off, every range
        // dark, the default window, and a schedule written elsewhere that is
        // not one window.
        'master_lights_always_on': (overrides) => overrides.addAll([
              ...nodeDetailOverrides(masterNodeEmptyDevices),
              ...nodeLightOverrides(routerLightsAlwaysOn),
            ]),
        'master_lights_always_off': (overrides) => overrides.addAll([
              ...nodeDetailOverrides(masterNodeEmptyDevices),
              ...nodeLightOverrides(routerLightsAlwaysOff),
            ]),
        'master_lights_scheduled': (overrides) => overrides.addAll([
              ...nodeDetailOverrides(masterNodeEmptyDevices),
              ...nodeLightOverrides(routerLightsScheduled),
            ]),
        'master_lights_schedule_elsewhere': (overrides) => overrides.addAll([
              ...nodeDetailOverrides(masterNodeEmptyDevices),
              ...nodeLightOverrides(routerLightsScheduleElsewhere),
            ]),
      },
      interactions: {
        // The pen after the router's name opens the name-only dialog, prefilled
        // and with Reset on. Found by identifier, so the same in every locale.
        'dialog_edit_router_name': Interaction(
          setup: (overrides) => overrides.addAll(
            nodeDetailOverrides(masterNodeNamed),
          ),
          steps: (tester) async {
            await tester
                .tap(find.bySemanticsIdentifier('node-detail-edit-name'));
            await pumpOverlayIn(tester);
          },
        ),
        // The node light dialog (#1900), opened from Change. On the default
        // window it opens on Night mode with both hour pickers.
        'dialog_node_lights_scheduled': Interaction(
          setup: (overrides) => overrides.addAll([
            ...nodeDetailOverrides(masterNodeEmptyDevices),
            ...nodeLightOverrides(routerLightsScheduled),
          ]),
          steps: _openNodeLights,
        ),
        // Opened on Always on: no hour pickers.
        'dialog_node_lights_always_on': Interaction(
          setup: (overrides) => overrides.addAll([
            ...nodeDetailOverrides(masterNodeEmptyDevices),
            ...nodeLightOverrides(routerLightsAlwaysOn),
          ]),
          steps: _openNodeLights,
        ),
        // A schedule written elsewhere: the default hours and the note that
        // saving replaces it.
        'dialog_node_lights_schedule_elsewhere': Interaction(
          setup: (overrides) => overrides.addAll([
            ...nodeDetailOverrides(masterNodeEmptyDevices),
            ...nodeLightOverrides(routerLightsScheduleElsewhere),
          ]),
          steps: _openNodeLights,
        ),
        // Both pickers on the same hour: the error under Turn on at, and
        // Save off.
        'dialog_node_lights_same_hours': Interaction(
          setup: (overrides) => overrides.addAll([
            ...nodeDetailOverrides(masterNodeEmptyDevices),
            ...nodeLightOverrides(routerLightsScheduled),
          ]),
          steps: (tester) async {
            await _openNodeLights(tester);
            await _pickHour(tester, 'node-light-on-at', 20);
          },
        ),
        // A save that stopped part-way: the dialog stays open with the
        // reason and the line that part of it landed.
        'dialog_node_lights_partly_applied': Interaction(
          setup: (overrides) => overrides.addAll([
            ...nodeDetailOverrides(masterNodeEmptyDevices),
            ...nodeLightOverrides(routerLightsScheduled,
                // A Set that did not answer in time after an earlier one
                // landed: the likely way a three-Set save stops part-way.
                saveError: const SavePartlyAppliedError(TimeoutError())),
          ]),
          steps: (tester) async {
            await _openNodeLights(tester);
            await _pickHour(tester, 'node-light-off-at', 22);
            await tester.tap(find.bySemanticsIdentifier('node-light-save'));
            await tester.pump(const Duration(milliseconds: 100));
            await pumpOverlayIn(tester);
          },
        ),
      },
    ),
  );
}

/// Taps Change on the node light card and waits for the dialog.
Future<void> _openNodeLights(WidgetTester tester) async {
  final change = find.bySemanticsIdentifier('node-light-change');
  await tester.ensureVisible(change);
  await tester.tap(change);
  await pumpOverlayIn(tester);
}

/// Sets the hour picker [identifier] to [hour], as choosing it from the menu
/// does, without the menu, which closes before the photograph.
Future<void> _pickHour(WidgetTester tester, String identifier, int hour) async {
  tester
      .widget<AppDropdown<int>>(find.byWidgetPredicate(
          (w) => w is AppDropdown<int> && w.identifier == identifier))
      .onChanged!(hour);
  await tester.pump();
}
