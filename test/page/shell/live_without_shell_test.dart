// Live is drawn without the app shell (#2202): no top bar and no bottom
// navigation while the dashboard is shown as Live. The grid, and every other
// page under the shell, keep both.
//
// Two places draw the shell's two bars, so there are two halves here. The top
// bar is the dashboard page's own (`UspDashboardView` holds `UspTopBar`), so it
// is measured on the real page. The bottom navigation is the shell's, which
// spans every `/usp*` page, so it is measured on the real `UspDashboardShell`
// as the builder of a real go_router `ShellRoute`, built the way the app builds
// it — `UspDashboardShell.forPage` — over a dashboard page and one other.
//
// Faked in the shell half, as in `usp_dashboard_shell_banner_semantics_test`:
// the SSE manager and its stream, the connection state, SSE bootstrap and
// dashboard readiness, the theme load, the remote-assistance client and the
// mascot's speech timer. The navigator key is the app's own
// `uspShellNavigatorKey`, because the menu draws itself only once that key's
// navigator is mounted.
//
// Deliberately untagged, so `run_tests.sh` runs it.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/components/styled/menus/widgets/bottom_navigation_menu.dart';
import 'package:privacy_gui/constants/pref_key.dart';
import 'package:privacy_gui/core/cloud/providers/remote_assistance/remote_client_provider.dart';
import 'package:privacy_gui/core/cloud/providers/remote_assistance/remote_client_state.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/mode/app_mode_profile.dart';
import 'package:privacy_gui/core/mode/local_mode_profile.dart';
import 'package:privacy_gui/core/usp/models/sse_connection_state.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/services/sse_connection_manager.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/dashboard/mascot/mascot_providers.dart';
import 'package:privacy_gui/page/dashboard/models/dashboard_style.dart';
import 'package:privacy_gui/page/dashboard/models/usp_layout_preferences.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_domain_ready_provider.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_preferences_provider.dart';
import 'package:privacy_gui/page/dashboard/views/usp_dashboard_view.dart';
import 'package:privacy_gui/page/shell/usp_dashboard_shell.dart';
import 'package:privacy_gui/page/shell/usp_top_bar.dart';
import 'package:privacy_gui/providers/theme_config_provider.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/route/router_provider.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/usp/mocks.dart';
import '../../mocks/provider_overrides/mock_common.dart';
import '../../layout_gate/families/page_surface_family.dart';
import '../../mocks/provider_overrides/mock_dashboard_page.dart';
import '../../util/settle.dart';

class _FixedConnectionState extends AppConnectionStateNotifier {
  @override
  AppConnectionState build() => AppConnectionState.authenticated;
}

class _FixedRemoteClient extends RemoteClientNotifier {
  @override
  RemoteClientState build() => const RemoteClientState();
}

class _SilentMascotCoordinator extends MascotCoordinatorNotifier {
  @override
  void build() {}
}

class _MockConnection extends Mock implements SseConnectionManager {}

final _theme = ThemeJsonConfig.defaultConfig().createLightTheme();

const _phone = Size(400, 800);
const _desktop = Size(1280, 900);

