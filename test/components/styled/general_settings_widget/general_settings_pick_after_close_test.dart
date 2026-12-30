import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/components/styled/general_settings_widget/general_settings_widget.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/providers/app_settings/app_settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../mocks/provider_overrides/mock_common.dart';
import '../../../util/dashboard_page_harness.dart' show dashboardTestTheme;
import '../../../util/settle.dart';

/// A theme picked from the account popup is applied (#2202).
///
/// The popup closes as its theme picker opens, and the pick lands after: the
/// items the popup holds are a widget of their own now, shared with Live's
/// drawer, and they go with the popup. So the pick is written through the
/// provider container, which outlives them, and not through their `ref`, which
/// is disposed by then.
///
/// Under a GoRouter, because the picker closes through `context.pop`.
/// Untagged, so `run_tests.sh` runs it (the popup's own suite is `ui`).
void main() {
  testWidgets('a theme picked after the popup has closed is applied',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const Scaffold(
          body: Center(child: GeneralSettingsWidget()),
        ),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: commonOverrides(),
      child: MaterialApp.router(
        theme: dashboardTestTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ));
    await settleIgnoringAnimations(tester);
    final container = ProviderScope.containerOf(
        tester.element(find.byType(GeneralSettingsWidget)));
    expect(container.read(appSettingsProvider).themeMode, isNot(ThemeMode.dark),
        reason: 'the premise');

    await tester
        .tap(find.bySemanticsIdentifier('now-topbar-icon-general-settings'));
    await settleIgnoringAnimations(tester);
    await tester.tap(find.bySemanticsIdentifier('now-general-settings-theme'));
    await settleIgnoringAnimations(tester);
    expect(find.byType(GeneralSettingsItems), findsNothing,
        reason: 'the premise: the popup closed as the picker opened');

    await tester.tap(find.text('Dark Mode'));
    await settleIgnoringAnimations(tester);

    expect(tester.takeException(), isNull);
    expect(container.read(appSettingsProvider).themeMode, ThemeMode.dark);
  });
}
