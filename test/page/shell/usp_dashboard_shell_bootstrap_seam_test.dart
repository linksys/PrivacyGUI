// #2171 — characterization of when the dashboard shell starts the push
// channel's bootstrap, before the shell stops naming `sseBootstrapProvider`.
//
// THE DECISION GUARDED. The shell is what starts the bootstrap that connects
// the push channel after login: it watches the bootstrap as it builds. #2171
// sends that through a neutral provider. When the bootstrap starts must not
// change while that moves: on the shell's first frame, whether or not the
// dashboard is ready, once however often the shell rebuilds, and not again
// after the user leaves the shell and comes back.
//
// WHY THIS TEST TYPE. The shell is pumped as `uspDashboardRoute` builds it (see
// `usp_dashboard_shell_banner_semantics_test.dart`, whose harness this
// follows), with `sseBootstrapProvider` itself replaced by one that logs its
// start and its disposal. Whatever the shell watches in its place is built on
// `sseBootstrapProvider`, so the log reads the same.
//
// Not tagged `ui`: the two CI jobs exclude `golden||loc||ui`.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/cloud/providers/remote_assistance/remote_client_provider.dart';
import 'package:privacy_gui/core/cloud/providers/remote_assistance/remote_client_state.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/data/live_updates_provider.dart';
import 'package:privacy_gui/core/mode/app_mode_profile.dart';
import 'package:privacy_gui/core/mode/local_mode_profile.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/services/sse_connection_manager.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/dashboard/mascot/mascot_providers.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_domain_ready_provider.dart';
import 'package:privacy_gui/page/shell/usp_dashboard_shell.dart';
import 'package:privacy_gui/providers/app_settings/app_settings_provider.dart';
import 'package:privacy_gui/providers/theme_config_provider.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/usp/mocks.dart';
import '../../mocks/provider_overrides/mock_common.dart';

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

void main() {
  late MockSseManager manager;
  late StreamController<LiveUpdatesState> sse;
  late List<String> log;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    manager = MockSseManager();
    final connection = _MockConnection();
    when(() => manager.tryReconnect()).thenAnswer((_) async => true);
    when(() => manager.connection).thenReturn(connection);
    when(() => connection.lastDisconnectCause)
        .thenReturn(LiveUpdatesDisconnectCause.none);
    sse = StreamController<LiveUpdatesState>.broadcast();
    log = [];
  });
  tearDown(() => sse.close());

  /// Pumps the shell as `uspDashboardRoute` does, with a page under it and a
  /// page outside it to leave to.
  Future<(ProviderContainer, GoRouter)> pumpShell(
    WidgetTester tester, {
    bool dashboardReady = true,
  }) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const AppModeProfile profile = LocalModeProfile();
    final router = GoRouter(
      initialLocation: '/dashboard',
      routes: [
        ShellRoute(
          navigatorKey: GlobalKey<NavigatorState>(),
          builder: (context, state, child) => UspDashboardShell(child: child),
          routes: [
            LinksysRoute(
              path: '/dashboard',
              name: 'shell_2171_page',
              builder: (context, state) => const Text('PAGE BODY'),
            ),
          ],
        ),
        LinksysRoute(
          path: '/elsewhere',
          name: 'shell_2171_elsewhere',
          builder: (context, state) => const Text('ELSEWHERE'),
        ),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...commonOverrides(),
        appModeProfileProvider.overrideWithValue(profile),
        sseManagerProvider.overrideWithValue(manager),
        liveUpdatesStateProvider.overrideWith((ref) => sse.stream),
        appConnectionStateProvider.overrideWith(_FixedConnectionState.new),
        sseBootstrapProvider.overrideWith((ref) async {
          log.add('bootstrap started');
          ref.onDispose(() => log.add('bootstrap disposed'));
        }),
        dashboardDomainReadyProvider.overrideWith((ref) =>
            dashboardReady ? Future.value() : Completer<void>().future),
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
    await tester.pump();
    return (
      ProviderScope.containerOf(tester.element(find.byType(UspDashboardShell))),
      router,
    );
  }

  /// Frames rather than settling: the mascot's idle bob never ends.
  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('the shell starts the bootstrap on its first frame',
      (tester) async {
    await pumpShell(tester);
    expect(log, [
      'bootstrap started',
    ]);
  });

  testWidgets('it starts before the dashboard is ready', (tester) async {
    await pumpShell(tester, dashboardReady: false);
    await frames(tester);
    expect(log, [
      'bootstrap started',
    ]);
  });

  testWidgets('a rebuilt shell does not start it again', (tester) async {
    final (container, _) = await pumpShell(tester);
    final settings = container.read(appSettingsProvider.notifier);
    for (final show in [false, true, false]) {
      settings.update(
          container.read(appSettingsProvider).copyWith(showMascot: show));
      await frames(tester);
    }
    expect(log, [
      'bootstrap started',
    ]);
  });

  testWidgets('leaving the shell and coming back does not start it again',
      (tester) async {
    final (_, router) = await pumpShell(tester);
    router.go('/elsewhere');
    await frames(tester);
    expect(find.text('ELSEWHERE'), findsOneWidget);
    expect(log, [
      'bootstrap started',
    ]);
    router.go('/dashboard');
    await frames(tester);
    expect(find.text('PAGE BODY'), findsOneWidget);
    expect(log, [
      'bootstrap started',
    ]);
  });
}
