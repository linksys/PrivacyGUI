import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/session/providers/session_provider.dart';
import 'package:privacy_gui/core/utils/device_image_helper.dart';
import 'package:privacy_gui/core/utils/icon_rules.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The router image the add-nodes motion shows, for both routers in it: the
/// controller's, by the model the session read on login.
///
/// The node has no image of its own. A scan reports no model, and a session
/// learns one per node only part-way through onboarding — too late for the
/// scene, which shows one node for all of them — so it borrows the
/// controller's.
ImageProvider watchAddNodesDeviceImage(WidgetRef ref) {
  final info = ref.watch(sessionProvider.select((s) => s.deviceInfo));
  return addNodesDeviceImage(
    modelNumber: info?.modelNumber ?? '',
    hardwareVersion: info?.hardwareVersion,
  );
}

/// [modelNumber]'s router image, for the add-nodes motion.
///
/// `DeviceImageHelper.getRouterImage`'s own, except for a model it has no
/// picture of — the M60, M61, M62 and SPNM6x among them, and no model at all.
/// The helper falls back to the standard MX6200 image, 71 px and framed for a
/// list row; the motion draws at 110 px, and the light it draws on the router
/// is placed on the XL one (`AddNodesJoinSceneSpec.ledX`), so that is the
/// fallback here.
ImageProvider addNodesDeviceImage({
  required String modelNumber,
  String? hardwareVersion,
}) {
  final image = DeviceImageHelper.getRouterImage(routerIconTestByModel(
    modelNumber: modelNumber,
    hardwareVersion: hardwareVersion,
  ));
  return image == _helperFallback
      ? Assets.images.devicesXl.routerMx6200.provider()
      : image;
}

/// What the helper returns for a model it has no picture of.
final _helperFallback = DeviceImageHelper.getRouterImage('');
