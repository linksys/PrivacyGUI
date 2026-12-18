import 'package:flutter/material.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// [child] under a theme that turns on the topology's animation, for the
/// topology page, the dashboard topology card and the Live dashboard's map
/// (#2145). The page and the card each carried a private copy of it until
/// #2145 gave Live one too and the three became this one.
///
/// **The spacing multiplier the page and the card used to apply here is gone,
/// and it was measured out rather than tidied away.** It doubled (the page:
/// x2.2) `nodeSpacing` and `orbitRadius` to stop nodes crowding at the width the
/// grid gives the card (#1299) — a real fix while the layout divided whatever
/// had to be placed into a fixed circle. ui_kit 3.4.0 sizes every ring from the
/// discs going on it, so the pitch is already guaranteed: measured 51.5px at 5,
/// 12, 30 and 70 leaves, with x1.0, x2.0 and x2.2 all producing **the same
/// 51.5**. The multiplier buys no separation.
///
/// What it does buy is a bigger bounding box, and after fit-to-screen that is a
/// *loss*. Measured on the card's 700x392 content box at 30 leaves: x1.0 fits at
/// 0.564 and draws a 29.1px pitch, x2.0 hits the kit's 0.5 fit floor and draws
/// 25.9px. The discs shrink with it, 36.1px to 32.2px. So the spread made the
/// graph slightly *smaller* than leaving it alone — the opposite of what it was
/// added to do, because the crowding it compensated for no longer exists.
///
/// The animation flag is why this override still exists at all.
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
