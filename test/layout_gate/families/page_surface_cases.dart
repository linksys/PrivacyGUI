/// The pages the gate sweeps: the #1349 pilot's two, #1377's wave 1 five,
/// #1378's wave 2 nine, #1379's wave 3 six, and #1380's wave 4 twenty-one — **43 of
/// the 45 page views under `lib/page/`**, the register's other two being excluded as
/// unreachable. `test/fixtures/page_roster.tsv` is where that arithmetic lives; this
/// file is where the 43 are declared, and the two are the same claim seen from the two
/// ends `page_roster_test.dart` joins.
///
/// ## The rule that constrained the choice
///
/// §8's graduation rule: **a surface earns a local probe only after it has been
/// fixed to zero.** A probe on a page that still carries debt would force a second
/// allowlist into existence, which is exactly what the empty
/// `test/fixtures/known_overflows.json` exists to avoid. That is what ruled out
/// every area holding the ~135 coordinates golden CI reports — devices, `_shared`,
/// statistics, topology, and admin's firmware-update page — *for the pilot*.
///
/// **Wave 1 (#1377) does not repeal that rule; it pays it.** Five of those pages
/// enter here, and the rule is why four of the five are one-line additions and the
/// fifth came with a widget fix: #1370's inventory re-checked #1302's five sites
/// and found four still clean, while the sweep it ran turned up a *different* site
/// — `usp_single_port_tab.dart:30`, 9 cells, worst +70px. It was fixed in the
/// widget before this list grew, so no page below arrives carrying debt. See
/// [kPortForwardingPageCase].
///
/// ## Why these two, and not one of them twice
///
/// The pilot's deliverable is a **bracket**, not a point: §1.2 has chrome-style
/// provider-free hosts at ~6ms per cell and golden's full-page pumps at ~170ms,
/// and a real page could resemble either. One page sampled once would produce a
/// number with nothing to compare it against, so the two are picked from opposite
/// ends of the cost range this family can span:
///
/// - **`page.dhcp`** — [UspDhcpDetailView], the cheap end and the shape most pages
///   have: a `UiKitPageView.withSliver` holding three cards, fed by three
///   overridden providers. It is also the page whose fixtures were already outside
///   `test/golden_test/` after #1361, so nothing had to move for it.
/// - **`page.wifi_settings`** — [UspWifiSettingsView], the expensive end: a
///   `TabController`, two `Preservable` feature-state providers, a responsive
///   column count that re-derives the grid per width, and four network cards each
///   holding its own row of tiles. If a page-level probe is unaffordable anywhere,
///   it is unaffordable here first.
///
/// Neither needed an allowlist entry, and both are at zero — but only
/// `page.wifi_settings` was at zero *before* this file existed. `page.dhcp` was
/// not: its first sweep reported `usp_dhcp_reservations_detail_card.dart:31` over
/// by 113px at 320px and 141px at 601px in `ar`, and #1349 chose to **fix** the
/// card rather than swap the page out, so the fix and the probe land together. The
/// spec's own remedy was a swap; §11.3 of
/// `doc/testing/overflow_gate_architecture.md` records why the fix was taken
/// instead, along with the run and the numbers. The order matters to anyone reading
/// this list as evidence that the graduation rule was followed: it was followed in
/// substance — no page enters the gate carrying debt — and not in sequence.
///
/// ## What each case pins, and why a page needs a premise a card does not
///
/// Both pages open with `if (status.isLoading) return AppLoader()`. A loader is a
/// centred 48px box: it cannot overflow at any width in any locale. So a fixture
/// that drifts out of shape does not turn this sweep red — it turns it *green over
/// nothing*, which is #1366's F11 finding one layer up (78 popup cells measured a
/// 122px tile while the coverage baseline stayed byte-identical). [PageSurfaceCase.requires]
/// is what closes it, and `page_surface_family_test.dart` is what stops the lists
/// from being quietly emptied.
library;

// No `Scaffold` here: the two dashboard pages that need one set
// [PageSurfaceCase.needsMaterialAncestor] and the host builds it — see
// [kSliverDashboardPageCase] for why those two need it and no other page does, and
// [PageSurfaceCase.view] for why the wrapper may not live in a `view` closure.
// Shown rather than imported whole because this file resolves widget names
// against ui_kit first, and a bare material import would quietly change which
// `AppText`-adjacent name a future `requires` entry means.
import 'package:flutter/material.dart'
    show GridView, LinearProgressIndicator, SizedBox;
import 'package:flutter_svg/flutter_svg.dart' show SvgPicture;
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/components/composed/app_node_list_card.dart';
import 'package:privacy_gui/components/customs/circular_countdown_widget.dart';
import 'package:privacy_gui/components/styled/menus/widgets/app_menu_card.dart';
import 'package:privacy_gui/components/views/service_error_view.dart';
import 'package:privacy_gui/page/_shared/components/detail_widgets.dart';
import 'package:privacy_gui/page/_shared/components/layout_blocks.dart';
import 'package:privacy_gui/page/add_nodes/views/add_nodes_view.dart';
import 'package:privacy_gui/page/add_nodes/views/components/add_nodes_phase_content.dart';
import 'package:privacy_gui/page/add_nodes/views/components/add_nodes_waiting_layout.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_scene.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_scan_rings.dart';
import 'package:privacy_gui/page/channel_finder/views/channel_finder_view.dart';
import 'package:privacy_gui/page/channel_finder/views/components/channel_finder_auto_channel.dart';
import 'package:privacy_gui/page/channel_finder/views/components/channel_finder_channel_row.dart';
import 'package:privacy_gui/page/channel_finder/views/components/channel_finder_content.dart';
import 'package:privacy_gui/page/internet_settings/models/auto_ipoe_models.dart';
import 'package:privacy_gui/page/internet_settings/views/sections/auto_ipoe_section.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_ipoe_view.dart';
import 'package:privacy_gui/page/admin/views/components/usp_password_card.dart';
import 'package:privacy_gui/page/admin/views/components/usp_system_actions_card.dart';
import 'package:privacy_gui/page/admin/views/components/usp_timezone_card.dart';
import 'package:privacy_gui/page/admin/views/usp_admin_view.dart';
import 'package:privacy_gui/page/administration/views/usp_administration_view.dart';
import 'package:privacy_gui/page/advanced_settings/views/usp_advanced_settings_view.dart';
import 'package:privacy_gui/page/ai_assistant/views/router_assistant_view.dart';
import 'package:privacy_gui/page/apps/views/usp_apps_view.dart';
import 'package:privacy_gui/page/dashboard/views/components/dashboard_header_bar.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_map.dart';
import 'package:privacy_gui/page/dashboard/views/usp_dashboard_view.dart';
import 'package:privacy_gui/page/dashboard/views/usp_sliver_dashboard_view.dart';
import 'package:privacy_gui/page/devices/views/components/device_data_used_tiles.dart';
import 'package:privacy_gui/page/devices/views/components/usp_device_filter_panel.dart';
import 'package:privacy_gui/page/devices/views/components/usp_device_list_tile.dart';
import 'package:privacy_gui/page/devices/views/components/usp_signal_strength_indicator.dart';
import 'package:privacy_gui/page/devices/views/usp_device_detail_view.dart';
import 'package:privacy_gui/page/devices/views/usp_device_list_view.dart';
import 'package:privacy_gui/page/dhcp/views/components/usp_dhcp_active_leases_card.dart';
import 'package:privacy_gui/page/dhcp/views/components/usp_dhcp_reservations_detail_card.dart';
import 'package:privacy_gui/page/dhcp/views/components/usp_dhcp_server_info_card.dart';
import 'package:privacy_gui/page/dhcp/views/usp_dhcp_detail_view.dart';
import 'package:privacy_gui/page/dmz/models/dmz_ui_model.dart'
    show DmzDestinationType, DmzSourceType;
import 'package:privacy_gui/page/dmz/views/usp_dmz_view.dart';
import 'package:privacy_gui/page/ddns/views/components/ddns_status_card.dart';
import 'package:privacy_gui/page/ddns/views/usp_ddns_view.dart';
import 'package:privacy_gui/page/_shared/components/usp_info_row.dart';
import 'package:privacy_gui/page/firewall/views/usp_firewall_view.dart';
import 'package:privacy_gui/page/firmware_update/views/components/firmware_install_phase_card.dart';
import 'package:privacy_gui/page/firmware_update/views/components/firmware_update_warning_note.dart';
import 'package:privacy_gui/page/firmware_update/views/firmware_ota_card.dart';
import 'package:privacy_gui/page/firmware_update/views/firmware_ota_view.dart';
import 'package:privacy_gui/page/firmware_update/views/firmware_update_available_banner.dart';
import 'package:privacy_gui/page/firmware_update/views/firmware_update_card.dart';
import 'package:privacy_gui/page/firmware_update/views/firmware_update_view.dart';
import 'package:privacy_gui/page/instant_privacy/views/instant_privacy_view.dart';
import 'package:privacy_gui/page/mac_filter/views/mac_filter_tab.dart';
import 'package:privacy_gui/page/instant_safety/views/instant_safety_view.dart';
import 'package:privacy_gui/page/instant_setup/views/components/pnp_isp_saving_progress.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_entry_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_isp_settings_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_modem_lights_off_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_no_internet_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_pppoe_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_add_nodes_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_flow_frame_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_guest_step_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_night_mode_step_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_wifi_step_view.dart';
import 'package:privacy_gui/page/instant_setup/views/components/pnp_steps_not_saved_note.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_your_network_step_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_static_ip_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_unplug_modem_view.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_waiting_modem_view.dart';
import 'package:privacy_gui/page/internet_settings/views/components/usp_connection_status_banner.dart';
import 'package:privacy_gui/page/internet_settings/views/sections/usp_ipv4_section.dart';
import 'package:privacy_gui/page/internet_settings/views/sections/usp_ipv6_section.dart';
import 'package:privacy_gui/page/internet_settings/views/sections/usp_optional_section.dart';
import 'package:privacy_gui/page/internet_settings/views/sections/usp_renew_section.dart';
import 'package:privacy_gui/page/internet_settings/views/usp_internet_settings_view.dart';
import 'package:privacy_gui/page/ipv6_port_service/views/usp_ipv6_port_service_view.dart';
import 'package:privacy_gui/page/local_network/views/usp_local_network_view.dart';
import 'package:privacy_gui/page/landing/views/home_view.dart';
import 'package:privacy_gui/page/login/views/local_reset_router_password_view.dart';
import 'package:privacy_gui/page/login/views/local_router_recovery_view.dart';
import 'package:privacy_gui/page/login/views/login_local_view.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/menu/views/usp_menu_view.dart';
import 'package:privacy_gui/page/_shared/components/rule_limit_note.dart';
import 'package:privacy_gui/page/port_forwarding/views/components/usp_port_range_tab.dart';
import 'package:privacy_gui/page/port_forwarding/views/components/usp_port_triggering_tab.dart';
import 'package:privacy_gui/page/port_forwarding/views/components/usp_single_port_tab.dart';
import 'package:privacy_gui/page/port_forwarding/views/usp_port_forwarding_detail_view.dart';
import 'package:privacy_gui/page/remote_assistance/views/remote_assistance_confirm_view.dart';
import 'package:privacy_gui/page/shell/usp_top_bar.dart';
import 'package:privacy_gui/page/static_routing/views/usp_static_routing_view.dart';
import 'package:privacy_gui/page/statistics/views/components/stats_section_card.dart';
// One section per statistics tab, imported for a premise and nothing else: an
// unselected `TabBarView` page has no elements, so the first section of a tab is the
// only widget that can tell a cell which tab it actually opened. See
// `kStatisticsDevicesPageCase`.
import 'package:privacy_gui/page/statistics/views/sections/stats_device_distribution_section.dart';
import 'package:privacy_gui/page/statistics/views/sections/stats_system_gauges_section.dart';
import 'package:privacy_gui/page/statistics/views/sections/stats_traffic_monitor_section.dart';
import 'package:privacy_gui/page/statistics/views/usp_statistics_view.dart';
import 'package:privacy_gui/page/notification_history/views/usp_notification_history_view.dart';
import 'package:privacy_gui/page/system_log/views/usp_system_log_view.dart';
import 'package:privacy_gui/page/support/views/usp_support_view.dart';
import 'package:privacy_gui/page/topology/views/components/backhaul_signal_indicator.dart';
import 'package:privacy_gui/page/topology/views/components/node_actions_card.dart';
import 'package:privacy_gui/page/node_light/views/node_blink_control.dart';
import 'package:privacy_gui/page/topology/views/node_reset_cleanup_view.dart';
import 'package:privacy_gui/page/topology/views/usp_node_detail_view.dart';
import 'package:privacy_gui/page/topology/views/usp_topology_view.dart';
import 'package:privacy_gui/page/unified_diagnostics/views/unified_diagnostics_view.dart';
import 'package:privacy_gui/page/unified_diagnostics/views/widgets/diagnostic_start_view.dart';
import 'package:privacy_gui/page/unified_diagnostics/views/widgets/diagnostic_flow_menu.dart';
import 'package:privacy_gui/page/unified_diagnostics/views/widgets/diagnostic_manual_tools_view.dart';
import 'package:privacy_gui/page/unified_diagnostics/views/widgets/diagnostic_results_view.dart';
import 'package:privacy_gui/page/unified_diagnostics/views/widgets/diagnostic_running_view.dart';
import 'package:privacy_gui/page/unified_diagnostics/views/widgets/flow_card.dart';
import 'package:privacy_gui/page/unified_diagnostics/views/widgets/recommendation_card.dart';
import 'package:privacy_gui/page/unified_diagnostics/views/widgets/traceroute_detail_card.dart';
import 'package:privacy_gui/page/wifi_settings/views/components/wifi_network_card.dart';
import 'package:privacy_gui/page/wifi_settings/views/tabs/wifi_advanced_tab.dart';
import 'package:privacy_gui/page/wifi_settings/views/usp_wifi_settings_view.dart';
import 'package:qr_flutter/qr_flutter.dart' show QrImageView;
import 'package:sliver_dashboard/sliver_dashboard.dart' show SliverDashboard;
import 'package:ui_kit_library/ui_kit.dart'
    show
        AppBadge,
        AppButton,
        AppCard,
        AppCheckbox,
        AppChartLegendEntry,
        AppDropdown,
        AppExpansionPanel,
        AppIconButton,
        AppIpv4TextField,
        AppLoader,
        AppPasswordInput,
        AppPinInput,
        AppRadioList,
        AppSelectAutoComplete,
        AppSliverTimeline,
        AppStepper,
        AppSwitch,
        AppTextField,
        AppTextFormField,
        AppTopology;

import '../../mocks/provider_overrides/mock_add_nodes.dart';
import '../../mocks/provider_overrides/mock_channel_finder.dart';
import '../../mocks/provider_overrides/mock_admin.dart';
import '../../mocks/provider_overrides/mock_administration.dart';
import '../../mocks/provider_overrides/mock_apps.dart';
import '../../mocks/provider_overrides/mock_auto_ipoe.dart';
import '../../mocks/provider_overrides/mock_dashboard_page.dart';
import '../../mocks/provider_overrides/mock_devices.dart';
import '../../mocks/provider_overrides/mock_dhcp.dart';
import '../../mocks/provider_overrides/mock_ddns.dart';
import '../../mocks/provider_overrides/mock_node_light.dart';
import '../../mocks/provider_overrides/mock_dmz.dart';
import '../../mocks/provider_overrides/mock_firewall.dart';
import '../../mocks/provider_overrides/mock_firmware_update.dart';
import '../../mocks/provider_overrides/mock_instant_privacy.dart';
import '../../mocks/provider_overrides/mock_mac_filter.dart';
import '../../mocks/provider_overrides/mock_instant_safety.dart';
import '../../mocks/provider_overrides/mock_internet_settings.dart';
import '../../mocks/provider_overrides/mock_ipv6_port_service.dart';
import '../../mocks/provider_overrides/mock_local_network.dart';
import '../../mocks/provider_overrides/mock_static_routing.dart';
import '../../mocks/provider_overrides/mock_statistics.dart';
import '../../mocks/provider_overrides/mock_notification_history.dart';
import '../../mocks/provider_overrides/mock_system_log.dart';
import '../../mocks/provider_overrides/mock_internet_troubleshooting.dart';
import '../../mocks/provider_overrides/mock_login.dart';
import '../../mocks/provider_overrides/mock_menu.dart';
import '../../mocks/provider_overrides/mock_pnp.dart';
import '../../mocks/provider_overrides/mock_port_forwarding.dart';
import '../../mocks/provider_overrides/mock_remote_assistance_confirm.dart';
import '../../mocks/provider_overrides/mock_router_assistant.dart';
import '../../mocks/provider_overrides/mock_topology.dart';
import '../../mocks/provider_overrides/mock_unified_diagnostics.dart';
import '../../mocks/provider_overrides/mock_wifi_settings.dart';
import '../../mocks/test_data/scenes/add_nodes_scene_data.dart';
import '../../mocks/test_data/scenes/channel_finder_scene_data.dart';
import '../../mocks/test_data/scenes/devices_scene_data.dart';
// Both scene files export a top-level `dataState`, so both are prefixed rather
// than one — a bare `dataState()` beside a `pf.dataState()` reads as the same
// fixture twice, and picking the wrong one is exactly the confusion the
// `_scene_data` naming convention exists to prevent (CLAUDE.md, testing structure).
import '../../mocks/test_data/scenes/dhcp_scene_data.dart' as dhcp;
import '../../mocks/test_data/scenes/login_scene_data.dart';
import '../../mocks/test_data/scenes/pnp_scene_data.dart';
import '../../mocks/test_data/scenes/port_forwarding_scene_data.dart' as pf;
import '../../mocks/test_data/scenes/dmz_scene_data.dart' as dmz;
import '../../mocks/test_data/scenes/ipv6_port_service_scene_data.dart' as ipv6;
import '../../mocks/test_data/scenes/node_light_scene_data.dart';
import '../../mocks/test_data/scenes/topology_scene_data.dart';
import '../../mocks/test_data/scenes/unified_diagnostics_scene_data.dart';
import '../../mocks/test_data/scenes/wifi_settings_scene_data.dart';
import 'page_surface_family.dart';

/// `page.dhcp` — the plain-form end of the bracket.
///
/// The fixture is the golden suite's `reservations_list` state: a populated
/// reservation list plus active leases, which is the widest of the three states
/// that page has (`empty` renders one placeholder row and would under-measure the
/// table).
///
/// ## The one exemption from the loader rule
///
/// Every case below forbids [AppLoader] except the one named in
/// [kPagesWhoseLoaderIsContent] — see there. The exemption is a value for the same
/// reason the premises are: `page_surface_family_test.dart` drives both branches off
/// it and pins its membership, so widening it is an edit someone has to make in a
/// named diff rather than a `forbids` list that quietly lost an entry.
///
/// All three cards are required, not just one. They are three independent
/// presentations — an info grid, a lease table and a reservation table — and each
/// is fed by a different provider, so requiring only the first would leave the
/// other two free to fall back to a spinner unnoticed.
final kDhcpPageCase = PageSurfaceCase(
  id: 'dhcp',
  view: () => const UspDhcpDetailView(),
  overrides: () => dhcpDetailOverrides(
    reservationState: dhcp.dataState(),
    lanInfo: dhcp.testLanInfo,
    clients: dhcp.testClients,
  ),
  requires: const [
    UspDhcpServerInfoCard,
    UspDhcpActiveLeasesCard,
    UspDhcpReservationsDetailCard,
  ],
  forbids: const [AppLoader],
);

/// `page.wifi_settings` — the provider-heavy end of the bracket.
///
/// `quickSetupOffState`, not `quickSetupOnState`: quick-setup-on collapses the four
/// per-band networks into two aggregate cards, so the off state renders strictly
/// more of the page. Paired with `defaultAdvancedState` because the view watches
/// both providers on every build regardless of which tab is showing.
///
/// This case measures **tab 0 only**; [kWifiSettingsAdvancedPageCase] is the other
/// tab. Until #1489's follow-up they were one case and this doc said the second tab
/// "would need a tap per cell — a second axis, and one the pilot deliberately does
/// not buy". The cost half of that was true and is now paid at a known price. The
/// mechanism half was not: a tap was never the only way in, and the pilot's own page
/// proved it — `usp_statistics_view` already took an `initialTab` the app supplies
/// from `?tab=N`. What kept this tab unmeasured was that this view had no such
/// argument, which is a missing parameter rather than a second axis. It has one now.
///
/// The lesson worth keeping is the one #1489 states: a limit inherited from another
/// case is a measurement nobody took. This paragraph was that, for four months.
///
/// `DetailSpeedCard` is not here and would be wrong here: it belongs to the device
/// and node detail pages, which are two of the areas §8's rule excludes.
final kWifiSettingsPageCase = PageSurfaceCase(
  id: 'wifi_settings',
  view: () => const UspWifiSettingsView(),
  overrides: () => wifiSettingsOverrides(
    wifiState: quickSetupOffState,
    advancedState: defaultAdvancedState,
  ),
  requires: const [WifiNetworkCard],
  forbids: const [AppLoader],
);

/// `usp_wifi_settings_view` at **tab 1 — Advanced**, the tab [kWifiSettingsPageCase]'s
/// doc spent four months explaining why nobody measured.
///
/// Same view class, same fixture, 234 more cells. It enters the tab the way a deep
/// link does — `initialTab: 1` — for which see [kStatisticsDevicesPageCase]; the two
/// pages now share one mechanism rather than one excuse.
///
/// ## Coverage: the whole tab, five cards
///
/// `UspWifiAdvancedTab` renders five `AppCard`s — client steering, node steering
/// (#1661), DFS and MLO (#1692), each one `Expanded` title + [AppSwitch] row over a
/// description, and the Channel Finder link (#1778), a `NavLinkBlock` with a
/// chevron. Until #1661 it was the DFS card alone. The MLO card is the only one
/// whose row holds a third widget, a status badge, and the only one with a second
/// paragraph, the `Inactive` hint; the fixture is `Inactive` so both are in the sweep. The green still means *the tab* and not a
/// prefix of it, for a reason that does not depend on [kPageSweepHeight]: the cards
/// sit in a `SingleChildScrollView`'s `Column`, which lays out every child whether
/// or not it is in the viewport — only a lazy sliver skips what is off screen.
///
/// It is the shape the rest of this file keeps arriving at as the *fix*, which made
/// it the tab least likely to find anything. The two steering cards were the
/// "future card added to this tab" this paragraph used to promise would inherit the
/// 234 cells, and they did: they entered green.
///
/// ## The premise, and the one thing it has to rule out
///
/// [UspWifiAdvancedTab] is on this tab and no other, so it is what makes `initialTab: 1`
/// a per-cell fact rather than a literal nobody checks — the same role
/// [StatsDeviceDistributionSection] plays for `page.statistics_devices`, and needed here
/// for the same reason: `initialTab` is an `int` behind a `clamp(0, 1)`, so every wrong
/// value is a legal one.
///
/// [AppSwitch] is the second entry. It used to guard a *third* rendering, a centred
/// `noAdvancedWifiSettings` string shown when `ieee80211hByRadio` was empty; #1661
/// removed that arm, because a successful fetch has always read both steering
/// switches and so the tab always has rows. What an empty radio map does now is drop
/// the DFS card only — and the DFS card is the one with the longest description, so
/// a fixture thinned to an empty map would sweep two short cards and report them as
/// this tab's coverage. `defaultAdvancedState` — an alias for `advancedDfsOnState`,
/// which is the name [kWifiSettingsPageCase]'s doc uses for the same object — carries
/// the 5 GHz radio, which is what keeps the DFS card in the sweep. Whichever name the alias
/// points at is what this case actually sweeps, which is the reason to say both here.
///
/// `triBandRadioModels`, for the same reason: with a 6 GHz radio the MLO card's
/// Inactive hint is `mloInactiveHintTriBand`, which names 6 GHz as well and is the
/// longer of its two strings (#2085). Without radios the tab reads none and sweeps
/// only the dual-band `mloInactiveHint`.
final kWifiSettingsAdvancedPageCase = PageSurfaceCase(
  id: 'wifi_settings_advanced',
  view: () => const UspWifiSettingsView(initialTab: 1),
  overrides: () => wifiSettingsOverrides(
    wifiState: quickSetupOffState,
    advancedState: defaultAdvancedState,
    radios: triBandRadioModels,
  ),
  requires: const [UspWifiAdvancedTab, AppSwitch],
  forbids: const [AppLoader, ServiceErrorView],
);

