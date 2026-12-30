import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/components/styled/general_settings_widget/general_settings_widget.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/apps/providers/apps_capability_provider.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_protection_section.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/menu/views/usp_menu_items.dart';
import 'package:privacy_gui/page/models/app_section_item_data.dart';
import 'package:privacy_gui/page/wifi_settings/views/usp_wifi_settings_view.dart';
import 'package:privacy_gui/providers/auth/_auth.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/navigation_extensions.dart';
import 'package:privacy_gui/util/app_utils.dart';
import 'package:privacy_gui/util/debug_mixin.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The drawer's width: the account menu's 280 and the side sheet's padding.
const kLiveDrawerWidth = 320.0;

/// What Live's drawer runs from Live rather than from itself, because it
/// closes first and each of these goes on after it: Instant Privacy's
/// confirmation, and Add nodes' check for a cleanup or an update, which asks
/// before it opens anything. Null [addNodes] where the router does not onboard.
typedef LiveDrawerHandlers = ({
  void Function(bool on, MacFilterData filter) setInstantPrivacy,
  VoidCallback? addNodes,
});

/// Opens Live's drawer from the left (#2202): over the map, with a scrim, at
/// every width. A tap outside it or Escape closes it.
///
/// A route of its own, ui_kit's [AppSideSheet] in its overlay mode, which
/// closes its route when its scrim is tapped; the route closes on Escape.
Future<void> openLiveDrawer(
  BuildContext context, {
  required LiveDrawerHandlers handlers,
}) =>
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      // The side sheet draws its own scrim, and slides itself in.
      barrierColor: Colors.transparent,
      transitionDuration: Duration.zero,
      pageBuilder: (_, __, ___) => AppSideSheet(
        position: SideSheetPosition.left,
        width: kLiveDrawerWidth,
        child: LiveDrawer(handlers: handlers),
      ),
    );

/// The button on the map's top row that opens the drawer, left of the title.
class LiveDrawerButton extends StatelessWidget {
  const LiveDrawerButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppIconButton(
        icon: const Icon(Icons.menu),
        identifier: 'dashboard-live-drawer-open',
        tooltip: loc(context).menu,
        styleVariant: ButtonStyleVariant.text,
        onTap: onTap,
      );
}

/// The global functions, which the app's shell held and Live draws without
/// (#2202), top to bottom: the protection in force, the Menu page's items,
/// Support and Apps, and the account menu.
///
/// The Menu page's items come from the list the Menu page builds
/// ([uspMenuItems]), so the two cannot differ. Each closes the drawer, then
/// opens its page.
class LiveDrawer extends ConsumerWidget {
  const LiveDrawer({super.key, required this.handlers});

  final LiveDrawerHandlers handlers;

  /// Closes the drawer, then runs [then]. A page opened from here is opened
  /// from this context, which is still mounted until the route has gone.
  void _close(BuildContext context, [VoidCallback? then]) {
    Navigator.of(context).pop();
    then?.call();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = loc(context);
    final hasFilter = ref
        .watch(deviceCapabilitiesProvider)
        .has(DeviceCapability.wifiMacFilter);
    // The session's filter, the one copy every surface reads (2026-12-29).
    final filter =
        hasFilter ? ref.watch(macFilterDataProvider).valueOrNull : null;
    final showApps =
        ref.watch(authProvider.select((v) => v.value?.isLoggedIn ?? false)) &&
            (ref.watch(appsCapabilityProvider).valueOrNull ?? false);
    final addNodes = handlers.addNodes;

    return Material(
      type: MaterialType.transparency,
      child: Semantics(
        identifier: 'dashboard-live-drawer',
        explicitChildNodes: true,
        child: SafeArea(
          right: false,
          // Built whole rather than as it scrolls into view: a short list,
          // and every row is in the tree for a reader or a test to find.
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.lg, end: AppSpacing.sm),
                  child: Row(
                    children: [
                      const Expanded(child: _DrawerTitle()),
                      AppIconButton(
                        icon: const Icon(Icons.close),
                        identifier: 'dashboard-live-drawer-close',
                        tooltip: l.close,
                        styleVariant: ButtonStyleVariant.text,
                        onTap: () => _close(context),
                      ),
                    ],
                  ),
                ),
                if (hasFilter) ...[
                  AppGap.md(),
                  LiveProtectionSection(
                    filter: filter,
                    onInstantPrivacy: filter == null
                        ? null
                        : (on) => _close(context,
                            () => handlers.setInstantPrivacy(on, filter)),
                    onOpenMacFilter: () => _close(
                        context,
                        () => context.pushNamed(RouteNamed.uspWifiSettings,
                                queryParameters: {
                                  'tab': '${UspWifiSettingsView.macFilterTab}'
                                })),
                    onOpenInstantPrivacy: () => _close(context,
                        () => context.pushNamed(RouteNamed.uspInstantPrivacy)),
                  ),
                ],
                const _Divider(),
                for (final item in uspMenuItems(context, ref))
                  _MenuRow(
                      item: item, onTap: () => _close(context, item.onTap)),
                if (addNodes != null)
                  AppListTile(
                    identifier: 'dashboard-live-drawer-add-nodes',
                    leading: const Icon(Icons.add_circle_outline),
                    title: AppText.bodyMedium(l.addNodes, maxLines: 3),
                    onTap: () => _close(context, addNodes),
                  ),
                const _Divider(),
                AppListTile(
                  identifier: 'dashboard-live-drawer-support',
                  leading: Icon(AppFontIcons.help),
                  title: AppText.bodyMedium(l.support, maxLines: 3),
                  onTap: () => _close(
                      context, () => context.goNamed(RouteNamed.uspSupport)),
                ),
                if (showApps)
                  AppListTile(
                    identifier: 'dashboard-live-drawer-apps',
                    leading: const Icon(Icons.apps),
                    title: AppText.bodyMedium(l.apps, maxLines: 3),
                    onTap: () => _close(
                        context,
                        () =>
                            context.pushNamedIfNotCurrent(RouteNamed.uspApps)),
                  ),
                const _Divider(),
                // The account menu, as the top bar's button opens it. Its
                // pickers open over the drawer, which stays.
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                  child: GeneralSettingsItems(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One of the Menu page's items: its icon, its name, and its badges.
class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.item, required this.onTap});

  final AppSectionItemData item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppListTile(
        identifier: 'dashboard-live-drawer-${item.identifier}',
        leading: item.iconData == null ? null : Icon(item.iconData),
        title: AppText.bodyMedium(item.title, maxLines: 3),
        trailing: item.badges.isEmpty
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, badge) in item.badges.indexed) ...[
                    if (i > 0) AppGap.xs(),
                    AppBadge(
                      label: badge.label,
                      color: badge.colorIn(context),
                      textColor: badge.textColor,
                    ),
                  ],
                ],
              ),
        onTap: onTap,
      );
}

/// The drawer's title, which takes the top bar's way to the app's log: six
/// taps in a row export it, as they did on the bar's title.
class _DrawerTitle extends StatefulWidget {
  const _DrawerTitle();

  @override
  State<_DrawerTitle> createState() => _DrawerTitleState();
}

class _DrawerTitleState extends State<_DrawerTitle> with DebugObserver {
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () {
          if (increase()) Utils.exportLogFile(context);
        },
        child: AppText.titleLarge(loc(context).appTitle),
      );
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: AppDivider(),
      );
}
