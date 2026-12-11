import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/constants/build_config.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/core/jnap/providers/polling_provider.dart';
import 'package:privacy_gui/core/jnap/providers/side_effect_provider.dart';
import 'package:privacy_gui/di.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/page/components/shortcuts/snack_bar.dart';
import 'package:privacy_gui/page/components/styled/consts.dart';
import 'package:privacy_gui/page/components/styled/menus/menu_consts.dart';
import 'package:privacy_gui/page/components/styled/menus/widgets/menu_holder.dart';
import 'package:privacy_gui/page/components/styled/status_label.dart';
import 'package:privacy_gui/page/components/styled/styled_page_view.dart';
import 'package:privacy_gui/page/dashboard/_dashboard.dart';
import 'package:privacy_gui/page/health_check/providers/speed_test_display.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_provider.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_state.dart';
import 'package:privacy_gui/page/instant_safety/providers/_providers.dart';
import 'package:privacy_gui/page/instant_topology/providers/instant_topology_provider.dart';
import 'package:privacy_gui/providers/connectivity/connectivity_info.dart';
import 'package:privacy_gui/providers/connectivity/connectivity_provider.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/router_provider.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacygui_widgets/widgets/card/card.dart';
import 'package:privacygui_widgets/widgets/container/responsive_layout.dart';
import 'package:privacygui_widgets/widgets/gap/const/spacing.dart';
import 'package:privacygui_widgets/widgets/label/status_label.dart';

import 'package:privacygui_widgets/widgets/panel/general_section.dart';

class DashboardMenuView extends ConsumerStatefulWidget {
  const DashboardMenuView({Key? key}) : super(key: key);

  @override
  ConsumerState<DashboardMenuView> createState() => _DashboardMenuViewState();
}

class _DashboardMenuViewState extends ConsumerState<DashboardMenuView> {
  @override
  void initState() {
    super.initState();
    ref.read(menuController).setTo(NaviType.menu);
  }

