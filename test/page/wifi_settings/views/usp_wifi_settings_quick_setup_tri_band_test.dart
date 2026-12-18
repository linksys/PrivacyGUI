import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_settings_state.dart';
import 'package:privacy_gui/page/wifi_settings/views/components/wifi_quick_setup_card.dart';
import 'package:privacy_gui/page/wifi_settings/views/usp_wifi_settings_view.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../layout_gate/families/page_surface_family.dart';
import '../../../mocks/provider_overrides/mock_wifi_settings.dart';
import '../../../mocks/test_data/scenes/wifi_settings_scene_data.dart';
import '../../../util/app_test_fonts.dart';

/// Quick Setup on a tri-band router (#2086): the Main card shows only what is
/// true of every band, and says what a save writes on 6 GHz when that differs
/// from the mode shown.
///
/// **Untagged on purpose** so `run_tests.sh` runs it.
void main() {
  setUpAll(() async {
    await loadAppFonts();
  });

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

  final mainCard = find.byWidgetPredicate(
    (w) => w is WifiQuickSetupCard && !w.isGuest,
    description: 'the Main Quick Setup card',
  );
  Finder inMainCard(Finder f) => find.descendant(of: mainCard, matching: f);

  testWidgets('WPA2 is shown with what 6 GHz is saved with', (tester) async {
    await pumpWifi(tester, quickSetupOnTriBandState);

    expect(inMainCard(find.text('HomeNetwork')), findsOneWidget);
    expect(inMainCard(find.text('WPA2-Personal')), findsOneWidget);
    expect(inMainCard(find.text('6 GHz: WPA3-Personal')), findsOneWidget);
  });

  testWidgets('bands that differ show no one name or mode as everyone\'s',
      (tester) async {
    await pumpWifi(tester, quickSetupOnTriBandDifferState);

    expect(inMainCard(find.text('Different on each band')), findsNWidgets(2),
        reason: 'the name and the security mode');
    expect(inMainCard(find.text('(No SSID)')), findsNothing);
    expect(inMainCard(find.textContaining('6 GHz:')), findsNothing,
        reason: 'no mode is chosen, so nothing is written on 6 GHz');
  });

  testWidgets('a mode picked over bands that differ is the mode shown',
      (tester) async {
    await pumpWifi(tester, quickSetupOnTriBandDifferState);

    // The security mode row is the second "Different on each band".
    await tester.tap(inMainCard(find.text('Different on each band')).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('WPA3-Personal').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, 'Ok'));
    await tester.pumpAndSettle();

    expect(inMainCard(find.text('WPA3-Personal')), findsOneWidget);
    expect(inMainCard(find.text('Different on each band')), findsOneWidget,
        reason: 'the name still differs');
  });

  final save = find.byWidgetPredicate(
    (w) => w is AppButton && w.identifier == 'page-save',
    description: 'the page Save button',
  );
  bool saveEnabled(WidgetTester tester) =>
      tester.widget<AppButton>(save).onTap != null;

  testWidgets(
      'a password over open bands asks for a mode first: the mode row turns '
      'red and Save waits', (tester) async {
    await pumpWifi(tester, quickSetupOnTriBandOpenBandsState);
    final modeRow = inMainCard(find.text('Different on each band'));
    Color? modeRowColor() => tester.widget<Text>(modeRow).style?.color;
    final error = Theme.of(tester.element(mainCard)).colorScheme.error;
    expect(modeRowColor(), isNot(error), reason: 'nothing typed yet');

    await tester.tap(inMainCard(find.text('(Unchanged)')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'newpass12');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, 'Ok'));
    await tester.pumpAndSettle();

    expect(modeRowColor(), error);
    expect(saveEnabled(tester), isFalse);

    await tester.tap(modeRow);
    await tester.pumpAndSettle();
    await tester.tap(find.text('WPA2-Personal').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, 'Ok'));
    await tester.pumpAndSettle();

    expect(inMainCard(find.text('WPA2-Personal')), findsOneWidget);
    expect(inMainCard(find.text('6 GHz: WPA3-Personal')), findsOneWidget);
    expect(saveEnabled(tester), isTrue);
  });
}