void main() {
  group('the top bar', () {
    /// The dashboard's whole page, as the layout gate pumps it.
    Future<ProviderContainer> pumpPage(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(pageSurfaceHost(
        // In the shell's Scaffold, as the app has it.
        view: const Scaffold(body: UspDashboardView()),
        locale: const Locale('en'),
        overrides: dashboardPageOverrides(),
      ));
      await settleIgnoringAnimations(tester);
      return ProviderScope.containerOf(
          tester.element(find.byType(UspDashboardView)));
    }

    for (final (name, size) in [('desktop', _desktop), ('phone', _phone)]) {
      testWidgets('is drawn over the grid, and not over Live ($name)',
          (tester) async {
        final container = await pumpPage(tester, size);
        expect(find.byType(UspTopBar), findsOneWidget);

        await container
            .read(uspLayoutPreferencesProvider.notifier)
            .setStyle(DashboardStyle.live);
        await settleIgnoringAnimations(tester);
        expect(find.byType(UspTopBar), findsNothing);

        await container
            .read(uspLayoutPreferencesProvider.notifier)
            .setStyle(DashboardStyle.grid);
        await settleIgnoringAnimations(tester);
        expect(find.byType(UspTopBar), findsOneWidget);
      });
    }
  });

  group('the bottom navigation', () {
    late MockSseManager manager;
    late StreamController<SseConnectionState> sse;

    setUp(() {
      manager = MockSseManager();
      final connection = _MockConnection();
      when(() => manager.tryReconnect()).thenAnswer((_) async => true);
      when(() => manager.connection).thenReturn(connection);
      when(() => connection.lastDisconnectCause)
          .thenReturn(SseDisconnectCause.none);
      sse = StreamController<SseConnectionState>.broadcast();
    });
    tearDown(() => sse.close());

    /// The shell on a phone, as the app builds it, over the dashboard's
    /// route and one other, with the dashboard shown as [style].
    Future<GoRouter> pumpShell(WidgetTester tester,
        {required DashboardStyle style}) async {
      SharedPreferences.setMockInitialValues({
        pUspLayoutPreferences:
            UspLayoutPreferences(style: style).toJsonString(),
      });
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const AppModeProfile profile = LocalModeProfile();
      final router = GoRouter(
        initialLocation: '/dashboard',
        routes: [
          ShellRoute(
            navigatorKey: uspShellNavigatorKey,
            builder: (context, state, child) =>
                UspDashboardShell.forPage(state, child),
            routes: [
              LinksysRoute(
                path: '/dashboard',
                name: RouteNamed.uspDashboard,
                builder: (context, state) => const Text('DASHBOARD'),
              ),
              LinksysRoute(
                path: '/other',
                name: RouteNamed.uspMenu,
                builder: (context, state) => const Text('OTHER'),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          ...commonOverrides(),
          appModeProfileProvider.overrideWithValue(profile),
          sseManagerProvider.overrideWithValue(manager),
          sseConnectionStateProvider.overrideWith((ref) => sse.stream),
          appConnectionStateProvider.overrideWith(_FixedConnectionState.new),
          sseBootstrapProvider.overrideWith((ref) {}),
          // Not ready: the mascot, which is not what this measures, stays off.
          dashboardDomainReadyProvider
              .overrideWith((ref) => Completer<void>().future),
          themeConfigProvider
              .overrideWith((ref) => ThemeJsonConfig.defaultConfig()),
          remoteClientProvider.overrideWith(_FixedRemoteClient.new),
          mascotCoordinatorProvider.overrideWith(_SilentMascotCoordinator.new),
        ],
        child: MaterialApp.router(
          theme: _theme,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ));
      await settleIgnoringAnimations(tester);
      return router;
    }

    testWidgets('is drawn under the grid', (tester) async {
      await pumpShell(tester, style: DashboardStyle.grid);

      expect(find.text('DASHBOARD'), findsOneWidget);
      expect(find.byType(BottomNavigationMenu), findsOneWidget);
    });

    testWidgets('is not drawn under Live', (tester) async {
      await pumpShell(tester, style: DashboardStyle.live);

      expect(find.text('DASHBOARD'), findsOneWidget);
      expect(find.byType(BottomNavigationMenu), findsNothing);
    });

    testWidgets(
        'is drawn on every other page while Live is chosen, and goes '
        'again on the way back', (tester) async {
      final router = await pumpShell(tester, style: DashboardStyle.live);

      router.goNamed(RouteNamed.uspMenu);
      await settleIgnoringAnimations(tester);
      expect(find.text('OTHER'), findsOneWidget);
      expect(find.byType(BottomNavigationMenu), findsOneWidget);

      router.goNamed(RouteNamed.uspDashboard);
      await settleIgnoringAnimations(tester);
      expect(find.text('DASHBOARD'), findsOneWidget);
      expect(find.byType(BottomNavigationMenu), findsNothing);
    });

    testWidgets('is drawn on a page pushed over Live', (tester) async {
      final router = await pumpShell(tester, style: DashboardStyle.live);

      unawaited(router.pushNamed(RouteNamed.uspMenu));
      await settleIgnoringAnimations(tester);
      expect(find.text('OTHER'), findsOneWidget);
      expect(find.byType(BottomNavigationMenu), findsOneWidget);
    });
  });
}