// ===========================================================================
// Wave 1 (#1377) — the five pages whose fixture was already written
// ===========================================================================
//
// Why these five and not five others: each is a `List<Override>` builder that
// already existed in `test/mocks/provider_overrides/`, so the wave's fixture cost
// is zero and what it validates is the wave *process* at the lowest price the epic
// can pay. #1370 then measured all six candidates through this family's own
// geometry, and `usp_statistics_view` dropped out — its builder exists and does not
// get that view past its loader, which is precisely the distinction `requires`
// exists to make. It is re-queued into #1380 with a fixture scope attached.
//
// Each fixture below is the *widest* state its builder offers, for the reason
// `kDhcpPageCase` states: an empty-list state renders a placeholder row and
// under-measures the page it is standing in for.

/// `page.device_list` — the most expensive page in the wave (49.5ms/cell, #1370).
///
/// `allDevices`, not `[]`: the empty state renders one [DetailEmptyBlock] where the
/// populated one renders a [UspDeviceListTile] per device, and the tile is the
/// widget that responds to width.
///
/// The premise names two widgets on two different providers. [UspDeviceListTile]
/// comes from `filteredDeviceListProvider` and [UspDeviceStatusSegmented] from
/// `deviceFilterOptionsProvider`, so requiring only the first would leave the
/// filter row free to vanish while the list still rendered.
///
/// Neither [UspDeviceFilterPanel] (desktop) nor `UspDeviceFilterChipBar` (mobile)
/// can be a premise here, and the reason generalises to every responsive page in
/// this family: a `requires` entry has to hold at **every** width in
/// `kPageSweepWidths` — nine since #1372 — and those two are on opposite sides of
/// the `AppResponsiveLayout` breakpoint. #1377 measured the panel at four of the
/// eight widths that existed then, which is four short of a premise either way.
final kDeviceListPageCase = PageSurfaceCase(
  id: 'device_list',
  view: () => const UspDeviceListView(),
  overrides: () => devicesListOverrides(devices: allDevices),
  requires: const [UspDeviceListTile, UspDeviceStatusSegmented],
  forbids: const [AppLoader],
);

/// `page.device_detail` — 33.7ms/cell (#1370).
///
/// `wifiDetailNoReservation` is the fixture `usp_device_detail_speed_card_overflow_test.dart`
/// picked and for the same reason: it carries **both** a downlink and an uplink
/// rate, so the page renders two [DetailSpeedCard]s side by side at half width
/// each. A single-rate fixture renders one full-width card that cannot overflow,
/// which is the shape that made #1302 invisible to the golden suite.
///
/// So this page's premise doubles as the regression guard for that fix: both
/// required widgets live in the Wi-Fi details card, which the view builds only when
/// `device.shouldShowWifiDetails`, and both are absent from the `device == null`
/// path. That path is why `forbids: [AppLoader]` is the weaker of the two
/// directions here — this view has no loader at all; its degenerate tree is a
/// centred "device not found" column. [PageSurfaceCase.requires] is what catches
/// it.
///
/// [DeviceDataUsedTiles] (#1927) is required too: the connection card builds
/// it only for a device with a WANStats counter, so the fixture carries one,
/// and a fixture that lost it would sweep the card without its longest line.
final kDeviceDetailPageCase = PageSurfaceCase(
  id: 'device_detail',
  view: () => UspDeviceDetailView(mac: wifiDetailNoReservation.device!.mac),
  overrides: () => deviceDetailOverrides(detail: wifiDetailNoReservation),
  requires: const [
    UspSignalStrengthIndicator,
    DetailSpeedCard,
    DeviceDataUsedTiles,
  ],
  forbids: const [AppLoader],
);

/// `page.topology` — 28.7ms/cell (#1370).
///
/// `meshNetworkWithNodeActionsDevicesData`, which is `meshNetworkDevicesData`
/// with the agent listing both node actions (#876), not `singleNodeDevicesData`:
/// the mesh state renders a gateway plus extenders plus their clients, so the
/// tree the ui_kit [AppTopology] lays out is the wider of the two the golden
/// suite covers, and every mesh row carries its menu button.
///
/// [AppTopology] is the premise, and this is the page where a premise earns its
/// keep most visibly. `usp_topology_view.dart:57` returns `SizedBox.shrink()` when
/// `systemInfoDataProvider` has no model — a *zero-sized* tree, which is even more
/// reliably green than a loader. Requiring the topology widget is what makes a
/// dropped `systemInfoData` override fail instead of sweeping 208 empty cells.
final kTopologyPageCase = PageSurfaceCase(
  id: 'topology',
  view: () => const UspTopologyView(),
  overrides: () => topologyViewOverrides(
    // The agent lists both node actions, so its row carries a menu button too
    // (#876), and the button is measured beside an agent's name.
    devicesData: meshNetworkWithNodeActionsDevicesData,
    systemInfoData: testSystemInfoData,
  ),
  requires: const [AppTopology],
  forbids: const [AppLoader],
);

/// `page.topology` with only the router (#2017, REQ-16): no child node, so the
/// page invites one with an Add nodes button above the graph. A second state of
/// the same page view, beside its sibling as #1489 set for cases of one page.
/// [AppButton] is the premise: the topology page draws none but the invitation,
/// so a fixture that grew a child would sweep the page without it and fail here.
final kTopologyRouterOnlyPageCase = PageSurfaceCase(
  id: 'topology_router_only',
  view: () => const UspTopologyView(),
  overrides: () => topologyViewOverrides(
    devicesData: singleNodeDevicesData,
    systemInfoData: testSystemInfoData,
  ),
  requires: const [AppTopology, AppButton],
  forbids: const [AppLoader],
);

/// `page.node_detail` — 33.5ms/cell (#1370).
///
/// `slaveNodeWithBackhaulTiming`, the widest of the seven states the golden suite
/// covers: a **slave** node is what gets the backhaul card built at all
/// (`node is SlaveNode`), a Wi-Fi `mediaType` plus a `signalStrength` is what gets
/// its two-tile interface row instead of the single ethernet block, a non-zero
/// `phyRate` builds the PHY-rate tile and a `lastContactTime` builds the tile beside
/// it. `masterNodeWithDevices` skips the backhaul card entirely and
/// `nodeNotFoundState` renders the not-found column.
///
/// It is a getter over `DateTime.now()` rather than a fixed date, and that is
/// load-bearing here for a different reason than in the golden suite: the tile
/// renders through `DateFormatUtils.formatRelativeTime`, whose `Just now` branch is
/// the only one whose *string length* does not drift day to day — and a string
/// length that drifts is a width that drifts, in 26 locales.
///
/// **What this fixture does not reach, recorded rather than papered over.** The
/// backhaul throughput row is `if (uplinkRate != null || downlinkRate != null)`
/// (`usp_node_detail_view.dart:400`) — *not* `phyRate`, which is what an earlier
/// draft of this case assumed. This fixture carries neither rate, so no
/// [DetailSpeedCard] renders on this page in any of the 234 cells. The premise
/// caught that assumption at all 26 locales of the first width, which is the
/// argument for `requires` being a value stated up front.
///
/// **The "no fixture exists" half of that is no longer true (#1442).**
/// `slaveNodeWithBackhaulRates` carries both rates, written for the qualifier
/// #1442 adds under that row. This case still pumps
/// `slaveNodeWithBackhaulTiming`, deliberately: a case is one page *and one
/// fixture* (§8), the last-contact tile only this fixture unlocks would go with
/// the swap, and changing it re-sweeps 234 cells against the ratchet for a row
/// that is already measured elsewhere. The throughput row is swept by
/// `usp_node_detail_backhaul_overflow_test.dart` — 16 cells, 4 locales × 4
/// widths, 13 of them red under the pre-#1302 caption shape.
///
/// A second case on this page with the rates fixture is the shape that would
/// close it at gate level, and it belongs to #1602's one-fixture-per-page
/// sweep rather than to #1442.
///
/// The premise therefore takes one widget from each card the fixture *does* unlock:
/// [BackhaulSignalIndicator] (the backhaul card's signal tile),
/// [UspDeviceListTile] (the connected-devices card) and [NodeActionsCard] (#876,
/// which the fixture unlocks by listing both node actions; an agent that lists
/// none gets no card). Three cards, three chances to notice the fixture went
/// thin.
///
/// The same node also has an `Identified_LED` row, and its blink is running
/// (#1899), so the actions card carries [NodeBlinkControl] at its widest — the
/// Blink button with the countdown and Stop beside it — above Reboot and
/// Factory Reset. That is the node light half of this fixture, not a second
/// one: the node is unchanged, and the cells are the same 234. Without the
/// node light overrides the page reads `Device.LEDs` through a USP client the
/// gate does not have and shows no blink, so [NodeBlinkControl] is required.
final kNodeDetailPageCase = PageSurfaceCase(
  id: 'node_detail',
  view: () =>
      UspNodeDetailView(deviceId: slaveNodeWithBackhaulTiming.node!.deviceId),
  overrides: () => [
    ...nodeDetailOverrides(slaveNodeWithBackhaulTiming),
    ...nodeLightOverrides(backhaulTimingNodeLights,
        blink: backhaulTimingNodeBlinking),
  ],
  // Not [UspDeviceListTile] since #2152: below 906px the devices are a tab of
  // their own, which [kNodeDetailDevicesPageCase] opens.
  requires: const [
    BackhaulSignalIndicator,
    NodeActionsCard,
    NodeBlinkControl,
  ],
  forbids: const [AppLoader],
);

/// [kNodeDetailPageCase]'s first tab for the router rather than a node (#2152).
/// Live's panel shows the router more than anything else, and no case drew its
/// narrow layout: both node cases are a node's. It has no backhaul card, and its
/// network card is the router's. `sharesTabWith` marks it a fixture state of the
/// node's first tab rather than a tab of its own.
final kNodeDetailRouterPageCase = PageSurfaceCase(
  id: 'node_detail_router',
  view: () => UspNodeDetailView(deviceId: masterNodeWithDevices.node!.deviceId),
  overrides: () => nodeDetailOverrides(masterNodeWithDevices),
  requires: const [DetailEditableName],
  forbids: const [AppLoader],
  sharesTabWith: 'node_detail',
);

/// [kNodeDetailPageCase] opened on its second tab (#2152): the devices on the
/// node. Below 906px the page is two tabs, and [UspDeviceListTile] is on this
/// tab and no other, which is what makes `initialTab: 1` per-cell rather than a
/// literal — `initialTab` is an `int` behind a `clamp(0, 1)`. On a desktop the
/// page is two columns and both cases draw both; the narrow widths are what this
/// case adds.
final kNodeDetailDevicesPageCase = PageSurfaceCase(
  id: 'node_detail_devices',
  view: () => UspNodeDetailView(
    deviceId: slaveNodeWithBackhaulTiming.node!.deviceId,
    initialTab: 1,
  ),
  overrides: () => [
    ...nodeDetailOverrides(slaveNodeWithBackhaulTiming),
    ...nodeLightOverrides(backhaulTimingNodeLights,
        blink: backhaulTimingNodeBlinking),
  ],
  requires: const [UspDeviceListTile],
  forbids: const [AppLoader],
);

/// `page.port_forwarding` — the cheapest page in the wave (22.5ms/cell, #1370) and
/// the only one that did **not** arrive at zero.
///
/// #1370's sweep found `usp_single_port_tab.dart:30` over by up to 70px in 9 of the
/// 208 cells: the tab's header `Row` gave its title no flex constraint, so a locale
/// whose `singlePortForwarding` is long pushed the add-button off the right edge.
/// §8 admits a page only at zero and forbids opening an allowlist entry for one, so
/// the title was wrapped in an `Expanded` **in the widget** and this case landed
/// with the fix, not beside it — the same order #1349 took for
/// `usp_dhcp_reservations_detail_card.dart`.
///
/// `dataState()` over `emptyDataState`: it carries two single-port rules, so the
/// rule rows are measured rather than a [DetailEmptyBlock] standing in for them.
/// Not `dirtyState()` — a dirty page also renders the bottom save bar, which is
/// page chrome the #1314/#1328 sweep already owns.
///
/// This case measures **tab 0**; [kPortRangePageCase] and [kPortTriggeringPageCase] are
/// the other two. All three arrived together with `initialTab`, replacing this doc's old
/// claim that the sibling tabs "would each need a tap per cell" — see
/// [kWifiSettingsPageCase] for what was wrong with that and what stays true about it.
///
/// [UspSinglePortTab] is therefore both the premise and the tab under measurement,
/// and it is on the loaded path only — `_buildTabContent` returns an [AppLoader]
/// while `status.isLoading` and a `ServiceErrorView` on error.
final kPortForwardingPageCase = PageSurfaceCase(
  id: 'port_forwarding',
  view: () => const UspPortForwardingDetailView(),
  overrides: () => portForwardingOverrides(pf.dataState()),
  requires: const [UspSinglePortTab],
  forbids: const [AppLoader],
);

/// `usp_port_forwarding_detail_view` at **tab 1 — Port Range**, and the case with the
/// sharpest reason to exist in this file: the widget it measures carries a fix that was
/// never verified.
///
/// `usp_port_range_tab.dart:32` says it, in a comment written when the fix landed: the
/// header `Row` has the same shape #1370 caught overflowing by up to 70px on
/// [UspSinglePortTab], so it was given the same `Expanded`, and the comment recorded
/// that the constraint was there "**by inspection rather than by a red cell**" because
/// the sweep reached tab 0 only. An honest note and a standing liability — a fix copied
/// to a surface no cell measures is a fix nobody has seen work. These 234 cells are what
/// settle it, and if the copy was wrong they are where that shows up. The comment has
/// been updated in place to point here, so it no longer reads as a live exemption.
///
/// ## Coverage
///
/// Whole tab, no depth limit: `dataState()`'s two range rules make a header plus two
/// rule rows, well inside [kPageSweepHeight] at every width. Entering the tab needs no
/// tap — see [kStatisticsDevicesPageCase].
///
/// ## The premise
///
/// [UspPortRangeTab] is on this tab and no other, which is what makes `initialTab: 1`
/// per-cell rather than a literal — `initialTab` is an `int` behind a `clamp(0, 2)`, so
/// a 0 typed here, or a 3, sweeps a tab that is already swept and still reports 234
/// cells.
///
/// [DetailEmptyBlock] is *forbidden* rather than a second required type, because this
/// tab's thin rendering is not a different widget but the same one with `rules.isEmpty`:
/// `usp_port_range_tab.dart:50` puts an empty block where the rows go, inside
/// [UspPortRangeTab], where the first entry cannot see it. A fixture that stopped
/// carrying range rules — `dataState()` filters by `isPortRange`, so dropping
/// `gameServerRangeRule` and `mediaStreamingRangeRule` from a *shared* default is
/// enough — would sweep a header and an icon and call it this tab's coverage.
final kPortRangePageCase = PageSurfaceCase(
  id: 'port_range',
  view: () => const UspPortForwardingDetailView(initialTab: 1),
  overrides: () => portForwardingOverrides(pf.dataState()),
  requires: const [UspPortRangeTab],
  forbids: const [AppLoader, ServiceErrorView, DetailEmptyBlock],
);

/// `usp_port_forwarding_detail_view` at **tab 2 — Port Triggering**, the deepest rule
/// row on the page and the reason this tab is worth its 234 cells.
///
/// The widget is the same [MapsToRow] all three tabs use
/// (`usp_port_triggering_tab.dart:84`); what differs is what goes into it, and that is
/// the width. Tab 0 and tab 1 put a port range on the left and a single internal target
/// on the right. This tab labels *both* halves and lets either be a range:
/// `"Trigger: 21 TCP"` → `"Forward: 1024-1030 TCP"`
/// (`port_triggering_rule_ui_model.dart:110` and `:114`). Two prefixes and a second
/// protocol is the widest row on the page, and it had never been laid out at 320px in
/// any locale.
///
/// Not the widest it *can* be, though, and the fixture is the limit: `ftpTriggerRule` is
/// single → range and `ircTriggerRule` is range → single (`port_forwarding_scene_data.dart:81`
/// and `:98`), so a range on both sides at once — the genuine worst case — is still
/// unswept. Adding it means widening a fixture three cases share, so it is measured as it
/// stands and the gap is written down rather than papered over.
///
/// One caveat these 234 cells cannot cover, recorded because it changes what a green
/// means here: both halves are built from hardcoded English prefixes, not `loc(context)`,
/// so this row's width does not vary with locale the way the rest of the page's does.
/// These cells sweep nine widths of one string, not nine widths of 26. Localizing those
/// two prefixes would widen this row in exactly the locales that are longest elsewhere,
/// so it is the one place on this page where a green cell is not evidence about the
/// other 25.
///
/// Coverage is the whole tab: `dataState()`'s `ftpTriggerRule` and `ircTriggerRule` make
/// a header plus two rows, each with a range on one side of the arrow and a single port
/// on the other. No depth limit, and no tap — see [kStatisticsDevicesPageCase].
///
/// Premise and `forbids` are [kPortRangePageCase]'s, for its reasons: [UspPortTriggeringTab]
/// is this tab's discriminator, and [DetailEmptyBlock] is forbidden because
/// `usp_port_triggering_tab.dart:50` renders one *inside* that type when
/// `triggeringRules` is empty — and `triggeringRules` is a separate list from the
/// forwarding rules, so this tab can be emptied without either sibling case noticing.
final kPortTriggeringPageCase = PageSurfaceCase(
  id: 'port_triggering',
  view: () => const UspPortForwardingDetailView(initialTab: 2),
  overrides: () => portForwardingOverrides(pf.dataState()),
  requires: const [UspPortTriggeringTab],
  forbids: const [AppLoader, ServiceErrorView, DetailEmptyBlock],
);

/// The three port forwarding tabs again, each with its list at FWDEV#204's rule
/// limit (#1611): 50 single-port, 25 range and 25 triggering rules.
///
/// A full list grows each tab by one row the default fixture never renders: the
/// [RuleLimitNote] under the header, saying why Add is disabled. It is a row of its
/// own rather than a neighbour of the Add button, so a long locale wraps it instead
/// of pushing the button off the edge the way the header title once did (#1377) —
/// and these cells are what show that it does. [RuleLimitNote] is each case's own
/// premise: no tab case requires it, and the default fixture is far below every
/// limit, so a fixture that drifted below one would fail rather than sweep the
/// sibling tab case's tree twice.
///
/// `sharesTabWith` marks each as a fixture state of the tab case it shares a tab
/// with, which is the one way `page_surface_family_test.dart` accepts two cases on
/// one `initialTab`.
final kPortForwardingFullPageCase = PageSurfaceCase(
  id: 'port_forwarding_full',
  view: () => const UspPortForwardingDetailView(),
  overrides: () => portForwardingOverrides(pf.fullDataState),
  requires: const [UspSinglePortTab, RuleLimitNote],
  forbids: const [AppLoader, ServiceErrorView, DetailEmptyBlock],
  sharesTabWith: 'port_forwarding',
);

/// [kPortForwardingFullPageCase] on the Port Range tab.
final kPortRangeFullPageCase = PageSurfaceCase(
  id: 'port_range_full',
  view: () => const UspPortForwardingDetailView(initialTab: 1),
  overrides: () => portForwardingOverrides(pf.fullDataState),
  requires: const [UspPortRangeTab, RuleLimitNote],
  forbids: const [AppLoader, ServiceErrorView, DetailEmptyBlock],
  sharesTabWith: 'port_range',
);

/// [kPortForwardingFullPageCase] on the Port Triggering tab.
final kPortTriggeringFullPageCase = PageSurfaceCase(
  id: 'port_triggering_full',
  view: () => const UspPortForwardingDetailView(initialTab: 2),
  overrides: () => portForwardingOverrides(pf.fullDataState),
  requires: const [UspPortTriggeringTab, RuleLimitNote],
  forbids: const [AppLoader, ServiceErrorView, DetailEmptyBlock],
  sharesTabWith: 'port_triggering',
);

// ===========================================================================
// Wave 2 (#1378) — the instant_setup flow, all nine of its reachable pages
// ===========================================================================
//
// A different kind of wave. Wave 1's five pages were *destinations*: each fetches,
// and its provider's state is "loading" then "loaded". These are the screens of a
// **state machine** — nine views over one `pnpProvider`, where the phase decides
// not merely whether a page has data but which page-sized tree it renders. So a
// fixture here is a phase, and `test/mocks/test_data/scenes/pnp_scene_data.dart`
// holds three composed `PnpState`s that all eight cases below draw from, through
// the single `pnpOverrides()` builder.
//
// **The fixture count, restated as a number (#1378 AC 3).** #1370's inventory said
// 2 of 9 would need a fixture. Reading the nine views says **6 of 9 need a pinned
// phase** and 3 need nothing — but all six are served by *one* override builder
// and three shared states, so the cost is one fixture file, not six. The six are
// the ones that read `pnpProvider` on their build path; the three that need
// nothing are `pnp_isp_settings` (reads it only while `_dhcpSaving`) and the two
// pure `StatelessWidget`s. #1369's projection should be corrected in that shape:
// more pages need a phase pinned than #1370 predicted, and the per-page fixture
// cost is lower than it assumed.
//
// **Nine, after a day at eight.** `pnp_setup` shipped `queued` because the wizard
// renders ui_kit's `AppStepper`, whose bar variant overflowed by `stepCount × 4` at
// every width in every locale — 208 of 208 cells at +12.0px — and the fix was in
// ui_kit rather than here. It was filed as `linksys/privacyGUI-UI-kit#70`, fixed
// there by `936c1da6` (the bar row is divided with `Expanded` instead of a measured
// width), released as **v2.40.2**, and the tripwire that pinned the arithmetic in
// `test/page/instant_setup/views/pnp_setup_view_test.dart` went red on the bump with
// an **empty** incident list — the signal it was written to give. So the last case
// below is the ninth, and the order it appears in is the order it was onboarded
// rather than the order the flow runs (see [kPageSurfaceCases]). `pnp_complete`
// stays excluded as unreachable, unchanged from #1370.

