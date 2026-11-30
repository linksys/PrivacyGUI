import 'package:flutter/material.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/widgets/gap/const/spacing.dart';
import 'package:privacygui_widgets/widgets/card/list_card.dart';
import 'package:privacygui_widgets/widgets/text/app_text.dart';

class AddRuleCard extends StatelessWidget {
  final VoidCallback? onTap;

  /// The card's identifier (constitution 11.3), such as `pf-trigger-add`. The
  /// caller names it, as the card adds a rule of the caller's feature.
  final String? identifier;
  const AddRuleCard({
    super.key,
    this.onTap,
    this.identifier,
  });

  @override
  Widget build(BuildContext context) {
    return AppListCard(
      padding: const EdgeInsets.all(Spacing.large2),
      title: AppText.labelLarge(
        loc(context).addRule,
      ),
      trailing: const Icon(LinksysIcons.add),
      identifier: identifier,
      onTap: onTap,
    );
  }
}