  @override
  Widget build(BuildContext context) {
    return StyledAppPageView(
      scrollable: true,
      backState: StyledBackState.none,
      title: loc(context).menu,
      menu: PageMenu(title: loc(context).myNetwork, items: [
        PageMenuItem(
            label: loc(context).restartNetwork,
            icon: LinksysIcons.restartAlt,
            identifier: 'menu-restart-network',
            isWrite: true,
            onTap: () {
              _restartNetwork();
            }),
        PageMenuItem(
            label: loc(context).menuSetupANewProduct,
            icon: LinksysIcons.add,
            identifier: 'menu-setup-new-product',
            onTap: () {
              context.pushNamed(RouteNamed.addNodes);
            })
      ]),
      child: (context, constraints) => Column(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildMenuGridView(createMenuItems()),
          const AppGap.large2(),
        ],
      ),
    );
  }

  Widget _buildMenuGridView(List<AppSectionItemData> items) {
    // The grid takes its real height, and the page scrolls. The old fixed
    // height did not count the spacing between rows.
    return Scrollbar(
      thickness: 0,
      child: GridView.builder(
        controller: Scrollable.maybeOf(context)?.widget.controller,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: ResponsiveLayout.isOverMedimumLayout(context) ? 3 : 1,
          mainAxisSpacing: ResponsiveLayout.isOverMedimumLayout(context)
              ? Spacing.medium
              : Spacing.small2,
          crossAxisSpacing: ResponsiveLayout.columnPadding(context),
          childAspectRatio: (205 / 152),
          mainAxisExtent:
              ResponsiveLayout.isOverMedimumLayout(context) ? 152 : 112,
        ),
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        itemCount: items.length,
        itemBuilder: (context, index) {
          return _buildDeviceGridCell(items[index]);
        },
      ),
    );
  }

  Widget _buildDeviceGridCell(AppSectionItemData item) {
    final isBridge =
        ref.watch(dashboardHomeProvider).isBridgeMode && item.disabledOnBridge;
    return Opacity(
      opacity: isBridge ? .3 : 1,
      child: AbsorbPointer(
        absorbing: isBridge,
        child: AppMenuCard(
          iconData: item.iconData,
          title: item.title,
          description: item.description,
          status: item.status,
          isBeta: item.isBeta,
          identifier: item.identifier,
          onTap: item.onTap,
        ),
      ),
    );
  }

  List<AppSectionItemData> createMenuItems() {
    final safetyState = ref.watch(instantSafetyProvider);
    final privacyState = ref.watch(instantPrivacyProvider);
    // External Speed test check
    final routerType = ref.watch(connectivityProvider
        .select((value) => value.connectivityInfo.routerType));
    final isBehindRouter = routerType == RouterType.behindManaged ||
        BuildConfig.forceCommandType == ForceCommand.local;
    final isSupportHealthCheck =
        ref.watch(dashboardHomeProvider).isHealthCheckSupported;
    final isSupportVPN = getIt.get<ServiceHelper>().isSupportVPN();
    final showSpeedTest = isDisplaySpeedTest(ref);

    return [
      AppSectionItemData(
          identifier: 'menu-incredible-wifi',
          title: loc(context).incredibleWiFi,
          description: loc(context).incredibleWiFiDesc,
          iconData: LinksysIcons.wifi,
          onTap: () {
            _navigateTo(RouteNamed.menuIncredibleWiFi);
          }),
      AppSectionItemData(
          identifier: 'menu-instant-admin',
          title: loc(context).instantAdmin,
          description: loc(context).instantAdminDesc,
          iconData: LinksysIcons.accountCircle,
          onTap: () {
            _navigateTo(RouteNamed.menuInstantAdmin);
          }),
      AppSectionItemData(
          identifier: 'menu-instant-topology',
          title: loc(context).instantTopology,
          description: loc(context).instantTopologyDesc,
          iconData: LinksysIcons.router,
          onTap: () {
            _navigateTo(RouteNamed.menuInstantTopology);
          }),
      AppSectionItemData(
          identifier: 'menu-instant-safety',
          title: loc(context).instantSafety,
          description: loc(context).instantSafetyDesc,
          iconData: LinksysIcons.encrypted,
          disabledOnBridge: true,
          status: safetyState.safeBrowsingType == InstantSafetyType.off,
          onTap: () {
            _navigateTo(RouteNamed.menuInstantSafety);
          }),
      AppSectionItemData(
          identifier: 'menu-instant-privacy',
          title: loc(context).instantPrivacy,
          description: loc(context).instantPrivacyDesc,
          iconData: LinksysIcons.smartLock,
          status: privacyState.status.mode != MacFilterMode.allow,
          isBeta: true,
          onTap: () {
            _navigateTo(RouteNamed.menuInstantPrivacy);
          }),
      AppSectionItemData(
          identifier: 'menu-instant-devices',
          title: loc(context).instantDevices,
          description: loc(context).instantDevicesDesc,
          iconData: LinksysIcons.devices,
          onTap: () {
            _navigateTo(RouteNamed.menuInstantDevices);
          }),
      AppSectionItemData(
          identifier: 'menu-advanced-settings',
          title: loc(context).advancedSettings,
          iconData: LinksysIcons.settings,
          onTap: () {
            _navigateTo(RouteNamed.menuAdvancedSettings);
          }),
      AppSectionItemData(
          identifier: 'menu-instant-verify',
          title: loc(context).instantVerify,
          description: loc(context).instantVerifyDesc,
          iconData: LinksysIcons.technician,
          onTap: () {
            _navigateTo(RouteNamed.menuInstantVerify);
          }),
      if (BuildConfig.enableInstantTest)
        AppSectionItemData(
            identifier: 'dashboard-menu-instant-test',
            title: loc(context).instantTest,
            description: loc(context).instantTestDesc,
            // 'troubleshoot' — distinct from the speed-test cards' networkCheck,
            // and fits the "fix common problems" purpose.
            iconData: LinksysIcons.troubleshoot,
            // Instant Test ships as a beta (linksys/linksys-ai-msdm#747).
            isBeta: true,
            onTap: () {
              _navigateTo(RouteNamed.menuInstantTest);
            }),
      if (isSupportVPN)
        AppSectionItemData(
            identifier: 'menu-vpn',
            title: loc(context).vpn,
            description: loc(context).vpnDesc,
            iconData: LinksysIcons.smartLock,
            onTap: () {
              _navigateTo(RouteNamed.settingsVPN);
            }),
      if (showSpeedTest) ...[
        if (!isSupportHealthCheck && isBehindRouter)
          AppSectionItemData(
              identifier: 'menu-external-speed-test',
              title: loc(context).externalSpeedText,
              description: loc(context).speedTestInternetToDeviceDesc,
              iconData: LinksysIcons.networkCheck,
              onTap: () {
                _navigateTo(RouteNamed.speedTestExternal);
              }),
        if (isSupportHealthCheck)
          AppSectionItemData(
              identifier: 'menu-speed-test',
              title: loc(context).speedTest,
              description: loc(context).speedTestInternetToRouterDesc,
              iconData: LinksysIcons.networkCheck,
              onTap: () {
                _navigateTo(RouteNamed.dashboardSpeedTest);
              }),
      ],
    ];
  }

  void _navigateTo(String name) {
    if (kIsWeb) {
      if (shellNavigatorKey.currentContext!.canPop()) {
        shellNavigatorKey.currentContext!.pushReplacementNamed(name);
      } else {
        shellNavigatorKey.currentContext!.pushNamed(name);
      }
    } else {
      shellNavigatorKey.currentContext!.pushNamed(name);
    }
  }

  void _restartNetwork() {
    if (ResponsiveLayout.isMobileLayout(context)) {
      context.pop();
    }
    showMessageAppDialog(
      context,
      dismissible: true,
      title: loc(context).alertExclamation,
      message: loc(context).menuRestartNetworkMessage,
      actions: [
        AppFilledButton(
          loc(context).ok,
          identifier: 'menu-restart-network-ok',
          onTap: () {
            context.pop();

            final reboot = Future.sync(
                    () => ref.read(pollingProvider.notifier).stopPolling())
                .then(
                    (_) => ref.read(instantTopologyProvider.notifier).reboot());
            doSomethingWithSpinner(context, reboot, messages: [
              '${loc(context).restarting}.',
              '${loc(context).restarting}..',
              '${loc(context).restarting}...'
            ]).then((value) {
              ref.read(pollingProvider.notifier).startPolling();
              showSuccessSnackBar(context, loc(context).successExclamation);
            }).catchError((error) {
              showRouterNotFoundAlert(context, ref);
            }, test: (error) => error is JNAPSideEffectError);
          },
        ),
        AppOutlinedButton(
          loc(context).cancel,
          identifier: 'menu-restart-network-cancel',
          onTap: () {
            context.pop();
          },
        )
      ],
    );
  }
}

