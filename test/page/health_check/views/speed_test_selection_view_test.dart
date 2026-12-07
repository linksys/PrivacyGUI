import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_state.dart';
import 'package:privacy_gui/page/health_check/views/speed_test_selection_view.dart';
import 'package:privacy_gui/providers/connectivity/_connectivity.dart';
import 'package:privacy_gui/route/constants.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';
import '../../../mocks/connectivity_notifier_mocks.dart';
import '../../../mocks/dashboard_manager_notifier_mocks.dart';
import '../../../test_data/dashboard_manager_test_state.dart';

const _ids = ['speed-test-internet-to-router', 'speed-test-internet-to-device'];

// E2E tests locate the page's controls by these (constitution 11.2, 11.3).
void main() {
  late MockDashboardManagerNotifier dashboardManager;
  late MockConnectivityNotifier connectivity;

  mockDependencyRegister();

  setUp(() {
    dashboardManager = MockDashboardManagerNotifier();
    when(dashboardManager.build()).thenReturn(
        DashboardManagerState.fromMap(dashboardManagerChrry7TestState));
    when(dashboardManager.isHealthCheckModuleSupported(any)).thenReturn(true);
    connectivity = MockConnectivityNotifier();
    when(connectivity.build()).thenReturn(const ConnectivityState(
        hasInternet: true,
        connectivityInfo:
            ConnectivityInfo(routerType: RouterType.behindManaged)));
  });

  for (final (id, route) in [
    (_ids[0], RouteNamed.dashboardSpeedTest),
    (_ids[1], RouteNamed.speedTestExternal),
  ]) {
    testWidgets('a test opens $route by its card', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(testableSingleRoute(
        overrides: [
          dashboardManagerProvider.overrideWith(() => dashboardManager),
          connectivityProvider.overrideWith(() => connectivity),
        ],
        locale: const Locale('en'),
        extraRoutes: [
          for (final name in [
            RouteNamed.dashboardSpeedTest,
            RouteNamed.speedTestExternal,
          ])
            GoRoute(
              name: name,
              path: '/$name',
              builder: (context, state) => Text('$name page'),
            ),
        ],
        child: const SpeedTestSelectionView(),
      ));
      await tester.pumpAndSettle();

      final found = identifierCounts(_ids);
      await tester.tap(find.bySemanticsIdentifier(id));
      await tester.pumpAndSettle();
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(found, {for (final id in _ids) id: 1});
      expect(find.text('$route page'), findsOneWidget);
    });
  }
}
