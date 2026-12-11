import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/components/shared_widgets.dart';

import '../../common/di.dart';
import '../../common/testable_router.dart';
import '../../constitution/semantics_identifier.dart';

// The node pages, the dashboard and Instant-Verify show a node's firmware
// status, and pass it nothing: it names itself (issue #1937, Rules). An E2E
// test opens the update from it (constitution 11.2).
void main() {
  mockDependencyRegister();

  late int taps;

  Future<void> pumpStatus(WidgetTester tester, bool hasNewFirmware) async {
    taps = 0;
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      child: Builder(
        builder: (context) => Center(
          child: SharedWidgets.nodeFirmwareStatusWidget(
              context, hasNewFirmware, () => taps++),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  group('nodeFirmwareStatusWidget', () {
    testWidgets('page-firmware-status opens an available update',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpStatus(tester, true);
      final problem = identifierProblem(tester, 'page-firmware-status');
      await tester.tap(find.bySemanticsIdentifier('page-firmware-status'));
      semantics.dispose();

      expect(problem, isNull);
      expect(taps, 1);
    });

    // An identifier does not change with state (constitution 11.3).
    testWidgets('is page-firmware-status when up to date too', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpStatus(tester, false);
      final problem = identifierProblem(tester, 'page-firmware-status');
      await tester.tap(find.bySemanticsIdentifier('page-firmware-status'));
      semantics.dispose();

      expect(problem, isNull);
      expect(taps, 0, reason: 'there is nothing to update');
    });
  });
}
