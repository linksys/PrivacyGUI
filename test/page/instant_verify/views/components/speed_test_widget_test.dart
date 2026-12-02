// Instant Verify's speed test card: when it says the last test ran. Before a
// new test, the card shows the latest result the poll reports.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/actions/better_action.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_state.dart';
import 'package:privacy_gui/core/jnap/providers/polling_provider.dart';
import 'package:privacy_gui/core/jnap/result/jnap_result.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_provider.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_state.dart';
import 'package:privacy_gui/page/health_check/_health_check.dart';
import 'package:privacy_gui/page/health_check/models/health_check_server.dart';
import 'package:privacy_gui/page/instant_verify/views/components/speed_test_widget.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/di.dart';
import '../../../../common/recording_polling.dart';
import '../../../../common/testable_router.dart';
import '../../../../common/testable_widget.dart';
import '../../../../constitution/semantics_identifier.dart';
import '../../../../mocks/_index.dart';
import '../../../../test_data/_index.dart';

/// `GetHealthCheckResults` with one speed test, run at 12:30 UTC.
const _healthCheckResults = JNAPSuccess(result: 'OK', output: {
  'healthCheckResults': [
    {
      'resultID': 30736,
      'timestamp': '2026-01-05T12:30:00Z',
      'healthCheckModulesRequested': ['SpeedTest'],
      'speedTestResult': {
        'resultID': 30736,
        'exitCode': 'Success',
        'serverID': '3967',
        'latency': 1,
        'uploadBandwidth': 91267,
        'downloadBandwidth': 97412,
      },
    },
  ],
});

void main() {
  mockDependencyRegister();

  // The router's timestamps are ISO 8601, on a 24-hour clock. The card shows
  // the time in the browser's time zone, so the text is that instant, local.
  testWidgets(
      "shows the last test, run in the 12 o'clock hour, at the time "
      'it ran', (tester) async {
    tester.view.physicalSize = const Size(1440, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testableWidget(
      overrides: [
        pollingProvider.overrideWith(() => RecordingPolling({
              JNAPAction.getHealthCheckResults: _healthCheckResults,
            })),
      ],
      locale: const Locale('en'),
      child: const SingleChildScrollView(child: SpeedTestWidget()),
    ));
    await tester.pump();

    final ranAt = DateTime.utc(2026, 1, 5, 12, 30).toLocal();
    final shown = tester
        .widget<Text>(find.descendant(
          of: find.byKey(const ValueKey('speedTestDateTime')),
          matching: find.byType(Text),
        ))
        .data;
    expect(shown,
        '${DateFormat.yMd('en').format(ranAt)} ${DateFormat.jms('en').format(ranAt)}');
  });

  // E2E tests locate the speed test's controls by these (constitution 11.2,
  // 11.3), whichever page shows it.
  group('identifiers', () {
    late MockHealthCheckProvider healthCheck;
    late MockDashboardManagerNotifier dashboardManager;

    setUp(() {
      healthCheck = MockHealthCheckProvider();
      dashboardManager = MockDashboardManagerNotifier();
      when(dashboardManager.build()).thenReturn(
          DashboardManagerState.fromMap(dashboardManagerChrry7TestState));
      when(dashboardManager.isHealthCheckModuleSupported('SpeedTest'))
          .thenReturn(true);
    });

    tearDown(() => reset(serviceHelper));

    Future<void> pumpSpeedTest(WidgetTester tester, String status) async {
      tester.view.physicalSize = const Size(1440, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final dashboardHome = MockDashboardHomeNotifier();
      when(dashboardHome.build()).thenReturn(
          DashboardHomeState.fromMap(dashboardHomeCherry7TestState));
      when(healthCheck.build()).thenReturn(HealthCheckState(status: status));
      // A route, so the server dialog opens over the app's theme.
      await tester.pumpWidget(testableSingleRoute(
        config: LinksysRouteConfig(noNaviRail: true),
        overrides: [
          healthCheckProvider.overrideWith(() => healthCheck),
          dashboardManagerProvider.overrideWith(() => dashboardManager),
          dashboardHomeProvider.overrideWith(() => dashboardHome),
        ],
        locale: const Locale('en'),
        child: const Scaffold(
            body: SingleChildScrollView(child: SpeedTestWidget())),
      ));
      await tester.pump();
    }

    testWidgets('go asks for a server, and cancelling runs nothing',
        (tester) async {
      when(serviceHelper.isSupportHealthCheckManager2()).thenReturn(true);
      when(healthCheck.updateServers()).thenAnswer((_) async => const [
            HealthCheckServer(
              serverID: '3967',
              serverName: 'Taipei',
              serverLocation: 'Taipei',
              serverCountry: 'Taiwan',
              serverHostname: 'speedtest.example.com',
              serverPort: 8080,
            ),
          ]);
      final semantics = tester.ensureSemantics();
      await pumpSpeedTest(tester, 'IDLE');

      final go = identifierProblem(tester, 'speed-test-widget-go');
      await tester.tap(find.bySemanticsIdentifier('speed-test-widget-go'));
      // The widget's spinner turns behind the dialog until it closes, so the
      // frames never settle.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final dialog = {
        for (final id in [
          'speed-test-widget-server-cancel',
          'speed-test-widget-server-ok',
        ])
          id: identifierProblem(tester, id),
      };
      await tester
          .tap(find.bySemanticsIdentifier('speed-test-widget-server-cancel'));
      await tester.pumpAndSettle();
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(go, isNull);
      expect(dialog.values, everyElement(isNull), reason: '$dialog');
      verifyNever(
          healthCheck.runHealthCheck(any, serverId: anyNamed('serverId')));
    });

    testWidgets('a finished test runs again from its button', (tester) async {
      when(serviceHelper.isSupportHealthCheckManager2()).thenReturn(false);
      final semantics = tester.ensureSemantics();
      await pumpSpeedTest(tester, 'COMPLETE');

      final again = identifierProblem(tester, 'speed-test-widget-test-again');
      await tester
          .tap(find.bySemanticsIdentifier('speed-test-widget-test-again'));
      // run() clears its spinner five seconds after it starts the test.
      await tester.pump(const Duration(seconds: 5));
      semantics.dispose();

      expect(again, isNull);
      verify(healthCheck.runHealthCheck(Module.speedtest, serverId: null))
          .called(1);
    });
  });
}
