import 'package:flutter/material.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/widgets/gap/const/spacing.dart';
import 'package:privacygui_widgets/widgets/gap/gap.dart';
import 'package:privacygui_widgets/widgets/card/list_card.dart';
import 'package:privacygui_widgets/widgets/text/app_text.dart';

class RuleItemCard extends StatelessWidget {
  final String title;
  final bool isEnabled;
  final VoidCallback? onTap;

  /// The card's whole identifier (constitution 11.3), such as
  /// `pf-trigger-edit-6000-6010-7000-7010`. The caller names it, with the key
  /// of the rule the card shows.
  final String? identifier;
  const RuleItemCard(
      {super.key,
      required this.title,
      required this.isEnabled,
      this.onTap,
      this.identifier});

  @override
  Widget build(BuildContext context) {
    return AppListCard(
      padding: const EdgeInsets.all(Spacing.large2),
      title: AppText.labelLarge(title),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppText.bodyLarge(
            isEnabled ? loc(context).on : loc(context).off,
          ),
          const AppGap.medium(),
          const Icon(LinksysIcons.edit),
        ],
      ),
      identifier: identifier,
      onTap: onTap,
    );
  }
}
