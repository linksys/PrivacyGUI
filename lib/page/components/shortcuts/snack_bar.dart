import 'package:flutter/material.dart';
import 'package:privacy_gui/route/router_provider.dart';
import 'package:privacy_gui/utils.dart';
import 'package:privacygui_widgets/theme/_theme.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacygui_widgets/widgets/container/responsive_layout.dart';
import 'package:privacygui_widgets/widgets/gap/const/spacing.dart';

showSuccessSnackBar(BuildContext context, String message) {
  showSimpleSnackBar(
    context,
    message,
    background: Theme.of(context).colorSchemeExt.secondaryGreen,
    textColor: Theme.of(context).colorSchemeExt.onSecondaryGreen,
    borderColor: Theme.of(context).colorSchemeExt.onSecondaryGreen,
  );
}

showFailedSnackBar(BuildContext context, String message) {
  showSimpleSnackBar(
    context,
    message,
    background: Theme.of(context).colorScheme.errorContainer,
    textColor: Theme.of(context).colorScheme.onErrorContainer,
    borderColor: Theme.of(context).colorScheme.onErrorContainer,
  );
}

showSimpleSnackBar(
  BuildContext context,
  String message, {
  Icon? icon,
  Color? borderColor,
  Color? textColor,
  Color? background,
}) {
  showSnackBar(
    context,
    background: background,
    content: Card(
      color: background ?? Theme.of(context).colorScheme.secondaryContainer,
      shape: RoundedRectangleBorder(
        side: BorderSide(
            color: borderColor ??
                Theme.of(context).colorScheme.onSecondaryContainer),
        borderRadius: CustomTheme.of(context).radius.asBorderRadius().small,
      ),
      child: Padding(
        padding: const EdgeInsets.all(Spacing.medium),
        child: Row(
          children: [
            if (icon != null) ...[
              icon,
              const AppGap.medium(),
            ],
            Flexible(
              child: AppText.bodySmall(
                message,
                color: textColor ??
                    Theme.of(context).colorScheme.onSecondaryContainer,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Exports the log, then shows the exported file's name in a snack bar, if
/// [context] is still mounted. The debug gestures of the top bar and the
/// app's shortcut call it.
Future<void> exportLogAndShowSnackBar(BuildContext context) async {
  final fileName = await Utils.exportLogFile(context);
  if (!context.mounted) return;
  showSnackBar(context, content: Text('Log exported - $fileName'));
}

showSnackBar(BuildContext context,
    {required Widget content, Color? background}) {
  final useWidth = shellNavigatorKey.currentContext == null;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: useWidth
          ? null
          : ResponsiveLayout.isMobileLayout(context)
              ? const EdgeInsets.only(
                  left: Spacing.large2,
                  right: Spacing.large2,
                  bottom: Spacing.large2)
              : EdgeInsets.only(
                  left: ResponsiveLayout.getContentWidth(context) * 0.6,
                  right: Spacing.large2,
                  bottom: Spacing.large2),
      width: !useWidth ? null : ResponsiveLayout.getContentWidth(context) * 0.6,
      content: content,
      backgroundColor: Colors.transparent,
      elevation: 0,
    ),
  );
}