/// `page.pnp_entry` — the flow's front door, pinned at its one loader-free phase.
///
/// Three of this view's four branches are a loader: `_buildLoading` is a bare
/// [AppLoader] and `_buildCheckingInternet` is an [AppCard] *containing* one, so
/// the blanket `forbids: [AppLoader]` rule leaves exactly `AdminReadFailure` — the
/// error card, and also the widest of the four (an icon, a wrapped message, a text
/// button).
///
/// The override is doing more here than picking a branch. `initState` fires
/// `startPostLoginFlow()` in a microtask, which on a real notifier reaches
/// `ref.read(uspClientProvider)!` and lands the flow in `AdminReadFailure` **via
/// its own null-check failure** — a page that looks measured while it is really
/// measuring a crash. `FixedPnpNotifier` no-ops that transition, so the phase
/// under measurement is the phase this case named.
final kPnpEntryPageCase = PageSurfaceCase(
  id: 'pnp_entry',
  view: () => const PnpEntryView(),
  overrides: () => pnpOverrides(pnpAdminReadFailureState),
  requires: const [AppCard, AppButton],
  forbids: const [AppLoader],
);

/// `page.pnp_isp_settings` — the ISP-type hub: three tappable option cards.
///
/// One of the three pages in this wave that needs **no** fixture, and the case
/// says so with an empty override list rather than pinning a phase it does not
/// read. `build` watches the troubleshooting run's phase only inside
/// `_dhcpSaving ? … : null` (`pnpProvider` until #1511 P1), so at rest this page
/// is independent of it.
///
/// [PnpIspSavingProgress] is forbidden for that reason: it is the one tree that
/// replaces the whole page, and its absence is what makes "at rest" a checked
/// claim instead of an assumption about a `bool` field's initial value.
final kPnpIspSettingsPageCase = PageSurfaceCase(
  id: 'pnp_isp_settings',
  view: () => const PnpIspSettingsView(),
  overrides: () => const [],
  requires: const [AppCard],
  forbids: const [AppLoader, PnpIspSavingProgress],
);

/// `page.pnp_no_internet` — the troubleshooter hub.
///
/// The tree does not depend on the phase, so pinning `TroubleshootingNoInternet`
/// is not what gets the page to render — it is what makes the branch a
/// *decision*, and it keeps the hub's listener from handing the run over. What
/// the tree does depend on since #1511 P1 is the caller's ending: PnP's supplies a
/// "continue without internet", which is the hub's "Log into router" button, so
/// the case is handed PnP's.
///
/// Both required widgets are here because they are on opposite sides of the page:
/// [AppCard] is the two option cards and [AppButton] is the two text buttons
/// beneath them, so a `Column` that lost its tail would still satisfy the first.
final kPnpNoInternetPageCase = PageSurfaceCase(
  id: 'pnp_no_internet',
  view: () => const PnpNoInternetView(ending: pnpTroubleshootingEndingScene),
  overrides: () =>
      internetTroubleshootingOverrides(wanPrefill: pnpCurrentWanSettings),
  requires: const [AppCard, AppButton],
  forbids: const [AppLoader],
);

/// `page.pnp_pppoe` — the PPPoE form, prefilled and with its VLAN row open.
///
/// This is the page where the fixture changes what is measured rather than whether
/// anything is. `_prefill` runs in `initState` and reads **only** the run's WAN
/// prefill (`NoInternet.currentWanSettings` until #1511 P1); without it every
/// field renders empty, and
/// `vlanEnabled` is what flips `_showVlan` and adds the VLAN label and field at
/// all. An unpinned fixture would sweep 234 cells of a shorter form than any real
/// user sees — the same under-measurement `kDhcpPageCase` warns about with its
/// empty-list state.
///
/// The premise names both field types because they are different widgets with
/// different intrinsic widths ([AppPasswordInput] carries a trailing reveal
/// button), plus the save button that closes the form.
final kPnpPppoePageCase = PageSurfaceCase(
  id: 'pnp_pppoe',
  view: () => const PnpPppoeView(),
  overrides: () =>
      internetTroubleshootingOverrides(wanPrefill: pnpCurrentWanSettings),
  requires: const [AppTextField, AppPasswordInput, AppButton],
  forbids: const [AppLoader, PnpIspSavingProgress],
);

/// `page.pnp_static_ip` — the static-IP form, prefilled and with DNS expanded.
///
/// Same fixture and the same argument as [kPnpPppoePageCase], one field type
/// further: a non-empty `dnsServer1`/`dnsServer2` flips `_showDns`, which adds two
/// more [AppIpv4TextField]s to the three the form always has. Five labelled IPv4
/// fields in 26 locales is the widest this page gets.
final kPnpStaticIpPageCase = PageSurfaceCase(
  id: 'pnp_static_ip',
  view: () => const PnpStaticIpView(),
  overrides: () =>
      internetTroubleshootingOverrides(wanPrefill: pnpCurrentWanSettings),
  requires: const [AppIpv4TextField, AppButton],
  forbids: const [AppLoader, PnpIspSavingProgress],
);

/// `page.pnp_unplug_modem` — step 1 of the modem-restart flow.
///
/// A pure [StatelessWidget] with no provider at all, so the empty override list is
/// the whole fixture. Its tip card's `Row` is the width-sensitive part: an icon, an
/// `Expanded` body and a chevron, with a tip string that triples in length in some
/// locales.
///
/// The tip **dialog** is not measured. It is behind a tap, and a dialog is a
/// surface of its own rather than a wider version of this page — the gate's own
/// §8 argument for why a new surface earns a new probe rather than a wider sweep.
final kPnpUnplugModemPageCase = PageSurfaceCase(
  id: 'pnp_unplug_modem',
  view: () => const PnpUnplugModemView(),
  overrides: () => const [],
  requires: const [AppCard, AppButton],
  forbids: const [AppLoader],
);

/// `page.pnp_modem_lights_off` — step 2 of the modem-restart flow.
///
/// Structurally [kPnpUnplugModemPageCase]'s twin — same shell, same tip card, a
/// different illustration and different strings. Both are declared rather than one
/// standing in for the other, because "different strings" is the entire axis this
/// family sweeps: they are the same layout only until a locale makes one of the two
/// tip strings wrap and the other not.
final kPnpModemLightsOffPageCase = PageSurfaceCase(
  id: 'pnp_modem_lights_off',
  view: () => const PnpModemLightsOffView(),
  overrides: () => const [],
  requires: const [AppCard, AppButton],
  forbids: const [AppLoader],
);

/// `page.pnp_waiting_modem` — step 3, at its instruction stage.
///
/// Three stages share this view and the phase picks between them:
/// `TroubleshootingNoInternet` renders the plug-back-in instruction,
/// `ModemRestartCountdown` a
/// [CircularCountdownWidget] and `ModemRestartCheckingInternet` a spinner. Only the
/// first is a page-shaped tree; the other two are centred fixed-size boxes.
///
/// So both forbids are load-bearing rather than ceremonial, and they are the reason
/// this page is pinned even though its instruction stage is also what an unpinned
/// fixture happens to render: [AppLoader] rules out the checking stage and
/// [CircularCountdownWidget] the countdown, which together are the only two ways
/// this case could be measuring 234 cells of something that cannot overflow.
final kPnpWaitingModemPageCase = PageSurfaceCase(
  id: 'pnp_waiting_modem',
  view: () => const PnpWaitingModemView(),
  overrides: () => internetTroubleshootingOverrides(),
  requires: const [AppButton],
  forbids: const [AppLoader, CircularCountdownWidget],
);

/// `page.pnp_flow_frame` — the PnP wizard's frame around its Wi-Fi step: the
/// four-step stepper over the split-mode form.
///
/// **This was `page.pnp_setup` until #1511 P4**, when `PnpSetupView` — one page for
/// every step and every status screen — became step pages inside the PnP shell,
/// with the top bar, the stepper and the status screens drawn by
/// `PnpFlowFrameView`. The four cases that swept `pnp_setup_view.dart` moved with
/// what they measure: this one and the three below to the frame, which is the only
/// thing that draws the stepper, and the form itself to [kPnpWifiStepPageCase]. A
/// step page pumped alone shows no stepper, so without this case the stepper — the
/// widget `linksys/privacyGUI-UI-kit#70` overflowed by `stepCount × 4` at every
/// width in every locale — would leave the gate.
///
/// [AppStepper] is the premise that matters most here, as it was on `pnp_setup`:
/// it pins that the frame is on a step of a multi-step plan, and it keeps #70's
/// regression test in the gate. The plan is the longest there is,
/// [pnpPlanWithNightMode] — a router with a guest SSID and a `night_mode_LED`
/// row (#1901), four segments with Your Network — since the more segments, the
/// less room each label has; every LED router gets it. The two field types pin that the
/// step underneath is laid out too — the frame and the widest form, three bands
/// deep because [pnpSplitRouter] is split-mode.
final kPnpFlowFramePageCase = PageSurfaceCase(
  id: 'pnp_flow_frame',
  view: () => const PnpFlowFrameView(stepId: 'wifi', child: PnpWifiStepView()),
  overrides: () => pnpOverrides(
      pnpWizardConfiguringState.copyWith(plan: pnpPlanWithNightMode),
      router: pnpSplitRouter),
  requires: const [AppStepper, AppTextField, AppPasswordInput],
  forbids: const [AppLoader],
);

/// The frame again, in the wizard's **firmware stage** (#1554 §4, folded in from
/// #1561 §2; `page.pnp_setup_firmware` until #1511 P4).
///
/// The wizard installs a newer firmware on first connection (#1553, REQ-B2), and
/// that stage is a status screen the frame draws over Your Network: no stepper, no
/// fields, a progress card. It fails both of the case above's lists, so it is a
/// case of its own — and since #1489 a second case on one view needs no second
/// roster row: `page_roster_test.dart` joins cases to rows through
/// `view().runtimeType`, which is `PnpFlowFrameView` for all four frame cases.
///
/// ## `AppLoader` is this page's *content*
///
/// [kPagesWhoseLoaderIsContent] holds this case for the reason its doc gives: the
/// screen is a router being flashed with the user told not to unplug it, and
/// `FirmwareInstallPhaseCard`'s linear `AppLoader` carries the percentage — a real
/// `LinearProgressIndicator` since ui_kit 3.3.2. So `requires` names `AppLoader`
/// rather than `forbids` naming it, which is the direction that can fail.
///
/// ## `forbids: [AppStepper]` is the sibling guard
///
/// `WizardConfiguring` is the phase a fixture that lost its override would land on,
/// and the frame draws the stepper there. REQ-B0 says the same from the other side —
/// the flash is not a fourth step — and its widget test can say *three* where a
/// `forbids` list can only say *none*.
///
/// **Not `AppButton`, though none is on screen and REQ-B2 requires that.** `forbids`
/// reports as "this cell measured the loading or error path rather than the page",
/// so a button legitimately added would fail 234 cells with a diagnosis about
/// fixtures. The lock has its own test in `pnp_flow_frame_view_test.dart`.
final kPnpFlowFrameFirmwarePageCase = PageSurfaceCase(
  id: 'pnp_flow_frame_firmware',
  view: () => const PnpFlowFrameView(
    stepId: 'network',
    child: PnpYourNetworkStepView(),
  ),
  // Two overrides, and the second is not optional: the phase hands
  // `firmwareUpdateNotifierProvider`'s state straight to W5's card, so without it a
  // real notifier's `build()` runs and its `loadBanks` reaches the USP client — 234
  // cells of a spinner behind an error, which `requires` is what turns red.
  overrides: () => [
    ...pnpOverrides(pnpWizardUpdatingFirmwareState),
    ...firmwareUpdateOverrides(state: gatePnpFirmwareInstallingState),
  ],
  requires: const [
    AppLoader,
    // **The one entry that says *which* progress phase this is**, and the case is
    // pointless without it. The other three are satisfied by `triggering`,
    // `rebooting` and `verifying` as well — `FirmwareInstallPhaseCard` returns the
    // same `_progressCard` for all of them — so a fixture that drifted off
    // `installing` would keep 234 cells green while the thing this case exists to
    // measure disappeared.
    //
    // `LinearProgressIndicator` is the discriminator because
    // `FirmwareOtaInstallProgress.percent` is non-null in exactly two statuses
    // (`downloading`, `installing`), the card passes `value: percent / 100`, and
    // since ui_kit 3.3.2 `AppLoader` routes a **null** value to each visual
    // language's own animation instead — so `value == null` puts no
    // `LinearProgressIndicator` in the tree at all. That is a stronger premise than
    // "there is a bar with a null value": it proves the determinate path was taken,
    // which is the only path with a *width* that is a function of the number.
    //
    // Pinned by mutation, not by reading: with the fixture's phase moved to
    // `rebooting` this case fails, and it fails on this line.
    LinearProgressIndicator,
    FirmwareInstallPhaseCard,
    FirmwareUpdateWarningNote,
  ],
  forbids: const [AppStepper],
);

/// The frame's **completion screens**, the two branches of `WizardWifiReady`
/// (#1602; `page.pnp_setup_complete_*` until #1511 P4).
///
/// They were missing because the gate's unit is `(page, one fixture)` and the view
/// was a state machine: the roster read `swept` on the strength of two cases while
/// most of its builders had no cell at any width. Joining the gate's case list
/// against the golden suite's `states:` keys is what found them. Swept at nine
/// widths, 320px overflowed in all 26 locales in both branches, and unified had a
/// second site — the Print/Done action `Row` — that a 480px golden never saw.
///
/// ## The premises pin the *branch*, not just the phase
///
/// `isSplitMode` is `bands.length > 1`, so the two fixtures differ only in a list.
/// Each case therefore requires the widget the other cannot build and forbids the
/// widget the other must: [LayoutBlock] is the split branch's per-band wrapper,
/// [QrImageView] the unified branch's QR code. That also covers the `bands.isEmpty`
/// fallback inside the split builder, which returns the *unified* tree.
///
/// `forbids: [AppStepper]` is the sibling guard the firmware case carries too. The
/// child is an empty box: the completion screen covers whatever page is under it,
/// and an empty one keeps this case measuring the screen.
final kPnpFlowFrameCompleteSplitPageCase = PageSurfaceCase(
  id: 'pnp_flow_frame_complete_split',
  view: () => const PnpFlowFrameView(stepId: null, child: SizedBox.shrink()),
  overrides: () => pnpOverrides(pnpWizardWifiReadySplitState),
  requires: const [LayoutBlock, AppButton],
  forbids: const [AppLoader, AppStepper, QrImageView],
);

/// `page.pnp_flow_frame_complete_unified` — the other branch of `WizardWifiReady`.
///
/// See [kPnpFlowFrameCompleteSplitPageCase]. The one thing this case carries alone:
/// it is the branch with the **action row** (`Print` beside `Done`), the second
/// overflow site #1602's golden report could not see, because it only goes over at
/// 320px.
final kPnpFlowFrameCompleteUnifiedPageCase = PageSurfaceCase(
  id: 'pnp_flow_frame_complete_unified',
  view: () => const PnpFlowFrameView(stepId: null, child: SizedBox.shrink()),
  overrides: () => pnpOverrides(pnpWizardWifiReadyUnifiedState),
  requires: const [QrImageView, AppButton],
  forbids: const [AppLoader, AppStepper, LayoutBlock],
);

// ===========================================================================
// Wave 3 (#1379) — the six entry surfaces
// ===========================================================================
//
// A third kind of wave. Wave 1's five were destinations that fetch; wave 2's nine
// were the screens of one state machine. These six are what a user sees **before**
// there is a session: the landing page, the three local-login pages, the menu the
// dashboard hands off to, and the first-login firmware screen. What they have in
// common is that four of the six read a provider that is a **USP-mode stub** —
// `routerPasswordProvider` and the since-deleted `autoParentFirstLoginProvider`
// returned hardcoded values — so a fixture here pins a *branch* rather than a
// payload, and two of the four pages have no loading state at all.
//
// **The prediction #1379 was filed on was falsified, and that is the wave's main
// finding.** #1370's inventory said to expect finds here, on the grounds that login
// pages are narrow-column forms in 26 locales. It then swept the five measurable
// ones and found all five at zero across every width and locale, and this wave
// re-confirms that at 9 widths: **no widget fix landed with these six.** So wave 3
// is five declarations and one fixture, and the cost of a wave is not predictable
// from how form-like its pages look.
//
// **The sixth is gone.** `auto_parent_first_login_view.dart` sat one directory
// deeper than the roster's other login pages and was the one page #1370 could not
// measure. It needed the wave's only new *behavioural* fixture and was the first page
// in the family whose loader is content. #1511 P0 deleted it as dead code — no
// in-app entry reached it, and its only exit named a route nothing registers — so
// wave 3 is five cases below, and [kPagesWhoseLoaderIsContent] lost its first entry.

/// `page.home` — the landing page, and the cheapest page in the family
/// (13.8ms/cell, #1370).
///
/// No overrides at all, and unlike [kPnpIspSettingsPageCase] that is not a claim
/// about a provider's initial state: this view watches nothing. Its `_isLoading` is a
/// `final bool = false`, so its `AppFullScreenLoader` branch is dead code — which is
/// exactly why `forbids: [AppLoader]` is worth stating here. `AppFullScreenLoader`
/// *contains* an [AppLoader], so the blanket rule catches that branch coming back to
/// life without this case naming a second type.
///
/// The premise is the two halves of the page, which are structurally unrelated: the
/// [SvgPicture] is the wordmark that is the entire body, and the [AppButton] is the
/// footer's login button. The footer also carries a `FutureBuilder` over
/// `getVersion()` whose `initialData` is `'-'`, so the version line renders in every
/// cell whether the plugin resolves or not — no type of its own to require, and
/// nothing to wait for either.
final kHomePageCase = PageSurfaceCase(
  id: 'home',
  view: () => const HomeView(),
  overrides: () => const [],
  requires: const [SvgPicture, AppButton],
  forbids: const [AppLoader],
);

/// `page.login_local` — the local login form, on a router that has a password hint
/// (23.3ms/cell, #1370).
///
/// Two overrides doing two different jobs, and only one of them is about layout.
///
/// `sessionProvider` is what makes the cell measurable at all. `initState` calls
/// `session.fetchDeviceInfoAndInitializeServices()`, which on the real notifier
/// reaches `sessionServiceProvider` and throws
/// `Service not initialized: USP service not available` — an exception, so the cell
/// fails rather than under-measures. Nothing the view renders depends on the result.
///
/// `authProvider` is the layout half, and it is a *sharpening* of
/// `commonOverrides()`'s shared default rather than a duplicate of it: that one is
/// fixed at `AuthState.empty()`, whose null `localPasswordHint` drops the
/// [AppExpansionPanel] from the card entirely. A hintless router is a real state, but
/// it is the narrower one, so [localLoginWithHintState] is the fixture for the same
/// reason [kDhcpPageCase] takes a populated list over an empty one.
///
/// The panel is therefore in `requires`, where it does double duty: it is a widget on
/// the loaded path, and it is the assertion that this case's own override reached the
/// view. Drop it and 234 cells measure a card one row shorter with nothing failing.
///
/// The `error:` branch of `state.when` is not measured and is not a gap this wave can
/// close: it calls `setErrorMessage` — a `setState` — *during build*, and pinning it
/// would mean measuring 234 cells of a tree that rebuilds itself while being laid
/// out.
final kLoginLocalPageCase = PageSurfaceCase(
  id: 'login_local',
  view: () => const LoginLocalView(),
  overrides: () => loginLocalOverrides(
    authState: localLoginWithHintState,
    deviceInfo: testLoginDeviceInfo,
  ),
  requires: const [AppPasswordInput, AppExpansionPanel, AppButton],
  forbids: const [AppLoader],
);

/// `page.local_router_recovery` — the recovery-key page, showing its error paragraph
/// (21.6ms/cell, #1370).
///
/// A page with no loading state and no loader, like [kDeviceDetailPageCase]: the
/// whole card is built unconditionally, so `forbids: [AppLoader]` is the weak
/// direction here and [AppPinInput] plus [AppButton] are what actually stand between
/// a measured page and a green empty one.
///
/// The fixture's job is the one thing on this page that *is* conditional:
/// `if (state.remainingErrorAttempts != null)` adds a two-line error paragraph under
/// the pin field. [routerRecoveryTwoAttemptsLeftState] pins it present, and which of
/// `_getErrorString`'s three branches is measured is argued at the scene rather than
/// here.
///
/// No type-level premise can see that paragraph — it is an `AppText` like the
/// description above it — so the pin lives in the scene file and in
/// `page_surface_family_test.dart`, which asserts the scene's field is non-null. That
/// is the honest shape for a premise a widget type cannot express, and stating it
/// beats requiring `AppText` and calling the page pinned.
final kLocalRouterRecoveryPageCase = PageSurfaceCase(
  id: 'local_router_recovery',
  view: () => const LocalRouterRecoveryView(),
  overrides: () => routerPasswordOverrides(routerRecoveryTwoAttemptsLeftState),
  requires: const [AppPinInput, AppButton],
  forbids: const [AppLoader],
);

/// `page.local_reset_router_password` — the new-password form (26.2ms/cell, #1370).
///
/// The widest form in the wave: two [AppPasswordInput]s and an [AppTextFormField],
/// each with its own localized label, above a save button. All three are required
/// because they are three different widgets with three different intrinsic widths,
/// and the retype field sits inside a `Focus` wrapper that a refactor could drop
/// without touching the first.
///
/// Like [kLocalRouterRecoveryPageCase] this view has no loader at all.
/// [routerPasswordValidState] pins the save button's enabled branch; the scene file
/// records both why that is pinned and the one part of this form the sweep does not
/// reach — the seven password rules, which ui_kit renders only on focus.
final kLocalResetRouterPasswordPageCase = PageSurfaceCase(
  id: 'local_reset_router_password',
  view: () => const LocalResetRouterPasswordView(),
  overrides: () => routerPasswordOverrides(routerPasswordValidState),
  requires: const [AppPasswordInput, AppTextFormField, AppButton],
  forbids: const [AppLoader],
);

