import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/session/providers/session_provider.dart';
import 'package:privacy_gui/core/utils/device_image_helper.dart';
import 'package:privacy_gui/core/utils/icon_rules.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// A router as the add-nodes screens draw it (#2120): its image at the two
/// sizes they use, and where the motion draws on that image.
///
/// The geometry belongs to the image, not to the motion: the light sits where
/// the image has its light, and the link stops where the image's body ends.
/// So it lives here, beside the choice of image, and new art for a model
/// brings its own numbers with it.
@immutable
class AddNodesRouterArt {
  const AddNodesRouterArt({
    required this.motion,
    required this.row,
    this.ledX = mx6200LedX,
    this.ledY = mx6200LedY,
    this.bodyWidthFraction = mx6200BodyWidthFraction,
    this.badgeY = mx6200BadgeY,
  });

  /// The image the motion draws at 110 px: the XL one where the model has
  /// one, framed for that size with wide margins round a narrow body, and the
  /// standard one where it has only that.
  final ImageProvider motion;

  /// The standard image, for a row, which draws it at 48 px. The standard
  /// images are framed tighter, so the body is not lost in its margins.
  final ImageProvider row;

  /// Where the light sits on [motion], as fractions of its square box.
  final double ledX;
  final double ledY;

  /// The body's width on [motion], as a fraction of the box's: where the link
  /// stops short of it and where the check sits beside it.
  final double bodyWidthFraction;

  /// How far down [motion]'s box the body's top right corner is, as a
  /// fraction of the box: where the check sits.
  final double badgeY;

  /// Measured on the MX6200 XL image (`devices_xl/router-mx6200.png`), the one
  /// every model without a picture of its own shows — the M60, M61, M62 and
  /// SPNM6x among them. On another model's image they are approximate.
  static const mx6200LedX = 0.59;
  static const mx6200LedY = 0.2;

  /// The body is about 38% of the box's width: 110 of 288 px.
  static const mx6200BodyWidthFraction = 0.38;
  static const mx6200BadgeY = 0.06;

  /// A row's image while its node's model is not known (#2120): grey, and
  /// about 55% as bright, so it reads grey in either theme. A white router
  /// only turns grey when it is darkened too: desaturated alone it stays
  /// white, and made translucent instead it washes out on a light page.
  static const unknownModelFilter = ColorFilter.matrix([
    _greyR, _greyG, _greyB, 0, 0, //
    _greyR, _greyG, _greyB, 0, 0, //
    _greyR, _greyG, _greyB, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  /// Each channel's share of the grey: its luminance weight (Rec. 709),
  /// darkened to [_greyBrightness].
  static const _greyR = 0.2126 * _greyBrightness;
  static const _greyG = 0.7152 * _greyBrightness;
  static const _greyB = 0.0722 * _greyBrightness;
  static const _greyBrightness = 0.55;

  @override
  bool operator ==(Object other) =>
      other is AddNodesRouterArt &&
      other.motion == motion &&
      other.row == row &&
      other.ledX == ledX &&
      other.ledY == ledY &&
      other.bodyWidthFraction == bodyWidthFraction &&
      other.badgeY == badgeY;

  @override
  int get hashCode =>
      Object.hash(motion, row, ledX, ledY, bodyWidthFraction, badgeY);
}

/// The controller's art, by the model the session read on login.
AddNodesRouterArt watchAddNodesControllerArt(WidgetRef ref) {
  final info = ref.watch(sessionProvider.select((s) => s.deviceInfo));
  return addNodesRouterArt(
    modelNumber: info?.modelNumber ?? '',
    hardwareVersion: info?.hardwareVersion,
  );
}

/// [modelNumber]'s art: the app's router image for it, as every other page
/// picks one (`routerIconTestByModel`), at both sizes.
///
/// A model the app has no picture of — the M60, M61, M62 and SPNM6x among
/// them — and no model at all draw the MX6200, which is the M60's image until
/// those models have art of their own. `DeviceImageHelper.getRouterImage`
/// falls back to the standard MX6200 at either size; the motion takes the XL
/// one instead, which its geometry is measured on.
///
/// A model the mapping does not know yet can match another model's picture
/// (an `M63` matches the LN12's): it shows that one until the mapping learns
/// it.
AddNodesRouterArt addNodesRouterArt({
  required String modelNumber,
  String? hardwareVersion,
}) {
  final icon = routerIconTestByModel(
    modelNumber: modelNumber,
    hardwareVersion: hardwareVersion,
  );
  final motion = DeviceImageHelper.getRouterImage(icon);
  return AddNodesRouterArt(
    motion: motion == _helperFallback
        ? Assets.images.devicesXl.routerMx6200.provider()
        : motion,
    row: DeviceImageHelper.getRouterImage(icon, xl: false),
  );
}

/// What the helper returns for a model it has no picture of.
final _helperFallback = DeviceImageHelper.getRouterImage('');
