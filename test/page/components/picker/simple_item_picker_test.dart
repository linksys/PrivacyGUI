import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/components/picker/simple_item_picker.dart';

import '../../../common/di.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';

// Nothing opens a SimpleItemPickerView today; a caller that does names it,
// and each item's identifier is keyed by the item's id, never its position or
// its translated title (constitution 11.3).
void main() {
  mockDependencyRegister();

  group('SimpleItemPickerView', () {
    test('keys each item by its id in kebab case', () {
      expect(
        {
          for (final id in ['DHCP', 'PPPoE', 'Static IP', 'Bridge_Mode'])
            id: Item(title: 'any', id: id).identifierKey,
        },
        {
          'DHCP': 'dhcp',
          'PPPoE': 'pppoe',
          'Static IP': 'static-ip',
          'Bridge_Mode': 'bridge-mode',
        },
      );
    });

    testWidgets('each item is {identifier}-item-{key}, a disabled one too',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(testableSingleRoute(
        locale: const Locale('en'),
        child: const SimpleItemPickerView(
          identifier: 'test-picker',
          args: {
            'items': [
              Item(title: 'Automatic', id: 'DHCP'),
              Item(title: 'Static', id: 'Static IP'),
            ],
            'disabled': ['Static IP'],
            'selected': 'DHCP',
          },
        ),
      ));
      await tester.pumpAndSettle();
      const ids = ['test-picker-item-dhcp', 'test-picker-item-static-ip'];
      final found = {for (final id in ids) id: identifierProblem(tester, id)};
      semantics.dispose();

      expect(found, {for (final id in ids) id: null});
    });
  });
}
