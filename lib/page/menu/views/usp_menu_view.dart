import 'package:flutter/material.dart';
import 'package:privacy_gui/page/models/menu_badge.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/local_network/providers/lan_data_provider.dart';
import 'package:privacy_gui/page/instant_safety/models/safe_browsing_ui_model.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/components/ui_kit_page_view.dart';
import 'package:privacy_gui/components/styled/menus/widgets/app_menu_card.dart';
import 'package:privacy_gui/page/add_nodes/views/add_nodes_entry.dart';
import 'package:privacy_gui/page/models/app_section_item_data.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/page/shell/usp_top_bar.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// USP Menu page — grid layout matching the JNAP dashboard menu style.
///
/// Only features with USP support are shown. More items will be added
/// as USP protocol coverage expands.
class UspMenuView extends ConsumerWidget {
  const UspMenuView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Adding a node is an action, not a page, so it is not a card in the grid,
    // whose cards each open a page (#2017, REQ-1). On a desktop it is the page
    // menu's, as 1.x's Menu page had it ("My Network"). On a narrower screen a
    // page menu has no side column, and ui_kit draws its items in a bar of
    // their own under the top bar, since this page has no app bar to hold them;
    // so there it is a button on the title's row instead.
    final addNodes = addNodesEntryOf(
      context,
      ref,
      open: () => context.pushNamed(RouteNamed.addNodes),
    );
    final inPageMenu = addNodes != null && context.isDesktopLayout;
    return UiKitPageView.withSliver(
      scrollable: true,
      appBarStyle: UiKitAppBarStyle.none,
      menuPosition: MenuPosition.left,
      menu: !inPageMenu
          ? null
          : UiKitMenuConfig(
              title: loc(context).myNetwork,
              items: [
                UiKitMenuItem(
                  label: loc(context).addNodes,
                  icon: Icons.add_circle_outline,
                  identifier: 'menu-add-nodes',
                  onTap: addNodes,
                ),
              ],
            ),
      topbar: const PreferredSize(
        preferredSize: Size.fromHeight(64),
        child: UspTopBar(),
      ),
      backState: UiKitBackState.none,
      child: (childContext, constraints) {
        final items = uspMenuItems(context, ref, fromMenuPage: true);
        return Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A Wrap, not a Row: where the title and the button do not fit
              // side by side (French at 320 px), the button takes a line of its
              // own instead of overflowing or cutting its label short.
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.md,
                children: [
                  AppText.headlineSmall(loc(context).menu),
                  if (addNodes != null && !inPageMenu)
                    addNodesButton(
                      context,
                      identifier: 'menu-add-nodes',
                      onTap: addNodes,
                    ),
                ],
              ),
              AppGap.xl(),
              _buildMenuGrid(context, items),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMenuGrid(BuildContext context, List<AppSectionItemData> items) {
    final isDesktop = !context.isMobileLayout;
    return SizedBox(
      height: (items.length / (isDesktop ? 3 : 1)).ceil() *
              (isDesktop ? 152 : 112) +
          kDefaultToolbarHeight,
      child: GridView.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: isDesktop ? 3 : 1,
          mainAxisSpacing: isDesktop ? AppSpacing.md : AppSpacing.sm,
          crossAxisSpacing: AppSpacing.lg,
          childAspectRatio: (205 / 152),
          mainAxisExtent: isDesktop ? 152 : 112,
        ),
        clipBehavior: Clip.none,
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          return AppMenuCard(
            iconData: item.iconData,
            title: item.title,
            description: item.description,
            onTap: item.onTap,
            badges: item.badges,
            semanticLabel: item.semanticLabel,
            identifier: item.identifier,
          );
        },
      ),
    );
  }
}

/// The Menu page's items, each opening a page: the Menu page draws them as its
/// cards, and Live's drawer and rail list them (#2202). One list, so they
/// cannot list different pages.
///
/// [fromMenuPage] picks the verb (#1434). From the Menu page an item replaces
/// it: each of these pages declares the Menu as its way back, so `go` and the
/// back fallback agree. From anywhere else an item pushes, so back returns to
/// where it was opened — from Live, to Live. Both verbs are spelled at each
/// item, so `usp_navigation_invariants_test.dart` reads every one of them.
///
/// Each item goes with [context], so a caller drawing them somewhere that is
/// not a page — a drawer that is its own route — closes that first and lets
/// the item go from the page that built the list.
List<AppSectionItemData> uspMenuItems(
  BuildContext context,
  WidgetRef ref, {
  required bool fromMenuPage,
}) {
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
      onTap: () => fromMenuPage
          ? context.goNamed(RouteNamed.uspWifiSettings)
          : context.pushNamed(RouteNamed.uspWifiSettings),
    ),
    AppSectionItemData(
      identifier: 'menu-topology',
      title: loc(context).topology,
      description: loc(context).menuTopologyDesc,
      iconData: Icons.account_tree,
      onTap: () => fromMenuPage
          ? context.goNamed(RouteNamed.uspTopology)
          : context.pushNamed(RouteNamed.uspTopology),
    ),
    AppSectionItemData(
      identifier: 'menu-devices',
      title: loc(context).devices,
      description: loc(context).instantDevicesDesc,
      iconData: Icons.devices,
      onTap: () => fromMenuPage
          ? context.goNamed(RouteNamed.uspDeviceList)
          : context.pushNamed(RouteNamed.uspDeviceList),
    ),
    AppSectionItemData(
      identifier: 'menu-instant-safety',
      title: loc(context).instantSafety,
      description: loc(context).menuInstantSafetyDesc,
      iconData: Icons.shield_outlined,
      badges: lanData != null
          ? [isSafetyEnabled ? MenuBadge.on : MenuBadge.off]
          : [],
      onTap: () => fromMenuPage
          ? context.goNamed(RouteNamed.uspInstantSafety)
          : context.pushNamed(RouteNamed.uspInstantSafety),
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
        onTap: () => fromMenuPage
            ? context.goNamed(RouteNamed.uspInstantPrivacy)
            : context.pushNamed(RouteNamed.uspInstantPrivacy),
      ),
    AppSectionItemData(
      identifier: 'menu-administration',
      title: loc(context).administration,
      description: loc(context).menuAdministrationDesc,
      iconData: Icons.admin_panel_settings,
      onTap: () => fromMenuPage
          ? context.goNamed(RouteNamed.uspAdmin)
          : context.pushNamed(RouteNamed.uspAdmin),
    ),
    AppSectionItemData(
      identifier: 'menu-advanced-settings',
      title: loc(context).advancedSettings,
      description: loc(context).menuAdvancedSettingsDesc,
      iconData: Icons.tune,
      onTap: () => fromMenuPage
          ? context.goNamed(RouteNamed.uspAdvancedSettings)
          : context.pushNamed(RouteNamed.uspAdvancedSettings),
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
      onTap: () => fromMenuPage
          ? context.goNamed(RouteNamed.uspStatistics)
          : context.pushNamed(RouteNamed.uspStatistics),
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
      onTap: () => fromMenuPage
          ? context.goNamed(RouteNamed.uspUnifiedDiagnostics)
          : context.pushNamed(RouteNamed.uspUnifiedDiagnostics),
    ),
  ];
}
