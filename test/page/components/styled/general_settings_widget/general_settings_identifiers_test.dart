import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/components/styled/general_settings_widget/general_settings_widget.dart';
import 'package:privacy_gui/page/components/styled/general_settings_widget/theme_color_tile.dart';
import 'package:privacy_gui/providers/app_settings/app_settings_provider.dart';
import 'package:privacy_gui/providers/auth/auth_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../common/di.dart';
import '../../../../common/testable_router.dart';
import '../../../../constitution/semantics_identifier.dart';

class _FakeAuth extends AuthNotifier {
  final LoginType loginType;

  _FakeAuth(this.loginType);

  @override
  Future<AuthState> build() async => AuthState(loginType: loginType);
}

// The top bar's general settings menu, which every page shows. E2E tests
// switch the language and theme, open the links and log out through these
// identifiers (constitution 11.2).
void main() {
  mockDependencyRegister();

  late ProviderContainer container;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// Opens the menu for a [loginType] login.
  Future<void> openMenu(WidgetTester tester, LoginType loginType) async {
    container = ProviderContainer(overrides: [
      authProvider.overrideWith(() => _FakeAuth(loginType)),
    ]);
    addTearDown(container.dispose);
    await container.read(authProvider.future);
    await tester.pumpWidget(testableSingleRoute(
      provider: container,
      // Not the shell's key: the menu opens over the shell navigator, which
      // the app has under its root navigator, and a single route has none.
      navigatorKey: GlobalKey<NavigatorState>(),
      locale: const Locale('en'),
      child: const Align(
          alignment: Alignment.topRight, child: GeneralSettingsWidget()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('topbar-general-settings'));
    await tester.pumpAndSettle();
  }

  /// Why each of [ids] would not reach the DOM, null for one that would.
  Map<String, String?> problems(WidgetTester tester, List<String> ids) =>
      {for (final id in ids) id: identifierProblem(tester, id)};

  Map<String, String?> noProblems(List<String> ids) =>
      {for (final id in ids) id: null};

  testWidgets('a logged-in menu names every control', (tester) async {
    final semantics = tester.ensureSemantics();
    await openMenu(tester, LoginType.local);
    const ids = [
      'general-settings-locale',
      'general-settings-theme',
      'general-settings-terms',
      'general-settings-third-party-licenses',
      'general-settings-privacy',
      'general-settings-logout',
    ];
    final found = problems(tester, ids);
    semantics.dispose();

    expect(found, noProblems(ids));
  });

  testWidgets('general-settings-theme moves to the next theme', (tester) async {
    final semantics = tester.ensureSemantics();
    await openMenu(tester, LoginType.local);
    await tester.tap(find.bySemanticsIdentifier('general-settings-theme'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(container.read(appSettingsProvider).themeMode, ThemeMode.dark);
  });

  testWidgets('general-settings-locale opens the language list',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await openMenu(tester, LoginType.local);
    await tester.tap(find.bySemanticsIdentifier('general-settings-locale'));
    await tester.pumpAndSettle();
    final list = identifierProblem(tester, 'locale-list');
    semantics.dispose();

    expect(list, isNull);
  });

  // Nothing shows it today; the menu's theme color row is commented out.
  testWidgets('ThemeColorTile names each swatch by its color', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(testableSingleRoute(
      provider: container,
      navigatorKey: GlobalKey<NavigatorState>(),
      locale: const Locale('en'),
      child: const ThemeColorTile(),
    ));
    await tester.pumpAndSettle();
    const ids = [
      'general-settings-theme-color-default',
      'general-settings-theme-color-amber',
      'general-settings-theme-color-deep-purple',
      'general-settings-theme-color-teal-accent',
      'general-settings-theme-color-pink',
    ];
    final found = problems(tester, ids);
    await tester
        .tap(find.bySemanticsIdentifier('general-settings-theme-color-amber'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(found, noProblems(ids));
    expect(container.read(appSettingsProvider).themeColor, Colors.amber);
  });

  testWidgets('a remote login ends the session through its own dialog',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await openMenu(tester, LoginType.remote);
    await tester.tap(find.bySemanticsIdentifier('general-settings-logout'));
    await tester.pumpAndSettle();
    const ids = ['ra-end-cancel', 'ra-end-confirm'];
    final found = problems(tester, ids);
    await tester.tap(find.bySemanticsIdentifier('ra-end-cancel'));
    await tester.pumpAndSettle();
    final dialogs = find.byType(AlertDialog).evaluate().length;
    semantics.dispose();

    expect(found, noProblems(ids));
    expect(dialogs, 0);
  });
}
