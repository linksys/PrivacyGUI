import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/auto_ipoe/providers/auto_ipoe_state.dart';
import 'package:privacy_gui/page/auto_ipoe/views/auto_ipoe_optional_pane.dart';

import '../../../common/testable_widget.dart';
import '../../../constitution/semantics_identifier.dart';

// E2E tests open the IPoE log by this (constitution 11.2, 11.3). The button's
// own semantics are replaced by a node that says what it shows, so the
// identifier has to be on that node for the web engine to write it.
void main() {
  for (final compact in [false, true]) {
    testWidgets(
        'a test opens the log by its identifier${compact ? ' in PnP' : ''}',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        testableWidget(
          locale: const Locale('en'),
          // The pages that show the pane scroll, and the open log is taller
          // than the test window.
          child: SingleChildScrollView(
            child: AutoIPoEOptionalPane(
              compactProgress: compact,
              state: const AutoIPoEState.init(),
              shouldTrackRuntime: false,
              awaitingCompletion: true,
              onContinueChecking: () {},
              onRetry: () {},
              onEditSettings: () {},
              onAwaitingCompletionChanged: (_) {},
            ),
          ),
        ),
      );

      final problem = identifierProblem(tester, 'auto-ipoe-log-toggle');
      await tester.tap(find.bySemanticsIdentifier('auto-ipoe-log-toggle'));
      await tester.pump();
      final log = find.byKey(const ValueKey('autoIpoeLogOutput'));
      final stillThere = identifierProblem(tester, 'auto-ipoe-log-toggle');
      semantics.dispose();

      expect(problem, isNull);
      expect(log, findsOneWidget);
      expect(stillThere, isNull);
    });
  }
}
