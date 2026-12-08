import 'package:flutter/painting.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// A node light's own colours, the same in either theme: the light is a part
/// of the product, not of the page.
///
/// From 1.x's node-light pictures (ui_kit's `node_light_*.svg`), so the dots
/// look like the lights 1.x's guide showed. Green, which those pictures lack,
/// is ui_kit's success green.
///
/// One set for the page: the light guide's dots (#2022) and the lights the
/// waiting scene draws on its routers, so a light the scene shows pulsing blue
/// is the blue the guide says to look for.
abstract final class AddNodesLightColors {
  static const off = Color(0xFF74777F);
  static const blue = Color(0xFF005BC1);
  static const white = Color(0xFFFFFFFF);
  static const yellow = Color(0xFFF9BD22);
  static const red = Color(0xFFBA1A1A);
  static const green = AppPalette.success;
}
