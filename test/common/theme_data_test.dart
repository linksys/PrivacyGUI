import 'package:flutter_test/flutter_test.dart';

import 'theme_data.dart';

void main() {
  testWidgets('the first test loads the fonts', (tester) async {
    await loadTestFonts();

    expect(fontLoadCount, 1);
  });

  testWidgets(
    'a later test is not held up by the first one, and loads nothing again',
    (tester) async {
      await loadTestFonts();

      // Loading again on every test is the leak that killed a 2,300-test run.
      expect(fontLoadCount, 1);
    },
    timeout: const Timeout(Duration(seconds: 10)),
  );
}
