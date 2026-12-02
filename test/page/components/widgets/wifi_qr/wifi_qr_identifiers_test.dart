import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/components/widgets/wifi_qr/wifi_qr_band.dart';
import 'package:privacy_gui/page/components/widgets/wifi_qr/wifi_qr_cards.dart';
import 'package:privacy_gui/page/components/widgets/wifi_qr/wifi_qr_warning_card.dart';
import 'package:privacy_gui/util/wifi_credential.dart';

import '../../../../common/di.dart';
import '../../../../common/testable_router.dart';
import '../../../../constitution/semantics_identifier.dart';

WiFiQRBand _band(String label, {SecurityType type = SecurityType.wpa}) =>
    WiFiQRBand(
      label: label,
      credential: WiFiCredential(ssid: 'Home', password: 'secret', type: type),
    );

// The end of setup and a WiFi Settings save show these cards, and pass them
// nothing: the cards name their own controls (issue #1937, Rules). E2E tests
// print, download and copy through them (constitution 11.2).
void main() {
  mockDependencyRegister();

  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      child: SingleChildScrollView(child: child),
    ));
    await tester.pumpAndSettle();
  }

  /// Why each of [ids] would not reach the DOM, null for one that would.
  Map<String, String?> problems(WidgetTester tester, List<String> ids) =>
      {for (final id in ids) id: identifierProblem(tester, id)};

  Map<String, String?> noProblems(List<String> ids) =>
      {for (final id in ids) id: null};

  group('WiFiQRCards', () {
    testWidgets('one code: its actions have no band key', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, WiFiQRCards(bands: [_band('2.4GHz')]));
      const ids = [
        'wifi-qr-print',
        'wifi-qr-download',
        'wifi-qr-copy-password'
      ];
      final found = problems(tester, ids);
      semantics.dispose();

      expect(found, noProblems(ids));
    });

    testWidgets('a code per band: each card keys its actions by its band',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(
        tester,
        WiFiQRCards(bands: [
          _band('2.4GHz'),
          _band('5GHz_2', type: SecurityType.none),
        ]),
      );
      const ids = [
        'wifi-qr-print-2-4ghz',
        'wifi-qr-download-2-4ghz',
        'wifi-qr-copy-password-2-4ghz',
        'wifi-qr-print-5ghz-2',
        'wifi-qr-download-5ghz-2',
      ];
      final found = problems(tester, ids);
      // An open network has no password to copy.
      final openCopy =
          find.bySemanticsIdentifier('wifi-qr-copy-password-5ghz-2');
      final openCopies = openCopy.evaluate().length;
      semantics.dispose();

      expect(found, noProblems(ids));
      expect(openCopies, 0);
    });
  });

  testWidgets('WiFiQRWarningCard: help opens the info, and close closes it',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const WiFiQRWarningCard(message: 'The codes change'));
    final help = identifierProblem(tester, 'wifi-qr-help');
    await tester.tap(find.bySemanticsIdentifier('wifi-qr-help'));
    await tester.pumpAndSettle();
    final close = identifierProblem(tester, 'wifi-qr-info-close');
    final opened = find.byType(AlertDialog).evaluate().length;
    await tester.tap(find.bySemanticsIdentifier('wifi-qr-info-close'));
    await tester.pumpAndSettle();
    final closed = find.byType(AlertDialog).evaluate().length;
    semantics.dispose();

    expect([help, close], [null, null]);
    expect([opened, closed], [1, 0]);
  });
}
