import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/page/dashboard/views/dashboard_shell_view.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/route/router_provider.dart';
import 'package:privacygui_widgets/theme/_theme.dart';
import 'package:privacygui_widgets/theme/custom_responsive.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';

import 'theme_data.dart';

Widget testableRouter({
  required GoRouter router,
  ProviderContainer? provider,
  List<Override> overrides = const [],
  ThemeMode themeMode = ThemeMode.system,
  ThemeData? theme,
  ThemeData? darkTheme,
  Locale? locale,
}) {
  return ProviderScope(
    overrides: overrides,
    parent: provider,
    child: MaterialApp.router(
      theme: theme ?? mockLightThemeData,
      darkTheme: darkTheme ?? mockDarkThemeData,
      locale: locale,
      themeMode: themeMode,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      debugShowCheckedModeBanner: false,
      builder: (context, child) => Material(
        child: CustomResponsive(
          child: child!,
        ),
      ),
      routeInformationProvider: router.routeInformationProvider,
      routeInformationParser: router.routeInformationParser,
      routerDelegate: router.routerDelegate,
    ),
  );
}

Widget testableSingleRoute({
  required Widget child,
  List<Override> overrides = const [],
  ThemeMode themeMode = ThemeMode.system,
  ThemeData? theme,
  ThemeData? darkTheme,
  LinksysRouteConfig? config,
  Locale? locale,
  ProviderContainer? provider,
  GlobalKey<NavigatorState>? navigatorKey,
  List<RouteBase> extraRoutes = const [],
}) {
  final router = GoRouter(
    navigatorKey: navigatorKey ?? shellNavigatorKey,
    initialLocation: '/',
    routes: [
      LinksysRoute(
        path: '/',
        config: config,
        builder: (context, state) => child,
      ),
      // Destinations the view under test may navigate to (e.g. the login page
      // after an Auto Master 401). Without them, `context.goNamed(...)` throws
      // "unknown route name" in this single-route harness.
      ...extraRoutes,
    ],
  );

  return testableRouter(
    router: router,
    overrides: overrides,
    themeMode: themeMode,
    theme: theme,
    darkTheme: darkTheme,
    locale: locale,
    provider: provider,
  );
}

Widget testableRouteShellWidget({
  required Widget child,
  List<Override> overrides = const [],
  ThemeMode themeMode = ThemeMode.system,
  LinksysRouteConfig? config,
  ThemeData? theme,
  ThemeData? darkTheme,
  Locale? locale,
}) {
  final router = GoRouter(
    navigatorKey: shellNavigatorKey,
    initialLocation: '/',
    routes: [
      ShellRoute(
          builder: (BuildContext context, GoRouterState state, Widget child) =>
              DashboardShell(child: child),
          routes: [
            LinksysRoute(
              name: '/',
              path: '/',
              config: config,
              builder: (context, state) => child,
            ),
          ])
    ],
  );

  return testableRouter(
    router: router,
    overrides: overrides,
    themeMode: themeMode,
    theme: theme,
    darkTheme: darkTheme,
    locale: locale,
  );
}
