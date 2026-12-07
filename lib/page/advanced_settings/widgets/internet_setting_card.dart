import 'package:flutter/material.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/widgets/card/setting_card.dart';

class InternetSettingCard extends StatelessWidget {
  final String title;
  final String? description;
  final Widget? trailing;
  final bool showBorder;
  final EdgeInsets? padding;
  final VoidCallback? onTap;
  final EdgeInsets? margin;

  /// The card's identifier (constitution 11.3). The caller names it, as the
  /// card opens a setting of the caller's page.
  final String? identifier;

  const InternetSettingCard({
    Key? key,
    required this.title,
    this.description,
    this.trailing,
    this.showBorder = true,
    this.padding,
    this.onTap,
    this.margin,
    this.identifier,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AppSettingCard(
      title: title,
      description: description,
      showBorder: showBorder,
      padding: padding,
      trailing: trailing ?? const Icon(LinksysIcons.chevronRight),
      identifier: identifier,
      onTap: onTap,
      margin: margin,
    );
  }
}
