import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/components/base_components/option_card.dart';

import '../../../common/di.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';

// Nothing builds an OptionCard today; a caller that does names it
// (constitution 11.2).
void main() {
  mockDependencyRegister();

  testWidgets('the card is its identifier, and tapping it presses',
      (tester) async {
    var presses = 0;
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      child: OptionCard(
        title: 'Title',
        description: 'Description',
        identifier: 'test-option',
        onPress: () => presses++,
      ),
    ));
    await tester.pumpAndSettle();
    // Its arrow image is not in assets/, so loading it fails; that is not what
    // is under test.
    tester.takeException();
    final problem = identifierProblem(tester, 'test-option');
    await tester.tap(find.bySemanticsIdentifier('test-option'));
    semantics.dispose();

    expect(problem, isNull);
    expect(presses, 1);
  });
}