/// `page.menu` — the ten-card menu grid, badges included (40.1ms/cell, #1370 — but
/// **23.0 measured**, and the wave's dearest page is the reset form at 26.4).
///
/// The one case in this file whose #1370 figure did not survive its own fixture. The
/// inventory measured this page with no overrides, where both providers below land in
/// `AsyncError`, and an error path costs a throw, a stack capture and a log line per
/// cell — so 40.1 was 234 cells paying for two failures each, not a heavy grid.
/// §11.11 draws the general rule out of it: a queued figure taken without a fixture is
/// an upper bound on the swept one, never a prediction of it.
///
/// Nine cards, the same in a debug and a release build. Until #1836 there was a
/// tenth, the `kDebugMode`-only usp-console item, and since `kDebugMode` is true
/// under `flutter test` this sweep measured a grid one row taller than a release
/// build rendered. That item went with the console, so the two grids are now one.
///
/// The grid is the page's width story. `crossAxisCount` is 3 above the mobile
/// breakpoint and 1 below it, with a fixed `mainAxisExtent` either way — so a card's
/// content box is roughly a third of the content width on six of this family's nine
/// widths and all of it on the other three, and its title row has to hold a localized
/// title plus a badge in both shapes.
///
/// Which is why both providers are overridden. Each feeds one badge and each renders
/// it only when its own value is non-null; unoverridden, both `build()`s reach a USP
/// service, land in `AsyncError`, and the page renders nine cards with two of them
/// silently missing an [AppBadge]. [AppBadge] is in `requires` to make that a failure
/// rather than a slightly narrower measurement — see `mock_menu.dart`.
final kMenuPageCase = PageSurfaceCase(
  id: 'menu',
  view: () => const UspMenuView(),
  // `dhcp.testLanInfo` rather than a LAN fixture of the menu's own: the view reads
  // exactly one field off it (`dnsServers`), so a second composed `LanInfoUIModel`
  // would be eight lines restating a fixture that already exists to say the same
  // thing. The scene stays where its own page's cases can see it.
  overrides: () => menuOverrides(
      lanInfo: dhcp.testLanInfo, privacyMode: MacFilterMode.allow),
  requires: const [AppMenuCard, AppBadge],
  forbids: const [AppLoader],
);

// ## Wave 4 (#1380): the last twenty-one, and what "the last" cost
//
// The wave that closes the epic, so it is the one that has to account for every
// row rather than pick the tractable ones. Its shape is set by #1370's inventory
// finding, not by a theme: **13 of the 21 had no fixture that got the view past
// its loader**, which is a different kind of work from wave 3's declarations and is
// why this wave is written in two slices — the eight pages that already render,
// then the thirteen that needed a fixture first.
//
// The four exclusion candidates are argued in `test/fixtures/page_roster.tsv` and
// §11.12, and three of the four were **kept**. Only unreachability excludes a page
// here, and only two rows in the register meet it.

/// `page.advanced_settings` — six navigation rows, and the wave's first widget fix
/// (16.9ms/cell, #1370).
///
/// The cheapest page in the wave and the only one of the 21 that needs no overrides
/// at all: a `StatelessWidget` that watches nothing and builds six
/// [AppSectionItemData] literals. So [LayoutBlock] in `requires` is not standing in
/// for a provider having resolved — there is no provider — it is standing for the
/// body having been built at all, which is what a cell that lost the page to its
/// chrome would lack.
///
/// It is also the page that shows why a premise of one type is enough *here* and
/// would not be elsewhere: all six rows are the same widget with a different
/// localized title, so requiring a second type would pin nothing a refactor could
/// break independently.
///
/// **The fix that landed with it** is `usp_advanced_settings_view.dart:110`, one of
/// #1370's five open sites. `_buildCard`'s `Row` held an [AppText] and a chevron with
/// no flex on either, so a long localized title pushed the icon past the row — the
/// same shape #1349 fixed in the reservations card and #1377 fixed in the single-port
/// tab, and the same trade: an overflow becomes a **wrap**, which no cell in this
/// family can see. So it carries a readability guard in
/// `test/page/_shared/page_surface_overflow_test.dart`, beside the other two.
final kAdvancedSettingsPageCase = PageSurfaceCase(
  id: 'advanced_settings',
  view: () => const UspAdvancedSettingsView(),
  overrides: () => const [],
  requires: const [LayoutBlock],
  forbids: const [AppLoader],
);

/// `page.remote_assistance` — the CA's session-confirmation card (13.3ms/cell,
/// #1370).
///
/// The page a Linksys agent lands on from an emailed link, and the wave's one page
/// whose fixture is a service rather than a state — `mock_remote_assistance_confirm.dart`
/// argues both that and why the session is `pending`.
///
/// The two constructor arguments are the premise as much as the overrides are. Both
/// default to `''`, and `''` sends `build` down `_buildMissingParamsView` before it
/// reads a provider at all — a centred icon and two paragraphs, which is a page that
/// cannot overflow and would have made all 234 cells green over nothing. So they are
/// passed non-empty here, and [AppButton] in `requires` is what proves it: the retry
/// button exists only on the validated-with-error path, so a cell that fell back to
/// the missing-params screen fails rather than under-measures.
///
/// No loading state to forbid in the usual sense — the validating branch renders a
/// bare [CircularProgressIndicator], not an [AppLoader] — but the blanket rule is
/// kept for the reason [kHomePageCase] keeps it: it costs nothing and it catches a
/// refactor that swaps in the ui_kit component.
final kRemoteAssistancePageCase = PageSurfaceCase(
  id: 'remote_assistance',
  view: () => const RemoteAssistanceConfirmView(
    sessionId: 'gate-session-0001',
    token: 'gate-token',
  ),
  overrides: () =>
      remoteAssistanceConfirmOverrides(sessionInfo: gateSessionPendingInfo),
  requires: const [AppCard, AppButton],
  forbids: const [AppLoader],
);

/// `page.support` — the FAQ page (41.0ms/cell, #1370).
///
/// Five [AppExpansionPanel]s over a static `faq_data.dart` list, then two
/// [LayoutBlock] rows — the remote-assistance entry point and the visit-support
/// footer — each an icon, an `Expanded` two-line column and a trailing chevron. Both
/// types are required because they are the page's two halves and neither implies the
/// other: the accordions come from a `static final` list that cannot fail, so
/// [AppExpansionPanel] alone would pass on a page whose bottom half had vanished.
///
/// The one override is not a layout fixture, and `mock_remote_assistance_confirm.dart` says
/// so in the two directions it *is* one — the per-cell cost of two `AsyncError`s, and
/// which state of the page is the honest one to pin.
///
/// ## What this case does not measure, stated rather than implied
///
/// `AppExpansionPanel` builds its content behind `if (widget.isExpanded)`, and this
/// view passes no `initialExpandedIndices` — so all five panels are collapsed in
/// every cell and **no FAQ answer is ever laid out**. The answers are the page's
/// longest strings and each is an `Expanded` text beside a 16px external-link icon,
/// so this is a real gap rather than a technicality.
///
/// It is also not one a provider override can close: the expansion state is the
/// widget's own `ValueNotifier`, reachable only by tapping, and this family's runner
/// measures a settled tree without interacting with it (that is the dashboard card
/// sweep's `cardTabIndexProvider` trick, and there is no equivalent knob here). The
/// same shape as [kLocalResetRouterPasswordPageCase]'s seven password rules, which
/// ui_kit renders only on focus. Closing it needs an interaction axis in the runner,
/// which is a change to `sweep.dart` and not to this list.
final kSupportPageCase = PageSurfaceCase(
  id: 'support',
  view: () => const UspSupportView(),
  overrides: () => deviceCredentialsOverrides(),
  requires: const [AppExpansionPanel, LayoutBlock],
  forbids: const [AppLoader],
);

/// `page.unified_diagnostics` — the diagnostics landing step (17.8ms/cell, #1370).
///
/// No overrides, and here that is a claim about a provider's initial state rather
/// than about the page watching nothing. `UnifiedDiagnosticsNotifier.build()` returns
/// `const UnifiedDiagnosticsState()` synchronously — `step` defaults to
/// `DiagnosticStep.idle` — and nothing in `build` touches
/// `unifiedDiagnosticsServiceProvider`, so the `switch (state.step)` in the view lands
/// on `DiagnosticStartView` with no service reached and no error path taken. The other
/// eight steps all require a run, which requires a `DiagnosticScope` from a real
/// executor; they are not reachable from a provider override and are not measured
/// here.
///
/// [DiagnosticStartView] is in `requires` rather than a ui_kit type, and this is the
/// one case in the family where the premise names a page-private view: it *is* the
/// step pin. `AppCard` would be satisfied by six of the nine steps, so requiring it
/// would leave the sweep free to measure whichever one a default-state change landed
/// on, which is precisely the drift a premise exists to catch.
///
/// **The fix that landed with it** is `diagnostic_start_view.dart:125`, #1370's
/// widest single site at +74px over 9 cells. `_PrimaryAction`'s `Row` already had an
/// `Expanded` on its text column, so the overflow was not a missing flex — it was the
/// trailing [AppButton], whose intrinsic width is a localized label plus padding and
/// which a tight `Expanded` sibling cannot squeeze. See the view for the shape the fix
/// took and why it is not a third instance of the wrap trade.
final kUnifiedDiagnosticsPageCase = PageSurfaceCase(
  id: 'unified_diagnostics',
  view: () => const UnifiedDiagnosticsView(),
  overrides: () => const [],
  requires: const [DiagnosticStartView, AppCard, AppButton],
  forbids: const [AppLoader],
);

/// `firmware_update_view` — the manual firmware flow's landing phase.
///
/// Two stacked cards and a footnote: a router status card (56px image, model and
/// serial in an `Expanded` column, then a list of firmware banks), the phase-driven
/// action card, and an icon-plus-`Expanded`-text warning note. Both cards are a `Row`
/// whose fixed child is an icon or an image and whose flexible child is a localized
/// string, which is the shape this whole wave has been fixing.
///
/// **#1549 took the third card off this page.** `_OtaCheckCard` — and the fix wave 4
/// landed in it — moved whole to [kFirmwareOtaPageCase], which is why this doc is
/// shorter than it was and why that case exists rather than this one growing a second
/// fixture. The two pages are now two surfaces with two card lists, and one case each
/// is what keeps a cell's coordinates meaning one thing.
///
/// **`forbids: [AppLoader]` earns its keep here**, which is worth saying because on
/// five of wave 3's six pages it was inert (§11.11). `_buildLoadingBanks` renders one
/// whenever the banks list is empty and still fetching, and seven of the eleven phases
/// render a linear one. So a fixture that lost either the banks override or the notifier
/// override would land on a spinner, and the `forbids` is what turns that into a failure
/// instead of 234 green cells.
///
/// #1549's split briefly made that an asymmetry with `firmware_ota` — the banks list
/// stayed here — and #1551 ended it: the status card is now
/// [FirmwareRouterStatusCard], shared by both pages, so both carry the same tripwire.
/// What is still asymmetric is the fixture, and deliberately: this case keeps the
/// default banks because its banks list is what it measures.
///
/// **The fixture pins the notifier, not just the data** — `mock_firmware_update.dart`
/// says why: `initState` posts a frame callback that calls `loadBanks()`, so without
/// that override the state a cell measures is decided by which frame the sweep settles
/// on.
final kFirmwareUpdatePageCase = PageSurfaceCase(
  id: 'firmware_update',
  view: () => const FirmwareUpdateView(),
  overrides: () => firmwareUpdateOverrides(),
  requires: const [AppCard, AppButton],
  forbids: const [AppLoader],
);

/// `firmware_ota_view` — the cloud firmware flow, split off the page above by #1549.
///
/// **Two cards and a footnote in the state it is swept in**, and it used to be one:
/// the shared router status card (#1551) above, then the check card, then the
/// phase-driven action card — which is `SizedBox.shrink()` in `idle` and `checkingOta`,
/// because on this page the entry point *is* the check card — then the warning note.
/// The nine widths were already worth paying for the check card alone, which is the
/// widest thing wave 4 measured.
///
/// **The status card arrives here already swept, and is re-measured anyway.** It is
/// [FirmwareRouterStatusCard], the same widget and the same 56px-image-plus-`Expanded`
/// row [kFirmwareUpdatePageCase] has always measured — but the banks fixture differs
/// (`gateFirmwareBanksWithOta`, whose two rows carry versions and whose third row must
/// not become a slot) and so does everything laid out beside it. A shared widget under
/// a different card list is a different measurement.
///
/// **This case inherits a measured site, not an assumption.** `_OtaCheckCard` was
/// wave 4's widest: **50 of 234 cells**, all 26 locales at 320px, worst `ru` at
/// +357px and `en` itself at +160px. It is also the one site where the obvious fix was
/// wrong — the sibling card twenty lines up lays two buttons out in a `Wrap`, but
/// neither of *these* two children fits a 256px line alone, and `RenderWrap` reports
/// nothing when a child does not fit. Copying the sibling would have turned a reported
/// overflow into an unreported one. The card carries its own `_stackBelow = 600.0` and
/// the measurement behind it, and it moved here unchanged, under the same card padding
/// at the same breakpoints.
///
/// **So the numbers carry, and the cells are still re-measured.** A moved widget under
/// identical constraints lays out identically — but "identical" is a claim about this
/// page's card list, not about the widget, and the card list is what changed. The
/// baseline rows for this group are generated against this page rather than copied
/// from `firmware_update`'s, for the same reason #1549's roster row forbids inheriting
/// a sibling's ms/cell: an inherited number has no error bar.
///
/// **`forbids: [AppLoader]` stopped being inert here when the status card arrived.**
/// It was, and was stated to be — the same honesty §11.11 owes for five of wave 3's
/// pages — because the check card expresses its busy state through
/// `AppButton.isLoading`, a figure layer over the button rather than a loader beside
/// it. The status card brought `_buildLoadingBanks` with it, which renders one whenever
/// the banks list is empty and still fetching, so this page now has the same tripwire
/// its sibling has always had: a fixture that lost the banks override or the notifier
/// override lands on a spinner and fails, instead of measuring 234 green cells of
/// placeholder. The tripwire that was already here is unchanged — four of the eleven
/// phases render `FirmwareInstallPhaseCard`'s linear loader, so a fixture that drifted
/// off the landing state fails rather than sweeping a progress card.
///
/// `gateFirmwareNoUpdateFoundState` pins a returned verdict, which is the widest
/// reachable form of the row — `mock_firmware_update.dart` says why that verdict is a
/// choice, and it is now a choice about *this* page.
///
/// **The banks fixture is the one this case cannot take the default of.** #1550 hides
/// the check button entirely on a router with no virtual `ota` row (REQ-A1), and
/// `gateFirmwareBanks` is exactly that router — two NAND banks and nothing else. The
/// default would therefore sweep a card holding one wrapping sentence, which is the
/// one state on this page that *cannot* overflow, at nine widths. `requires:
/// [AppButton]` is what makes that a failure rather than 234 green cells: the sibling
/// case above keeps the default because its banks list is what it measures, so the two
/// fixtures stay apart and each says why.
///
/// **What #1551 added to this page and this case does not sweep: the install button.**
/// `updateAvailable` renders a second, full-width [AppButton] (`firmware-ota-install`)
/// under the verdict, and no cell anywhere renders it — the fixture pins
/// `noUpdateFound`, which is a verdict with no offer attached. Recorded as a gap rather
/// than closed, and the reason is not cost:
///
///   * **swapping this fixture's verdict would break a measured guard.** The
///     readability group `'readability at the site wave 4 fixed in firmware_ota'`
///     (`page_surface_overflow_test.dart`) pumps `overrides()` from this case and
///     hard-requires `loc.firmwareNoUpdateFound` present exactly once, with a
///     re-derived `kOtaStatusLineCeiling` and its clip, wrap and split-token
///     assertions all built on that sentence. It is the guard standing over wave 4's
///     50 red cells; trading it for the offer state is a net loss.
///   * **adding a tenth case, or a second group, costs the gate bookkeeping** —
///     `kReadabilityGuardWeightMs` and its prose derivation, the roster row, the
///     baseline rows — which on this seam has repeatedly dwarfed the change itself.
///   * **and the risk it would be buying is measured at zero.** A throwaway probe
///     pumped this page in the `updateAvailable` state at all nine widths in all 26
///     locales — the same 234 coordinates a cell would add — under real fonts, and
///     found no overflow exception, no clipped label, and no negative slack on either
///     button. `updateNow`'s intrinsic width is below `checkForUpdates`'s in **every**
///     locale (worst `de` 117.2px vs `fr` 177.9px), and the install button is granted
///     the full content box rather than the check button's share of a `Row` — so the
///     already-swept button dominates it on both terms of the comparison.
///
/// That last bullet is why this stays a note: the gap is in the coverage, not in the
/// page. What would reopen it is a *third* control in that arm or a label that is no
/// longer dominated, and either is a reason to pay for the tenth case then.
/// `firmware_update_view` again, in its **`failed`** phase — and the case that found a
/// live overflow rather than recording a coverage gap.
///
/// The second fixture-state case in this family after `pnp_setup_firmware`, and the
/// mechanism is the one that case established: same view file, one roster row, its own
/// `requires`/`forbids`. What is different is what it bought. `FirmwareInstallPhaseCard`
/// is rendered by both firmware pages and by the setup wizard, in six of eleven phases,
/// and **not one cell rendered the two arms that open with a title `Row`** — `_failed`
/// and `_done`. Both were a bare `Row(Icon(24), AppGap.sm(), AppText.titleMedium(...))`
/// with no `Expanded`, which at the 320px floor leaves the sentence about 198px.
/// Measured on this state at nine widths in 26 locales: **`pl` +30.0px, `it` +21.0px,
/// `es` +12.0px, `sv` +11.0px**, all four at 320px. Fixed in `lib/` first — §8's
/// graduation rule — so this case arrives at zero and `known_overflows.json` stays empty.
///
/// **The manual page rather than the OTA page**, for two reasons that both cut the same
/// way: the OTA case's fixture is pinned by two readability guards now (wave 4's
/// `firmwareNoUpdateFound` and #1572's `notChecked` history line), so a third state was
/// never going to live there; and `_failed`'s body is where #1572's seven error-code
/// sentences land, which is the manual flow's own failure surface as much as the OTA
/// one's.
///
/// ## What the premise can and cannot pin
///
/// `requires: [FirmwareInstallPhaseCard, AppButton]` with `forbids: [AppLoader]` rules
/// out everything except the two title-`Row` arms:
///
///   * `idle` renders the upload card and no phase card at all — caught by `requires`.
///   * `triggering`, `installing`, `rebooting`, `verifying` render the progress card's
///     linear loader — caught by `forbids`.
///   * `done` passes. **That one is a deliberate equivalence, not a hole**: the two arms
///     are the same tree with a different icon, string and body, so a fixture drifting
///     between them measures the same `Row` this case exists for. It is stated here
///     because `pnp_setup_firmware` needed a type-unique premise
///     (`LinearProgressIndicator`) and this one has none available — there is no widget
///     type only `failed` renders. If the two arms ever diverge, that is the moment this
///     case needs a real discriminator.
final kFirmwareFailedPageCase = PageSurfaceCase(
  id: 'firmware_failed',
  view: () => const FirmwareUpdateView(),
  overrides: () => firmwareUpdateOverrides(state: gateFirmwareFailedState),
  requires: const [FirmwareInstallPhaseCard, AppButton],
  forbids: const [AppLoader],
);

final kFirmwareOtaPageCase = PageSurfaceCase(
  id: 'firmware_ota',
  view: () => const FirmwareOtaView(),
  overrides: () => firmwareUpdateOverrides(banks: gateFirmwareBanksWithOta),
  requires: const [AppCard, AppButton],
  forbids: const [AppLoader],
);

/// `router_assistant_view` — the AI assistant's configuration screen.
///
/// The one page in the family that builds its own `Scaffold` and Material `AppBar`
/// instead of going through the app's page chrome, which is why #1370 found a title
/// overflow here and nowhere else: the chrome sweep (#1314/#1328) measures
/// `AppTopBar`, and this page does not use it.
///
/// **Which of its two screens a cell measures, and why there is no choice.** `build`
/// returns the config screen while `_needsConfig`, the chat screen otherwise, and
/// `_needsConfig` is true for every cell because `dotenv` is never loaded in a widget
/// test — `mock_router_assistant.dart` argues that at length. The chat screen is not
/// merely unmeasured, it is unreachable: reaching it means constructing a
/// `RouterChatController`, whose first act is an AWS Bedrock call.
///
/// [AppPasswordInput] therefore carries the whole premise. It is the one widget of
/// the three that the chat screen cannot produce — the chat input is an
/// [AppTextField] and it has an [AppButton] too — so it is what fails if a future
/// edit makes the chat screen the default, or if the store override stops resolving
/// and the form is measured sealed.
///
/// **`forbids: [AppLoader]` is inert here**, as it was on five of wave 3's six pages
/// (§11.11): this view renders no [AppLoader] in either screen. While restoring, it
/// seals the inputs and relabels the button `loading` instead — a state the fixture
/// resolves inside the first frame, and one that a `forbids` could not have caught
/// anyway. Kept because the blanket rule is what makes an *exemption* argue for
/// itself; see [kPagesWhoseLoaderIsContent].
///
/// **The fix that landed with it** is `router_assistant_view.dart:409`, the wave's
/// only chrome site: 7 of 234 cells, all at 320px, `tr` worst at +89px. The title
/// needs a 409px screen to sit on one line, so the fix gives it a second line and
/// the toolbar the height for it below 420px. The view says why two lines beat both
/// an ellipsis and a smaller font, and the same edit covers the chat screen's copy
/// of the `Row` — which the gate does not measure and which this case's own doc
/// explains it cannot.
final kRouterAssistantPageCase = PageSurfaceCase(
  id: 'router_assistant',
  view: () => const RouterAssistantView(),
  overrides: () => routerAssistantOverrides(),
  requires: const [AppPasswordInput, AppTextField, AppButton],
  forbids: const [AppLoader],
);

