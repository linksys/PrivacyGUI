import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/jnap/actions/better_action.dart';
import 'package:privacy_gui/core/jnap/providers/polling_provider.dart';
import 'package:privacy_gui/page/dashboard/_dashboard.dart';
import 'package:privacy_gui/page/dashboard/views/components/wifi_grid.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/_index.dart';
import '../../../mocks/polling_notifier_mocks.dart';
import '../../../test_data/_index.dart';

DashboardWiFiItem _item(List<String> radios, {bool isGuest = false}) =>
    DashboardWiFiItem(
      ssid: 'Linksys03041',
      password: 'password',
      radios: radios,
      isGuest: isGuest,
      isEnabled: true,
      numOfConnectedDevices: 0,
    );

void main() {
  group('dashboardWiFiIdentifierKey', () {
    test('is the band of a main network, as WiFi QR keys it', () {
      expect(dashboardWiFiIdentifierKey(_item(['RADIO_2.4GHz'])), '2-4ghz');
      expect(dashboardWiFiIdentifierKey(_item(['RADIO_5GHz'])), '5ghz');
      expect(dashboardWiFiIdentifierKey(_item(['RADIO_6GHz'])), '6ghz');
    });

    test('joins the bands of a network on more than one radio', () {
      expect(
        dashboardWiFiIdentifierKey(_item(['RADIO_5GHz', 'RADIO_5GHz_2'])),
        '5ghz-5ghz-2',
      );
    });

    test('is guest for the guest network, whichever radios it is on', () {
      expect(
        dashboardWiFiIdentifierKey(
            _item(['RADIO_2.4GHz', 'RADIO_5GHz'], isGuest: true)),
        'guest',
      );
    });
  });

  // E2E tests locate each network's card, switch and share button by the
  // network's band, never by its position in the grid (constitution 11.2,
  // 11.3), and the buttons of the dialogs those open.
  group('identifiers', () {
    late MockDashboardHomeNotifier home;
    late MockPollingNotifier polling;

    mockDependencyRegister();

    setUp(() {
      home = MockDashboardHomeNotifier();
      polling = MockPollingNotifier();
      initBetterActions();
      // Two main networks, 2.4GHz and 5GHz, and the guest network.
      when(home.build()).thenReturn(
          DashboardHomeState.fromMap(dashboardHomeCherry7TestState));
      when(polling.build()).thenReturn(
          const CoreTransactionData(lastUpdate: 0, isReady: true, data: {}));
    });

    Future<void> pump(WidgetTester tester) async {
      await tester.setScreenSize(device1440w);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
        locale: const Locale('en'),
        overrides: [
          accessPolicyProvider.overrideWithValue(AccessPolicy.full),
          dashboardHomeProvider.overrideWith(() => home),
          pollingProvider.overrideWith(() => polling),
        ],
        child: const DashboardWiFiGrid(),
      ));
      await tester.pumpAndSettle();
    }

    Map<String, String?> problemsOf(WidgetTester tester, List<String> ids) =>
        {for (final id in ids) id: identifierProblem(tester, id)};

    testWidgets('each network\'s card, switch and share button',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);

      final cards = problemsOf(tester, [
        for (final key in ['2-4ghz', '5ghz', 'guest']) ...[
          'dashboard-wifi-$key',
          'dashboard-wifi-$key-enable',
          'dashboard-wifi-$key-share',
        ],
      ]);
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(cards.values, everyElement(isNull), reason: '$cards');
    });

    testWidgets('the buttons of the switch\'s and the share dialogs',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);

      await tester
          .tap(find.bySemanticsIdentifier('dashboard-wifi-5ghz-enable'));
      await tester.pumpAndSettle();
      final toggle = problemsOf(tester, [
        'dashboard-wifi-toggle-cancel',
        'dashboard-wifi-toggle-ok',
      ]);
      await tester
          .tap(find.bySemanticsIdentifier('dashboard-wifi-toggle-cancel'));
      await tester.pumpAndSettle();
      final toggleClosed = find.byType(AlertDialog).evaluate().isEmpty;

      await tester.tap(find.bySemanticsIdentifier('dashboard-wifi-5ghz-share'));
      await tester.pumpAndSettle();
      final share = problemsOf(tester, [
        'dashboard-wifi-share-close',
        'dashboard-wifi-share-download',
      ]);
      await tester
          .tap(find.bySemanticsIdentifier('dashboard-wifi-share-close'));
      await tester.pumpAndSettle();
      final shareClosed = find.byType(AlertDialog).evaluate().isEmpty;
      semantics.dispose();

      expect(toggle.values, everyElement(isNull), reason: '$toggle');
      expect(toggleClosed, isTrue);
      expect(share.values, everyElement(isNull), reason: '$share');
      expect(shareClosed, isTrue);
    });
  });
}