class AppMenuCard extends StatelessWidget {
  const AppMenuCard({
    super.key,
    this.iconData,
    this.title,
    this.description,
    this.onTap,
    this.color,
    this.borderColor,
    this.status,
    this.isBeta = false,
    this.identifier,
  });

  final IconData? iconData;
  final String? title;
  final String? description;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final bool? status;
  final bool isBeta;
  final String? identifier;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      color: color,
      borderColor: borderColor,
      explicitChildNodes: false,
      identifier: identifier,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              FittedBox(
                fit: BoxFit.fill,
                child: Icon(
                  iconData,
                  size: 24,
                ),
              ),
              if (status != null)
                AppStatusLabel(
                  isOff: status!,
                )
            ],
          ),
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(top: Spacing.small2),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.start,
                spacing: Spacing.small2,
                children: [
                  AppText.titleSmall(
                    title ?? '',
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (isBeta) ...[
                    betaLabel(),
                  ],
                ],
              ),
            ),
          if (description != null)
            Padding(
              padding: const EdgeInsets.only(top: Spacing.small1),
              child: AppText.bodySmall(
                description ?? '',
                overflow: TextOverflow.ellipsis,
                maxLines: ResponsiveLayout.isOverMedimumLayout(context) ? 3 : 1,
                color:
                    Theme.of(context).colorScheme.onBackground.withOpacity(0.5),
              ),
            ),
        ],
      ),
    );
  }
}
