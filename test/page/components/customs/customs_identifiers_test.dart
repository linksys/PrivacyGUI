import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/components/customs/hidden_password_widget.dart';
import 'package:privacy_gui/page/components/customs/stateful_popup_menu_item.dart';

import '../../../common/di.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';

// Nothing builds these today; a caller that does names them, and they name
// their parts after it (constitution 11.2, 11.3).
void main() {
  mockDependencyRegister();

  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      child: Material(child: child),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('HiddenPasswordWidget: {identifier}-visibility shows it',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester,
        const HiddenPasswordWidget(password: 'secret', identifier: 'test-pw'));
    final problem = identifierProblem(tester, 'test-pw-visibility');
    await tester.tap(find.bySemanticsIdentifier('test-pw-visibility'));
    await tester.pumpAndSettle();
    final shown = find.text('secret').evaluate().length;
    semantics.dispose();

    expect(problem, isNull);
    expect(shown, 1);
  });

  testWidgets('StatefulPopupMenuItem: the item is its identifier',
      (tester) async {
    var taps = 0;
    final semantics = tester.ensureSemantics();
    await pump(
      tester,
      StatefulPopupMenuItem<void>(
        identifier: 'test-item',
        onTap: () => taps++,
        child: const Text('Item'),
      ),
    );
    final problem = identifierProblem(tester, 'test-item');
    await tester.tap(find.bySemanticsIdentifier('test-item'));
    semantics.dispose();

    expect(problem, isNull);
    expect(taps, 1);
  });
}
