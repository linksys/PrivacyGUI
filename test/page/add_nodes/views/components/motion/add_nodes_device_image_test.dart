import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/utils/device_image_helper.dart';
import 'package:privacy_gui/core/utils/icon_rules.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_device_image.dart';
import 'package:ui_kit_library/ui_kit.dart';

void main() {
  final xlDefault = Assets.images.devicesXl.routerMx6200.provider();

  test('a model the helper has no picture of shows the XL default router', () {
    for (final model in ['M60DU-EU', 'M62', 'SPNM60', '']) {
      expect(addNodesDeviceImage(modelNumber: model), xlDefault,
          reason: model.isEmpty ? 'no model' : model);
    }
  });

  test('it is the helper that falls back to the standard one', () {
    // The premise of the override: were this the XL image, it would be moot.
    expect(DeviceImageHelper.getRouterImage(''), isNot(xlDefault));
  });

  test("a model with a picture of its own shows the helper's", () {
    const model = 'MR7350';
    final helpers = DeviceImageHelper.getRouterImage(
        routerIconTestByModel(modelNumber: model));
    expect(helpers, isNot(DeviceImageHelper.getRouterImage('')),
        reason: '$model has a picture of its own');
    expect(addNodesDeviceImage(modelNumber: model), helpers);
  });
}
