import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/utils/device_image_helper.dart';
import 'package:privacy_gui/core/utils/icon_rules.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_device_image.dart';
import 'package:ui_kit_library/ui_kit.dart';

void main() {
  final xlDefault = Assets.images.devicesXl.routerMx6200.provider();
  final standardDefault = DeviceImageHelper.getRouterImage('', xl: false);

  group('the motion', () {
    test('a model the helper has no picture of shows the XL default router',
        () {
      for (final model in ['M60DU-EU', 'M62', 'M62-US', 'SPNM60', '']) {
        expect(addNodesRouterArt(modelNumber: model).motion, xlDefault,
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
      expect(addNodesRouterArt(modelNumber: model).motion, helpers);
    });
  });

  group('a row (#2120)', () {
    test('shows the standard image, the size a row is framed for', () {
      const model = 'MR7350';
      expect(
          addNodesRouterArt(modelNumber: model).row,
          DeviceImageHelper.getRouterImage(
              routerIconTestByModel(modelNumber: model),
              xl: false));
    });

    test('shows the same image before its model arrives as after, for an M6x',
        () {
      // So the row does not change size when the model arrives: only its
      // colour does.
      for (final model in ['M60', 'M61', 'M62-US', 'SPNM62']) {
        expect(addNodesRouterArt(modelNumber: model).row,
            addNodesRouterArt(modelNumber: '').row,
            reason: model);
      }
      expect(addNodesRouterArt(modelNumber: '').row, standardDefault);
    });
  });

  test("every model draws its light and body by the MX6200's measures today",
      () {
    for (final model in ['', 'M62', 'MR7350']) {
      final art = addNodesRouterArt(modelNumber: model);
      expect(art.ledX, AddNodesRouterArt.mx6200LedX, reason: model);
      expect(art.ledY, AddNodesRouterArt.mx6200LedY, reason: model);
      expect(art.bodyWidthFraction, AddNodesRouterArt.mx6200BodyWidthFraction,
          reason: model);
    }
  });

  test('the unknown-model filter turns any colour a darker grey', () {
    // Each output channel is the same weighted sum of the input's, so the
    // result is grey; the weights add up to the brightness kept.
    final m = _matrixOf(AddNodesRouterArt.unknownModelFilter);
    final red = m.sublist(0, 5);
    expect(m.sublist(5, 10), red);
    expect(m.sublist(10, 15), red);
    expect(red[0] + red[1] + red[2], closeTo(0.55, 1e-9),
        reason: 'white becomes 55% grey');
    expect(red[3], 0, reason: 'alpha does not tint it');
    expect(red[4], 0, reason: 'no offset: black stays black');
    expect(m.sublist(15), [0, 0, 0, 1, 0], reason: 'alpha is kept');
  });
}

/// The 4×5 matrix a `ColorFilter.matrix` was built with, read back from its
/// description, which is the only way the engine type exposes it.
List<double> _matrixOf(ColorFilter filter) {
  final text = filter.toString();
  final inside = text.substring(text.indexOf('[') + 1, text.lastIndexOf(']'));
  return [for (final n in inside.split(',')) double.parse(n.trim())];
}
