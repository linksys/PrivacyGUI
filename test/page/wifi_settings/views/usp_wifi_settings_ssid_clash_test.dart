import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/data/row_id.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_settings_state.dart';
import 'package:privacy_gui/page/wifi_settings/views/components/wifi_network_card.dart';
import 'package:privacy_gui/page/wifi_settings/views/components/wifi_quick_setup_card.dart';
import 'package:privacy_gui/page/wifi_settings/views/usp_wifi_settings_view.dart';
import 'package:ui_kit_library/ui_kit.dart';
import '../../../layout_gate/families/page_surface_family.dart';
import '../../../mocks/provider_overrides/mock_wifi_settings.dart';
import '../../../mocks/test_data/scenes/wifi_settings_scene_data.dart';
import '../../../util/app_test_fonts.dart';

/// A guest SSID equal to a main SSID, or the reverse, is refused on the page
/// (#2058, LinksysWRT 1.0 parity): the name dialog says so while the name is
/// typed, and the page's Save says so without starting the save.
///
/// **Untagged on purpose** so `run_tests.sh` runs it.
void main() {
  setUpAll(() async {
    await loadAppFonts();
  });

  const clashMessage = 'Guest network names must be different from your main '
      'network names. Please enter a different name.';

  Future<void> pumpWifi(WidgetTester tester, UspWifiSettingsState state) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(pageSurfaceHost(
      view: const UspWifiSettingsView(),
      locale: const Locale('en'),
      overrides: wifiSettingsOverrides(
        wifiState: state,
        advancedState: defaultAdvancedState,
      ),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  final ok = find.widgetWithText(AppButton, 'Ok');
  bool okEnabled(WidgetTester tester) =>
      tester.widget<AppButton>(ok).onTap != null;

  /// Opens the name dialog by tapping the name [shown] inside [card].
  Future<void> openName(WidgetTester tester, Finder card, String shown) async {
    await tester.tap(find.descendant(of: card, matching: find.text(shown)));
    await tester.pumpAndSettle();
  }

  Future<void> typeName(WidgetTester tester, String name) async {
    await tester.enterText(find.byType(TextField).last, name);
    await tester.pumpAndSettle();
  }

  Finder quickSetupCard({required bool guest}) => find.byWidgetPredicate(
        (w) => w is WifiQuickSetupCard && w.isGuest == guest,
        description: guest ? 'the Guest Quick Setup card' : 'the Main card',
      );

  group('Quick Setup', () {
    testWidgets("the guest name dialog refuses the main network's name",
        (tester) async {
      await pumpWifi(tester, quickSetupOnState);
      await openName(tester, quickSetupCard(guest: true), 'HomeNetwork-Guest');

      await typeName(tester, 'HomeNetwork');
      expect(find.text(clashMessage), findsOneWidget);
      expect(okEnabled(tester), isFalse);

      // Exact and case-sensitive, as on 1.0.
      await typeName(tester, 'homenetwork');
      expect(find.text(clashMessage), findsNothing);
      expect(okEnabled(tester), isTrue);
    });

    testWidgets(
        'a main name changed first is what the guest name is checked against',
        (tester) async {
      await pumpWifi(tester, quickSetupOnState);
      await openName(tester, quickSetupCard(guest: false), 'HomeNetwork');
      await typeName(tester, 'Same');
      await tester.tap(ok);
      await tester.pumpAndSettle();

      await openName(tester, quickSetupCard(guest: true), 'HomeNetwork-Guest');
      await typeName(tester, 'Same');
      expect(find.text(clashMessage), findsOneWidget);
      expect(okEnabled(tester), isFalse);

      // The main network's old name is free now.
      await typeName(tester, 'HomeNetwork');
      expect(find.text(clashMessage), findsNothing);
      expect(okEnabled(tester), isTrue);
    });
  });

  group('per network', () {
    Finder networkCard(RowId network) => find.byWidgetPredicate(
          (w) => w is WifiNetworkCard && w.network == network,
          description: 'the card of ${network.serviceValue}',
        );

    testWidgets("a main network's name dialog refuses a guest network's name",
        (tester) async {
      await pumpWifi(tester, quickSetupOffState);
      final main5 = networkCard(quickSetupOffState.settings.current.networks
          .firstWhere((n) => !n.isGuest && n.band.startsWith('5'))
          .ssidRowId);
      await openName(tester, main5, 'HomeNetwork');

      await typeName(tester, 'HomeNetwork-Guest');
      expect(find.text(clashMessage), findsOneWidget);
      expect(okEnabled(tester), isFalse);

      // Main names equal to each other stay allowed.
      await typeName(tester, 'HomeNetwork');
      expect(find.text(clashMessage), findsNothing);
      expect(okEnabled(tester), isTrue);
    });
  });

  testWidgets('Save with a clash pending shows the message and starts no save',
      (tester) async {
    // A clash that reached the pending edits without a dialog: the guest
    // 2.4 GHz name set to the main name.
    final current = quickSetupOffState.settings.current;
    final clashing = quickSetupOffState.copyWith(
      settings: quickSetupOffState.settings.update(current.copyWith(networks: [
        for (final n in current.networks)
          n.isGuest && n.band.startsWith('2')
              ? n.copyWith(ssid: 'HomeNetwork')
              : n,
      ])),
    );
    await pumpWifi(tester, clashing);

    await tester.tap(find.byWidgetPredicate(
      (w) => w is AppButton && w.identifier == 'page-save',
      description: 'the page Save button',
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(clashMessage), findsOneWidget);
    expect(find.textContaining('Router is applying changes'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}
