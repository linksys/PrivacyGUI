import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/components/picker/day_picker_view.dart';

import '../../../common/di.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';

// Nothing builds a DayPickerView today; a caller that does names it, and each
// day's identifier is keyed by the day's id, never its position
// (constitution 11.3).
void main() {
  mockDependencyRegister();

  group('DayPickerView', () {
    test('keys each day by its id in lower case', () {
      expect(weeklyId.map(dayIdentifierKey).toList(),
          ['su', 'mo', 'tu', 'we', 'th', 'fr', 'sa']);
    });

    testWidgets('each day is {identifier}-{day}, and tapping one picks it',
        (tester) async {
      List<bool>? changed;
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(testableSingleRoute(
        locale: const Locale('en'),
        child: DayPickerView(
          identifier: 'test-days',
          onChanged: (days) => changed = days,
        ),
      ));
      await tester.pumpAndSettle();
      const ids = [
        'test-days-su',
        'test-days-mo',
        'test-days-tu',
        'test-days-we',
        'test-days-th',
        'test-days-fr',
        'test-days-sa',
      ];
      final found = {for (final id in ids) id: identifierProblem(tester, id)};
      await tester.tap(find.bySemanticsIdentifier('test-days-mo'));
      semantics.dispose();

      expect(found, {for (final id in ids) id: null});
      expect(changed, [false, true, false, false, false, false, false]);
    });
  });
}
