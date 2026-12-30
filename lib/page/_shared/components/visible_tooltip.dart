import 'package:flutter/widgets.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// [button], an icon button, named by [name] under a pointer and on a long
/// press.
///
/// ui_kit's AppIconButton keeps its `tooltip` for screen readers and draws
/// nothing (`app_icon_button.dart`, v3.10.9), so an icon-only button had no
/// visible name (Austin, 2026-12-30). Asked of the kit; this goes once it
/// draws its own. A disabled button is named too, its reason often being the
/// name.
///
/// The tap stays the button's, and the tooltip adds no second semantics label:
/// the button's own label and hint stay the one announcement.
Widget withVisibleTooltip(String name, Widget button) => AppTooltip(
      message: name,
      semanticLabel: '',
      enableTapToggle: false,
      child: button,
    );
