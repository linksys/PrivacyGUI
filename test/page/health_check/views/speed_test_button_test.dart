import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/health_check/views/speed_test_button.dart';

import '../../../common/semantics_identifiers.dart';

// Nothing in lib/ builds TriLayerButton yet, so its caller names it
// (constitution 11.2, 11.3).
void main() {
  testWidgets('a test taps TriLayerButton by its caller\'s identifier',
      (tester) async {
    var taps = 0;
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: TriLayerButton(
              identifier: 'speed-test-start',
              onPressed: () => taps++,
              child: const SizedBox(),
            ),
          ),
        ),
      ),
    ));

    final found = identifierCounts(['speed-test-start']);
    await tester.tap(find.bySemanticsIdentifier('speed-test-start'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found, {'speed-test-start': 1});
    expect(taps, 1);
  });
}
