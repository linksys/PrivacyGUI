import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/instant_safety/models/safe_browsing_ui_model.dart';
import 'package:privacy_gui/page/local_network/providers/lan_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/models/app_section_item_data.dart';
import 'package:privacy_gui/page/models/menu_badge.dart';
import 'package:privacy_gui/route/constants.dart';

/// The Menu page's items, each opening a page: the Menu page draws them as its
/// cards, and Live's drawer lists them (#2202). One list, so the two cannot
/// list different pages.
///
/// Each item goes with [context], so a caller drawing them somewhere that is
/// not a page — a drawer that is its own route — closes that first and lets
/// the item go from the page that built the list.
List<AppSectionItemData> uspMenuItems(BuildContext context, WidgetRef ref) {
  // Read from L1 providers for applied state (not page-level pending state)
  final lanData = ref.watch(lanDataProvider).valueOrNull;

  // Instant Privacy is the shared MAC filter in Allow mode, so it exists only on
  // firmware that serves the filter (#1635). Gate the watch as well as the card:
  // the provider fetches on build, and on firmware without the filter that
  // fetch fails and the badge would read Off for a feature that is not there.
  final hasInstantPrivacy =
      ref.watch(deviceCapabilitiesProvider).has(DeviceCapability.wifiMacFilter);
  // The session-wide MAC filter (L1), which a pushed mode change re-reads, so
  // the badge follows the hardware privacy switch without a reload (#1755).
  final privacy = hasInstantPrivacy ? ref.watch(macFilterDataProvider) : null;

  // Instant Safety is enabled when DNS is set to OpenDNS
  final isSafetyEnabled = lanData != null &&
      SafeBrowsingUIModel.isOpenDns(lanData.model.dnsServers);

  return [
    AppSectionItemData(
      identifier: 'menu-wifi-settings',
      title: loc(context).menuWifiSettings,
      description: loc(context).menuWifiSettingsDesc,
      iconData: Icons.wifi,
      onTap: () => context.goNamed(RouteNamed.uspWifiSettings),
    ),
    AppSectionItemData(
      identifier: 'menu-topology',
      title: loc(context).topology,
      description: loc(context).menuTopologyDesc,
      iconData: Icons.account_tree,
      onTap: () => context.goNamed(RouteNamed.uspTopology),
    ),
    AppSectionItemData(
      identifier: 'menu-devices',
      title: loc(context).devices,
      description: loc(context).instantDevicesDesc,
      iconData: Icons.devices,
      onTap: () => context.goNamed(RouteNamed.uspDeviceList),
    ),
    AppSectionItemData(
      identifier: 'menu-instant-safety',
      title: loc(context).instantSafety,
      description: loc(context).menuInstantSafetyDesc,
      iconData: Icons.shield_outlined,
      badges: lanData != null
          ? [isSafetyEnabled ? MenuBadge.on : MenuBadge.off]
          : [],
      onTap: () => context.goNamed(RouteNamed.uspInstantSafety),
    ),
    if (privacy != null)
      AppSectionItemData(
        identifier: 'menu-instant-privacy',
        title: loc(context).instantPrivacy,
        description: loc(context).instantPrivacyDesc,
        iconData: Icons.lock_outlined,
        // The applied mode, not the page's unsaved edit — and on only in
        // `Allow`, so MAC Filter's `Deny` reads Off here.
        badges: privacy.when(
          data: (filter) =>
              [filter.isInstantPrivacyOn ? MenuBadge.on : MenuBadge.off],
          // Not read yet, or the read failed: the mode is unknown, so no
          // badge rather than an Off it cannot vouch for.
          loading: () => [],
          error: (_, __) => [],
        ),
        onTap: () => context.goNamed(RouteNamed.uspInstantPrivacy),
      ),
    AppSectionItemData(
      identifier: 'menu-administration',
      title: loc(context).administration,
      description: loc(context).menuAdministrationDesc,
      iconData: Icons.admin_panel_settings,
      onTap: () => context.goNamed(RouteNamed.uspAdmin),
    ),
    AppSectionItemData(
      identifier: 'menu-advanced-settings',
      title: loc(context).advancedSettings,
      description: loc(context).menuAdvancedSettingsDesc,
      iconData: Icons.tune,
      onTap: () => context.goNamed(RouteNamed.uspAdvancedSettings),
    ),
    // AppSectionItemData(
    //   identifier: 'menu-system-logs',
    //   title: 'System Logs',
    //   description: 'View router log files',
    //   iconData: Icons.article_outlined,
    //   onTap: () => context.goNamed(RouteNamed.uspSystemLog),
    // ),
    AppSectionItemData(
      identifier: 'menu-statistics',
      title: loc(context).statistics,
      description: loc(context).menuStatisticsDesc,
      iconData: Icons.bar_chart,
      onTap: () => context.goNamed(RouteNamed.uspStatistics),
    ),
    // AppSectionItemData(
    //   identifier: 'menu-speed-test',
    //   title: loc(context).speedTest,
    //   description: loc(context).menuSpeedTestDesc,
    //   iconData: Icons.speed,
    //   onTap: () => context.goNamed(RouteNamed.uspSpeedTest),
    // ), // disabled: blocked by FW support (#857)
    AppSectionItemData(
      identifier: 'menu-network-diagnostics',
      title: loc(context).networkDiagnostics,
      description: loc(context).menuNetworkDiagnosticsDesc,
      iconData: Icons.network_check,
      onTap: () => context.goNamed(RouteNamed.uspUnifiedDiagnostics),
    ),
  ];
}
