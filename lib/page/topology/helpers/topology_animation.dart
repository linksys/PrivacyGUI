import 'package:flutter/material.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// [child] under a theme that turns on the topology's animation.
///
/// The same override the topology page and the dashboard topology card each
/// apply privately (`_withTopologyAnimation`, where the reasons are written
/// down); the Live dashboard's map (#2145) is the first caller to share it.
Widget withTopologyAnimation(BuildContext context, Widget child) {
  final appTheme = Theme.of(context).extension<AppDesignTheme>();
  if (appTheme == null) return child;

  return Theme(
    data: Theme.of(context).copyWith(
      extensions: <ThemeExtension<dynamic>>[
        appTheme.copyWith(
          visualEffects:
              appTheme.visualEffects | AppThemeConfig.effectTopologyAnimation,
        ),
      ],
    ),
    child: child,
  );
}
