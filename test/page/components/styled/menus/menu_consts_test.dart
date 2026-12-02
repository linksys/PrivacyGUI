import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/components/styled/menus/menu_consts.dart';

/// Lower-case words and digits joined by single hyphens (constitution 11.3).
final _kebabCase = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

// The top and bottom navigation build each item's identifier, nav-{key}, on
// this key (constitution 11.3): the type's name, never its translated label.
void main() {
  group('NaviType.identifierKey', () {
    test('is the type\'s name', () {
      expect(
        {for (final type in NaviType.values) type: type.identifierKey},
        {
          NaviType.home: 'home',
          NaviType.menu: 'menu',
          NaviType.support: 'support',
        },
      );
    });

    test('is kebab case and different for every type', () {
      final keys = NaviType.values.map((type) => type.identifierKey).toList();

      expect(keys, everyElement(matches(_kebabCase)));
      expect(keys.toSet(), hasLength(keys.length));
    });
  });
}