/// `usp_sliver_dashboard_view` — the dashboard grid itself, and this family's most
/// expensive page by a factor of ten.
///
/// **The one page whose pieces were all already measured, and which is swept anyway.**
/// Its header is [DashboardHeaderBar], which the chrome sweep has pumped at every
/// screen width in every locale since #1314; its cards are the nineteen the #1183 card
/// sweep pumps at each one's narrowest realization. So the case for excluding it writes
/// itself, and it is wrong for a reason worth stating once: both of those sweeps
/// measure a piece in a box of the gate's own choosing. This one measures the
/// composition — the header at the page's `pageMargin`, and each card at the width the
/// *real* grid gives it, which is the widest realization rather than the narrowest,
/// under a `SliverDashboard` whose column count the controller re-derives per
/// breakpoint. A card that is clean at its narrowest 4-column slot and broken at its
/// 12-column one is invisible to every other suite in the gate.
///
/// **What it does not reach, said plainly.** `SliverDashboard` is a lazy sliver and
/// `kPageSweepHeight` is 1600px, so a cell builds the cards above the fold and stops:
/// measured, **4 of the 19 at 320–905px and 7 at 1080px and up**, in `createDefaultLayout`
/// order — the stats panel, device info, network status and topology, joined at the wide
/// widths by LAN info, ethernet ports and system status. The other twelve are measured by
/// the card sweep at their narrowest realization and by nothing at their widest. Raising
/// the height for one page is not something this family can express — `kPageSweepHeight`
/// is one number for 43 pages — and scrolling a cell is not something [runOverflowSweep]
/// does, so closing the gap is a §11 change rather than a fixture one. The 234 cells are
/// still worth their 15 seconds: the composition defect this sweep exists to catch is a
/// grid-width defect, and the grid is widest at the top.
///
/// **What the premise pins**, and here it earns its keep more than anywhere else in the
/// family. [DashboardHeaderBar] is the page's own header; [SliverDashboard] is the grid
/// engine, so it fails if the layout controller hands back nothing; [AppCard] is the
/// cards, so it fails if the factory builds none. Between them they say the three
/// layers this page is made of are all present — which is exactly the claim a fixture
/// this large can lose one layer of and stay green.
///
/// **One of the two cases that sets [PageSurfaceCase.needsMaterialAncestor]**, and what
/// the host then supplies is a bare `Scaffold`. Every other page in this list returns
/// its own — a `UiKitPageView`, a `StyledAppPageView` — so [pageSurfaceHost]'s
/// `LinksysRoute` is all the scaffolding they need. This page has none: in the app its
/// `Material` comes from `UspDashboardShell`, the `ShellRoute` above it
/// (`route_usp_dashboard.dart:5`). Pumped bare it throws `No Material widget found`
/// from every [AppCard]'s `InkWell` — 17 exceptions per cell, measured, and none of
/// them an overflow.
///
/// It is a flag and not a `Scaffold(body: …)` inside `view` because this case was
/// written the second way first, and it broke the #1382 roster oracle in both
/// directions on the day wave 4 finished the roster: the join reads
/// `view().runtimeType`, which was `Scaffold`, so this case resolved to no page file
/// and this page resolved to no case. See [PageSurfaceCase.view].
///
/// The wrapper is a `Scaffold` rather than the real shell for the reason the rest of
/// the family already settled: **no page here is pumped under the shell.** `device_list`,
/// `topology` and eleven others sit under the same `ShellRoute` in the app and are swept
/// without it, because the shell's content — the SSE banner, the bottom `MenuHolder`,
/// the mascot overlay, the theme-studio panel — belongs to none of them. Adding it here
/// alone would make this the one page measured with chrome the others are measured
/// without, and would pull SSE bootstrap, the mascot coordinator and the remote-assistance
/// guard into a fixture that today needs one override. What the shell contributes to
/// *this page's* geometry is a `Material` ancestor and a viewport shortened by the bottom
/// bar; the first is what `Scaffold` gives, and the second only removes height from a
/// page whose grid scrolls. The gap that leaves — the shell's own chrome is swept by
/// nothing — is real and is §11's, not this case's.
final kSliverDashboardPageCase = PageSurfaceCase(
  id: 'sliver_dashboard',
  view: () => const UspSliverDashboardView(),
  needsMaterialAncestor: true,
  overrides: () => dashboardPageOverrides(),
  requires: const [DashboardHeaderBar, SliverDashboard, AppCard],
  forbids: const [AppLoader],
);

/// [kSliverDashboardPageCase] shown as Live (#2145): the network map with the
/// user's cards beside it on a desktop, and behind a "Cards" button below that.
///
/// **A second fixture state of the same view file**, like `pnp_setup_firmware`:
/// `UspSliverDashboardView` builds either the grid or `LiveDashboard`, and the two
/// trees share only the header. Re-pointing the grid case's fixture was not an
/// option, because Live fails both of its lists — it has no [SliverDashboard], and
/// below 906px no [AppCard] either, the cards being in a drawer nobody opened.
///
/// **What it measures that no other suite does.** The map, whose box is the page
/// width less a 400px column on a desktop and the whole page below that; and on a
/// desktop the column itself: the header in Live's own action set — print,
/// refresh, and "Card grid" in place of "Live map" and Edit — in its wide form at
/// 368px, since 2026-12-21 the panel's rather than the page's, and under it the
/// cards above the fold, each as tall as its content up to the tallest the desktop
/// grid allows it — a tabbed card as tall as the desktop grid scales down to a
/// phone. A
/// card at 368px is already covered: for width by the card sweep's monotonicity,
/// since it is wider than every width that sweep realizes, and for the height it
/// sizes itself to by `dashboard_card_live_column_overflow_test.dart`. So the
/// column is measured here as part of the page, not as a card coordinate of its
/// own.
///
/// **What it does not reach.** The drawer and the bottom sheet: a cell pumps the
/// page and does not tap, and the two hold the same column the desktop shows. The
/// header there is the same 368px wide form in the drawer, and the collapsed form
/// at the screen's width in the sheet, which the chrome sweep measures.
///
/// **The premise.** [DashboardHeaderBar] is not in it: below 906px it is in a
/// drawer the cell does not open. [LiveDashboardMap] is the one type only Live
/// renders, so a
/// fixture whose stored style failed to load fails here instead of sweeping the
/// grid a second time; [AppTopology] is the map's own content, so a map left on its
/// loader fails too. [SliverDashboard] is forbidden for the first reason, and
/// [AppLoader] as on every page.
final kSliverDashboardLivePageCase = PageSurfaceCase(
  id: 'sliver_dashboard_live',
  view: () => const UspSliverDashboardView(),
  needsMaterialAncestor: true,
  overrides: () => liveDashboardPageOverrides(),
  requires: const [LiveDashboardMap, AppTopology],
  forbids: const [AppLoader, SliverDashboard],
);

