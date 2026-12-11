import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/instant_privacy/views/instant_privacy_view.dart';
import 'package:privacy_gui/page/wifi_settings/views/usp_wifi_settings_view.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../layout_gate/families/page_surface_family.dart';
import '../../../mocks/provider_overrides/mock_instant_privacy.dart';
import '../../../mocks/provider_overrides/mock_mac_filter.dart';
import '../../../mocks/test_data/scenes/instant_privacy_scene_data.dart';
import '../../../mocks/test_data/scenes/mac_filter_scene_data.dart';
import '../../../util/app_test_fonts.dart';

/// #2103: the shared "Add device manually" dialog tells the user what the list
/// does to the device. MAC Filtering's list blocks the devices on it; Instant
/// Privacy's lets only those devices join. The dialog said "allow" for both.
///
/// Opened from each real page, so the test holds the caller's choice of text,
/// not only the dialog's rendering of whatever it is given. Hosted through
/// [pageSurfaceHost] because `UspTopBar` reaches `GoRouter.of(context)`.
void main() {
  setUpAll(() async {
    await loadAppFonts();
  });

  const blockText = 'Enter the MAC address of the device to block.';
  const allowText = 'Enter the MAC address of the device to allow.';

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> openFrom(
    WidgetTester tester, {
    required Widget host,
    required String addButtonId,
  }) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(host);
    await settle(tester);
    await tester.tap(find.byWidgetPredicate(
      (w) => w is AppButton && w.identifier == addButtonId,
    ));
    await settle(tester);

    expect(find.text('Add device manually'), findsOneWidget,
        reason: 'the add-device dialog is open');
  }

  testWidgets('from MAC Filtering, the dialog says the device will be blocked',
      (tester) async {
    await openFrom(
      tester,
      host: pageSurfaceHost(
        view: const UspWifiSettingsView(
            initialTab: UspWifiSettingsView.macFilterTab),
        locale: const Locale('en'),
        overrides: wifiMacFilterTabOverrides(state: denyWithDevicesState),
      ),
      addButtonId: 'mac-filter-add-device',
    );

    expect(find.text(blockText), findsOneWidget);
    expect(find.text(allowText), findsNothing);
  });

  testWidgets(
      'from Instant Privacy, the dialog says the device will be allowed',
      (tester) async {
    await openFrom(
      tester,
      host: pageSurfaceHost(
        view: const InstantPrivacyView(),
        locale: const Locale('en'),
        overrides: instantPrivacyOverrides(enabledWithDevicesState),
      ),
      addButtonId: 'instant-privacy-add-device',
    );

    expect(find.text(allowText), findsOneWidget);
    expect(find.text(blockText), findsNothing);
  });
}
