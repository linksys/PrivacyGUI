import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/instant_verify/providers/instant_verify_pivot_provider.dart';
import 'package:privacy_gui/page/instant_verify/prototypes/mock_pivot_notifier.dart'
    as preview;
import 'package:privacy_gui/page/instant_verify/services/browser_diagnostic_service.dart';
import 'package:privacy_gui/page/instant_verify/views/instant_test_view.dart';
import 'package:privacy_gui/page/instant_verify/views/my_network_tab_view.dart';

import '../../../../common/di.dart';
import '../../../../common/test_responsive_widget.dart';
import '../../../../common/testable_router.dart';
import 'instant_test_loc_app.dart';

// Layout-gate cases (constitution 3.3/3.5) for the Instant-Test pages that the
// route-driven suites reach only through their routes: each case constructs
// the page itself, inside the DashboardShell, over the preview's default data.
// Instant-Test strings are hardcoded English: every locale renders English.

void main() {
  mockDependencyRegister();

  Widget app(Widget page, Locale locale) => testableRouteShellWidget(
        child: page,
        locale: locale,
        overrides: [
          instantVerifyPivotProvider
              .overrideWith(preview.MockInstantVerifyPivotNotifier.new),
          browserDiagnosticServiceProvider
              .overrideWithValue(preview.MockBrowserDiagnosticService()),
        ],
      );

  // The preview's checks keep a spinner running, so pump a fixed time
  // instead of waiting for the frame queue to settle.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testLocalizations('Instant-Test page', (tester, locale) async {
    await tester.pumpWidget(app(const InstantTestPage(), locale));
    await settle(tester);
    expect(find.byType(InstantTestPage), findsOneWidget);
  }, screens: instantTestScreens);

  testLocalizations('Instant-Test my network tab', (tester, locale) async {
    await tester.pumpWidget(app(const MyNetworkTab(), locale));
    await settle(tester);
    expect(find.byType(MyNetworkTab), findsOneWidget);
  }, screens: instantTestScreens);
}