/// `usp_dashboard_view` — the frame around [kSliverDashboardPageCase]: a top bar that
/// hides on scroll, and the three-way branch on the orchestrator.
///
/// **#1380 asked for this page's verdict on coordinates, so here they are.** The
/// exclusion argument is that the page is a delegator — 82 lines, no content of its own
/// — and every line of it is already measured: the bar by the chrome sweep since #1314,
/// the body by the case above. Two coordinates say otherwise.
///
/// `usp_dashboard_view.dart:38`–`:44` wraps [UspTopBar] in an
/// `AnimatedContainer(height: barsVisible ? 64 : 0, clipBehavior: Clip.hardEdge)`. The
/// chrome sweep pumps the same bar as a `Column` child at its natural height
/// (`page_chrome_family.dart:318`), so it measures what the bar *wants*; only this cell
/// measures the bar under a tight 64px, which is what the app gives it. A translation
/// that makes the bar taller than 64px is clipped here and reported nowhere there.
///
/// `usp_dashboard_view.dart:50`–`:66` is the branch, and it is why this case's
/// `forbids` is not the inert one three wave-3 pages carry. [AppLoader] here is the
/// `loading` arm at `:52` and the refresh strip at `:48`; [ServiceErrorView] is the
/// `error` arm at `:55`. Both are live states of this page, so forbidding them is the
/// assertion that the fixture reached `data` — which for a page whose whole job is that
/// choice is the only premise worth having. Without it this cell would be 234 green
/// measurements of an error page, which is exactly what an unfixtured run produces
/// (`mock_dashboard_page.dart`'s [SettledDashboardOrchestrator] says why).
///
/// The cost of the overlap with [kSliverDashboardPageCase] is real and is 234 cells of
/// mostly-repeated work. It is paid because the two pages fail differently: this one can
/// only fail in the bar's 64px or in the branch, and both are one-line edits away.
///
/// The second and last [PageSurfaceCase.needsMaterialAncestor] page, for the same reason
/// as the case above and by the same route: the shell it delegates to is where its
/// `Material` comes from in the app, and its body is that page's grid of [AppCard]s.
///
/// **[FirmwareUpdateAvailableBanner] is #1552's, and it is the third coordinate this
/// page now has of its own.** It is an `AppCard` between the 64px bar and the grid,
/// inset to `context.pageMargin` so it lines up with the grid under it: one sentence —
/// widest in `fr`/`fr_ca`, 72 characters and 455.9px unwrapped — beside or above two
/// localized buttons in a `Wrap`.
///
/// **Both of its arms are in this sweep, which is the point of requiring it here.** It
/// stacks below 780px of content width (the widget's `_stackBelow`, measured), and the
/// nine widths land on both sides: 320/480/601 stack, 905 and up are a single row. The
/// stacked arm is the one that matters — it exists so the 320px column cannot crush the
/// sentence the way #1549's version row was crushed, and a `RenderParagraph` handed too
/// little width wraps rather than overflowing, so this cell is the only thing that says
/// in pixels which arm each width actually got. Requiring it also
/// pins the fixture: the banner reads two providers `mock_dashboard_page.dart` pins to
/// a router-has-an-update reading, and unpinned it renders `SizedBox.shrink` in all 234
/// cells while the case stays green.
///
/// The banner is opt-in — `dashboardPageOverrides(firmwareBanner: true)` — and this is
/// the only caller that opts in. Off, the fixture's banks have no ota row and the real
/// predicate hides the strip; that is what [kSliverDashboardPageCase] and the seven
/// `dashboard_page_harness.dart` tests get, so none of them measures a grid this page's
/// notice has pushed down.
///
/// On, that fixture also pins a third provider — the banner's visibility flag — so the
/// banner has its height on frame one rather than on frame two. That is not a
/// convenience: unpinned, `screen_px=601` fails in every locale inside ui_kit, on a
/// defect this repo cannot fix. The fixture's own header is where that is written down,
/// and it is worth reading before changing either file.
final kUspDashboardPageCase = PageSurfaceCase(
  id: 'usp_dashboard',
  view: () => const UspDashboardView(),
  needsMaterialAncestor: true,
  overrides: () => dashboardPageOverrides(firmwareBanner: true),
  requires: const [
    UspTopBar,
    DashboardHeaderBar,
    SliverDashboard,
    FirmwareUpdateAvailableBanner,
  ],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `usp_admin_view` — timezone, password, firmware entry and the two destructive
/// actions, in one column through 905px and two above it.
///
/// **The `AppResponsiveLayout` is why this page is worth nine widths.** Five cards in one
/// column become two `SizedBox(width: context.colWidth(6))` columns on desktop
/// (`usp_admin_view.dart:145`–`:180`), so the widest card is measured at the full page
/// width in four of the nine widths (320, 480, 601, 905) and at half of it in five
/// (1080 up) — a difference no card suite reproduces, because the cards in question are
/// the two firmware cards and neither is a dashboard card.
///
/// **Five, not four, since #1549 split the firmware entry point in two.** The fifth is
/// `FirmwareUpdateCard`, and it is the one card on this page that is not always here:
/// `_manualUpdateEntry` routes it through `surfaceStrategyProvider.firmwareManualEntry`,
/// so local mode gets five cards and remote assistance four. This case measures the
/// five-card layout, which is the taller of the two and the only one where both firmware
/// cards share a column — the mode-dependent absence itself is behaviour, pinned in
/// `test/page/_shared/mode/surface_consumers_test.dart` rather than measured in pixels
/// here.
///
/// That split is four-and-five rather than two-and-seven because of this wave. The page
/// left `AppResponsiveLayout.tablet` unset, which falls back to `desktop`, so 601px and
/// 905px were laying two `colWidth(6)` columns out of a phone-width screen: ~253px each,
/// *narrower* than the 288px a 320px screen gives the same card in one column. The
/// sweep's worst coordinates were at 601px rather than at its floor, and the fix was to
/// name the band. Nothing about the desktop layout moved; four widths changed which
/// builder they reach.
///
/// All five cards are required. They are five independent presentations of four
/// different sources — `state.timeSettings`, `state.adminUser`,
/// `systemInfoDataProvider` for `FirmwareOtaCard`, and nothing at all for the actions
/// card or the manual card — so requiring one would leave the others free to fall back
/// to a spinner or an `N/A` unnoticed. `mock_admin.dart`'s [adminPageOverrides] says
/// what the firmware one needed.
///
/// **The OTA card is now the tallest thing in its column, and by choice** (2026-09-15).
/// Its `checkForUpdates` button is gone — the label promised a check and only navigated
/// — so the whole version block is the tappable row and ends in a 20px chevron, and the
/// width pressure that made this the wave's hardest card went with it. What replaced it
/// is height: when the router offers an image, a second two-line block appears under the
/// version, from a *third* provider (`firmwareBanksDataProvider`, pinned by
/// [adminPageOverrides] to the offering shape). Both of those strings are localized and
/// absent unless that provider is pinned, which is the same half-a-guard problem
/// [FirmwareAutoUpdateToggleRow] has below — the difference is that this one is measured
/// by name in `page_surface_overflow_test.dart` rather than by `requires:` here, because
/// what matters about it is the width its column grants, not its presence.
///
/// **The manual card followed a day later** (2026-09-16), for the sharper version of the
/// same reason: `Update` promised a flash and a reboot where `checkForUpdates` only
/// over-promised a read. So neither firmware card holds a localized button any more, and
/// this column's width pressure is now entirely prose — the manual card's one sentence
/// wraps in 79 of the 234 cells, three lines deep at 320px. That is measured in
/// `page_surface_overflow_test.dart` rather than here for the same reason the OTA card's
/// is: what matters is the width the column grants it, not its presence.
///
/// Requiring `FirmwareUpdateCard` is also what makes this case fail if the surface gate
/// ever hides the manual card in local mode: the gate host does not override
/// `appModeProfileProvider`, so it renders whatever the default profile is, and a gate
/// that inverted would silently drop a card from every one of the 234 cells.
///
/// **[FirmwareAutoUpdateToggleRow] is required for a sharper reason than the cards**, and
/// it is the one entry here that is not a card at all. #1552 put the auto-update switch
/// inside `FirmwareOtaCard`, and that row *hides itself* — `SizedBox.shrink` — when its
/// `autoupdate_flags` read failed, because a switch drawn from a failed read states a
/// policy nobody knows. [adminPageOverrides] pins the provider so the row renders, and
/// that pin is only half a guard: a code-side regression (an inverted `hasError`, an
/// exception moved into the mapping, an early return on a null policy) deletes the row
/// from all 234 cells in all 26 locales and every one of them still passes, because a
/// page with one fewer row cannot overflow. Naming the row is what turns the fixture's
/// intent into something the gate checks. It is also why that widget is public while the
/// card's other two parts are not.
///
/// What stays unmeasured is the five dialogs: timezone edit, password change, reboot
/// and factory-reset confirmations, and the password-invalid state. #1380 puts dialogs
/// out of scope for the whole wave, and the golden suite already pumps all five.
final kAdminPageCase = PageSurfaceCase(
  id: 'admin',
  view: () => const UspAdminView(),
  overrides: () => adminPageOverrides(),
  requires: const [
    UspTimezoneCard,
    UspPasswordCard,
    FirmwareOtaCard,
    FirmwareAutoUpdateToggleRow,
    FirmwareUpdateCard,
    UspSystemActionsCard,
  ],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `usp_apps_view` — the installed-app grid, plus the `Store` button that leaves for
/// the router's own app store.
///
/// **Its `crossAxisCount` is why nine widths are not seven.** The grid is 1 column at
/// or below `context.isMobileLayout` and 3 above it, with a `mainAxisExtent` that also
/// switches (112px to 152px) and a `childAspectRatio` that does not — so the card box
/// this page hands `_AppGridCard` is a *step* function of screen width, and the step
/// lands between 480px and 601px. Below it a card is the page's whole content box; above
/// it a card is a third of it minus two `AppSpacing.lg` gutters, which at 601px is the
/// narrowest box any cell in this family gives a card that also has to hold a 36px icon
/// tile, a badge and a version-bearing description.
///
/// [GridView] carries the premise on its own, which is why this case's `forbids` is
/// short. The page has four arms — `loading`, `error`, empty-data and populated-data —
/// and exactly one of them builds a grid: the error arm at `usp_apps_view.dart:44` is a
/// hand-rolled `Column` (not [ServiceErrorView], because these failures are plain
/// `Exception`s off a lighttpd file rather than `ServiceError`s), and the empty arm at
/// `:66` is a centred icon and one line. So requiring the grid rules out all three
/// without naming any of them, and none of the three could be mistaken for the page by a
/// broken fixture.
///
/// [AppBadge] is required for the fixture rather than for the page. It is the only thing
/// in the card's header `Row` that is not fixed-size, and the row is under
/// `spaceBetween` beside a 36px tile, so a fixture that quietly stopped marking any app
/// `New` or `user` would take the badge out of every cell and leave the sweep green over
/// the one arrangement that cannot overflow. `apps_scene_data.dart` says why the recent
/// name is a system app.
///
/// What stays unmeasured is the store itself and the app links: both are `openUrl` calls
/// into another origin, and both read `uspClientProvider` inside `onTap` rather than in
/// `build`, so no cell touches them.
final kAppsPageCase = PageSurfaceCase(
  id: 'apps',
  view: () => const UspAppsView(),
  overrides: () => appsOverrides(),
  requires: const [UspTopBar, GridView, AppBadge],
  forbids: const [AppLoader],
);

/// `usp_dmz_view` — one switch and two two-option radio lists (the DMZ host by IP or
/// by MAC since #1775, then the source), in three cards that appear as the switch is
/// turned on.
///
/// **The first Type A form page in this family that is not a `pnp` step**, and what it
/// adds over wave 2's forms is a field whose width is fixed in logical pixels rather
/// than granted by the layout. Until #1775 the destination was an `AppIpv4TextField`,
/// four boxes and three separators; it is now an `AppTextFormField` under an
/// [AppSelectAutoComplete]. The CIDR field under the source list is an
/// `AppTextFormField` inside a
/// `BoxConstraints(maxWidth: 429)` (`_buildSourceCard` in `usp_dmz_view.dart`). At 320px the content box
/// is 288px, so the constraint is inert and the field takes what it is given — but both
/// sit inside `LayoutBlock`s inside `AppCard`s with `AppSpacing.md` padding twice over,
/// which is 24px of the 288 gone before the field starts. That stack is what these
/// cells measure and what no `pnp` page has.
///
/// The premise is one widget per card: [AppSwitch] is the enable card,
/// `AppRadioList<DmzDestinationType>` and its [AppSelectAutoComplete] the destination
/// card, `AppRadioList<DmzSourceType>` the source card. Naming them all
/// is not belt-and-braces here — the last two render only
/// `if (pending.isEnabled)`, so a fixture that lost `isEnabled` would still satisfy a
/// premise that named the switch alone, and 234 cells would measure a page with
/// two-thirds of its content absent and nothing to overflow. The radio list is named at
/// its **instantiation** — `AppRadioList<DmzSourceType>`, not the bare generic — because
/// `find.byType` compares `runtimeType`, so a `List<Type>` entry of `AppRadioList`
/// resolves to `AppRadioList<dynamic>` and matches nothing this page builds. It is the
/// family's first generic premise and the failure it produces is legible
/// (`Found 0 widgets with type "AppRadioList<dynamic>"`), which is the only reason this
/// is a comment and not a helper. [ServiceErrorView] joins
/// [AppLoader] in `forbids` because this page has a real error arm at `:93` that renders
/// it, so the blunt direction can actually fail here.
///
/// The `expandedWidget` is why the scene selects `cidr` — see `dmz_scene_data.dart`.
/// What stays unmeasured is the save path and the two snackbars: both are `onTap`
/// bodies, and `updateSetting` is stubbed in the override precisely so no cell can
/// change the state it is measuring.
final kDmzPageCase = PageSurfaceCase(
  id: 'dmz',
  view: () => const UspDmzView(),
  overrides: () => dmzOverrides(),
  requires: const [
    UspTopBar,
    AppSwitch,
    AppRadioList<DmzDestinationType>,
    AppSelectAutoComplete,
    AppRadioList<DmzSourceType>,
  ],
  forbids: const [AppLoader, ServiceErrorView],
);

/// [kDmzPageCase] with the DMZ host given by MAC (#1775).
///
/// Since #1775 the destination card is a second radio list, IP address or MAC
/// address (FWDEV#204's `X_LINKSYS_DestMACAddress`), whose selected item expands
/// into an [AppSelectAutoComplete] over an `AppTextFormField`; it replaced the
/// `AppIpv4TextField` the default case used to require. What MAC mode adds is
/// text, not widgets: the radio list's selected item moves to the second row, and
/// the field's hint — `macAddressHint`, "MAC Address (e.g. AA:BB:CC:DD:EE:FF)" —
/// is the longest string the card renders, which is why the scene leaves the
/// field empty.
///
/// **The premise cannot tell the two modes apart, and says so.** Both build the
/// same types, so a fixture that drifted back to IP mode would satisfy these
/// `requires` and sweep its sibling's tree twice. The scene pins the mode
/// (`gateDmzMacState`, `destinationType: mac`) and nothing here re-checks it.
/// Not a tab case, so no `sharesTabWith`; it pairs the way `firmware_failed` and
/// `ipv6_port_service_full` do.
final kDmzMacPageCase = PageSurfaceCase(
  id: 'dmz_mac',
  view: () => const UspDmzView(),
  overrides: () => dmzOverrides(dmz.gateDmzMacState),
  requires: const [
    UspTopBar,
    AppSwitch,
    AppRadioList<DmzDestinationType>,
    AppSelectAutoComplete,
    AppRadioList<DmzSourceType>,
  ],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `usp_administration_view` — Advanced Settings → Administration (#1660, #1694,
/// #1696). Not [kAdminPageCase], the menu's page of the same title.
///
/// Three cards, one row each: a label `Expanded` beside an [AppSwitch]. `upnp` is
/// `UPnP` in 25 locales and `UPnPi` in `pt`, the least text the family lays out;
/// `administrationApplicationLayerGateway` ("Application Layer Gateway (SIP)") and
/// `administrationAllowLocalManagementWirelessly` ("Allow local management
/// wirelessly") are 1.x's strings, carried over in all 26 locales, and the longer
/// ones. The page is swept for the reason [kWifiSettingsAdvancedPageCase] gives —
/// "it looks safe" is the claim the gate exists to replace. It arrived with the
/// `lib/` change that created it, straight to `swept`, as `firmware_ota` and
/// `notification_history` did.
///
/// [UspUpnpCard], [UspSipAlgCard] and [UspManagementWifiCard] are the premise: the page
/// has a loader arm and a [ServiceErrorView] arm, both in `forbids`, and the cards
/// are all the data arm renders. The fixture is the clean `upnpOnState`, on a
/// firmware with the management rule, so all three render; without the rule the
/// page shows two of the same rows, a subset. The dirty state adds only ui_kit's
/// Save bar, out of scope as it is for [kDmzPageCase]; see
/// `mock_administration.dart`.
final kAdministrationPageCase = PageSurfaceCase(
  id: 'administration',
  view: () => const UspAdministrationView(),
  overrides: () => administrationOverrides(),
  requires: const [
    UspTopBar,
    UspUpnpCard,
    UspSipAlgCard,
    UspManagementWifiCard,
    AppSwitch,
  ],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `usp_ddns_view` — Advanced Settings → DDNS (#641): a provider card and a status
/// card, side by side from the desktop breakpoint and stacked below it, as 1.x laid
/// them out.
///
/// The provider card is an [AppDropdown] over the router's `Server` rows and, once a
/// provider is chosen, three fields: user name and host name as [AppTextFormField]s
/// and the password as an [AppPasswordInput], whose reveal toggle is a fixed-width
/// suffix. All three show their errors as a line of text under the field
/// (`AppErrorDisplayMode.text`), so an error adds height rather than an icon. The
/// status card is a title beside a refresh [AppIconButton], then two [UspInfoRow]s —
/// `internetIPAddress` and the status — and, on a connection failure behind a
/// private address, a note under them (`ddnsWanAddressPrivate`, the longest text on
/// the page). It arrived with the `lib/` change that created it, straight to
/// `swept`.
///
/// The scene is the page at its fullest, which no single moment of a real flow is:
/// see `ddns_scene_data.dart`. The premise names one widget per part of it.
/// [AppPasswordInput] and [AppTextFormField] render only while a provider is
/// chosen, and [UspInfoRow] only while the router's client is not disabled — the
/// card returns an empty box then — so a fixture that lost either half would fail
/// its premise rather than sweep a page with half its content gone. [AppDropdown]
/// is named at its instantiation, `AppDropdown<String>`, for the reason
/// [kDmzPageCase] gives about `AppRadioList`. The loader and the
/// [ServiceErrorView] are the page's other two arms.
final kDdnsPageCase = PageSurfaceCase(
  id: 'ddns',
  view: () => const UspDdnsView(),
  overrides: () => ddnsOverrides(),
  requires: const [
    UspTopBar,
    AppDropdown<String>,
    AppTextFormField,
    AppPasswordInput,
    DdnsStatusCard,
    UspInfoRow,
  ],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `usp_firewall_view` — ten rows in three cards: two SPI switches, three VPN
/// passthrough switches, four internet filters and a link out to IPv6 port service.
///
/// **The family's densest label-plus-control page, and the one with no branch at all.**
/// Every row is a [SwitchBlock] — a label on the left, a fixed-width `AppSwitch` on the
/// right — and the labels are the longest in the advanced-settings area
/// (`ipv4SpiFirewall`, `ipsecPassthrough`, `filterAnonymous`,
/// `filterInternetNATRedirection`). Ten of them render unconditionally, so unlike
/// [kDmzPageCase] there is no state in which this page shows less, and unlike every card
/// page there is no grid to absorb a long string by reflowing. What a cell measures is
/// ten independent label/control rows at the same width, which is ten chances for one
/// locale to be the long one.
///
/// The premise is [SwitchBlock] and [NavLinkBlock] — the two row types — and nothing
/// finer. There is no count here on purpose: the page reads nine booleans out of one
/// model and renders the same ten rows whichever way they are set, so a fixture cannot
/// silently reduce what this sweep measures the way `apps`' badge or `dmz`' switch can.
/// The only fixture failure available is "no content at all", and that is what these two
/// types plus the two `forbids` cover.
///
/// [NavLinkBlock] is required rather than assumed because it is the one row whose right
/// half is not a switch: a chevron plus a two-line title/description column, so it is the
/// row that overflows first if the description is long and the block ever stops wrapping.
/// It also sits outside the three cards, directly in the page's `Column`.
final kFirewallPageCase = PageSurfaceCase(
  id: 'firewall',
  view: () => const UspFirewallView(),
  overrides: () => firewallOverrides(),
  requires: const [UspTopBar, SwitchBlock, NavLinkBlock],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `instant_privacy_view` — the one-tap MAC whitelist: a description, an optional
/// warning banner, a toggle card, and a device list that is a different list on each
/// side of the toggle.
///
/// **The family's first page whose worst case is a list row, not a form field.** Every
/// device is a [LayoutBlock] holding one `Row`: an optional [AppBadge], a 20px icon, and
/// an `Expanded` two-line column of name over MAC. The badge is the interesting part —
/// it is fixed-width, it carries a localized string (`privateMacLabel`), and it sits
/// *before* the `Expanded`, so it takes its width off the top in every locale. At 320px
/// the column that remains has to hold a 17-character MAC, which does not wrap.
///
/// The premise names four widgets and each one pins a different branch:
///
/// - [UspTopBar] — the chrome, as everywhere in this family.
/// - [AppSwitch] — the toggle card, which is the only region that renders in every state.
/// - [AppButton] — the *ON* branch's `addDevice` action. `_buildConnectedDevicesList`
///   has no button and the top bar uses `AppIconButton`, so this type is present only
///   when `_buildAllowedDevicesList` ran, which is the branch with the `spaceBetween`
///   header row: a count label and a text button, neither of them `Expanded`.
/// - [AppBadge] — a device row rendered *and* it is a private-MAC row. This is the
///   premise that a fixture cannot satisfy by accident: `isPrivateMac` defaults to
///   false, so the badge and the page banner are exactly what the golden states never
///   show. `instant_privacy_scene_data.dart` says why the gate scene sets it.
///
/// The banner itself is a bare `Container` and cannot be named, which is the usual limit
/// of a type-level premise — but it renders under the same `hasPrivateMacInList` flag
/// the badge does, so [AppBadge] stands for both.
final kInstantPrivacyPageCase = PageSurfaceCase(
  id: 'instant_privacy',
  view: () => const InstantPrivacyView(),
  overrides: () => instantPrivacyOverrides(),
  requires: const [UspTopBar, AppSwitch, AppButton, AppBadge],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `usp_wifi_settings_view` on its third tab — MAC Filtering (#1636), the
/// network-wide MAC filter in `Deny`: one `AppSwitch` (Deny ⟷ Off — `Allow` is
/// Instant Privacy's page), plus a list editor (header + Add button + device
/// rows) that appears when it is on. The gate scene (`gateMacFilterState`) is Deny
/// with a populated list, so header, Add button and rows all render at once.
///
/// A tab case like [kWifiSettingsAdvancedPageCase], so it opens the page on
/// `initialTab: 2` and requires [MacFilterTab] — the one type no sibling case
/// requires, which is how a cell knows it measured this tab. The tab exists only
/// on firmware that serves the filter (#1635), so the case must also grant the
/// capability: without it the page builds two tabs and `initialTab: 2` clamps
/// onto Advanced, which [MacFilterTab] in `requires` turns into a red rather than
/// 234 cells of the wrong tab.
final kWifiSettingsMacFilterPageCase = PageSurfaceCase(
  id: 'wifi_settings_mac_filter',
  view: () =>
      const UspWifiSettingsView(initialTab: UspWifiSettingsView.macFilterTab),
  overrides: () => wifiMacFilterTabOverrides(),
  requires: const [MacFilterTab, AppSwitch, AppButton],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `instant_safety_view` — one switch for OpenDNS safe browsing, and two lines of
/// server prose that appear only while it is on.
///
/// **The family's smallest page, and it is in the sweep because small is not the same
/// as safe.** The whole content is one `AppCard` holding a toggle row and an info
/// block, and the toggle row already carries the `Expanded` that
/// [kInstantPrivacyPageCase]'s header row was missing — so the row this page would
/// have failed at is the one row in wave 4 that was written correctly to begin with.
/// What is left to measure is the info block: `openDnsFamilyShieldDesc` is the longest
/// single string any page in this wave renders, and it sits in a `LayoutBlock` inside
/// an `AppCard` inside the page padding, which is three insets deep at 320px.
///
/// The premise is the toggle and the chrome, and the page's own honest limit is
/// recorded in `instant_safety_scene_data.dart` rather than here: both branches render
/// [AppSwitch] and `LayoutBlock`, so no type-level premise can tell the enabled card
/// from the disabled one. `dmz` could name its expanded field's type; this page cannot,
/// and saying so at the fixture is better than a premise that looks like it covers the
/// branch and does not.
final kInstantSafetyPageCase = PageSurfaceCase(
  id: 'instant_safety',
  view: () => const UspInstantSafetyView(),
  overrides: () => instantSafetyOverrides(),
  requires: const [UspTopBar, AppCard, AppSwitch],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `usp_internet_settings_view` — a status banner over four sections, and **the first
/// page in this family that is two different layouts across the width axis**.
///
/// `AppResponsiveLayout` gives mobile a single stacked column and desktop a two-column
/// `Row` of `Expanded`s. That makes the nine widths #1372 settled do something here they
/// do at no other page: 320 and 480 measure one layout, 601 and up measure the other,
/// and the *narrowest content box on the page* is not at the narrowest screen. At 601px
/// each column is roughly 253px against the ~288px a 320px phone gives the whole page —
/// the same tablet-band step that `admin` and `apps` were both red at, arriving here by
/// a different mechanism.
///
/// What the rows look like is `usp_info_row.dart`: a label box capped at
/// `kUspLabelMaxWidth` beside an `Expanded` value. It cannot overflow — the label is
/// `maxLines: 1` with an ellipsis — so what this sweep actually guards on this page are
/// the *other* rows: `_switchRow`'s fixed 160px label box plus `Spacer` plus switch, the
/// renew cards' `Expanded` column plus button, and the banner's dot-plus-column-plus-icon.
/// The ellipsis is real gate blindness of the #1240 kind and is recorded rather than
/// worked around: an unreadable label here passes.
///
/// The premise names one widget per region, so a fixture that lost a whole section
/// fails rather than measuring less:
///
/// - [UspConnectionStatusBanner] — the banner, above the responsive split.
/// - [UspIpv4Section] and [UspIpv6Section] — the left column on desktop.
/// - [UspOptionalSection] and [UspRenewSection] — the right column, and [UspRenewSection]
///   is also the `isEditing == false` pin: it renders only `if (!isEditing)`, so an
///   editing fixture would drop it and take the form-field layout the scene argues
///   against.
///
/// No [UspTopBar] in the premise, because this page's `UiKitPageView` declares no
/// `topbar` — one of six wave-4 views that do not (`remote_assistance`,
/// `unified_diagnostics`, `router_assistant`, `sliver_dashboard`,
/// `usp_dashboard` and this one — seven until #1836 deleted `test_console`;
/// `usp_dashboard` is the one of the six that mounts
/// [UspTopBar] itself instead, at `usp_dashboard_view.dart:43`). Being a child route of
/// `advanced_settings`, which has the bar, is *not* the explanation — `local_network` is
/// a sibling child route and declares one. So this is the page's own shape, and the
/// premise is written from what the tree contains rather than from a rule about where
/// the page sits.
final kInternetSettingsPageCase = PageSurfaceCase(
  id: 'internet_settings',
  view: () => const UspInternetSettingsView(),
  overrides: () => internetSettingsOverrides(),
  requires: const [
    UspConnectionStatusBanner,
    UspIpv4Section,
    UspIpv6Section,
    UspOptionalSection,
    UspRenewSection,
  ],
  forbids: const [AppLoader, ServiceErrorView],
);

/// The page ids whose [AppLoader] is content rather than a loading state.
///
/// `page_surface_family_test.dart` asserts that every case forbids [AppLoader],
/// because on a page that opens with `if (isLoading) return AppLoader()` a spinner is
/// the single most likely thing a broken fixture measures — 234 cells of a centred
/// 48px box, green at every width in every locale. That rule holds for 42 of the 43
/// cases — and wave 4 doubling the case list without adding a second entry here is
/// the evidence the paragraph below asks for: twenty-one more pages, every one of them
/// forbidding its loader.
///
/// It cannot hold for a page whose loader is the subject of the screen rather than a
/// stand-in for it. The first such page was `auto_parent_first_login`, a "we are
/// installing firmware, do not unplug the router" screen; #1511 P0 deleted it with its
/// dead route, so the two entries below are what is left. The exemption is a set here,
/// and not an omitted `forbids` entry there, so that:
///
/// 1. the oracle drives **both** branches off one value — an exempt case must *require*
///    [AppLoader], which is the claim "the loader is this page's content" written as
///    an assertion rather than as a gap;
/// 2. the membership is pinned. Adding an id is then an edit to a named set with a
///    reason attached, where dropping `AppLoader` from a `forbids` list is the exact
///    silent narrowing #1364/#1366 found three times.
///
/// A second entry here should be argued hard. "This page always shows a spinner" is
/// usually a fixture that has not been written yet, which is what a `-` in
/// `test/fixtures/page_roster.tsv` is for.
///
/// **The second entry arrived on 2026-09-16 (#1554 §4), and it made the same
/// argument as the first rather than a new one.** `pnp_setup_firmware` is the setup
/// wizard's firmware stage — literally the sentence this doc used to justify
/// `auto_parent_first_login`, "we are installing firmware, do not unplug the router",
/// on the other of the two screens that said it. Both draw a progress bar as their
/// subject; neither has a loaded state behind it to wait for. The test that fails a
/// fixture is `requires: [AppLoader]` in both cases, which is why the set is worth
/// having rather than merely counting: the pair now names *why* an entry is here, and
/// a third page whose loader is a stand-in would have no such sentence to write.
///
/// Note what the second entry is **not**: it is not this page as a whole. The wizard's
/// other case, `pnp_setup`, still forbids the loader, because on the form phase a
/// spinner really is the stand-in this rule is about. The exemption is per case, not
/// per view file.
// ===========================================================================
// #1602's second half — the unified diagnostics state machine's other screens
// ===========================================================================
//
// [kUnifiedDiagnosticsPageCase] above sweeps this view's `idle` step and nothing
// else: its fixture is `const []`, so nobody had ever picked a state for it. The
// view is a `switch (state.step)` into seven arms, five of which are separate
// page-sized widgets, and the golden suite #1586 gave it enumerates **28** states
// against that one case. Joining those two lists is what found this — the same
// instrument that found the setup wizard's completion screens, one page over.
//
// **Eight cases, not 28 and not five.** Five would be one per builder, and would
// leave three of the five sites this branch fixed with no cell: the *data* inside a
// results or manual-tools state decides which sub-widget renders, so
// `results_traceroute` draws a [TracerouteDetailCard] no other results state draws,
// and the manual-tools blocks are gated on `state.activeTab`. 28 would be 6,084
// cells for ~60s on the page file's clock; these eight are 1,872 for ~18s, and they
// are picked so that every site the probe found is held by a cell.
//
// Measured before the fixes, 27 states x 9 widths x 26 locales = 6,318 cells: **302
// red, every one of them at 320px**, over five sites, four of which were the same
// shape — a title `Row` with no `Expanded` on its text, which is exactly the defect
// #1554 found in `FirmwareInstallPhaseCard`. Fixing the summary header moved 221 of
// them and re-pointed the remaining 81 at the counts group it created; both are
// `Wrap`s now and the sweep reads zero. 480px and above were clean throughout.

/// `page.unified_diagnostics_select_flow` — the flow menu, on the WAN-down branch.
///
/// `selectFlowWanDownState` rather than `selectFlowInternetOkState` because the
/// pre-qualifier result decides how many [FlowCard]s the menu offers and which one
/// is badged `recommended`: the WAN-down branch is the longest list, and it overflowed
/// in 18 locales against `internet_ok`'s 13. The fix is in `flow_card.dart` — its
/// title had no flex, so a long one plus the badge went over by up to 45px.
///
/// [FlowCard] is the premise that matters. [DiagnosticFlowMenu] alone would hold
/// against a menu whose cards had gone missing, which is the state a fixture drifting
/// off `selectFlow` would most plausibly produce.
final kDiagnosticsSelectFlowPageCase = PageSurfaceCase(
  id: 'unified_diagnostics_select_flow',
  view: () => const UnifiedDiagnosticsView(),
  overrides: () => unifiedDiagnosticsOverrides(selectFlowWanDownState),
  requires: const [DiagnosticFlowMenu, FlowCard],
  forbids: const [AppLoader, DiagnosticStartView],
);

/// `page.unified_diagnostics_running` — a diagnostic in progress.
///
/// `runningSpeedTestState` of the four running fixtures: it is the only one that draws
/// the speed gauge, so it is the widest of them. All four measured clean, so this case
/// is a coverage claim and not a fix — the 328 lines of `diagnostic_running_view.dart`
/// simply had no cell at any width before it.
///
/// **This case was drafted as the loader exemption's third entry and the draft was
/// wrong**, which is worth keeping because the mistake was made by reading the file
/// rather than pumping it. `diagnostic_running_view.dart` does contain an [AppLoader] —
/// a 12x12 spinner inside the marker of whichever step `isCurrent` — so the draft
/// argued the screen was loader-is-content and required it. Nine coordinates then
/// failed with `rendered no AppLoader`: on the speed-test fixture no step is marked
/// current, so the spinner this case was exempted for is never built. `forbids` is
/// therefore the honest direction here, and the exemption's third entry turned out to
/// be [kDiagnosticsManualToolsPageCase] instead — a determinate bar, i.e. the rule's
/// existing argument rather than a new kind of it. A `requires` entry naming a widget
/// that is conditional in the source is a premise about the *fixture*, and only a run
/// can tell you which way it goes.
final kDiagnosticsRunningPageCase = PageSurfaceCase(
  id: 'unified_diagnostics_running',
  view: () => const UnifiedDiagnosticsView(),
  overrides: () => unifiedDiagnosticsOverrides(runningSpeedTestState),
  requires: const [DiagnosticRunningView],
  forbids: const [AppLoader, DiagnosticStartView, DiagnosticResultsView],
);

/// `page.unified_diagnostics_results` — the results screen at its richest.
///
/// `multipleRecommendationsState` because [RecommendationCard] is the part of this
/// screen whose count is data-driven, and the premise names it: a results state with no
/// recommendations still renders [DiagnosticResultsView], so requiring only the view
/// would hold against the empty version of the screen this case exists to measure.
///
/// The summary header at the top is the site that carried 180 of the 302 red cells, and
/// it is now two nested `Wrap`s — see `diagnostic_results_view.dart` for why the second
/// one was needed, and the readability guard in this family's suite file for the oracle
/// those `Wrap`s take away.
final kDiagnosticsResultsPageCase = PageSurfaceCase(
  id: 'unified_diagnostics_results',
  view: () => const UnifiedDiagnosticsView(),
  overrides: () => unifiedDiagnosticsOverrides(multipleRecommendationsState),
  requires: const [DiagnosticResultsView, RecommendationCard],
  forbids: const [AppLoader, DiagnosticStartView, TracerouteDetailCard],
);

/// `page.unified_diagnostics_results_traceroute` — the same screen carrying a hop table.
///
/// The family's first case that exists for a **data variant** rather than for a branch
/// of a `switch`: `showingResults` renders [TracerouteDetailCard] only when a step's
/// result holds traceroute hops, so seven of the eight results fixtures never build it
/// and its 131 lines had no cell. It was over by 120px at 320px in 26 locales — the
/// interpolated hostname makes its title's length *data*, not translation.
///
/// This is the shape `kCardDataProfileSweeps` solves on the card sweep, declared here as
/// a sibling case because the page family has no profile axis.
///
/// **The separation from its sibling is one-directional, and measurement is why.** The
/// draft also forbade [RecommendationCard] here, on the assumption that a traceroute
/// results state would carry no recommendations; nine coordinates failed with `still
/// shows RecommendationCard`, because it carries one. So the split is: this case
/// *requires* the hop table, and the sibling *forbids* it. Each still requires a type
/// the other does not, which is all the separation needs — a symmetric pair of
/// `forbids` lists would only have been a second, redundant statement of the same fact,
/// and this one happened to be false.
final kDiagnosticsResultsTraceroutePageCase = PageSurfaceCase(
  id: 'unified_diagnostics_results_traceroute',
  view: () => const UnifiedDiagnosticsView(),
  overrides: () => unifiedDiagnosticsOverrides(tracerouteResultsState),
  requires: const [DiagnosticResultsView, TracerouteDetailCard],
  forbids: const [AppLoader, DiagnosticStartView],
);

/// `page.unified_diagnostics_manual_tools` — the manual tools pane, showing a ping result.
///
/// ## The three manual cases share a premise, and a separate test is what pins them apart
///
/// `diagnostic_manual_tools_view.dart` renders one of three result blocks gated on
/// `state.activeTab`, and all three are **private methods returning `LayoutBlock`** — so
/// there is no `Type` that distinguishes ping from traceroute from nslookup, and
/// `requires` takes nothing else. Extracting three public widgets would give this family
/// a discriminator, and was rejected as the wrong trade: the risk being guarded is *"the
/// fixture drifted off its tool"*, which is one fact per run rather than one per cell.
/// So it is pinned once, by `the three manual-tools fixtures each select their own tool`
/// in this family's suite file, which can use a text finder where `requires` cannot.
///
/// `manualToolsPingResultState` for this case: the ping block measured clean, so this
/// one is the pane's coverage and the two below are its fixes.
///
/// ## The loader exemption's third entry, and it makes the existing argument
///
/// Found by the sweep rather than by reading: nine coordinates failed with `still shows
/// AppLoader`, because `_buildPingResult` ends in a **determinate linear** `AppLoader`
/// whose `value` is `result.successRate / 100` — the success-rate bar. That is
/// [kPagesWhoseLoaderIsContent]'s existing sentence, not a new kind of it: the same
/// claim `pnp_setup_firmware` makes, where the bar's width *is* the number being
/// reported. So the rule's doc and pin did not need widening; only the membership did.
///
/// `requires` names [AppLoader] rather than `forbids` excluding it, which is the
/// direction that can fail: a fixture that drifted to `manualToolsPingIdleState` would
/// render the pane with no result block at all, and that is what this catches. It is
/// also what splits this case from its two siblings — neither the traceroute nor the
/// nslookup block draws a bar — so the fixture-contract test below is left with exactly
/// one job: telling *those two* apart.
final kDiagnosticsManualToolsPageCase = PageSurfaceCase(
  id: 'unified_diagnostics_manual_tools',
  view: () => const UnifiedDiagnosticsView(),
  overrides: () => manualToolsOverrides(manualToolsPingResultState),
  requires: const [DiagnosticManualToolsView, AppLoader],
  forbids: const [DiagnosticStartView],
);

/// `page.unified_diagnostics_manual_traceroute` — the manual traceroute result.
///
/// Its header was `icon + gap + titleSmall + Spacer + bodySmall` with no flex on the
/// title, over by 90px at 320px in 25 locales. The fix replaces the `Spacer` with an
/// `Expanded` title rather than adding a `Flexible` beside it — both are flex:1, so a
/// `Flexible` sharing the row with a `Spacer` would be handed half the free space and
/// wrap while room went unused.
///
/// See [kDiagnosticsManualToolsPageCase] for why this case's premise cannot name the
/// block it measures, and where that is pinned instead.
final kDiagnosticsManualTraceroutePageCase = PageSurfaceCase(
  id: 'unified_diagnostics_manual_traceroute',
  view: () => const UnifiedDiagnosticsView(),
  overrides: () => manualToolsOverrides(manualToolsTracerouteResultState),
  requires: const [DiagnosticManualToolsView],
  forbids: const [AppLoader, DiagnosticStartView],
);

/// `page.unified_diagnostics_manual_nslookup` — the manual nslookup result.
///
/// The same header shape and the same fix as the traceroute block above, over by 56px at
/// 320px in 24 locales. Two cases rather than one because `activeTab` makes the three
/// blocks mutually exclusive: a single manual-tools fixture measures exactly one of them.
final kDiagnosticsManualNsLookupPageCase = PageSurfaceCase(
  id: 'unified_diagnostics_manual_nslookup',
  view: () => const UnifiedDiagnosticsView(),
  overrides: () => manualToolsOverrides(manualToolsNsLookupResultState),
  requires: const [DiagnosticManualToolsView],
  forbids: const [AppLoader, DiagnosticStartView],
);

/// `page.unified_diagnostics_completed` — the terminal screen.
///
/// The only one of this view's arms that is built inline rather than delegated to a
/// widget of its own, so it is also the only one with **no type to require**: it is an
/// `Icon`, a headline and one [AppButton]. The premise is therefore inverted — it names
/// the button and forbids all five sub-views, which between them cover every other arm
/// the `switch` can take. That is the one case in this pair of waves where `forbids`
/// carries the whole guard rather than backing up a `requires`.
///
/// Measured clean at every width and locale, so this is coverage.
final kDiagnosticsCompletedPageCase = PageSurfaceCase(
  id: 'unified_diagnostics_completed',
  view: () => const UnifiedDiagnosticsView(),
  overrides: () => unifiedDiagnosticsOverrides(completedState),
  requires: const [AppButton],
  forbids: const [
    AppLoader,
    DiagnosticStartView,
    DiagnosticFlowMenu,
    DiagnosticRunningView,
    DiagnosticResultsView,
    DiagnosticManualToolsView,
  ],
);

const kPagesWhoseLoaderIsContent = <String>{
  // `pnp_setup_firmware` until #1511 P4 moved the firmware screen to the frame.
  'pnp_flow_frame_firmware',
  // #1602's entry, and it makes `pnp_flow_frame_firmware`'s argument rather than a
  // new one:
  // the manual ping result ends in a determinate linear `AppLoader` whose `value` is
  // the success rate, so the bar's width is the number being reported. Same claim as
  // the PnP firmware screen's percentage bar. Note which case this is *not*:
  // `unified_diagnostics_running` was drafted as the third entry, on a spinner the
  // source contains but the swept fixture never builds — see
  // [kDiagnosticsRunningPageCase].
  'unified_diagnostics_manual_tools',
  // #1778's entry, on the same argument: each channel row's busyness is a
  // determinate linear `AppLoader` whose `value` is the channel's utilization.
  // See [kChannelFinderPageCase].
  'channel_finder',
};

/// Every case the gate sweeps: the pilot's two, then wave 1's five, then wave 2's nine,
/// then wave 3's six, then wave 4's twenty-one — 43, which was every page view under
/// `lib/page/` except the two `page_roster.tsv` excludes as unreachable — and then seven
/// more that arrived one at a time rather than in a wave: #1489's five sibling tab cases,
/// #1549's `firmware_ota` (the 44th page, split off `firmware_update`) and #1554's
/// `pnp_setup_firmware` (a second fixture state of a page already swept). **50 cases over
/// 44 pages**, and the two counts have been separate quantities since #1489.
///
/// One list, so `page_surface_family_test.dart` can pin the premises of all of
/// them without naming each — a case added here without a premise fails there.
///
/// The order was the order the pages were onboarded, and the oracle pins it exactly —
/// but a second case for a page sits beside its sibling rather than at the end (#1489's
/// choice, followed by #1554), so it is now onboarding order for *pages* and
/// declaration locality within one.
/// That pin is the epic's per-wave checkpoint: it goes red on every wave by design,
/// and the reason string it carries is where the wave says which pages it added and
/// why. A wave that empties the list to get green has deleted the checkpoint.
/// `usp_ipv6_port_service_view` — a CRUD list of IPv6 pinholes, and the second page
/// in this wave whose content is one repeated row.
///
/// The premise is the row, not the page: [AppSwitch] and [AppIconButton] are both in
/// `_buildRuleCard` *and* in the header ([AppIconButton] is the add button), so
/// [LayoutBlock] is what separates "the list rendered" from "the heading rendered
/// above an empty list" — it is the rule card's own container and nothing else on the
/// page uses it. [DetailEmptyBlock] is therefore forbidden rather than merely absent:
/// the fixture is what keeps it away, and a fixture that lost its rules would
/// otherwise sweep 234 cells of a one-line empty state and report them green.
///
/// The two dialogs (`_showAddDialog`, `_showEditDialog`) are not measured — dialogs
/// are out of scope for #1380 — and neither is the dirty page's save bar, for the
/// reason `ipv6_port_service_scene_data.dart` gives.
final kIpv6PortServicePageCase = PageSurfaceCase(
  id: 'ipv6_port_service',
  view: () => const UspIpv6PortServiceView(),
  overrides: () => ipv6PortServiceOverrides(),
  requires: const [UspTopBar, LayoutBlock, AppSwitch, AppIconButton],
  forbids: const [AppLoader, ServiceErrorView, DetailEmptyBlock],
);

/// [kIpv6PortServicePageCase] with the list at FWDEV#204's limit of 15 rules
/// (#1687). A full list adds the one row the default fixture never renders: the
/// [RuleLimitNote] under the Rules header, saying why Add is disabled — the row
/// #1611 added to the port forwarding tabs. [RuleLimitNote] is the premise: the
/// default fixture holds two rules, so a fixture that drifted below the limit
/// would fail here rather than sweep its sibling's tree a second time.
///
/// Not a tab case, so no `sharesTabWith`: this page has no tabs, and like
/// `firmware_failed` this is a second fixture state of one view file.
final kIpv6PortServiceFullPageCase = PageSurfaceCase(
  id: 'ipv6_port_service_full',
  view: () => const UspIpv6PortServiceView(),
  overrides: () => ipv6PortServiceOverrides(ipv6.fullState),
  requires: const [UspTopBar, LayoutBlock, RuleLimitNote],
  forbids: const [AppLoader, ServiceErrorView, DetailEmptyBlock],
);

/// `usp_local_network_view` — hostname, router IP and the whole DHCP server, which is
/// nine form fields in five [LayoutBlock]s once the server is on.
///
/// [AppIpv4TextField] is the premise that means "the DHCP server is expanded": the
/// router card has two of them and the expanded card has five more, but a *collapsed*
/// DHCP card renders only its header row — so the field type alone cannot tell the two
/// apart. `AppTextFormField` can: there are exactly two on the page, the hostname and
/// the lease time, and the lease time is inside the expanded block. Requiring both
/// types is what pins the scene open, and `gateLocalNetworkState` is what supplies it.
///
/// This page is the family's one unconditional bottom bar — `_buildBottomBar` returns
/// a config whether or not the page is dirty, deliberately, so its `UiKitBottomBar` is
/// in every one of these 234 cells. That is chrome the #1314/#1328 sweep does not own
/// (it sweeps the top bar and the dashboard header) and it is ui_kit's own internals,
/// so it is measured here but not fixable here: an overflow inside it goes upstream,
/// the way `pnp_setup`'s `AppStepper` did.
final kLocalNetworkPageCase = PageSurfaceCase(
  id: 'local_network',
  view: () => const UspLocalNetworkView(),
  overrides: () => localNetworkOverrides(),
  requires: const [
    UspTopBar,
    AppSwitch,
    AppIpv4TextField,
    AppTextFormField,
    LayoutBlock,
  ],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `usp_static_routing_view` — the same CRUD-list shape as `ipv6_port_service`, one
/// page down the advanced-settings menu, and declared with the same premise for the
/// same reason: [LayoutBlock] is the rule card's own container, so it and not
/// [AppSwitch] or [AppIconButton] is what separates a rendered list from a heading
/// above an empty one.
///
/// [DetailEmptyBlock] is forbidden rather than merely absent — see
/// `kIpv6PortServicePageCase`, and `static_routing_scene_data.dart` for what the two
/// routes are chosen to make wide.
///
/// `AppRadioList<bool>` is the NAT / Dynamic routing switch (#1100), shown only on
/// a router that offers it: a scene that lost `ripEnabled` would still render the
/// routes and sweep green with the radio unmeasured.
final kStaticRoutingPageCase = PageSurfaceCase(
  id: 'static_routing',
  view: () => const UspStaticRoutingView(),
  overrides: () => staticRoutingOverrides(),
  requires: const [
    UspTopBar,
    LayoutBlock,
    AppSwitch,
    AppIconButton,
    AppRadioList<bool>,
  ],
  forbids: const [AppLoader, ServiceErrorView, DetailEmptyBlock],
);

/// `usp_statistics_view` — twenty chart sections behind three tabs, and the one page
/// in this family swept by **three cases**: this one, [kStatisticsDevicesPageCase]
/// and [kStatisticsSystemPageCase], differing only in `initialTab`. Why one page can
/// be three cases here where `wifi_settings` and `port_forwarding` stop at their
/// first tab is argued at [kStatisticsDevicesPageCase]. This doc covers tab 0 and the
/// depth limit all three share.
///
/// **Tab 0 is Network, and these 234 cells cover four of its nine sections.** Every
/// other page in this family hands its scroll view a `Column`, which lays out all of
/// its children whatever the height. This one hands it a `CustomScrollView` +
/// `SliverList`, which lays out the viewport plus the cache extent and no more.
/// Measured rather than assumed: at [kPageSweepHeight] exactly `Traffic Monitor`,
/// `Traffic Comparison`, `Traffic Distribution` and `Traffic Trends` build — and the
/// count is **4 at all nine swept widths**, and 4 in `en`, `ru` and `zh` alike,
/// because what decides it is the sliver's extent and not the text. The other five
/// (`HealthScore`, `ErrorRates`, `PacketLoss`, `FirewallRules`, `PortMapping`) never
/// build, so this sweep says nothing about them at any width.
///
/// So 234 green cells here mean: the page frame — top bar, tab bar, the sliver
/// padding arithmetic — plus the four sections a phone opens the Network tab on.
/// Raising [kPageSweepHeight] would measure more and would cost every other page in
/// the family the same multiple; that trade belongs to whoever wants the coverage,
/// and #1380 declined to take it silently.
///
/// ## The tab limit this doc used to state, and why it was wrong (#1489)
///
/// Until the two sibling cases landed, limit 1 here read: "**Tab 0 of 3**, for the
/// reason `kWifiSettingsPageCase` and `kPortForwardingPageCase` give about their own
/// second tabs: the others are behind a `TabController` and would need a tap per
/// cell." That reason is true of those two pages and was **false of this one**. It
/// was inherited from a case about a different page and never re-checked here:
/// `UspStatisticsView` takes an `initialTab` argument
/// (`usp_statistics_view.dart:15`), clamps it into the controller at :31, and the app
/// itself supplies it from a route parameter — `?tab=N` at
/// `route_usp_dashboard.dart:139-140`. A cell therefore opens tab 1 or tab 2 by
/// construction, with no tap, and the tree it measures is one the app really serves.
///
/// What believing it cost is the argument for re-reading an inherited limit instead of
/// copying it: 11 of this page's 20 sections were never laid out at any width in any
/// locale, and four legend `Row`s inside them overflowed a 288px section in up to 26
/// locales — **35 red cells that appeared the instant the two cases existed**, fixed
/// under #1488. The 234 cells here were honest the whole time. They were green because
/// those rows were absent from the measurement, not because they fit.
///
/// ## What already covers the rest, and did before this wave
///
/// `stats_traffic_monitor_legend_test.dart`, `stats_legend_rows_test.dart` and
/// `stats_wifi_channels_section_test.dart` pump single sections through
/// `test/util/statistics/stats_section_probe.dart`, which models this page's two
/// different paddings on purpose — its header explains why the Devices tab is measured
/// narrower than production. The three cases do not replace them and must not be read
/// as covering what they cover: a section suite is how a section below the fold gets
/// measured at all, and after #1489 that is still **8 of the page's 20** — five on
/// tab 0, three on tab 1, none on tab 2.
///
/// ## The premise, which is four types and not one, and why each is there
///
/// [PageSurfaceCase.requires] is checked per cell, so every entry has to be a widget a
/// *wrong* cell would lack. All three cases carry the same four-part shape, and only
/// entry 3 differs per tab:
///
/// 1. [UspTopBar] — the page frame rendered at all.
/// 2. [StatsSectionCard] — every section's own container, so it separates "the tab's
///    sliver laid out content" from "the tab bar rendered above an empty viewport",
///    which is exactly what a fixture-less scene produces here.
/// 3. **The first section of this case's tab** — [StatsTrafficMonitorSection] here,
///    [StatsDeviceDistributionSection] and [StatsSystemGaugesSection] on the siblings.
///    This is the entry that makes the tab claim falsifiable, and it exists because of
///    the one thing `initialTab` cannot do: it is a *number*, so a case that fell back
///    to tab 0 — a copy-pasted literal, or `initialIndex:` dropped from
///    `usp_statistics_view.dart:31` — would still render a top bar, a tab bar and four
///    section cards, and all 702 cells would stay green while two thirds of them
///    measured the same tab. `TabBarView` builds only the selected page, so a section
///    that belongs to another tab is absent from the element tree, which makes "which
///    tab is this" a `find.byType` away. Every other tabbed case in this family states
///    its tab in prose; these three assert it, once per cell.
/// 4. [AppChartLegendEntry] — the entry that proves the fixture, not the layout. Every
///    section renders its placeholder *inside* its [StatsSectionCard] (`state.current ==
///    null ? Center(waitingForDeviceData) : _buildChart(...)`), so entries 2 and 3
///    survive a scene thinned down to placeholders — and a placeholder has no legend
///    row, which is precisely the widget #1488's 35 red cells lived in. The kit legend
///    entry (the page's legend since #1324 replaced the hand-rolled dot) is rendered
///    only on the populated path — by each tab's first section, the one entry 3
///    names — so requiring
///    it turns "someone dropped a provider from `gateStatisticsOverrides()`" from a
///    silent narrowing into 234 red cells. `mock_statistics.dart` says which providers
///    those are.
final kStatisticsPageCase = PageSurfaceCase(
  id: 'statistics',
  view: () => const UspStatisticsView(),
  overrides: () => gateStatisticsOverrides(),
  requires: const [
    UspTopBar,
    StatsSectionCard,
    StatsTrafficMonitorSection,
    AppChartLegendEntry,
  ],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `usp_statistics_view` at **tab 1 — Devices** (#1489). Identical to
/// [kStatisticsPageCase] but for `initialTab: 1`: same view class, same fixture, same
/// premise, same 234 cells.
///
/// ## Why a case per tab costs no interaction
///
/// `TabBarView` builds the selected page only — `UiKitPageView.withSliver`'s
/// `tabContentViews` reach it at `ui_kit_library`'s
/// `lib/src/layout/app_page_view.dart:671`, note the file is in the package and not in
/// this repo — so an unselected tab has no elements, no `RenderFlex`es, and nothing the
/// overflow collector can receive. It is handed
/// `physics: NeverScrollableScrollPhysics()` there, so not even a drag reaches a
/// sibling tab: tapping the tab bar is the only interaction that does, and it costs an
/// interaction per cell and pumps a tree [pageSurfaceHost] does not model. The other
/// way in is to **construct the page on it**: `initialTab` is a constructor argument
/// the app itself supplies from `?tab=N`, so this case enters the tab the same way a
/// deep link does. Nothing is tapped and nothing about the tree is synthesised for the
/// test.
///
/// When this case landed, this was the only page in the family where that second way
/// existed, and the paragraph here said so. It is no longer a property of this page:
/// the follow-up gave [UspWifiSettingsView] and [UspPortForwardingDetailView] the same
/// argument — four lines each — and their sibling tabs entered as ordinary cases too.
/// So all three tabbed pages now get a case per tab, by the same mechanism, and what
/// was once this page's distinguishing feature is just the family's way of reaching a
/// tab. See [kWifiSettingsPageCase] for the claim that kept the other two waiting.
///
/// ## Coverage in numbers: 4 of this tab's 7 sections
///
/// [kStatisticsPageCase]'s depth limit applies here unchanged, and was measured the
/// same way. At [kPageSweepHeight], at all nine swept widths, in `en`, `ru` and `zh`,
/// this tab builds its first four: `DeviceDistribution`, `ConnectionTrends`,
/// `ActivityHeatmap`, `SignalQuality`.
///
/// **`WifiSignal`, `WifiSpeed` and `WifiChannels` never build.** They are named here
/// so that a green `page.statistics_devices` cannot be read as covering the tab:
/// these 234 cells say nothing about those three at any width. `WifiChannels` has its
/// own section suite (`stats_wifi_channels_section_test.dart`); the other two have
/// nothing, which is the honest state of it.
///
/// Both of this tab's #1488 defect sites are inside the built four —
/// `DeviceDistribution` 1st, `SignalQuality` 4th — which is why this case lands at
/// the current [kPageSweepHeight] rather than waiting on a taller surface.
///
/// [StatsDeviceDistributionSection] is in the premise for the reason
/// [kStatisticsPageCase] gives at entry 3: it is on this tab and no other, so it is what
/// makes "tab 1" a per-cell assertion rather than a claim in a doc comment. It is also
/// this tab's first section, so the depth limit cannot reach past it, and it is one of
/// #1488's two sites here — a cell that finds it has the fixed row on screen.
final kStatisticsDevicesPageCase = PageSurfaceCase(
  id: 'statistics_devices',
  view: () => const UspStatisticsView(initialTab: 1),
  overrides: () => gateStatisticsOverrides(),
  requires: const [
    UspTopBar,
    StatsSectionCard,
    StatsDeviceDistributionSection,
    AppChartLegendEntry,
  ],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `usp_statistics_view` at **tab 2 — System** (#1489), and the one case in this
/// family whose page-tab has **no depth limit left**: the System tab has four
/// sections and all four build.
///
/// Measured, not inferred from the count — the reason [kStatisticsPageCase] states its
/// depth as a number is that "the sliver lays out the viewport plus the cache extent"
/// is not a bound anyone can read off a section list. At [kPageSweepHeight], at all
/// nine swept widths, in `en`, `ru` and `zh`: `SystemGauges`, `ResourceTrends`,
/// `CpuDistribution`, `Correlation` — **4 of 4**. This is the shallowest of the three
/// tabs (9 / 7 / 4 sections), which is why the height that reaches four of nine on
/// tab 0 reaches the end of this one.
///
/// So this is the only one of the three cases whose green sweep means *the tab*, and
/// the one to reach for when asking what full-page coverage would look like: it is
/// what the other two would be at a height that reached their ends.
///
/// Its two #1488 defect sites are `ResourceTrends` and `CpuDistribution`, 2nd and 3rd
/// of the four. See [kStatisticsDevicesPageCase] for why entering a tab on this page
/// needs no tap, and [kStatisticsPageCase] for the four-part premise all three share.
///
/// [StatsSystemGaugesSection] carries the most weight of the three tab discriminators,
/// because this is the case whose green sweep is claimed to mean the whole tab: without
/// it, "4 of 4" and "0 of 4, on the wrong tab" are the same green.
final kStatisticsSystemPageCase = PageSurfaceCase(
  id: 'statistics_system',
  view: () => const UspStatisticsView(initialTab: 2),
  overrides: () => gateStatisticsOverrides(),
  requires: const [
    UspTopBar,
    StatsSectionCard,
    StatsSystemGaugesSection,
    AppChartLegendEntry,
  ],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `usp_system_log_view` — two log-file cards, and the 45th page.
///
/// The page's whole horizontal risk is one row per card: `Max Size: 512 KB`, a
/// `Persistent`/`Volatile` badge, a `Spacer`, and an `AppButton.text` carrying
/// `loc.export` — four inflexible children, which is the shape that has produced an
/// overflow on every other page in this wave that had it. The card's *other* row is
/// already `Expanded` around the file name, so it is not the one to watch.
/// `system_log_scene_data.dart` records which of the row's strings are localized (the
/// export label, and only it) and therefore what a locale-specific failure here means.
///
/// [AppCard] is the premise that does real work, and it does two jobs. It is the log
/// card's own container, so it separates the loaded page from the loader; and this page
/// has a third content state the other cases do not — an empty log list renders a
/// centred icon over one line of prose and **no card at all**, which is a tree that
/// cannot overflow at any width. Requiring [AppCard] is what stops a drifted fixture
/// from turning all 234 cells into a measurement of that.
final kSystemLogPageCase = PageSurfaceCase(
  id: 'system_log',
  view: () => const UspSystemLogView(),
  overrides: () => systemLogOverrides(),
  requires: const [UspTopBar, AppCard, AppButton],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `usp_notification_history_view` — the Remote Assistance notification history
/// (#1580), and the 47th page view file.
///
/// **The page's whole horizontal risk is each row's inline summary.** The list is an
/// [AppSliverTimeline] whose rows show a part of their body — a TR-181 path beside
/// its value, a command name beside a localised "Success" — and a path is one
/// unbroken word that does not shorten in any locale and can be longer than a phone
/// is wide. It is a `Wrap`, which is the fix wave 4 arrived at rather than something
/// to rediscover; `gateNotificationDetails` carries the longest leaf the app
/// subscribes to and the longest command it issues, so that a `Row` there would be
/// measured. The message id and command
/// key, which were this page's widest lines as a card list, are in the dialog now and
/// no cell renders them.
///
/// **The premise carries more weight on this page than on any other case**, because
/// this page has *four* content states and three of them cannot overflow at all:
///
/// - the loader, which every case guards with `forbids: [AppLoader]`;
/// - the **"not available in this mode"** state, which is what a local build renders
///   and which the gate reaches by default — the page reads
///   `notificationHistoryAvailableProvider`, i.e. `BridgeConfig.remoteReads`, and
///   there is no Guardian session in a test. A centred icon over one sentence;
/// - the **empty** state, an icon over one line of prose, which is the normal state
///   of a fresh support session.
///
/// So [AppCard] separates content from the first two and
/// [NotificationHistoryTypeFilter] separates it
/// from the third — the type filter renders only when there are rows. Without both,
/// "234 cells green" and "234 cells of a sentence in a `Center`" are the same result.
/// `notificationHistoryOverrides()` is the other half; see its library doc.
///
/// [AppSliverTimeline] is required because the filter renders above the list, not in
/// it: a cell could carry the filter and still not reach the rows. It does not prove
/// the rows show their bodies rather than a loading or failure line — nothing in
/// `requires` can, since all three are text. That is asserted beside the sweep, in
/// `the notification history cells measured every inline summary`.
///
/// [AppButton] is required for one more thing the fixture could lose quietly: the Show
/// more button, which `gateNotificationHistoryState` reaches by pinning `visibleCount`
/// below its row count rather than by carrying twenty-six rows.
final kNotificationHistoryPageCase = PageSurfaceCase(
  id: 'notification_history',
  view: () => const UspNotificationHistoryView(),
  overrides: () => notificationHistoryOverrides(),
  requires: const [
    UspTopBar,
    AppCard,
    NotificationHistoryTypeFilter,
    AppSliverTimeline,
    AppButton,
  ],
  forbids: const [AppLoader, ServiceErrorView],
);

// The PnP ready state must show the supported mode controls and Execute action.
final kAutoIPoEPageCase = PageSurfaceCase(
  id: 'pnp_ipoe',
  view: () => const PnpIPoEView(ending: pnpTroubleshootingEndingScene),
  overrides: autoIPoEOverrides,
  requires: const [AutoIPoESection, AppDropdown<AutoIPoEMode>, AppButton],
  forbids: const [AppLoader, ServiceErrorView],
);

/// `page.node_reset_cleanup` waiting (#2117): the mesh scene's leaving beat,
/// the heading and its line, and two rows, each with its request to unplug a
/// cable: one counting down in the wired wording, one in the conditional
/// wording for a node with no reported medium. The page's longest waiting
/// screen; the resetting one has shorter rows and no prompt.
///
/// [resetCleanupWaitingScene]. Requiring [NodeResetCleanupCablePrompt] is what
/// makes a fixture whose minute ran out, or that lost its wiring, fail.
final kNodeResetCleanupWaitingPageCase = PageSurfaceCase(
  id: 'node_reset_cleanup_waiting',
  view: () => const NodeResetCleanupView(),
  overrides: () => resetCleanupOverrides(resetCleanupWaitingScene),
  requires: const [MeshScene, NodeResetCleanupRow, NodeResetCleanupCablePrompt],
  forbids: const [AppLoader],
);

/// `page.node_reset_cleanup` ended (#2117): a row of every result, the
/// longest sentences the page has, the line about a node that may have gone
/// offline unnamed, and Done.
///
/// [resetCleanupDoneScene]. A second case on `node_reset_cleanup_view.dart`,
/// as no other case draws the results. Forbidding
/// [NodeResetCleanupCablePrompt] is what makes a fixture that slipped back to
/// waiting fail: a result asks for no cable.
final kNodeResetCleanupDonePageCase = PageSurfaceCase(
  id: 'node_reset_cleanup_done',
  view: () => const NodeResetCleanupView(),
  overrides: () => resetCleanupOverrides(resetCleanupDoneScene),
  requires: const [MeshScene, NodeResetCleanupRow],
  forbids: const [AppLoader, NodeResetCleanupCablePrompt],
);

/// `page.add_nodes` (#879).
///
/// [addNodesPartialState], the widest state the page has since #1738: four
/// nodes, one added and three not, so the node list carries a row of each
/// result outcome — the added one with its check mark, the others with their
/// outcome under the model or, with none reported, the BLE MAC — above the
/// failure's three-step checklist and the Try again / Done pair. The waiting
/// phases put the same rows under their motion and two centred lines; the joined
/// screen swaps the checklist for a two-line note and drops a button; the
/// guidance is a title and prose. Requiring [AppNodeListCard] is what makes a
/// fixture that lost its nodes fail rather than sweep an empty list.
final kAddNodesPageCase = PageSurfaceCase(
  id: 'add_nodes',
  view: () => const AddNodesView(),
  overrides: () => addNodesOverrides(addNodesPartialState),
  requires: const [AddNodesPhaseContent, AppNodeListCard],
  forbids: const [AppLoader],
);

/// `page.add_nodes` picking (#2012): the topology's list after a scan, one card
/// per node with its MAC, a checkbox and its signal as bars, below the
/// description that says the list runs strongest first, and above the
/// "Add N nodes" / "Search again" pair.
///
/// [addNodesPickingCheckedState]: three rows, the nearest checked, so the Add
/// label carries its count and one row shows its selected look; the third row
/// has no RSSI, so the narrow row without bars is swept too. A second case on
/// `add_nodes_view.dart`, as `statistics` has three: the list is a layout the
/// partial state does not draw. Requiring [AppCard] and [AppCheckbox] is what
/// makes a fixture that lost its list fail rather than sweep the guidance.
final kAddNodesPickingPageCase = PageSurfaceCase(
  id: 'add_nodes_picking',
  view: () => const AddNodesView(),
  overrides: () => addNodesOverrides(addNodesPickingCheckedState),
  requires: const [AddNodesPhaseContent, AppCard, AppCheckbox],
  forbids: const [AppLoader],
);

/// `page.add_nodes` waiting for the nodes to come online (#2077): the session
/// is over and DataElements is still read, so the screen is the join motion,
/// the centred title and the node list. The one waiting phase whose title is a
/// plural, and the longest title of the page in 14 of the 26 locales; in the
/// other 12 it is [kAddNodesSearchingChosenPageCase]'s.
///
/// [addNodesWaitingOnlineState]: three rows, one added and two waited for, so
/// the title takes its plural form and the list carries both the Added row with
/// its check mark and the two rows waiting to come online. A third case on
/// `add_nodes_view.dart`: neither the partial state nor the list draws a
/// waiting phase. Requiring [MeshScene] is what makes a fixture that
/// slipped to a result screen fail rather than sweep the partial layout again;
/// one that slipped to the onboarding phase would still pass, as it draws the
/// same scene and list under another title.
final kAddNodesWaitingOnlinePageCase = PageSurfaceCase(
  id: 'add_nodes_waiting_online',
  view: () => const AddNodesView(),
  overrides: () => addNodesOverrides(addNodesWaitingOnlineState),
  requires: const [AddNodesPhaseContent, MeshScene, AppNodeListCard],
  forbids: const [AppLoader],
);

/// `page.add_nodes` searching for the nodes the user chose (#2077): after
/// `Start(MACAddresses)` the router scans again before it adds anything, so the
/// screen is the mesh scene's finding beat and the centred title "Searching for
/// the nodes you chose…" — the page's longest title in 12 of the 26 locales.
///
/// [addNodesSearchingChosenState]: one node chosen, none found yet, so no list.
/// A fourth case on `add_nodes_view.dart`, as no other case draws this title.
/// Forbidding [AddNodesScanRings] is what makes a fixture that lost its choice
/// fail: with nothing chosen the same phase draws the rings and the plain
/// "Searching for nodes…".
final kAddNodesSearchingChosenPageCase = PageSurfaceCase(
  id: 'add_nodes_searching_chosen',
  view: () => const AddNodesView(),
  overrides: () => addNodesOverrides(addNodesSearchingChosenState),
  requires: const [AddNodesPhaseContent, MeshScene],
  forbids: const [AppLoader, AddNodesScanRings, AppNodeListCard],
);

/// `page.add_nodes` adding the second of three checked nodes (#2075): the join
/// scene's handover, the title with its progress line "Node 2 of 3" under it,
/// and a list of three rows — the first node waiting to come online, the
/// second being added, the third queued.
///
/// [addNodesSecondNodeState]. A fifth case on `add_nodes_view.dart`, as no
/// other case draws the progress line or an adding row. Requiring
/// [MeshScene] and [AppNodeListCard] is what makes a fixture that
/// slipped to a result screen fail. One that slipped to searching or to the
/// waiting phase would still pass: with nodes checked, each draws the same
/// scene and list without the progress line. The view tests pin the line on
/// this fixture.
final kAddNodesSecondNodePageCase = PageSurfaceCase(
  id: 'add_nodes_second_node',
  view: () => const AddNodesView(),
  overrides: () => addNodesOverrides(addNodesSecondNodeState),
  requires: const [AddNodesPhaseContent, MeshScene, AppNodeListCard],
  forbids: const [AppLoader],
);

/// `page.add_nodes` adding the first of six checked nodes (#2119): more rows
/// than a 900 px window holds, so from the switch width up the rows are a
/// column beside the motion that scrolls on its own, and below it a list under
/// the words that the page scrolls.
///
/// [addNodesSixRowsState]. A sixth case on `add_nodes_view.dart`, as no other
/// case has more rows than fit. Requiring [AddNodesWaitingFrame] is what makes
/// a fixture that slipped to a result screen fail, as a result screen is not a
/// waiting screen.
final kAddNodesSixRowsPageCase = PageSurfaceCase(
  id: 'add_nodes_six_rows',
  view: () => const AddNodesView(),
  overrides: () => addNodesOverrides(addNodesSixRowsState),
  requires: const [
    AddNodesPhaseContent,
    AddNodesWaitingFrame,
    MeshScene,
    AppNodeListCard,
  ],
  forbids: const [AppLoader],
);

/// `page.channel_finder` (#1778): how busy each Wi-Fi channel is, after a
/// finished scan of three bands shaped after the bench's
/// ([channelFinderPageResult]: eleven 2.4 GHz channels, the first band shown),
/// with the automatic channel card under the scan card
/// ([channelFinderAutoChannelStatuses], #2010).
///
/// In [kPagesWhoseLoaderIsContent], on `unified_diagnostics_manual_tools`'s
/// argument: every [ChannelFinderChannelRow] draws its busyness as a
/// determinate linear [AppLoader] whose `value` is the channel's utilization,
/// so the bar's width is the number being reported. UI Kit has no other bar,
/// and the dashboard's Wi-Fi Performance card draws its signal meters the same
/// way. The premise is the rows themselves, which only a finished scan builds;
/// the scan in progress, whose indeterminate loader is a real loading state, is
/// not this fixture.
final kChannelFinderPageCase = PageSurfaceCase(
  id: 'channel_finder',
  view: () => const ChannelFinderView(),
  overrides: () => channelFinderOverrides(channelFinderPageDoneState),
  requires: const [
    ChannelFinderContent,
    ChannelFinderAutoChannel,
    ChannelFinderChannelRow,
    AppLoader,
  ],
  // Nothing to forbid by type: the idle and scanning states differ from this one
  // by having no channel rows, which `requires` already catches.
  forbids: const [],
);

/// `page.pnp_add_nodes` (#1734): the same flow opened from the PnP wizard's Your
/// Network step.
///
/// The same state as [kAddNodesPageCase], [addNodesPartialState], and on purpose:
/// the two pages share [AddNodesPhaseContent] and differ only in their frame —
/// the wizard's 9-column route and no app bar here, the topology's top bar
/// there — so one state across both is what makes the frame the only variable.
///
/// The step that opens it is a page of its own since #1511 P4 and has its own case,
/// [kPnpYourNetworkStepPageCase].
final kPnpAddNodesPageCase = PageSurfaceCase(
  id: 'pnp_add_nodes',
  view: () => const PnpAddNodesView(),
  overrides: () => addNodesOverrides(addNodesPartialState),
  requires: const [AddNodesPhaseContent, AppNodeListCard],
  forbids: const [AppLoader],
);

/// `page.pnp_add_nodes` adding the second of three nodes (#2075): the same
/// screen as [kAddNodesSecondNodePageCase] in the wizard's frame, from
/// [addNodesPnpSecondNodeState] — PnP's session as it reads it, with no node
/// checked, so the progress line counts the rows listed. A second case on
/// `pnp_add_nodes_view.dart`, as its first is a result screen.
final kPnpAddNodesSecondNodePageCase = PageSurfaceCase(
  id: 'pnp_add_nodes_second_node',
  view: () => const PnpAddNodesView(),
  overrides: () => addNodesOverrides(addNodesPnpSecondNodeState),
  requires: const [AddNodesPhaseContent, MeshScene, AppNodeListCard],
  forbids: const [AppLoader],
);

/// `page.pnp_add_nodes` with six rows (#2119): [kAddNodesSixRowsPageCase] in
/// the wizard's frame, from [addNodesPnpSixRowsState], with no node checked.
/// A third case on `pnp_add_nodes_view.dart`.
final kPnpAddNodesSixRowsPageCase = PageSurfaceCase(
  id: 'pnp_add_nodes_six_rows',
  view: () => const PnpAddNodesView(),
  overrides: () => addNodesOverrides(addNodesPnpSixRowsState),
  requires: const [
    AddNodesPhaseContent,
    AddNodesWaitingFrame,
    MeshScene,
    AppNodeListCard,
  ],
  forbids: const [AppLoader],
);

/// `page.pnp_wifi_step` (#1511 P4): the PnP wizard's Wi-Fi step, a page of its own
/// inside the PnP shell — what `page.pnp_setup` measured under its stepper until
/// the wizard's steps became routes.
///
/// Split mode, three bands, so one [LayoutBlock] per band each with an
/// [AppTextField] and an [AppPasswordInput] and its rule list: the widest form a
/// step has, for the reason [pnpSplitRouter] gives. Pumped alone it shows no
/// stepper — the frame draws that, [kPnpFlowFramePageCase] — so its premise is the
/// form and the footer's button.
final kPnpWifiStepPageCase = PageSurfaceCase(
  id: 'pnp_wifi_step',
  view: () => const PnpWifiStepView(),
  overrides: () =>
      pnpOverrides(pnpWizardConfiguringState, router: pnpSplitRouter),
  requires: const [AppTextField, AppPasswordInput, AppButton],
  forbids: const [AppLoader, AppStepper],
);

/// `page.pnp_guest_step` (#1511 P4): the guest step — the switch, and with the
/// guest network on, a name and password per band.
///
/// [pnpSplitRouter]'s guest network is on and split across two bands, so this is
/// the step's widest tree; [AppSwitch] pins the step and [AppPasswordInput] pins
/// that the guest network's form is open, which the switch hides when it is off.
final kPnpGuestStepPageCase = PageSurfaceCase(
  id: 'pnp_guest_step',
  view: () => const PnpGuestStepView(),
  overrides: () =>
      pnpOverrides(pnpWizardConfiguringState, router: pnpSplitRouter),
  requires: const [AppSwitch, AppPasswordInput, AppButton],
  forbids: const [AppLoader, AppStepper],
);

/// `page.pnp_night_mode_step` (#1901): the Night Mode step — the switch, and
/// the line under it that says what the switch's position means.
///
/// On, on a schedule another tool wrote that is not one window, so that line is
/// the longest it gets (that the router keeps that schedule); and the step is the
/// save step of [pnpPlanWithNightMode], so its footer is Back beside Save, the
/// pair the step footer's `Wrap` exists for. [AppSwitch] pins the step.
final kPnpNightModeStepPageCase = PageSurfaceCase(
  id: 'pnp_night_mode_step',
  view: () => const PnpNightModeStepView(),
  overrides: () =>
      pnpOverrides(pnpWizardNightModeState, nightMode: pnpNightModeOnElsewhere),
  requires: const [AppSwitch, AppButton],
  forbids: const [AppLoader, AppStepper],
);

/// `page.pnp_your_network_step` (#1511 P4): Your Network — the mesh nodes, Add
/// nodes, and Done.
///
/// Never swept before #1511 P4: on `pnp_setup` it was the third step, behind two
/// taps per cell. Two nodes, so a list with a divider and both role labels, and
/// the onboarding capability is on in the case's fixture so the Add nodes button
/// is in the row — [AppNodeListCard] and [AppButton] are the two premises. On
/// the flow's Your Network phase since #1511 P5, when the step moved after the
/// save: its footer is Done alone, where it was Back beside Save.
///
/// After a save whose Night Mode write failed (#1901), so the note that says
/// so sits under the title: [PnpStepsNotSavedNote] is the third premise. The
/// same nodes and Add nodes as before; the note only adds height.
final kPnpYourNetworkStepPageCase = PageSurfaceCase(
  id: 'pnp_your_network_step',
  view: () => const PnpYourNetworkStepView(),
  overrides: () => [
    ...pnpOverrides(pnpWizardYourNetworkNotSavedState),
    deviceCapabilitiesProvider.overrideWithValue(
        DeviceCapabilities(const {DeviceCapability.bleOnboarding})),
  ],
  requires: const [AppNodeListCard, AppButton, PnpStepsNotSavedNote],
  forbids: const [AppLoader, AppStepper],
);

final kPageSurfaceCases = <PageSurfaceCase>[
  kDhcpPageCase,
  kWifiSettingsPageCase,
  kWifiSettingsAdvancedPageCase,
  kWifiSettingsMacFilterPageCase,
  kDeviceListPageCase,
  kDeviceDetailPageCase,
  kTopologyPageCase,
  // #2017: the same page with only the router, a second state of it.
  kTopologyRouterOnlyPageCase,
  kNodeDetailPageCase,
  kNodeDetailRouterPageCase,
  kNodeDetailDevicesPageCase,
  kPortForwardingPageCase,
  kPortRangePageCase,
  kPortTriggeringPageCase,
  kPortForwardingFullPageCase,
  kPortRangeFullPageCase,
  kPortTriggeringFullPageCase,
  // Wave 2 (#1378), in flow order rather than cost order — the flow is what makes
  // the set legible, and every page in it costs about the same anyway.
  kPnpEntryPageCase,
  kPnpNoInternetPageCase,
  kPnpIspSettingsPageCase,
  kPnpPppoePageCase,
  kPnpStaticIpPageCase,
  kPnpUnplugModemPageCase,
  kPnpModemLightsOffPageCase,
  kPnpWaitingModemPageCase,
  // The ninth, appended rather than slotted into the flow above: in flow order it
  // belongs between `pnp_entry` and `pnp_no_internet`, but it was onboarded a day
  // later — after ui_kit v2.40.2 fixed `AppStepper` — and this list's order is the
  // onboarding order the oracle pins. Moving it to its flow position would make the
  // list read as though wave 2 had declared nine pages in one go, which is the one
  // thing the record of this page should not say.
  //
  // `pnp_setup` until #1511 P4, which moved it and the three after it onto
  // `PnpFlowFrameView`, in place: renamed where they stand, so the onboarding
  // order still reads true.
  kPnpFlowFramePageCase,
  kPnpFlowFrameFirmwarePageCase,
  // #1602's two, appended for the same reason the ninth was: onboarding order, not
  // flow order. In flow order they are this wizard's last screen.
  kPnpFlowFrameCompleteSplitPageCase,
  kPnpFlowFrameCompleteUnifiedPageCase,
  // Wave 3 (#1379), in the order a user meets them: the landing page, then the three
  // local-login pages, then the menu. Unlike wave 2 this order is also the onboarding
  // order — none of the six waited on anything — so the two readings of this list
  // agree here. The sixth, the first-login firmware screen, was deleted by #1511 P0.
  kHomePageCase,
  kLoginLocalPageCase,
  kLocalRouterRecoveryPageCase,
  kLocalResetRouterPasswordPageCase,
  kMenuPageCase,
  // Wave 4 (#1380), the epic's last twenty-one. Onboarding order again, and here that
  // is the order the two slices ran in: slice A is the seven pages whose
  // `List<Override>` builder already reached the view, and they came first because five
  // of them carried #1370's open sites and a fix has to land before a declaration does.
  // Slice B is the fourteen the roster had marked as owing a fixture. The slices are
  // not the fixture bill: **18 of the 21 pages ended up needing one**, because four of
  // slice A had a builder that the gate is not allowed to import or none at all, and
  // only three pages in the wave render under `commonOverrides()` alone. Architecture
  // doc §11.12 has the breakdown; `page_roster_test.dart` has why the column read 13.
  kAdvancedSettingsPageCase,
  kRemoteAssistancePageCase,
  kSupportPageCase,
  kUnifiedDiagnosticsPageCase,
  // #1602's second half: this view's other five builders, plus the three data
  // variants whose sub-widget no sibling fixture renders. Beside their sibling for the
  // reason the pnp cases are — nine cases now measure one view file.
  kDiagnosticsSelectFlowPageCase,
  kDiagnosticsRunningPageCase,
  kDiagnosticsResultsPageCase,
  kDiagnosticsResultsTraceroutePageCase,
  kDiagnosticsManualToolsPageCase,
  kDiagnosticsManualTraceroutePageCase,
  kDiagnosticsManualNsLookupPageCase,
  kDiagnosticsCompletedPageCase,
  kFirmwareUpdatePageCase,
  kFirmwareFailedPageCase,
  // #1549, and not wave 4 — it sits here for the reason the three statistics tabs sit
  // beside `statistics`: it is the other half of the page above it. The split moved
  // `_OtaCheckCard` out of `firmware_update_view.dart` whole, which took wave 4's widest
  // fixed site with it, so this case is where that measurement now lives. Placing it at
  // the end of the list would have left the wave-4 narrative pointing at a card that is
  // no longer on the page it names.
  kFirmwareOtaPageCase,
  kRouterAssistantPageCase,
  // The two dashboard pages, inner first: `sliver_dashboard` is where the fixture was
  // written and `usp_dashboard` is 40 lines of frame around it, so the order is the
  // order they were debugged in and reads as the containment it is.
  kSliverDashboardPageCase,
  // #2145: the same view file shown as Live, beside its sibling as the second
  // fixture states before it are.
  kSliverDashboardLivePageCase,
  kUspDashboardPageCase,
  kAdminPageCase,
  kAppsPageCase,
  kDmzPageCase,
  kDmzMacPageCase,
  kFirewallPageCase,
  kInstantPrivacyPageCase,
  kInstantSafetyPageCase,
  kInternetSettingsPageCase,
  kIpv6PortServicePageCase,
  kIpv6PortServiceFullPageCase,
  kLocalNetworkPageCase,
  kStaticRoutingPageCase,
  kStatisticsPageCase,
  // #1489, and the only place this list holds three cases for one page view. They sit
  // beside `statistics` rather than at the end because the reader of this list wants
  // "which pages" and they are one page; the id suffix is what says they are tabs of
  // it. `page_roster.tsv` keys on the *file*, so all three still join to the single
  // `usp_statistics_view.dart` row — its `# tabs` header block carries the per-tab
  // ms/cell, which the register has no column for.
  kStatisticsDevicesPageCase,
  kStatisticsSystemPageCase,
  kSystemLogPageCase,
  kNotificationHistoryPageCase,
  kAdministrationPageCase,
  kAutoIPoEPageCase,
  kAddNodesPageCase,
  // #2012: the topology's list to pick from, a second case on the same page.
  kAddNodesPickingPageCase,
  // #2077: waiting for the nodes to come online, a third case on the same page.
  kAddNodesWaitingOnlinePageCase,
  // #2077: searching for the chosen nodes, a fourth case on the same page.
  kAddNodesSearchingChosenPageCase,
  kAddNodesSecondNodePageCase,
  kAddNodesSixRowsPageCase,
  kPnpAddNodesPageCase,
  kPnpAddNodesSecondNodePageCase,
  kPnpAddNodesSixRowsPageCase,
  // #641: Advanced Settings → DDNS, arriving with the `lib/` change that
  // creates it.
  kDdnsPageCase,
  // #1511 P4: the PnP wizard's steps as pages of their own, arriving with the
  // `lib/` change that made them.
  kPnpWifiStepPageCase,
  kPnpGuestStepPageCase,
  kPnpNightModeStepPageCase,
  kPnpYourNetworkStepPageCase,
  // #1778: Channel Finder, arriving with the `lib/` change that creates it.
  kChannelFinderPageCase,
  // #2117: the cleanup after a node Factory Reset, arriving with the `lib/`
  // change that creates it; its results are a second case on the same page.
  kNodeResetCleanupWaitingPageCase,
  kNodeResetCleanupDonePageCase,
];
