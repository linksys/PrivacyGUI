import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_state.dart';
import 'package:privacy_gui/core/jnap/providers/node_wan_status_provider.dart';
import 'package:privacy_gui/core/jnap/providers/polling_provider.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_provider.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_state.dart';
import 'package:privacy_gui/page/dashboard/views/components/port_and_speed.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../common/theme_data.dart';
import '../../../constitution/semantics_identifier.dart';

/// A first poll that has come back, so the card leaves its loading tile.
class _ReadyPolling extends PollingNotifier {
  @override
  CoreTransactionData build() =>
      const CoreTransactionData(lastUpdate: 0, isReady: true, data: {});
}

class _FakeDashboardHome extends DashboardHomeNotifier {
  _FakeDashboardHome(this._state);

  final DashboardHomeState _state;

  @override
  DashboardHomeState build() => _state;
}

/// No device info: a model that shows the speed test.
class _FakeDashboardManager extends DashboardManagerNotifier {
  @override
  DashboardManagerState build() => const DashboardManagerState();
}

// E2E tests locate the speed test buttons by these (constitution 11.2): in
// each layout the card shows them in, under one identifier each.
void main() {
  mockDependencyRegister();

  Future<void> pump(WidgetTester tester, DashboardHomeState state) async {
    // Real fonts: the card's tiles have fixed heights.
    await loadTestFonts();
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      overrides: [
        accessPolicyProvider.overrideWithValue(AccessPolicy.full),
        pollingProvider.overrideWith(_ReadyPolling.new),
        dashboardHomeProvider.overrideWith(() => _FakeDashboardHome(state)),
        dashboardManagerProvider.overrideWith(_FakeDashboardManager.new),
        internetStatusProvider.overrideWith((ref) => InternetStatus.online),
        isRemoteLoginProvider.overrideWithValue(false),
      ],
      // In a scrolling page, as on the dashboard, and as narrow as the
      // dashboard's column beside the LAN ports.
      child: const Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(width: 320, child: DashboardHomePortAndSpeed()),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Map<String, String?> problemsOf(WidgetTester tester, List<String> ids) =>
      {for (final id in ids) id: identifierProblem(tester, id)};

  const external = [
    'dashboard-speed-test-cloudflare',
    'dashboard-speed-test-fast',
    'dashboard-speed-test-info',
  ];

  // Without the health check the card links to external speed tests: in a
  // row without LAN ports, in a column beside them.
  for (final (name, state) in [
    ('without LAN ports', const DashboardHomeState()),
    (
      'beside LAN ports',
      const DashboardHomeState(lanPortConnections: ['None', '1Gbps'])
    ),
  ]) {
    testWidgets('the external speed tests $name', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, state);

      final problems = problemsOf(tester, external);
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(problems.values, everyElement(isNull), reason: '$problems');
    });
  }

  testWidgets('the speed test of a router with the health check',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const DashboardHomeState(isHealthCheckSupported: true));

    final problems = problemsOf(tester, ['dashboard-speed-test']);
    semantics.dispose();

    expect(problems.values, everyElement(isNull), reason: '$problems');
  });
}
