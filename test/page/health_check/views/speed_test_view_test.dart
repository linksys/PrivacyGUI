// The Speed Test page: when it says the last test ran, and the identifiers E2E
// tests locate its controls by (constitution 11.2, 11.3).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/di.dart';
import 'package:privacy_gui/page/health_check/_health_check.dart';
import 'package:privacy_gui/page/health_check/models/health_check_server.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';
import '../../../mocks/health_check_notifier_mocks.dart';
import '../../../test_data/health_check_state_data.dart';

HealthCheckServer _server(String id) => HealthCheckServer(
      serverID: id,
      serverName: 'Server $id',
      serverLocation: 'Taipei',
      serverCountry: 'Taiwan',
      serverHostname: 'speedtest$id.example.com',
      serverPort: 8080,
    );

void main() {
  mockDependencyRegister();

  late MockHealthCheckNotifier healthCheck;

  setUp(() => healthCheck = MockHealthCheckNotifier());

  group('speedTestServerIdentifierKey', () {
    test('is the server ID', () {
      expect(speedTestServerIdentifierKey(_server('10233')), '10233');
    });

    test('turns what is not a letter or a digit into a hyphen', () {
      expect(speedTestServerIdentifierKey(_server('TPE 01/A')), 'tpe-01-a');
    });

    test('is none for the empty choice the list starts with', () {
      expect(speedTestServerIdentifierKey(HealthCheckServer.empty()), 'none');
    });
  });

  // The router's timestamps are ISO 8601, on a 24-hour clock. The page shows
  // the time in the browser's time zone, so the text is that instant, local.
  testWidgets("shows a test run in the 12 o'clock hour at the time it ran",
      (tester) async {
    tester.view.physicalSize = const Size(1440, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    when(healthCheck.build()).thenReturn(HealthCheckState.fromJson(
        healthCheckStateSuccessGood.replaceAll(
            '2024-06-24T09:20:09Z', '2026-01-05T12:30:00Z')));

    await tester.pumpWidget(testableSingleRoute(
      overrides: [healthCheckProvider.overrideWith(() => healthCheck)],
      locale: const Locale('en'),
      child: const SpeedTestView(),
    ));
    await tester.pump(const Duration(seconds: 2));

    final ranAt = DateTime.utc(2026, 1, 5, 12, 30).toLocal();
    final shown = [
      for (final text in tester.widgetList<Text>(find.byType(Text)))
        if (text.data?.startsWith('As of ') ?? false) text.data,
    ];
    expect(shown, [
      'As of ${DateFormat.jm('en').format(ranAt)} '
          '${DateFormat.yMMMd('en').format(ranAt)}',
    ]);
  });

  group('identifiers', () {
    final first = _server('10233');
    final second = _server('20466');

    /// The page before a test, on a router that lists its servers.
    Future<void> pumpInit(WidgetTester tester, HealthCheckState state) async {
      tester.view.physicalSize = const Size(1440, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final serviceHelper = getIt<ServiceHelper>();
      when(serviceHelper.isSupportHealthCheckManager2()).thenReturn(true);
      addTearDown(() => reset(serviceHelper));
      when(healthCheck.build()).thenReturn(state);
      when(healthCheck.updateServers()).thenAnswer((_) async => state.servers);
      await tester.pumpWidget(testableSingleRoute(
        overrides: [healthCheckProvider.overrideWith(() => healthCheck)],
        locale: const Locale('en'),
        child: const SpeedTestView(),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('a test picks a server and starts the test', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpInit(
          tester,
          HealthCheckState.init()
              .copyWith(servers: [first, second], selectedServer: first));

      final closed = identifierCounts(
          ['speed-test-go', 'speed-test-server', 'speed-test-server-retry']);
      await tester.tap(find.bySemanticsIdentifier('speed-test-server'));
      await tester.pumpAndSettle();
      final items = identifierCounts([
        'speed-test-server-item-none',
        'speed-test-server-item-10233',
        'speed-test-server-item-20466',
      ]);
      await tester
          .tap(find.bySemanticsIdentifier('speed-test-server-item-20466'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('speed-test-go'));
      await tester.pumpAndSettle();
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(closed, {
        'speed-test-go': 1,
        'speed-test-server': 1,
        'speed-test-server-retry': 0,
      });
      expect(items.values, everyElement(1), reason: '$items');
      verify(healthCheck.setSelectedServer(second)).called(1);
      verify(healthCheck.runHealthCheck(Module.speedtest)).called(1);
    });

    testWidgets('a test reloads a server list that failed', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpInit(
          tester, HealthCheckState.init().copyWith(serversError: true));

      final found =
          identifierCounts(['speed-test-server-retry', 'speed-test-server']);
      await tester.tap(find.bySemanticsIdentifier('speed-test-server-retry'));
      await tester.pumpAndSettle();
      semantics.dispose();

      expect(found, {'speed-test-server-retry': 1, 'speed-test-server': 0});
      // Once when the page opens, once for the tap.
      verify(healthCheck.updateServers()).called(2);
    });

    testWidgets('a test runs the test again from the result', (tester) async {
      tester.view.physicalSize = const Size(1440, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      when(healthCheck.build())
          .thenReturn(HealthCheckState.fromJson(healthCheckStateSuccessGood));
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(testableSingleRoute(
        overrides: [healthCheckProvider.overrideWith(() => healthCheck)],
        locale: const Locale('en'),
        child: const SpeedTestView(),
      ));
      await tester.pump(const Duration(seconds: 2));

      final found = identifierCounts(['speed-test-again', 'speed-test-go']);
      await tester.tap(find.bySemanticsIdentifier('speed-test-again'));
      await tester.pump(const Duration(seconds: 2));
      semantics.dispose();

      expect(found, {'speed-test-again': 1, 'speed-test-go': 0});
      verify(healthCheck.resetState()).called(1);
    });
  });
}
