import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/components/ui_kit_page_view.dart';
import 'package:privacy_gui/components/styled/menus/widgets/app_menu_card.dart';
import 'package:privacy_gui/page/add_nodes/views/add_nodes_entry.dart';
import 'package:privacy_gui/page/models/app_section_item_data.dart';
import 'package:privacy_gui/page/menu/views/usp_menu_items.dart';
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
        final items = uspMenuItems(context, ref);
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
