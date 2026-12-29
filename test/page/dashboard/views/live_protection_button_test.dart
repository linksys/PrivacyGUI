import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_protection_button.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_in_force_notifier.dart';
import 'package:privacy_gui/page/wifi_settings/views/usp_wifi_settings_view.dart';
import 'package:privacy_gui/route/constants.dart';

import '../../../mocks/provider_overrides/mock_mac_filter.dart'
    show FixedMacFilterInForceNotifier;
import '../../../util/dashboard_page_harness.dart' show dashboardTestTheme;
import '../../../util/settle.dart';

/// The protection popup's ways to the two pages (#2180, criterion 7): the
/// MAC Filtering tab of Wi‑Fi Settings, and Instant Privacy's page. Pumped
/// under a GoRouter, which Live's own suite does not mount.
void main() {
  Future<GoRouter> pump(WidgetTester tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(
            body: Center(child: LiveProtectionButton()),
          ),
        ),
        GoRoute(
          name: RouteNamed.uspWifiSettings,
          path: RoutePath.uspWifiSettings,
          builder: (_, state) =>
              Text('wifi tab=${state.uri.queryParameters['tab']}'),
        ),
        GoRoute(
          name: RouteNamed.uspInstantPrivacy,
          path: RoutePath.uspInstantPrivacy,
          builder: (_, __) => const Text('instant privacy'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        deviceCapabilitiesProvider.overrideWithValue(
            DeviceCapabilities(const {DeviceCapability.wifiMacFilter})),
        macFilterInForceProvider.overrideWith(() =>
            FixedMacFilterInForceNotifier(
                const MacFilterData(mode: MacFilterMode.disabled, macs: []))),
      ],
      child: MaterialApp.router(
        theme: dashboardTestTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ));
    await settleIgnoringAnimations(tester);
    await tester.tap(find.bySemanticsIdentifier('dashboard-live-protection'));
    await settleIgnoringAnimations(tester);
    return router;
  }

  testWidgets('MAC Filtering opens Wi‑Fi Settings on its tab', (tester) async {
    await pump(tester);

    await tester.tap(find
        .bySemanticsIdentifier('dashboard-live-protection-open-mac-filter'));
    await settleIgnoringAnimations(tester);

    expect(find.text('wifi tab=${UspWifiSettingsView.macFilterTab}'),
        findsOneWidget);
  });

  testWidgets('Instant Privacy opens its page', (tester) async {
    await pump(tester);

    await tester.tap(find.bySemanticsIdentifier(
        'dashboard-live-protection-open-instant-privacy'));
    await settleIgnoringAnimations(tester);

    expect(find.text('instant privacy'), findsOneWidget);
  });
}
