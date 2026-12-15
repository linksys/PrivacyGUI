import 'package:flutter/widgets.dart';
import 'package:privacy_gui/core/utils/extension.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';

enum MenuDisplay {
  none,
  top,
  bottom,
  ;
}

enum NaviType {
  home,
  menu,
  support,
  ;

  String resloveLabel(BuildContext context) => switch (this) {
        NaviType.home => loc(context).home,
        NaviType.menu => loc(context).menu,
        NaviType.support => loc(context).support,
      };
  IconData resolveIcon() => switch (this) {
        NaviType.home => LinksysIcons.home,
        NaviType.menu => LinksysIcons.menu,
        NaviType.support => LinksysIcons.help,
      };

  /// The key of the item's identifier, `nav-{key}`, in the top and bottom
  /// navigation (constitution 11.3): the type's name in kebab case, such as
  /// `home`. It never comes from [resloveLabel], which is translated.
  String get identifierKey => name.kebab();

  String resolvePath() => switch (this) {
        NaviType.home => RouteNamed.dashboardHome,
        NaviType.menu => RouteNamed.dashboardMenu,
        NaviType.support => RouteNamed.dashboardSupport,
      };
}
