import 'package:flutter/material.dart';
import 'package:privacy_gui/di.dart';
import 'package:privacy_gui/page/components/styled/menus/menu_consts.dart';
import 'package:privacy_gui/page/dashboard/views/dashboard_shell_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';

class BottomNavigationMenu extends StatefulWidget {
  final List<NaviType> items;
  final void Function(int)? onItemClick;
  final NaviType? selected;
  const BottomNavigationMenu({
    super.key,
    required this.items,
    this.onItemClick,
    this.selected,
  });

  @override
  State<BottomNavigationMenu> createState() => _BottomNavigationMenuState();
}

class _BottomNavigationMenuState extends State<BottomNavigationMenu> {
  static const menuItemsMap = {
    NaviType.home: DashboardNaviItem(
        icon: LinksysIcons.home,
        type: NaviType.home,
        rootPath: RouteNamed.dashboardHome),
    NaviType.menu: DashboardNaviItem(
        icon: LinksysIcons.menu,
        type: NaviType.menu,
        rootPath: RouteNamed.dashboardMenu),
    NaviType.support: DashboardNaviItem(
        icon: LinksysIcons.help,
        type: NaviType.support,
        rootPath: RouteNamed.dashboardSupport),
  };
  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    final theme = getIt.get<ThemeData>(instanceName: 'darkThemeData');
    return Theme(
      data: theme.copyWith(),
      child: NavigationBar(
        selectedIndex: widget.items.indexOf(widget.selected ?? NaviType.home),
        destinations: widget.items
            .map((e) => menuItemsMap[e])
            .nonNulls
            .map((e) => _bottomSheetIconView(e))
            .toList(),
        onDestinationSelected: widget.onItemClick,
        indicatorColor: Theme.of(context).colorScheme.primary,
        elevation: 0,
      ),
    );
  }

  Widget _bottomSheetIconView(DashboardNaviItem item) {
    // The same identifier as the top navigation's item, so a test moves
    // between pages the same way in both layouts. A destination takes no
    // identifier, so it is on a node of its own (constitution 11.1.2).
    return Semantics(
      container: true,
      identifier: 'nav-${item.type.identifierKey}',
      child: NavigationDestination(
        icon: Icon(
          item.icon,
          semanticLabel: item.type.resloveLabel(context),
        ),
        selectedIcon: Icon(
          item.icon,
          color: Theme.of(context).colorScheme.onPrimary,
        ),
        label: item.type.resloveLabel(context),
      ),
    );
  }
}
