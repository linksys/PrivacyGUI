@Tags(['layout-gate'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart' show SvgPicture;
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/components/customs/circular_countdown_widget.dart';
import 'package:privacy_gui/components/styled/menus/widgets/app_menu_card.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/components/detail_widgets.dart';
import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_models.dart';
import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_snapshot.dart';
import 'package:privacy_gui/page/internet_settings/views/sections/auto_ipoe_section.dart';
import 'package:privacy_gui/page/devices/views/components/usp_device_filter_panel.dart';
import 'package:privacy_gui/page/devices/views/components/usp_device_list_tile.dart';
import 'package:privacy_gui/page/devices/views/components/usp_signal_strength_indicator.dart';
import 'package:privacy_gui/page/dhcp/views/components/usp_dhcp_active_leases_card.dart';
import 'package:privacy_gui/page/dhcp/views/components/usp_dhcp_reservations_detail_card.dart';
import 'package:privacy_gui/page/dhcp/views/components/usp_dhcp_server_info_card.dart';
import 'package:privacy_gui/page/instant_setup/views/components/pnp_isp_saving_progress.dart';
import 'package:privacy_gui/page/port_forwarding/views/components/usp_single_port_tab.dart';
import 'package:privacy_gui/page/port_forwarding/views/usp_port_forwarding_detail_view.dart';
import 'package:privacy_gui/page/shell/usp_top_bar.dart';
import 'package:privacy_gui/page/statistics/views/components/stats_section_card.dart';
import 'package:privacy_gui/page/statistics/views/sections/stats_device_distribution_section.dart';
import 'package:privacy_gui/page/statistics/views/sections/stats_system_gauges_section.dart';
import 'package:privacy_gui/page/statistics/views/sections/stats_traffic_monitor_section.dart';
import 'package:privacy_gui/page/statistics/views/usp_statistics_view.dart';
import 'package:privacy_gui/page/topology/views/components/backhaul_signal_indicator.dart';
import 'package:privacy_gui/page/wifi_settings/views/components/wifi_network_card.dart';
import 'package:privacy_gui/page/topology/views/usp_node_detail_view.dart';
import 'package:privacy_gui/page/wifi_settings/views/usp_wifi_settings_view.dart';
import 'package:sliver_dashboard/sliver_dashboard.dart' show SliverDashboard;
import 'package:ui_kit_library/ui_kit.dart';

import '../../mocks/test_data/scenes/auto_ipoe_scene_data.dart';
import '../../mocks/test_data/scenes/login_scene_data.dart';
import '../../util/dashboard/dashboard_card_probe.dart'
    show kMinSupportedScreenWidth;
import '../sweep.dart';
import 'page_surface_cases.dart';
import 'page_surface_family.dart';

/// The content box ui_kit grants a page at [screen] — the quantity the sweep's
/// widths are chosen against.
///
/// Calls `AppLayoutConfig.margin` rather than restating the six margins, for the
/// reason `stats_section_probe.dart:41` gives: a copy of production's numbers is a
/// second source of truth that goes stale without failing.
double _contentWidth(double screen) =>
    screen - AppLayoutConfig.margin(screen) * 2;

/// The page family's oracle (#1349).
///
/// `layout-gate` and **not** `overflow`, like the three oracles before it
/// (`ratchet_test.dart`, `sweep_test.dart`, `dashboard_card_gate_test.dart`): the
/// `overflow` tag means "pumps cells and asserts zero overflow", and this file
/// asserts things *about* a sweep. The arithmetic in the skill doc — `--tags
/// overflow` measures exactly what naming the sweep files measures — is what would
/// break if this joined the pre-commit selector.
///
/// ## What this file is for, and why the sweep cannot do its job
///
/// `page_surface_overflow_test.dart` is green when sixty-two cases fit. It is *also*
/// green when sixty-two cases never render: `PageSurfaceCase.requires` is what stands
/// between those, and a list is deletable in silence. That is #1364/#1366 stated
/// once more — three separate premises were emptied and 102, 1,368 and 80 tests
/// respectively stayed green — with the difference that this family was written
/// after the lesson, so the premise is a value from the first line. A value is only
/// enforceable if something pins it, and nothing in the sweep can: the sweep reads
/// the lists, so a sweep assertion over them would be the lists agreeing with
/// themselves.
///
/// So the three things pinned here are the three the sweep structurally cannot:
///
/// 1. **Each case's premise, by name.** Emptying or shrinking `requires` fails
///    here, at the list, not later at a page nobody noticed had stopped rendering.
/// 2. **That the premise is an assertion rather than coverage** — the one test
///    that pumps. A loader is measured: zero overflow, and red anyway.
/// 3. **That `kPageSweepWidths` is what its doc claims** — every width at which
///    the content box narrows, computed from ui_kit rather than read from the
///    table in the family's header, which is prose and cannot fail.
void main() {
  test('Auto-IPoE fixture pins supported ready content and controls', () {
    expect(gateAutoIPoESnapshot.capabilities.isSupported, isTrue);
    expect(gateAutoIPoESnapshot.outcomeFor(ipoeSubmission),
        AutoIPoEOutcome.succeeded);
    expect(gateAutoIPoEPageState.status.loading, isFalse);
    expect(gateAutoIPoEPageState.status.error, isNull);
    expect(
        kAutoIPoEPageCase.requires,
        containsAll([
          AutoIPoESection,
          AppDropdown<AutoIPoEMode>,
          AppButton,
        ]));
    expect(kAutoIPoEPageCase.forbids, contains(AppLoader));
  });

  // "Cases" and not "pages", corrected by #1489: this list is eighty-four cases over
  // fifty-two pages (recounted at #1511 P0, which deleted one page and its one case, at
  // #1778, which added one of each, at #2012, which added a case and no page, at
  // #1901, which added one of each, at #2077, which added two cases and no page, at
  // #2075, which added two more and no page, at #2145 and #2152, which added three
  // cases and no page, and at #2117, which added a page and two cases on it),
  // because several of those pages are
  // swept more than once. The two counts were equal
  // for the whole of #1369 and the group title read "pages"
  // throughout, which is exactly the kind of coincidence a name should not be built on
  // — `kPageViewCount` is 51, a third quantity again (page view *files*, which no case
  // can move), and it is equal to neither.
  //
  // **Two counts drifted before #1554 re-measured them, and only in the prose.** The
  // title read "forty-eight over forty-three" — #1489's numbers — through #1549, which
  // split one firmware page in two and added `firmware_ota` to the list below without
  // touching the sentence above it. Re-measured 2026-09-17 after #1554 gained a second
  // fixture-state case on top of #1572: `kPageSurfaceCases` held 51 and the roster
  // holds 44 `swept` rows of 46. **#1602 makes it 53**, by giving `pnp_setup_view.dart`
  // its third and fourth case — the two `WizardWifiReady` branches — so one view file
  // now carries four cases and the roster still carries one row for it. **Three of the
  // five multiply-swept pages are tabs and two are fixture states** —
  // `pnp_setup`/`pnp_setup_firmware`/`pnp_setup_complete_*` and
  // `firmware_update`/`firmware_failed` — so "swept more than once" has two
  // mechanisms behind it, not one.
  //
  // #1602 is also the first addition found by *joining two enumerations* rather than
  // by a nightly failure at a coordinate this gate already swept: the golden suite's
  // `states:` keys are an independent count of one view's screens, and comparing them
  // against this list is what showed `PnpSetupView` had eight and the gate two. Run
  // across every view with both, the same join found `UnifiedDiagnosticsView` at 28
  // against **one** — and that one on an empty override list — so #1602's second half
  // took the count to **61**, nine cases on that one view file. The join is the cheap
  // instrument for this whole axis; what it cannot see is the 18 swept views with no
  // golden suite at all, where there is no second enumeration to compare against.
  // **#1580 makes it 62** the other way — a new page rather than a new state of an old
  // one: `notification_history`, the forty-fifth swept page and the first the remote
  // surface adds. The two landed on separate branches, each counting from 51.
  // **And #1636 makes it 63** — `wifi_settings_mac_filter`, a third Wi-Fi tab and so a
  // case with no new page. It too counted from 61 on its own branch and wrote "62",
  // which is the same collision a third time: two branches each adding one case
  // each write the count they would have alone. Recounted at the merge, 2026-10-02.
  //
  // These counts are written out in **five** places — this group, the page sweep file's
  // header, `dart_test.yaml`'s `overflow:` block, the skill doc and the architecture
  // doc — and every one of them had drifted, because none of them is read by an
  // assertion. The list below is; that is the whole difference, and it is why the list
  // was right while five sentences about it were wrong. Writing a number in prose beside
  // an assertion that does not read it is the failure mode, and copying it to a fifth
  // place is how it becomes hard to notice.
  group(
      'the gate declares eighty-four cases over fifty-two pages, and which '
      'eighty-four is a decision', () {
    test(
        'kPageSurfaceCases holds the pilot two, wave 1\'s five, wave 2\'s nine, '
        'wave 3\'s five, wave 4\'s twenty-one, #1489\'s five non-default tabs, '
        '#1549\'s split page, #1554\'s two fixture states, #1602\'s two '
        'completion branches plus eight diagnostics screens, #1580\'s '
        'remote-only page, #1636\'s third Wi-Fi tab, #1611\'s three '
        'rules-full tabs, #1664\'s Auto-IPoE page, #641\'s DDNS page, '
        '#1778\'s Channel Finder page, #2012\'s add-nodes list, #1901\'s '
        'PnP Night Mode step, #2077\'s two add-nodes waiting screens, '
        '#2075\'s add-nodes progress screen on both entries, #2145\'s '
        'Live dashboard, #2152\'s router and node devices tab, and #2117\'s '
        'reset cleanup page in two states', () {
      expect(
        kPageSurfaceCases.map((c) => c.id),
        [
          'dhcp',
          'wifi_settings',
          'wifi_settings_advanced',
          // #1636: MAC Filtering, the Wi-Fi page's third tab — beside its sibling
          // tab, the placement #1489 set for tab cases.
          'wifi_settings_mac_filter',
          'device_list',
          'device_detail',
          'topology',
          // #2017: the same page with only the router, a second state of it.
          // No new page view file.
          'topology_router_only',
          'node_detail',
          // #2152: the router on the node's first tab, and the node's devices,
          // its second tab below 906px.
          'node_detail_router',
          'node_detail_devices',
          'port_forwarding',
          'port_range',
          'port_triggering',
          // #1611: the three tabs again with each list at its rule limit — a
          // fixture state of each tab, marked with `sharesTabWith`. Beside them,
          // the placement #1489 set for cases of one page.
          'port_forwarding_full',
          'port_range_full',
          'port_triggering_full',
          'pnp_entry',
          'pnp_no_internet',
          'pnp_isp_settings',
          'pnp_pppoe',
          'pnp_static_ip',
          'pnp_unplug_modem',
          'pnp_modem_lights_off',
          'pnp_waiting_modem',
          // `pnp_setup` and its three siblings until #1511 P4, which moved all four
          // onto `PnpFlowFrameView` — renamed where they stand, so the list still
          // reads as the record it is.
          'pnp_flow_frame',
          // #1554 §4: the same view file's firmware stage. Beside its sibling rather
          // than appended, which is the placement #1489 established for the five tab
          // cases — this list stopped being strictly onboarding-ordered then, and
          // declaration locality is the more useful of the two orders for a reader
          // asking "what else sweeps this page".
          'pnp_flow_frame_firmware',
          // #1602: the same view file again, its two `WizardWifiReady` branches.
          // Beside their siblings for the reason the firmware case is — four cases
          // now measure one page view file, and a reader asking "what else sweeps
          // this page" wants all four in one screenful.
          'pnp_flow_frame_complete_split',
          'pnp_flow_frame_complete_unified',
          'home',
          'login_local',
          'local_router_recovery',
          'local_reset_router_password',
          'menu',
          'advanced_settings',
          'remote_assistance',
          'support',
          'unified_diagnostics',
          // #1602's second half: this view's other five builders plus the three
          // data variants whose sub-widget no sibling fixture renders. Nine cases
          // over one view file, the family's largest fan-out — see the roster's
          // `# second-state` block for what that costs its ms_per_cell column.
          'unified_diagnostics_select_flow',
          'unified_diagnostics_running',
          'unified_diagnostics_results',
          'unified_diagnostics_results_traceroute',
          'unified_diagnostics_manual_tools',
          'unified_diagnostics_manual_traceroute',
          'unified_diagnostics_manual_nslookup',
          'unified_diagnostics_completed',
          'firmware_update',
          // #1554, added after #1572: the same view file's `failed` phase. The first
          // case in this family that arrived because of a *defect* rather than a gap —
          // the two title `Row`s in `FirmwareInstallPhaseCard` had no cell at all, and
          // `pl` overflowed by 30px at 320px.
          'firmware_failed',
          'firmware_ota',
          'router_assistant',
          'sliver_dashboard',
          // #2145: the same view file shown as Live, beside its sibling.
          'sliver_dashboard_live',
          'usp_dashboard',
          'admin',
          'apps',
          'dmz',
          // #1775: the same page with the DMZ host given by MAC, beside its
          // sibling as `ipv6_port_service_full` is.
          'dmz_mac',
          'firewall',
          'instant_privacy',
          'instant_safety',
          'internet_settings',
          'ipv6_port_service',
          // #1687: the same page with its list at FWDEV#204's 15-rule limit,
          // beside its sibling for the reason #1611's three are.
          'ipv6_port_service_full',
          'local_network',
          'static_routing',
          'statistics',
          'statistics_devices',
          'statistics_system',
          'system_log',
          // #1580: the first case in this family whose page the *remote* surface
          // adds. Appended rather than slotted, because its page has one case and
          // the declaration-locality rule above only applies to siblings. What is
          // new about it is the fixture's job: the page's default state is
          // "not available in this mode", so `notificationHistoryOverrides()` has
          // to switch availability on before there is anything to measure — and
          // `requires` names five types instead of the usual two because this page
          // has four content states, three of which cannot overflow, and its list
          // sits below the filter that proves the first premise.
          'notification_history',
          // #1660: Advanced Settings → Administration, a new page view file that
          // arrives with the `lib/` change creating it — the 48th. Not `admin`
          // above, the menu's page with the same title.
          'administration',
          'pnp_ipoe',
          // #879: adding a node, a new page view file that arrives with the `lib/`
          // change creating it — the 49th.
          'add_nodes',
          // #2012: the same page's list of scanned nodes to pick from, a second
          // state of it — beside its sibling, the placement #1489 set for cases of
          // one page. No new page view file.
          'add_nodes_picking',
          // #2077: the same page waiting for its nodes to come online, a third
          // state of it, beside its siblings. No new page view file.
          'add_nodes_waiting_online',
          // #2077: and searching for the nodes the user chose, a fourth.
          'add_nodes_searching_chosen',
          // #2075: and adding its second node, the progress line, a fifth.
          'add_nodes_second_node',
          // #2119: and six rows, more than fit beside the motion, a sixth.
          'add_nodes_six_rows',
          // #1734: the same flow in the PnP wizard's frame, the 50th, the same way.
          'pnp_add_nodes',
          // #2075: the same progress screen in the wizard's frame, its second.
          'pnp_add_nodes_second_node',
          // #2119: and the six rows in the wizard's frame, its third.
          'pnp_add_nodes_six_rows',
          // #641: Advanced Settings → DDNS, a page view file arriving the same
          // way.
          'ddns',
          // #1511 P4: the PnP wizard's three steps, page view files of their own
          // since the steps became routes — the 52nd to 54th, arriving with the
          // `lib/` change that made them.
          'pnp_wifi_step',
          'pnp_guest_step',
          // #1901: the Night Mode step, a page view file of its own arriving with
          // the `lib/` change that makes it — the 56th, beside the step it
          // follows in the plan.
          'pnp_night_mode_step',
          'pnp_your_network_step',
          // #1778: the Channel Finder page, arriving with the `lib/` change that
          // creates it — the 55th.
          'channel_finder',
          // #2117: the cleanup after a node Factory Reset, a page view file
          // arriving with the `lib/` change that creates it — the 57th — and
          // its results, a second case on it.
          'node_reset_cleanup_waiting',
          'node_reset_cleanup_done',
        ],
        // Updated by #1377, #1378, #1379 and #1380, and the wording is the point of
        // the test.
        // This pin is the epic's per-wave checkpoint: it goes red on every wave
        // *by design*, so that the wave has to say here which pages it added and
        // on what grounds. Trimming the list to whatever `kPageSurfaceCases`
        // happens to hold is how the checkpoint stops existing.
        //
        // **The pilot's two (#1349)**: a plain form page and a provider-heavy one,
        // bracketing the cost range §1.2 records.
        //
        // **Wave 1's five (#1377)**: every page whose `List<Override>` builder
        // already existed, so the wave's fixture cost is zero and what it buys is
        // the wave *process* at the lowest price the epic can pay. Six were
        // candidates; `usp_statistics_view` has a builder that does not get the
        // view past its loader, so it is re-queued into #1380 with a fixture scope
        // — which is `requires` making exactly the distinction it exists for.
        //
        // §8's graduation rule is paid, not repealed: four of the five were already
        // at zero, and `port_forwarding` was fixed in the widget
        // (`usp_single_port_tab.dart:30`, 9 cells, worst +70px) *before* it was
        // added here. No page in this list arrives carrying debt, and
        // `known_overflows.json` is still `{"tracking": {}, "allowlist": {}}`.
        //
        // **Wave 2's nine (#1378)**: the instant_setup flow, which is a different
        // kind of wave — nine views over one `pnpProvider`, where a fixture is a
        // *phase* rather than a payload. Six of the nine need one pinned, three need
        // nothing, and all six are served by one override builder over three
        // composed states. That corrects #1370's "2 of 9" in both directions: more
        // pages need a phase than it predicted, at a lower fixture cost.
        //
        // `pnp_setup` is last rather than in flow position because it was onboarded
        // a day after the other eight, and this list's order is the onboarding
        // order. It shipped `queued` on a defect in ui_kit's `AppStepper`, whose bar
        // variant overflowed by `stepCount × 4` at every width in every locale
        // (`AppFocusIndicator` padded each bar unconditionally while
        // `_buildBarStepper` divided the raw width) — 208 of 208 cells at +12.0px.
        // §8's graduation rule is what kept it out, and the one fixture that would
        // have rendered it clean was a single-step wizard, i.e. one with no
        // `AppStepper` in it — the workaround #1378 forbade. It was filed as
        // `linksys/privacyGUI-UI-kit#70`, fixed there by `936c1da6` and released as
        // v2.40.2; the tripwire in
        // `test/page/instant_setup/views/pnp_setup_view_test.dart` went red with an
        // empty incident list on the bump and was deleted. `pnp_complete_view` is
        // the flow's tenth view and stays excluded as unreachable.
        //
        // **Wave 3's six (#1379)**: the pre-session surfaces — the landing page, the
        // three local-login pages, the menu, and the first-login firmware screen.
        // The wave was filed expecting finds ("narrow-column forms in 26 locales")
        // and found none: all five measurable pages were already at zero at nine
        // widths, so §8's graduation rule cost nothing here and
        // `known_overflows.json` is still `{"tracking": {}, "allowlist": {}}`. The
        // prediction being wrong is the finding — a wave's cost is not readable off
        // how form-like its pages look.
        //
        // What the wave did cost is fixtures: five of the six need one, and
        // `login_local` needs a `sessionProvider` that does not reach a USP service
        // (its `initState` throws otherwise, so that cell fails rather than
        // under-measures). The sixth, `auto_parent_first_login`, was the roster's
        // 45th file, the one page #1370 could not measure and the family's first
        // loader-is-content page. #1511 P0 deleted it as dead code, so wave 3 now
        // contributes five ids here.
        //
        // **Wave 4's twenty-one (#1380)**: everything left, which is what makes this
        // the wave with a different shape from the three before it — the earlier waves
        // were *chosen* (a bracket, then the free ones, then a flow, then the entry
        // surfaces) and this one is a remainder. Two slices: the seven whose
        // `List<Override>` builder already reached the view, and the fourteen the
        // roster had marked as owing one.
        //
        // The fixture bill came in above both slices' arithmetic: **18 of the 21
        // needed a fixture**, served by 16 files, two of which serve two pages each.
        // Only three pages need none at all (`advanced_settings`,
        // `unified_diagnostics`, `test_console`). Nine builders moved verbatim out of
        // `test/golden_test/` under #1361's rule (eight of them 1:1; `admin` moved and
        // then grew from 2 declarations to 6), ten fixture files moved, six were
        // authored from nothing, and one superset wrapper was authored beside a
        // builder that already worked — `statistics`, whose golden fixtures exist but
        // split one per tab state, which is a fact about the *fixtures* and not about
        // the tabs: #1489 sweeps all three tabs off one wrapper. This clause used to
        // read "three tab states the gate cannot tap between", which was the same
        // falsified limit as the case doc's. So the split is
        // roughly half relocation, half authoring. Architecture doc §11.12 and
        // `page_roster_test.dart` carry why the roster's column read 13.
        //
        // What it cost in `lib/` is the number that separates this wave from the three
        // before it: waves 1-3 needed **one** widget fix between the twenty pages they
        // added, and wave 4 needed **fourteen** — fourteen reported coordinates, fixed by
        // sixteen edits in 13 files, because two of the coordinates had a sibling in the
        // same row that had to give up width before flex could do anything. Those are not
        // different populations of
        // page; they are different populations of *choice*, and a remainder is where a
        // wave stops being able to pick the clean ones. §8's graduation rule is paid
        // fourteen times over here rather than repealed once, and
        // `known_overflows.json` is still `{"tracking": {}, "allowlist": {}}`.
        //
        // The four pages this wave inherited as exclusion candidates
        // (`sliver_dashboard`, `usp_dashboard`, `test_console`, `router_assistant`) were
        // all four in this list; three are, since #1836 deleted the USP test console. `test/fixtures/page_roster.tsv`'s `# verdict` block is
        // where each one is argued; the short version is that unreachability is the
        // only reason this epic accepts for an exclusion and none of the four is
        // unreachable.
        //
        // Nothing remains. The 2 that are not here are excluded as unreachable, with
        // their reasons in `test/fixtures/page_roster.tsv` — so this list and that file
        // now account for all 45, which is the whole of what #1369 was opened to do.
        // (45 was the roster's length when the epic closed. It is 46 now; see #1549 at
        // the bottom of this comment.)
        //
        // **#1489's five, which are not a fifth wave.** `statistics_devices`,
        // `statistics_system`, `wifi_settings_advanced`, `port_range` and
        // `port_triggering` add no page — they are the non-default tabs of three pages
        // already here. Their grounds are not "one more wave" but "a stated limit was
        // re-read and did not hold": every one of those three cases carried a doc saying
        // the sibling tabs are behind a `TabController` and would need a tap per cell.
        // On `statistics` that was false when written, and the 11 sections it left
        // unswept were hiding four overflowing legend rows (#1488: 35 red cells the
        // moment those two cases existed).
        //
        // The first two landed saying the limit "holds for `wifi_settings` and
        // `port_forwarding`", which was this checkpoint repeating a claim from the very
        // docs it had just falsified. It did not hold there either. A tap was never the
        // only way in — constructing the page on the tab is — and what actually blocked
        // those two was that neither view took an `initialTab`. That is a missing
        // parameter, not a second axis, and the parameter is four lines per view. Both
        // now take one, from `?tab=N`, the way `statistics` always did.
        //
        // Those three tabs measured **702 cells at zero incidents**, so unlike #1488
        // nothing in `lib/` needed fixing — but two of them were not free of findings:
        // `usp_port_range_tab.dart:32` carried #1370's `Expanded` fix copied across "by
        // inspection rather than by a red cell", by its own comment, and `port_range` is
        // what finally measured it. A fix nobody has seen work is the thing this gate is
        // for, and it sat one constructor argument away for four months.
        //
        // So this list stops being one row per page here, and the wave arithmetic above
        // stops adding up to its length: 2 + 5 + 9 + 6 + 21 = 43 pages, 48 cases.
        //
        // **#1549's one, which is a page the epic never saw.** `firmware_ota` is not a
        // wave, not a tab and not a re-read limit: it is a view file that did not exist
        // when the epic closed. #1549 split one firmware entry point into two pages, so
        // `firmware_update_view.dart` lost `_OtaCheckCard` to a new
        // `firmware_ota_view.dart` and the roster gained a 46th file.
        //
        // It is here rather than deferred because the card it is built around is the one
        // wave 4 measured widest — 50 of 234 cells, all 26 locales at 320px, worst `ru`
        // at +357px — and a fix that moves to a page with no case is a fix nobody
        // measures again. The numbers carry (identical widget, identical card padding,
        // identical breakpoints) but the *cells* do not: this page's card list is one
        // card shorter than its sibling's, so its baseline group is generated against it
        // rather than copied. That is the same rule the roster row applies to ms/cell,
        // for the same reason — an inherited number has no error bar.
        //
        // A page split is therefore the fourth way this list grows, after a wave, a tab
        // and a falsified limit. It is also the only one of the four where the count of
        // *pages* goes up without any page being newly reachable: 44 pages, 49 cases.
        //
        // **#1636's one, which is a tab and not a page.** `wifi_settings_mac_filter`
        // is MAC Filtering, the Wi-Fi page's third tab — it shipped briefly as a page
        // of its own (`mac_filter`) and moved under Wi-Fi Settings, so it adds a case
        // and no page, the way #1489's tabs did. It is Instant Privacy's `Deny` sibling
        // over the same device filter, and gets a case of its own rather than
        // inheriting `instant_privacy`'s because the list header's `Wrap` carries a
        // different label. The tab exists only when the device serves the filter
        // (#1635), so the case grants that capability. Recounted 2026-09-30 on its
        // own branch: 62 cases, 44 swept pages of 46 page-view files. With #1580's
        // `notification_history` merged in (2026-10-02): 63 cases, 45 swept pages
        // of 47 page-view files.
        //
        // **#1611's three, which are fixture states of tabs already swept.** Each
        // port forwarding tab again with its list at FWDEV#204's rule limit, where
        // a `RuleLimitNote` row appears under the header. The first cases to share
        // an `initialTab` with another case; `sharesTabWith` says so, and the
        // per-tab test below is what holds that claim to the tab both open. 66
        // cases, still 45 swept pages of 47 page-view files.
        //
        // **#1687's one, a fixture state of a page with no tabs.** IPv6 port
        // services with its list at FWDEV#204's 15-rule limit, where the same
        // `RuleLimitNote` row appears under the Rules header. No `sharesTabWith`,
        // as `firmware_failed` has none. 67 cases, still 45 swept pages of 47
        // page-view files.
        //
        // **#1775's one, the same shape.** DMZ with the host given by MAC, the
        // second option of the destination card's new radio list. 68 cases on
        // its branch.
        reason: 'a wave adds pages to this list on purpose, so a mismatch is '
            'either a wave that has not updated its own checkpoint or a page '
            'that left the gate without one. Read the comment above before '
            'editing the expectation: the rule is fix to zero, then declare, '
            'then capture — never declare then allowlist.',
      );
    });

    test('every case has a distinct id, since the id is the sweep name', () {
      expect(
        kPageSurfaceCases.map((c) => c.id).toSet(),
        hasLength(kPageSurfaceCases.length),
        reason: 'the id becomes `page.<id>`, which namespaces the coverage '
            'baseline. Two cases sharing one would collide every cell of both.',
      );
    });
  });

  group('each case carries its premise as a value', () {
    // The generic half: whatever the cases are, none of them may be premise-free.
    // Written over the list rather than per case so a case added without a premise
    // fails here instead of sweeping 208 green cells over a spinner.
    for (final page in kPageSurfaceCases) {
      test('page.${page.id} requires at least one widget of the loaded page',
          () {
        expect(
          page.requires,
          isNotEmpty,
          reason: 'a page opens with `if (isLoading) return AppLoader()`, or — '
              'worse for this gate — with a `SizedBox.shrink()` or a not-found '
              'column. Every one of those fits at any width in any locale, so an '
              'empty `requires` does not turn the sweep red; it turns 234 cells '
              'green over nothing.',
        );
      });

      test('page.${page.id} states its rule for the loading path', () {
        // Two branches off one value (#1379), which is why the name says "states its
        // rule" and not "forbids the loader": for a loader-is-content page this test
        // asserts the *opposite* of forbidding, and a name that claimed otherwise
        // would misreport which branch ran. The exemption is a declared set, so a
        // page cannot leave this rule by quietly dropping `AppLoader` from its
        // `forbids` list — which is the silent narrowing #1364/#1366 found three
        // times over.
        if (kPagesWhoseLoaderIsContent.contains(page.id)) {
          expect(
            page.forbids,
            isNot(contains(AppLoader)),
            reason:
                'page.${page.id} is declared loader-is-content, so forbidding '
                'the loader would fail all 234 of its cells. If this page has '
                'grown a real loading state, take it out of '
                'kPagesWhoseLoaderIsContent rather than forbidding a loader it '
                'still renders.',
          );
          expect(
            page.requires,
            contains(AppLoader),
            reason:
                'the exemption is only honest in the direction that can fail: '
                'a page whose loader is its content must *require* it. Without '
                'this, "exempt" would mean "this page says nothing about its '
                'spinner" — and a fixture that drifted to a genuine loading state '
                'would sweep 234 green cells looking exactly like success.',
          );
          return;
        }
        expect(
          page.forbids,
          contains(AppLoader),
          reason: '`requires` already excludes a loader by implication; naming '
              'it here is what makes the failure say "this page is still '
              'loading" rather than "a card is missing".',
        );
      });
    }

    test(
        'exactly two pages are exempt from the loader rule, and both are named',
        () {
      // The membership pin. The two-branch test above is satisfied by *any*
      // exemption set — including one that grew an entry because a fixture was hard
      // to write, which is the failure mode `kPagesWhoseLoaderIsContent`'s own doc
      // warns about. A page that always shows a spinner is usually a page whose
      // fixture does not exist yet, and that belongs in the roster as a `-`.
      //
      // **One entry until #1554 §4, and the second one makes the first one's
      // argument rather than a new one** — which is the bar this pin exists to hold.
      // Both exempt cases are a router being flashed with the user told not to
      // unplug it, and both draw the progress bar as the subject of the screen. The
      // set growing by a page that says the same sentence is evidence the rule names
      // a *kind* of screen; it would not have been evidence of anything if the second
      // entry had arrived with a fixture excuse.
      //
      // Note it is two *cases*, not two views: `pnp_flow_frame` — the same view file
      // on the wizard's form — still forbids the loader, because there a spinner
      // really is the stand-in this rule is about. (Both were `pnp_setup*` until
      // #1511 P4 moved the wizard's screens onto `PnpFlowFrameView`.)
      //
      // **The third entry (#1602) held the bar, and the case that did not is the more
      // useful half of the story.** `unified_diagnostics_manual_tools` is exempt because
      // `_buildPingResult` ends in a determinate linear `AppLoader` whose `value` is the
      // success rate — the bar's width *is* the number, which is the PnP firmware screen's
      // sentence verbatim. What was drafted as the third entry was
      // `unified_diagnostics_running`, on the grounds that the running view paints a
      // 12x12 spinner in whichever step `isCurrent`; that argued a *new* kind of
      // loader-is-content page and would have widened this rule. The sweep refused it —
      // nine coordinates failed with `rendered no AppLoader`, because on the speed-test
      // fixture no step is current and the spinner is never built. So the entry that
      // arrived is the one whose loader a *cell* can see, and the rule still names one
      // kind of screen. A `requires` naming a conditional widget is a claim about the
      // fixture, and reading the source cannot settle it.
      //
      // **#1511 P0 removed the first entry**, `auto_parent_first_login`, by deleting
      // its page as dead code — not by un-exempting it. The two that remain still make
      // its argument.
      expect(
        kPagesWhoseLoaderIsContent,
        const {
          'pnp_flow_frame_firmware',
          'unified_diagnostics_manual_tools',
          // #1778: each channel row's busyness bar is a determinate linear
          // AppLoader whose value is the utilization it reports, the manual
          // tools' sentence.
          'channel_finder',
        },
        reason:
            'pnp_flow_frame_firmware exists to say "we are installing firmware, '
            'do not unplug the router" — the progress bar is the subject of the '
            'screen — and unified_diagnostics_manual_tools is a determinate bar '
            'whose value is the success rate it reports. A third entry needs that '
            'same argument made in the case doc, not just a passing sweep.',
      );
      expect(
        kPageSurfaceCases.map((c) => c.id),
        containsAll(kPagesWhoseLoaderIsContent),
        reason: 'an exempt id that names no case is an exemption nothing is '
            'checking, and it would keep passing after the page left the gate',
      );
    });

    test('exactly two pages are pumped under a Material the host supplies', () {
      // The other membership pin of this family, and the same shape of claim: every
      // page here is measured with the scaffolding the app gives it and no more, so
      // "which pages get an extra ancestor" is a list someone has to defend rather
      // than a closure body nobody reads (#1364's finding, applied to the host).
      // Every entry is the dashboard pair, whose `Material` comes from
      // `UspDashboardShell` in the app — the grid page twice since #2145, once as
      // the grid and once as Live, which is one page and one argument. A new entry
      // means either a page grew a real dependency on chrome the other 41 are
      // measured without, or a fixture was hard to write and a `Scaffold` made the
      // exceptions go away.
      expect(
        kPageSurfaceCases
            .where((c) => c.needsMaterialAncestor)
            .map((c) => c.id)
            .toSet(),
        const {'sliver_dashboard', 'sliver_dashboard_live', 'usp_dashboard'},
        reason:
            'a page that needs a Material ancestor is a page with no chrome '
            'of its own. Adding one needs the argument in '
            'kSliverDashboardPageCase made again — including why a bare '
            '`Scaffold` and not the real shell.',
      );
    });

    test('every case pumps the page class its `view` names', () {
      // The cheap half of `page_roster_test.dart`'s third assertion, kept here
      // because this is the file that pins the family's shape and because the
      // roster's version reads 45 files to say it. `view()` must be the page, so a
      // wrapper belongs in `hostedView()`: both dashboard cases were written as
      // `Scaffold(body: TheView())` and the roster join then resolved them to
      // `Scaffold`, which no file under lib/page/**/views/ declares — the case
      // looked like a page nothing declares and its page looked like a file no case
      // sweeps, in the same run (#1380).
      for (final page in kPageSurfaceCases) {
        expect(
          page.view().runtimeType,
          isNot(Scaffold),
          reason: 'page.${page.id} returns a wrapper rather than its own view. '
              'Set needsMaterialAncestor: true instead — the host applies it and '
              'the roster oracle can still see which page this case sweeps.',
        );
      }
    });

    // The specific half: the lists themselves, by name. This is the assertion that
    // fails when a `requires` is quietly narrowed to one cheap widget — which is
    // the shape #1366 found, where the premise was still present and no longer
    // said anything.
    test('page.dhcp requires all three of its cards, not just the first', () {
      expect(
        kDhcpPageCase.requires,
        containsAll(<Type>[
          UspDhcpServerInfoCard,
          UspDhcpActiveLeasesCard,
          UspDhcpReservationsDetailCard,
        ]),
        reason: 'the three cards are three independent presentations fed by '
            'three different providers. Requiring only one leaves the other two '
            'free to fall back to a spinner while this sweep reports a clean '
            'page — and the reservations card is the one #1349 found overflowing '
            'at 320px and 601px, so dropping it drops the regression test for '
            'the fix that shipped with this sweep.',
      );
    });

    test('page.wifi_settings requires the card its widths actually stress', () {
      expect(
        kWifiSettingsPageCase.requires,
        contains(WifiNetworkCard),
        reason: 'quick-setup-off renders four of these, one per band, and they '
            'are the page content that responds to width. A premise naming only '
            'the page shell would hold against a shell with no cards in it.',
      );
    });

    // Wave 1's five (#1377). One pin per page, each naming the thing that would
    // otherwise be free to disappear — not a restatement of the list, which the
    // generic half above already covers.

    test('page.device_list requires both of its providers to have arrived', () {
      expect(
        kDeviceListPageCase.requires,
        containsAll(<Type>[UspDeviceListTile, UspDeviceStatusSegmented]),
        reason: 'the tile comes from `filteredDeviceListProvider` and the '
            'segmented filter from `deviceFilterOptionsProvider`. Requiring only '
            'the tile leaves the filter row free to vanish while the list still '
            'renders, which is a page measured at the wrong height in all 208 '
            'cells.',
      );
      expect(
        kDeviceListPageCase.requires,
        isNot(contains(UspDeviceFilterPanel)),
        reason: 'the panel is the desktop half of an `AppResponsiveLayout` and '
            '`UspDeviceFilterChipBar` is the mobile half, so neither can hold at '
            'all eight widths. A `requires` entry that is width-conditional turns '
            'the premise into a second, hidden width list — the failure would say '
            '"this page did not render" about a page that rendered correctly.',
      );
    });

    test('page.device_detail requires the two-card geometry #1302 needed', () {
      expect(
        kDeviceDetailPageCase.requires,
        containsAll(<Type>[UspSignalStrengthIndicator, DetailSpeedCard]),
        reason:
            'this page is the one place the gate reproduces #1302: a fixture '
            'with both an uplink and a downlink rate renders two speed cards at '
            'half width each, and a single-rate fixture renders one full-width '
            'card that cannot overflow. Dropping `DetailSpeedCard` from the '
            'premise is how that regression becomes invisible again — and this '
            'view has no `AppLoader` at all, so `forbids` cannot catch it.',
      );
    });

    test('page.topology requires the tree, not the page that would hold it',
        () {
      expect(
        kTopologyPageCase.requires,
        contains(AppTopology),
        reason: '`usp_topology_view.dart` returns `SizedBox.shrink()` when '
            '`systemInfoDataProvider` has no model — a zero-sized tree, which is '
            'greener than a loader and reports as clean at every width. Requiring '
            'the topology widget is what makes a dropped override fail instead of '
            'sweeping 208 empty cells.',
      );
    });

    test('page.node_detail requires one widget per card its fixture unlocks',
        () {
      expect(
        kNodeDetailPageCase.requires,
        contains(BackhaulSignalIndicator),
        reason: 'the backhaul card exists only for a slave node with a signal '
            'strength, and the connected-devices card only with clients. Two '
            'cards, two chances to notice the fixture went thin.',
      );
      expect(
        kNodeDetailDevicesPageCase.requires,
        contains(UspDeviceListTile),
        reason: 'the connected-devices card, since #2152 the second tab below '
            '906px, so the second card\'s chance is the tab case\'s.',
      );
      expect(
        kNodeDetailPageCase.requires,
        isNot(contains(DetailSpeedCard)),
        reason: 'not an omission — the throughput row is gated on '
            '`uplinkRate != null || downlinkRate != null` '
            '(`usp_node_detail_view.dart:400`) and *this case\'s* fixture '
            '(`slaveNodeWithBackhaulTiming`) carries neither rate, so no speed '
            'card renders in any of the 234 cells. Requiring it fails all 26 '
            'locales of the first width, which is how #1377 found the assumption. '
            'Updated by #1442: a fixture with rates now exists '
            '(`slaveNodeWithBackhaulRates`), so the reason this pin holds is the '
            'one-fixture-per-case rule rather than an absent fixture — see the '
            'case\'s doc. The row is swept at widget level in '
            '`usp_node_detail_backhaul_overflow_test.dart`; putting it in these '
            '234 cells means a second case, which is #1602\'s scope.',
      );
    });

    test('page.port_forwarding requires the tab it can actually reach', () {
      expect(
        kPortForwardingPageCase.requires,
        contains(UspSinglePortTab),
        reason: 'this case measures tab 0, so the single-port tab is both its '
            'premise and its surface under measurement — and it is on the loaded '
            'path only: `_buildTabContent` returns an `AppLoader` while loading '
            'and a `ServiceErrorView` on error. The other two tabs are measured '
            'by `page.port_range` and `page.port_triggering`, which reach them '
            'through `initialTab` rather than a tap; the earlier version of this '
            'reason said a tap per cell was the only way in, which was the claim '
            '#1489 falsified.',
      );
    });

    // Wave 2's nine (#1378). Grouped rather than one pin per page, because what
    // is worth pinning about this wave is not nine separate widget lists — the
    // generic half already holds those non-empty — it is the two things a
    // state-machine flow gets wrong that a data-fed page cannot: a `forbids` that
    // names only `AppLoader` while the page's real waiting state is something
    // else, and a phase pinned on a page that never reads one. `pnp_setup` gets a
    // pin of its own below, for a third reason neither of those covers.

    test('the three ISP-form pages forbid the overlay, not just the loader',
        () {
      // None of these three renders an `AppLoader` while saving. `PnpIspSettingsView`
      // and both forms hand the whole surface to `PnpIspSavingProgress` — a
      // full-page progress screen that lays out clean at every width, so a cell
      // showing it is green and measures nothing about the form underneath. Naming
      // only `AppLoader` in `forbids` would leave exactly that hole, and it is a
      // hole the fixture can fall into by accident: `_dhcpSaving`, `_pppoeSaving`
      // and `_staticSaving` are plain widget state, so any override that let a save
      // start would swap the surface out mid-sweep.
      for (final page in <PageSurfaceCase>[
        kPnpIspSettingsPageCase,
        kPnpPppoePageCase,
        kPnpStaticIpPageCase,
      ]) {
        expect(
          page.forbids,
          contains(PnpIspSavingProgress),
          reason: 'page.${page.id} would measure a progress screen as a clean '
              'page. `AppLoader` alone is not this flow\'s waiting state.',
        );
      }
    });

    test('page.pnp_waiting_modem forbids the stage it is not measuring', () {
      expect(
        kPnpWaitingModemPageCase.forbids,
        contains(CircularCountdownWidget),
        reason: 'three stages share this one view and the phase picks between '
            'them: `NoInternet` renders the plug-back-in instruction this case '
            'measures, `ModemRestartCountdown` renders a countdown ring and '
            '`ModemRestartCheckingInternet` a spinner. The other two are a ring '
            'and a spinner in a `Center` — clean at every width — so without this '
            'a phase drift would move the page to a different screen and report '
            '208 green cells for the one it was declared to cover.',
      );
    });

    test('the two ISP forms require the fields their fixture unlocks', () {
      expect(
        kPnpPppoePageCase.requires,
        containsAll(<Type>[AppTextField, AppPasswordInput]),
        reason: 'the username and password fields are the width-sensitive '
            'content, and the password one is the reason the pair is named '
            'rather than just `AppTextField`: `AppPasswordInput` carries a '
            'trailing reveal button inside the same row as the label, which is '
            'the narrower box of the two.',
      );
      expect(
        kPnpStaticIpPageCase.requires,
        contains(AppIpv4TextField),
        reason: 'five labelled IPv4 fields is this page at its widest, and the '
            'last two exist only because the fixture\'s `dnsServer1`/'
            '`dnsServer2` flip `_showDns`. A premise naming a plain '
            '`AppTextField` would hold against a form with the DNS rows '
            'collapsed, which is three fields and a narrower page.',
      );
    });

    test('six of wave 2\'s nine pin a phase and three deliberately do not', () {
      // The fixture story as a value. #1370 predicted 2 of the 9 instant_setup
      // pages would need a fixture; reading the views gives **6**, all six served
      // by one override builder over three composed states. The three with an empty
      // list are empty because the view reads no provider on the path swept, not
      // because nobody wrote one, and that distinction is only checkable while it
      // is written down: an empty `overrides` that *should* have pinned a phase is
      // how a page silently renders a different screen than the one it names.
      //
      // `pnp_setup` is the sixth, and it is the one page here whose fixture was
      // never in question: it got past its loader on the first attempt and spent a
      // day `queued` on a ui_kit defect instead (see its own pin below).
      final pinned = <String>[];
      final unpinned = <String>[];
      for (final page in <PageSurfaceCase>[
        kPnpEntryPageCase,
        kPnpNoInternetPageCase,
        kPnpIspSettingsPageCase,
        kPnpPppoePageCase,
        kPnpStaticIpPageCase,
        kPnpUnplugModemPageCase,
        kPnpModemLightsOffPageCase,
        kPnpWaitingModemPageCase,
        kPnpFlowFramePageCase,
      ]) {
        (page.overrides().isEmpty ? unpinned : pinned).add(page.id);
      }
      expect(
        unpinned,
        const ['pnp_isp_settings', 'pnp_unplug_modem', 'pnp_modem_lights_off'],
        reason:
            'these three read no flow state on the path this sweep measures — '
            'the ISP hub watches the troubleshooting run only while '
            '`_dhcpSaving`, and the two modem-restart steps are plain '
            'StatelessWidgets. Any *other* page appearing here is a phase that '
            'stopped being pinned: on the entry and the wizard, the page then '
            'renders whatever `PnpState.initial()` selects, '
            '`AdminCheckingInternet`, a spinner; on the troubleshooting pages '
            '(since #1511 P1 pinned through `internetTroubleshootingOverrides`), '
            'the real run reaches a USP service the fixture does not have.',
      );
      expect(pinned, hasLength(6));
    });

    test('page.pnp_flow_frame requires the widget that was blocking it', () {
      expect(
        kPnpFlowFramePageCase.requires,
        containsAll(<Type>[AppStepper, AppTextField, AppPasswordInput]),
        reason:
            'AppStepper is doing two jobs here that no other premise in this '
            'file does. It pins that the frame is on a step of a multi-step plan '
            '— the case\'s fixture carries one — and it keeps the regression test '
            'for linksys/privacyGUI-UI-kit#70 in the gate, since that defect was '
            'in the stepper and nowhere else. Since #1511 P4 the frame is the only '
            'page that draws the stepper (this was page.pnp_setup until the '
            'wizard\'s steps became routes); a step page pumped alone shows none. '
            'The two field types pin that the Wi-Fi step under it is laid out '
            'too, three bands deep because the fixture is split-mode.',
      );
    });

    // Wave 3's six (#1379). What is worth pinning about this wave is the inverse of
    // wave 2's: five of the six pages have **no reachable loading state**, so the
    // blanket `forbids: [AppLoader]` above is inert on them and `requires` is the
    // whole guard. `local_router_recovery`, `local_reset_router_password` and
    // `usp_menu_view` render no loader anywhere in the file; `home_view`'s
    // `AppFullScreenLoader` sits behind `final bool _isLoading = false`, i.e. dead
    // code; and `auto_parent_first_login`'s loader was the content (#1511 P0 deleted
    // that page). Only `login_local_view` has a live one (`loading:`, and `data:`
    // while `_p != null`).
    //
    // That is the case #1366 made in general, arriving here as five pages at once: a
    // premise that is only a loader-forbid is a premise that cannot fail. Two of the
    // pins below are therefore about the *scene* rather than the widget list, because
    // the conditional row they pin has no type of its own.

    test('page.home requires both halves of a page with no loading state', () {
      expect(
        kHomePageCase.requires,
        containsAll(<Type>[SvgPicture, AppButton]),
        reason:
            'the wordmark is the whole body and the button is the footer, and '
            'they are fed by nothing — this view watches no provider, so there is '
            'no override to drift and no live loader branch to catch it if one '
            'did. These two types are the only thing standing between 234 '
            'measured cells and 234 cells of whatever a broken HomeView renders.',
      );
    });

    test('page.login_local requires the row its own override adds', () {
      expect(
        kLoginLocalPageCase.requires,
        contains(AppExpansionPanel),
        reason: 'the hint panel renders only for a router with a '
            '`localPasswordHint`, and `commonOverrides()` supplies '
            '`AuthState.empty()`, which has none. So this entry does a second job '
            'beyond naming loaded-path content: it asserts that the case\'s own '
            '`authProvider` override reached the view at all. Drop it and a lost '
            'override measures a card one row shorter, in every cell, green.',
      );
      expect(
        localLoginWithHintState.localPasswordHint,
        isNotEmpty,
        reason: 'the requires entry above is only satisfiable while the scene '
            'carries a hint. An empty string renders no panel, which would fail '
            'all 234 cells — loudly, which is fine — but it would fail them for a '
            'reason nothing here states, and the next reader would look for a '
            'broken view.',
      );
    });

    test(
        'page.local_router_recovery pins its error row in the scene, not the '
        'widget list', () {
      expect(
        routerRecoveryTwoAttemptsLeftState.remainingErrorAttempts,
        isNotNull,
        reason: 'this is the wave\'s clearest case of a premise a widget type '
            'cannot express. `if (state.remainingErrorAttempts != null)` adds a '
            'two-line localized paragraph under the pin field, and the paragraph '
            'is an `AppText` like the description above it — so `requires` cannot '
            'tell the two states apart and this assertion is the only thing that '
            'can. Null here is a page measured shorter than the one a user who '
            'mistyped a recovery key sees.',
      );
    });

    test('page.local_reset_router_password requires three field types, not one',
        () {
      expect(
        kLocalResetRouterPasswordPageCase.requires,
        containsAll(<Type>[AppPasswordInput, AppTextFormField, AppButton]),
        reason: 'three widgets with three different intrinsic widths, and the '
            'retype field sits inside a `Focus` wrapper a refactor could drop '
            'without touching the first. `AppPasswordInput` alone would hold '
            'against a form that had lost the hint field entirely. The seven '
            '`AppPasswordRule`s are the part of this form the sweep does not '
            'reach — ui_kit renders them on focus only — and that gap is recorded '
            'in the scene file rather than papered over with an `AppText`.',
      );
    });

    test('page.menu requires the badge, not just the nine cards', () {
      expect(
        kMenuPageCase.requires,
        containsAll(<Type>[AppMenuCard, AppBadge]),
        reason:
            'both of this page\'s overrides exist for the badges alone: each '
            'renders only while its provider has a value, and unoverridden both '
            '`build()`s reach a USP service and land in `AsyncError`, whose '
            '`valueOrNull` is null. The page still renders, nine cards still '
            'render, and two title rows are quietly a badge narrower — in all 234 '
            'cells, with nothing failing. `AppMenuCard` alone cannot see that; '
            '`AppBadge` is what makes it a failure.',
      );
    });

    // ---------------------------------------------------------------------------
    // Wave 4 (#1380). Twenty-one pages arrived and seven are pinned by name here,
    // on the same standard the three waves above used: a premise gets its own test
    // when it makes a claim the generic loop cannot state — an absence, a set, or a
    // relationship between two cases. The other fourteen say only "these widgets are
    // the loaded page", which the `requires is not empty` loop already covers, and
    // writing them out would grow this file by fourteen tests that cannot fail
    // independently of it.
    // ---------------------------------------------------------------------------

    test('the seven pages that need no fixture at all are named, both ways',
        () {
      // Written for wave 4 but pinned over the whole family, because the interesting
      // fact turned out not to be wave-shaped: seven of the forty-three cases sweep
      // 234 cells on `overrides: () => const []`, and they are the family's cheapest
      // rows in every sense — no scene to write, none to keep in step with `lib`.
      //
      // Four are pre-session or in-flow screens whose content is static prose and
      // buttons (`pnp_isp_settings`'s form starts empty, `pnp_unplug_modem` and
      // `pnp_modem_lights_off` are instruction screens, `home` is the landing page).
      // Two arrived with wave 4: `advanced_settings` and `unified_diagnostics` are
      // link/entry surfaces. (`test_console`, a developer form whose fields start empty,
      // was the third until #1836 deleted it.)
      //
      // Both directions, because each catches a different mistake. Membership catches
      // a page recorded as fixture-free that has since grown a scene — harmless, but
      // it makes this record wrong. The equality catches the one that is not harmless:
      // a page whose scene was *deleted* joins this set silently, and a page sweeping
      // 234 cells on no overrides looks exactly like a page sweeping 234 cells on the
      // right ones. `requires` is what would actually fail then; this is what says
      // which page to look at.
      const fixtureFree = {
        'pnp_isp_settings',
        'pnp_unplug_modem',
        'pnp_modem_lights_off',
        'home',
        'advanced_settings',
        'unified_diagnostics',
      };
      for (final id in fixtureFree) {
        final page = kPageSurfaceCases.firstWhere((c) => c.id == id);
        expect(page.overrides(), isEmpty,
            reason:
                'page.$id is recorded as needing no fixture. If it has grown '
                'one, take it out of this set — the set is the record of what '
                'the epic\'s waves actually cost in fixtures.');
      }
      expect(
        kPageSurfaceCases.where((c) => c.overrides().isEmpty).map((c) => c.id),
        unorderedEquals(fixtureFree),
        reason:
            'a page sweeping 234 cells on no overrides at all is either one '
            'of these seven or a scene that has gone missing, and the second '
            'looks exactly like green.',
      );
    });

    test('page.internet_settings pins five sections and no top bar', () {
      // The wave's one premise built out of an absence. Its `UiKitPageView` declares
      // no `topbar`, so requiring `UspTopBar` here would fail all 234 cells — and the
      // case doc records that being a child route of `advanced_settings` is not the
      // reason, since `local_network` is a sibling child route and does declare one.
      expect(
        kInternetSettingsPageCase.requires,
        isNot(contains(UspTopBar)),
        reason: 'this page has no top bar to require. If one has been added to '
            'the view, add it here too — but check the view first, because the '
            'other direction of this test is what makes the five sections load '
            'bearing.',
      );
      expect(
        kInternetSettingsPageCase.requires,
        hasLength(5),
        reason: 'with no bar in the premise the five sections are the whole of '
            'it, and this page is the wave\'s longest form. Dropping one leaves '
            'four sections vouching for a page that renders five.',
      );
    });

    test('the two dashboard pages pin the containment they are in', () {
      // `usp_dashboard` is roughly forty lines of frame around `sliver_dashboard`, and
      // the two cases are the only pair in the family where one page's tree is inside
      // the other's. That makes the pair worth pinning in both directions: they share
      // the content premise, and the outer page is the only one of the two that can
      // vouch for the frame.
      expect(
        kSliverDashboardPageCase.requires,
        contains(SliverDashboard),
        reason:
            'the inner page is the grid. Without this its premise would hold '
            'against a header bar over an empty viewport.',
      );
      expect(
        kUspDashboardPageCase.requires,
        contains(SliverDashboard),
        reason: 'the outer page renders the inner one, so it must require the '
            'grid too — otherwise its 234 cells could be measuring a frame '
            'around nothing, which is the exact failure the two-case split was '
            'meant to make visible.',
      );
      expect(
        kUspDashboardPageCase.requires,
        contains(UspTopBar),
        reason: 'and the bar is what the outer page adds. It is mounted by the '
            'view itself at usp_dashboard_view.dart:43 rather than passed as '
            '`UiKitPageView.topbar`, so it is the one premise here that would '
            'survive the inner page being swapped in.',
      );
      expect(
        kSliverDashboardPageCase.requires,
        isNot(contains(UspTopBar)),
        reason: 'the inner page has no bar. Requiring one would make the two '
            'cases indistinguishable, and the reason there are two is that the '
            'frame is worth measuring separately.',
      );
    });

    test('page.local_network requires what its 104.7ms per cell bought', () {
      // The most expensive page in the roster by 65% over the second, so it is the one
      // page where "is this cost buying coverage" is a real question. The premise is
      // the answer: five widget types, three of them form fields, which is what makes
      // the page expensive in the first place.
      expect(
        kLocalNetworkPageCase.requires,
        containsAll(<Type>[AppIpv4TextField, AppTextFormField, AppSwitch]),
        reason:
            'a cheaper premise here would be the worst trade in the family: '
            'the same 234 cells at the same price, vouching for less.',
      );
    });

    // The three cases over one page (#1489), each pinned separately rather than in a
    // loop. The premise is the same widget in all three, but what a lost premise
    // *costs* is a different number per tab — 4 of 9, 4 of 7, 4 of 4 — and that number
    // is the whole argument for the assertion, so it is stated where it can be read.
    // The three counts are also how this file records that entering a tab needs no tap
    // here: a case doc can claim coverage, a pinned per-tab premise is what makes the
    // claim falsifiable.
    test('page.statistics requires a section card, not just its tab bar', () {
      // Tab 0, Network: four of its nine sections, because `kPageSweepHeight` decides
      // how far the sliver builds. A tab bar over an empty viewport is exactly what a
      // fixture-less scene produces here, and it fits at every width.
      //
      // This comment used to read "tab 0 of 3, and four of tab 0's nine sections". The
      // second half stands; the first was a limit inherited from a case about another
      // page and is gone — see `kStatisticsPageCase` for the correction.
      expect(
        kStatisticsPageCase.requires,
        contains(StatsSectionCard),
        reason: 'every section on this page is wrapped in one, so the card is '
            'the difference between "the sliver laid out content" and "the tab '
            'bar rendered". Since the case already covers only four of tab 0\'s '
            'nine sections, losing the premise would leave it covering none.',
      );
      expect(
        kStatisticsPageCase.requires,
        contains(StatsTrafficMonitorSection),
        reason: 'the section card is on all three tabs, so it cannot say which '
            'one a cell opened. This one is on tab 0 only, and it is tab 0\'s '
            'first section, so the depth limit cannot drop it.',
      );
      expect(
        kStatisticsPageCase.requires,
        contains(AppChartLegendEntry),
        reason: 'a section renders its "waiting for data" placeholder inside '
            'its own card, so the two premises above survive a scene thinned '
            'to placeholders. The legend entry is on the populated path only — '
            'and a legend row is the thing #1488 fixed, so a cell that cannot '
            'find one is not measuring what this page was swept for.',
      );
    });

    test('page.statistics_devices requires a section card on the tab it opens',
        () {
      // Tab 1, Devices: four of seven, measured — `DeviceDistribution`,
      // `ConnectionTrends`, `ActivityHeatmap`, `SignalQuality`. The premise does one
      // more job here than on tab 0: `initialTab` is a *number*, so a case that
      // silently fell back to tab 0 would still render a tab bar and section cards.
      // What separates the two is which sections are on screen, and this suite's
      // section-level assertion is the card being required at all.
      expect(
        kStatisticsDevicesPageCase.requires,
        contains(StatsSectionCard),
        reason: 'the 1st and 4th sections of this tab are two of the four '
            'legend rows #1488 fixed, and both are inside the depth limit. A '
            'lost premise turns those 234 cells back into what they were '
            'before this case existed: a measurement with those rows absent.',
      );
      expect(
        kStatisticsDevicesPageCase.requires,
        contains(StatsDeviceDistributionSection),
        reason: 'this is the entry that makes `initialTab: 1` a per-cell fact. '
            'It is on tab 1 and no other, and `TabBarView` builds only the '
            'selected page, so a cell that fell back to tab 0 — by a '
            'copy-pasted literal here, or by `initialIndex:` going missing in '
            'usp_statistics_view.dart — cannot find it. Without this entry '
            'that mutation leaves all 702 statistics cells green while two '
            'thirds of them measure the same tab.',
      );
    });

    test('page.statistics_system requires a section card on the tab it opens',
        () {
      // Tab 2, System: four of four — the one *statistics* tab with no depth limit
      // left, so it is the only one of the three whose green sweep means the tab
      // rather than the top of it. (Three of #1489's other tab cases are also
      // whole-tab; this is a statement about statistics, not about the family.)
      // That makes the premise the *only* thing standing between that claim and an
      // empty viewport.
      expect(
        kStatisticsSystemPageCase.requires,
        contains(StatsSectionCard),
        reason:
            'this is the family\'s one fully-covered tab, and full coverage '
            'of nothing is what an emptied premise would report. Its 2nd and '
            '3rd sections are the other two of #1488\'s four legend rows.',
      );
      expect(
        kStatisticsSystemPageCase.requires,
        contains(StatsSystemGaugesSection),
        reason:
            'and this is what makes "fully covered" checkable. The claim on '
            'this case is the strongest of the three — four of four — so it is '
            'the one that most needs a cell to prove it opened tab 2 rather '
            'than reporting tab 0\'s first four sections a third time.',
      );
    });

    test('the three statistics cases differ only in the tab they open', () {
      // The premise of the two above, pinned as a fact rather than left to the reader
      // of three declarations: one page, one fixture, three tabs. If a later edit gives
      // one of them a different scene or drops part of the shared premise, the three
      // sweeps stop being comparable — and "tab 1 is green" would no longer mean the
      // same thing as "tab 0 is green", which is the only reason to declare them this
      // way instead of as three pages.
      //
      // "Differ only in the tab" is deliberately not "carry an identical `requires`".
      // An identical premise would forbid the one entry that makes the tab claim
      // checkable, so what is pinned is the shape: a shared premise every case carries,
      // plus exactly one entry that is the tab, and the three of those all different.
      //
      // Two of those properties — distinct tabs, distinct discriminators — are also
      // asserted generically below, for every per-tab page. The overlap is deliberate
      // and its cost is known: an edit to the statistics cases reds both tests, with
      // two different messages. What only this test says is that the three sweeps are
      // *comparable* — one fixture, one shared premise, exactly one extra type — which
      // is the whole reason to declare them as three cases of one page instead of as
      // three pages. The generic one says only that each case can tell which tab it
      // opened.
      final statisticsCases = kPageSurfaceCases
          .where((c) => c.view().runtimeType == UspStatisticsView)
          .toList();
      expect(
        statisticsCases.map((c) => c.id),
        ['statistics', 'statistics_devices', 'statistics_system'],
        reason: 'the tab cases are found by the class they pump, not by their '
            'ids, so this also catches a fourth tab arriving without a doc.',
      );
      expect(
        statisticsCases
            .map((c) => (c.view() as UspStatisticsView).initialTab)
            .toList(),
        [0, 1, 2],
        reason: 'the tab is a plain `int` with a `clamp(0, 2)` behind it, so '
            'every wrong value here is a legal one: 1 typed twice, or a 3 that '
            'clamps to 2, both sweep a tab twice and report 702 cells. This is '
            'the assertion that a copy-paste cannot pass.',
      );

      // The three entries every case must have, and the reason each is shared: the
      // frame, the fact that the sliver laid out content, and the fact that the fixture
      // populated it. Only the tab's own section is allowed to vary.
      const sharedPremise = <Type>[
        UspTopBar,
        StatsSectionCard,
        AppChartLegendEntry,
      ];
      final tabDiscriminators = <Type>[];
      for (final page in statisticsCases) {
        expect(
          page.requires,
          containsAll(sharedPremise),
          reason: 'page.${page.id} must carry the whole shared premise: three '
              'sweeps of one page are only worth having if a green cell means '
              'the same thing in all three.',
        );
        expect(
          page.forbids,
          kStatisticsPageCase.forbids,
          reason: 'page.${page.id} must exclude the same loading and error '
              'trees tab 0 does.',
        );
        final own =
            page.requires.where((t) => !sharedPremise.contains(t)).toList();
        expect(
          own,
          hasLength(1),
          reason: 'page.${page.id} may add exactly one type to the shared '
              'premise, the first section of the tab it opens. Two would mean '
              'the cases are drifting apart on something other than the tab; '
              'none would mean this case cannot tell which tab it measured.',
        );
        tabDiscriminators.add(own.single);
      }
      expect(
        tabDiscriminators.toSet(),
        hasLength(3),
        reason: 'and the three must be different types. Two cases sharing a '
            'discriminator is exactly the failure the `initialTab` assertion '
            'above catches on the other side — one tab swept twice — reached '
            'from the premise instead of from the view.',
      );
    });

    test('every page swept per-tab opens a distinct tab and can prove which',
        () {
      // The test above is the statistics trio's own, tighter, contract: one fixture,
      // one shared premise, one section each. This one is the rule that outlives it,
      // and applies to all three pages the family now sweeps per tab.
      //
      // The rule is not "the cases look alike" — `wifi_settings`' two do not, and
      // should not: its tabs render unrelated trees, so they have no premise to
      // share. What every per-tab case must have is a required type **no sibling
      // requires**. That is the whole mechanism by which a cell knows which tab it
      // measured, and without it a case that opened the wrong tab reports its 234
      // cells green — which is the defect #1489 found on `statistics` and its
      // follow-up found waiting on these two.
      //
      // What that check can and cannot see, since it is the load-bearing one: it
      // compares *declarations*, so it proves each case named something its siblings
      // did not. It does not prove that type renders only on this tab — `MapsToRow`
      // is on all three `port_forwarding` tabs, so a case declaring it would satisfy
      // this test and still be satisfiable on the wrong tab. Only pumping shows that,
      // which is what the mutation recorded in #1489 did by hand.
      //
      // `(int, int)` per tab-carrying view: the tab this case opens, and how many
      // that page has. The count comes off the view's own `tabCount`, so a case
      // declaring a tab the page does not have — which `clamp` would silently fold
      // onto an already-swept tab — is a red here rather than 234 duplicate cells.
      (int, int)? tabOf(Widget view) => switch (view) {
            UspStatisticsView(:final initialTab) => (
                initialTab,
                UspStatisticsView.tabCount
              ),
            UspWifiSettingsView(:final initialTab) => (
                initialTab,
                UspWifiSettingsView.tabCount
              ),
            UspPortForwardingDetailView(:final initialTab) => (
                initialTab,
                UspPortForwardingDetailView.tabCount
              ),
            UspNodeDetailView(:final initialTab) => (
                initialTab,
                UspNodeDetailView.tabCount
              ),
            // `null`, not 0: "this page has no tabs as far as this test knows" is a
            // different fact from "this case opens tab 0", and conflating them is
            // what would make a *fixture-state* second case read as a tab case.
            _ => null,
          };

      // Grouped by view class, but selected by "some case declares a non-zero tab"
      // rather than by "this page has two cases". The family's next planned coverage
      // step is a second *fixture state* for an existing page — two cases, one tab —
      // and keying on the count would red this test with a diagnosis about tabs.
      final byPage = <Type, List<PageSurfaceCase>>{};
      for (final page in kPageSurfaceCases) {
        byPage.putIfAbsent(page.view().runtimeType, () => []).add(page);
      }
      final perTab = Map.of(byPage)
        ..removeWhere(
            (_, cases) => cases.every((c) => (tabOf(c.view())?.$1 ?? 0) == 0));

      expect(
        perTab.keys.toSet(),
        {
          UspStatisticsView,
          UspWifiSettingsView,
          UspPortForwardingDetailView,
          UspNodeDetailView,
        },
        reason:
            'the four pages swept per tab, found by the tab their cases declare '
            'rather than by reading ids. A fourth page joining them lands here '
            'first — this assertion runs before the per-page ones below — which is '
            'the prompt to give it a `tabOf` arm and a doc on its case.',
      );

      perTab.forEach((viewClass, cases) {
        final tabs = cases.map((c) => tabOf(c.view())!).toList();
        final shown =
            cases.map((c) => '${c.id}=${tabOf(c.view())!.$1}').join(', ');
        // Two cases may open one tab only as two fixture states of it — #1611's
        // "rules full" tabs. A case marks itself as one by naming the tab it
        // shares in `sharesTabWith`; every other pair must open different tabs.
        // Without the mark, a second case on a tab is still what it always was:
        // a wrong `initialTab` the clamp folded onto a swept tab, sweeping it
        // twice while reporting 234 cells each.
        final byTab = <int, List<PageSurfaceCase>>{};
        for (final c in cases) {
          byTab.putIfAbsent(tabOf(c.view())!.$1, () => []).add(c);
        }
        byTab.forEach((tab, onTab) {
          final unmarked = onTab.where((c) => c.sharesTabWith == null).toList();
          expect(
            unmarked,
            hasLength(1),
            reason: '$viewClass tab $tab is opened by '
                '${onTab.map((c) => c.id).join(', ')}. Exactly one may be the '
                'tab\'s own case; any other must be a fixture state of it and say '
                'so with `sharesTabWith`. Every `initialTab` is an `int` behind '
                'a `clamp`, so an unmarked duplicate is a wrong literal: $shown.',
          );
          for (final c in onTab.where((c) => c.sharesTabWith != null)) {
            expect(
              c.sharesTabWith,
              unmarked.single.id,
              reason: 'page.${c.id} says it shares a tab with '
                  '${c.sharesTabWith}, but tab $tab belongs to '
                  '${unmarked.single.id}.',
            );
          }
        });
        for (final (tab, count) in tabs) {
          expect(
            tab,
            allOf(greaterThanOrEqualTo(0), lessThan(count)),
            reason: '$viewClass has $count tabs, so a case declaring tab $tab '
                'clamps onto another case\'s tab and sweeps it twice: $shown. '
                'Distinctness above cannot catch this one, because the clamp '
                'happens inside the view and the declarations still differ.',
          );
        }
        // Deliberately not "tabs 0..n-1, one each": a page may be swept on a
        // non-contiguous subset of its tabs. #1370 recorded exactly that shape —
        // a tab whose fixture cannot get past its loader — and contiguity would
        // report the honest {0, 2, 3} as a duplicate-tab error.

        for (final page in cases) {
          // Siblings are the cases on *other* tabs. A fixture state of the same
          // tab shares its tab type by design; the block above pins those.
          final tab = tabOf(page.view())!.$1;
          final siblings = cases.where((c) => tabOf(c.view())!.$1 != tab);
          final shared = siblings.expand((c) => c.requires).toSet();
          expect(
            page.requires.where((t) => !shared.contains(t)),
            isNotEmpty,
            reason: 'page.${page.id} requires nothing its siblings do not, so '
                'no cell of it can tell that it opened tab '
                '${tabOf(page.view())!.$1} rather than a sibling tab. Add the '
                'tab\'s own widget type to `requires` — `TabBarView` builds the '
                'selected page only, which is what makes such a type a per-cell '
                'fact.',
          );
        }
      });
    });

    test(
        'page.system_log requires the card its third content state has none of',
        () {
      // Wave 4's other narrow premise, and the family's only case whose page has a
      // *third* content state: an empty log list renders a centred icon over one line
      // of prose and no card at all — a tree with no `Row` in it, which cannot
      // overflow at any width in any locale.
      expect(
        kSystemLogPageCase.requires,
        contains(AppCard),
        reason:
            'the empty-list state fits everywhere, so a fixture that drifted '
            'to it would turn all 234 cells green over a page with nothing in '
            'it. The card is what makes those cells mean the two log rows.',
      );
      expect(
        kSystemLogPageCase.requires,
        contains(AppButton),
        reason:
            'and the export button is the right-hand end of the one row this '
            'page can overflow — the row #1380 fixed. Requiring the card alone '
            'would vouch for a card whose tight row had gone.',
      );
    });
  });

  group('the premise is an assertion, not coverage', () {
    // One cell, pumped. The distinction cf91cddc named — a hook that opens the
    // surface runs without ever being able to fail — is only observable by
    // measuring a cell that *should* fail, so this is the one test here that pays
    // for a pump. It costs a `settleIgnoringAnimations` timeout, because a loader
    // animates forever and that is the point of it.
    testWidgets('a page that never left its loader is measured, and fails',
        (tester) async {
      // Deliberately not one of the real cases: this is the tree a drifted
      // fixture produces, and it has to be constructible without a drifted
      // fixture. `requires` is dhcp's, so the failure names a real card.
      final stuckOnLoader = PageSurfaceCase(
        id: 'loader_only',
        view: () => const Center(child: AppLoader()),
        overrides: () => const [],
        requires: kDhcpPageCase.requires,
        forbids: kDhcpPageCase.forbids,
      );
      final family = PageSurfaceFamily(stuckOnLoader);
      final cell = family.enumerateCells().first;

      final verdict = await measureOverflowCell(
        tester,
        family: family,
        cell: cell,
      );

      // Both halves matter, and the first is why the second is needed at all.
      expect(
        verdict.significant,
        isEmpty,
        reason:
            'a loader fits at 320px in every locale — which is exactly why a '
            'sweep that only asked "did a RenderFlex overflow" would call this '
            'cell clean and move on',
      );
      expect(
        verdict.error,
        isNotNull,
        reason:
            'the premise is what turns a clean-but-meaningless cell red. If '
            'this passes with a null error, `onCellSettled` has stopped '
            'asserting and every real sweep is green over whatever renders.',
      );
      expect(
        verdict.error.toString(),
        contains('other than the loaded page'),
        reason: 'the failure has to say what went wrong with the fixture, not '
            'just that something did',
      );
    });

    testWidgets('a page that did render its premise is clean', (tester) async {
      // The control. Without it, the test above is satisfied by an `onCellSettled`
      // that throws unconditionally — which would fail every real cell, but only
      // after someone ran the real sweeps.
      final rendersItsPremise = PageSurfaceCase(
        id: 'premise_met',
        view: () => const Placeholder(),
        overrides: () => const [],
        requires: const [Placeholder],
        forbids: const [AppLoader],
      );
      final family = PageSurfaceFamily(rendersItsPremise);

      final verdict = await measureOverflowCell(
        tester,
        family: family,
        cell: family.enumerateCells().first,
      );

      expect(verdict.error, isNull, reason: verdict.summary);
      expect(verdict.significant, isEmpty);
    });
  });

  group('kPageSweepWidths is derived from ui_kit, not sampled', () {
    test('content narrows at every width the sweep calls a step-up', () {
      for (final width in const [601.0, 1241.0, 1441.0, 1681.0]) {
        expect(
          _contentWidth(width),
          lessThan(_contentWidth(width - 1)),
          reason: '$width is in the sweep because the page gets a *narrower* '
              'content box there than one pixel earlier. If ui_kit\'s margins '
              'changed, this width no longer means what the family\'s header '
              'table says and the list has to be re-derived.',
        );
        expect(kPageSweepWidths, contains(width));
      }
    });

    test('no step-up is missing from the list', () {
      // Enumerated, not sampled — #1225's lesson applied to a different axis. A
      // width list that missed a step-up would be a sweep whose worst case is
      // outside it, and no test of the widths it *does* hold could say so.
      final missed = <double>[];
      for (var width = kMinSupportedScreenWidth + 1; width <= 2560; width++) {
        final narrows = _contentWidth(width) < _contentWidth(width - 1);
        if (narrows && !kPageSweepWidths.contains(width)) missed.add(width);
      }
      expect(
        missed,
        isEmpty,
        reason: 'ui_kit narrows the content box at these widths and the sweep '
            'does not visit them, so each is a pinch the gate cannot see. Add '
            'them to kPageSweepWidths and re-pin both cell counts (each width '
            'is 26 cells per page).',
      );
    });

    test('every width golden CI is recorded sweeping is in the list', () {
      // §8's join key is `file:line`, but the join is only *checkable* where both
      // sides measured the same screen, so every coordinate golden CI visits has
      // to be here or the overlap is smaller than §8 claims.
      //
      // **Four, not two (#1370).** This test read "the two coordinates golden CI
      // shares", which conflated two different sets: `GoldenDevice.defaults` is
      // two (`phone480`, `desktop1280`, `golden_test_config.dart:33`), but golden
      // CI synthesises a device per `--dart-define=screens=<width>`
      // (`golden_runner.dart:43`) and §1.3 records it sweeping four.
      //
      // **Five since #1372 (2026-08-26).** `screen1080` arrived in golden CI on
      // 2026-08-24 (§5's note) and used to be named here as a ticketed gap rather
      // than asserted, because a test cannot pin a width the sweep does not visit.
      // The sweep visits it now, so it is asserted like the rest.
      expect(
        kPageSweepWidths,
        containsAll(<double>[320, 480, 1080, 1241, 1280]),
        reason: 'dropping any of these leaves "the gate found what golden CI '
            'missed" unfalsifiable at that width',
      );
    });

    test('the widest content box the list renders, and the band left over', () {
      // 1080's own pin, and the only one it has. It is not a step-up, so the two
      // tests above cannot hold it: `no step-up is missing` walks the widths where
      // the content box *narrows*, and 1080 is in the middle of a band where it
      // widens. Golden CI's `containsAll` does hold it today, but that couples a
      // coverage decision to another repo's screen set — if golden CI ever drops
      // 1080, the reason it is here would vanish with it.
      //
      // The reason it is here is stated as arithmetic instead: before #1372 the
      // widest content box any swept width granted was 1681's 977px, while the app
      // grants 1192px at 1240px and 1856px at 2560px. Every other width in the list
      // was chosen for a *narrow*-side reason, so a defect needing a wide box was
      // outside the sweep by construction.
      final widestSwept =
          kPageSweepWidths.map(_contentWidth).reduce((a, b) => a > b ? a : b);
      expect(
        widestSwept,
        1032.0,
        reason: 'This is 1080\'s content box, and it is the widest the sweep '
            'renders. If it fell back to 977 someone removed 1080 and reopened '
            'the wide-side band #1372 narrowed; if it rose, a wider width was '
            'added and the header table and the cell-count pins both need it.',
      );

      // The residual band, pinned so it stays a stated gap rather than a forgotten
      // one. #1372 narrowed it from 977→1856 to 1032→1856; it did not close it, and
      // no page has ever been swept at a content box above 1032px.
      expect(
        _contentWidth(1240),
        1192.0,
        reason:
            'the widest content box below the 1241px pinch, and 160px wider '
            'than anything the sweep renders',
      );
      expect(
        _contentWidth(2560),
        1856.0,
        reason: 'ui_kit stops growing the margin at 1681px, so above it the '
            'content box grows without bound — the far end of the band the '
            'sweep still does not reach',
      );
    });

    test('the product floor is the floor the card sweep enumerates from', () {
      expect(
        kPageSweepWidths.first,
        kMinSupportedScreenWidth,
        reason: '320px is a product commitment (density design §2.3), not a '
            'number this family chose. Reading it from the card probe is what '
            'keeps the two sweeps agreeing about where the product ends.',
      );
    });
  });

  group('each page pins its own cell count', () {
    // The pins live in the suite, as `runOverflowSweep` requires. What is checkable
    // here is the arithmetic behind them: the suite says 234 once per page, and 234 is
    // 9 widths × 26 locales — so a locale added to the app fails the suite's pins
    // and this test says why.
    //
    // 208 until #1372 added 1080 on 2026-08-26. Fifteen literals moved with it, and
    // so did every row of the committed `page` baseline (3,120 → 3,510) — which is
    // the cost the ticket weighed and the reason it had to be decided before the
    // remaining waves capture anything.
    test('234 is 9 widths x 26 locales, for every page in the list', () {
      expect(
        kPageSweepWidths.length * AppLocalizations.supportedLocales.length,
        234,
        reason: 'every pin in page_surface_overflow_test.dart is this product '
            'spelled as a literal. If the app ships another locale, every '
            'pins move together — and that is a coverage change worth an '
            'explicit edit, which is why the pin is a literal in the first place.',
      );
      for (final page in kPageSurfaceCases) {
        expect(PageSurfaceFamily(page).enumerateCells(), hasLength(234));
      }
    });

    test('every cell measures the width its axis names', () {
      // The axis value is a string in the cell id and a double in the surface;
      // they are written from the same loop variable today, and a cell whose id
      // disagreed with its viewport would file every finding under the wrong
      // coordinate.
      for (final page in kPageSurfaceCases) {
        final family = PageSurfaceFamily(page);
        for (final cell in family.enumerateCells()) {
          expect(
            cell.axes['screen_px'],
            cell.surfaceSize.width.toStringAsFixed(0),
            reason: '${overflowSweepCellId(family, cell)} was laid out at '
                '${cell.surfaceSize.width}px',
          );
          expect(cell.surfaceSize.height, kPageSweepHeight);
        }
      }
    });
  });
}
