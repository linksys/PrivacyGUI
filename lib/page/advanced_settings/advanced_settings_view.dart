import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/core/utils/extension.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/di.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/components/styled/styled_page_view.dart';
import 'package:privacy_gui/page/dashboard/_dashboard.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacygui_widgets/widgets/card/setting_card.dart';
import 'package:privacygui_widgets/widgets/container/responsive_layout.dart';
import 'package:privacygui_widgets/widgets/gap/const/spacing.dart';
import 'package:privacygui_widgets/widgets/panel/general_section.dart';

class AdvancedSettingsView extends ConsumerStatefulWidget {
  const AdvancedSettingsView({Key? key}) : super(key: key);

  @override
  ConsumerState<AdvancedSettingsView> createState() =>
      _AdvancedSettingsViewState();
}

class _AdvancedSettingsViewState extends ConsumerState<AdvancedSettingsView> {
  List<AppSectionItemData> advancedSettings = [];
  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    advancedSettings = _initAdvancedSettingsItems();
    return StyledAppPageView(
      title: loc(context).advancedSettings,
      scrollable: true,
      // The grid and the list take their real height, and the page scrolls.
      // Their old fixed heights left out the spacing between rows.
      child: (context, constraints) => Column(
        children: [
          ResponsiveLayout(
              desktop: GridView.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: Spacing.medium,
                  crossAxisSpacing: ResponsiveLayout.columnPadding(context),
                  childAspectRatio: (430 / 56),
                  mainAxisExtent: 56,
                ),
                physics: const NeverScrollableScrollPhysics(),
                itemCount: advancedSettings.length,
                itemBuilder: (context, index) {
                  return _advancedSettingCard(index);
                },
                shrinkWrap: true,
              ),
              mobile: ListView.separated(
                physics: const NeverScrollableScrollPhysics(),
                itemCount: advancedSettings.length,
                shrinkWrap: true,
                itemBuilder: (context, index) {
                  return _advancedSettingCard(index);
                },
                separatorBuilder: (BuildContext context, int index) {
                  return const AppGap.small2();
                },
              )),
        ],
      ),
    );
  }

  List<AppSectionItemData> _initAdvancedSettingsItems() {
    return [
      AppSectionItemData(
        identifier: 'advanced-settings-internet',
        title: loc(context).internetSettings.capitalizeWords(),
        onTap: () => context.goNamed(RouteNamed.internetSettings),
      ),
      AppSectionItemData(
          identifier: 'advanced-settings-local-network',
          title: loc(context).localNetwork,
          onTap: () => context.goNamed(RouteNamed.settingsLocalNetwork),
          disabledOnBridge: true),
      AppSectionItemData(
        identifier: 'advanced-settings-static-routing',
        title: loc(context).advancedRouting,
        onTap: () => context.goNamed(RouteNamed.settingsStaticRouting),
        disabledOnBridge: true,
      ),
      AppSectionItemData(
        identifier: 'advanced-settings-administration',
        title: loc(context).administration,
        onTap: () => context.goNamed(RouteNamed.settingsAdministration),
        disabledOnBridge: true,
      ),
      AppSectionItemData(
        identifier: 'advanced-settings-firewall',
        title: loc(context).firewall,
        onTap: () => context.goNamed(RouteNamed.settingsFirewall),
        disabledOnBridge: true,
      ),
      AppSectionItemData(
        identifier: 'advanced-settings-dmz',
        title: loc(context).dmz,
        onTap: () => context.goNamed(RouteNamed.settingsDMZ),
        disabledOnBridge: true,
      ),
      // Scheduled reboot reboots the whole network, so it also works in
      // bridge mode (PRODUCT_MANAGEMENT#155).
      if (getIt.get<ServiceHelper>().isSupportScheduledReboot())
        AppSectionItemData(
          identifier: 'advanced-settings-schedules',
          title: loc(context).schedules,
          onTap: () => context.goNamed(RouteNamed.settingsSchedules),
        ),
      AppSectionItemData(
          identifier: 'advanced-settings-apps-gaming',
          title: loc(context).appsGaming,
          onTap: () => context.goNamed(RouteNamed.settingsAppsGaming),
          disabledOnBridge: true),
    ];
  }

  Widget _advancedSettingCard(int index) {
    final item = advancedSettings[index];
    final isBridge = ref.watch(dashboardHomeProvider).isBridgeMode;
    final disabled = item.disabledOnBridge && isBridge;
    return Opacity(
      opacity: disabled ? .3 : 1,
      child: AppSettingCard(
        identifier: item.identifier,
        title: item.title,
        trailing: const Icon(LinksysIcons.chevronRight),
        onTap: disabled ? null : item.onTap,
      ),
    );
  }
}
