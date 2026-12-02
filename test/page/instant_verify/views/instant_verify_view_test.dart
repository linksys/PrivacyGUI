import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_state.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_state.dart';
import 'package:privacy_gui/core/jnap/providers/firmware_update_provider.dart';
import 'package:privacy_gui/core/jnap/providers/firmware_update_state.dart';
import 'package:privacy_gui/core/jnap/providers/node_wan_status_provider.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_provider.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_state.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_provider.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_state.dart';
import 'package:privacy_gui/page/instant_topology/providers/instant_topology_provider.dart';
import 'package:privacy_gui/page/instant_verify/providers/instant_verify_provider.dart';
import 'package:privacy_gui/page/instant_verify/providers/instant_verify_state.dart';
import 'package:privacy_gui/page/instant_verify/views/instant_verify_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/_index.dart';
import '../../../mocks/instant_verify_notifier_mocks.dart';
import '../../../test_data/_index.dart';
import '../../../test_data/instant_verify_test_state.dart';

/// The channel the in-app browser opens a page through.
const _browserChannel =
    MethodChannel('com.pichillilorenzo/flutter_inappbrowser');

// E2E tests locate the page's controls by these (constitution 11.2, 11.3). The
// speed test the page shows on a router with a health check module carries its
// own, tested with its widget.
void main() {
  late MockInstantVerifyNotifier verifyNotifier;
  late List<String> openedUrls;

  mockDependencyRegister();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    openedUrls = [];
  });

  Future<void> pumpVerify(WidgetTester tester) async {
    await tester.setScreenSize(device1440w.copyWith(height: 1280));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(_browserChannel, (call) async {
      if (call.method == 'open') {
        final request = (call.arguments as Map)['urlRequest'] as Map;
        openedUrls.add(request['url'] as String);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(_browserChannel, null));

    final dashboardHome = MockDashboardHomeNotifier();
    final firmware = MockFirmwareUpdateNotifier();
    final deviceManager = MockDeviceManagerNotifier();
    final privacy = MockInstantPrivacyNotifier();
    final topology = MockInstantTopologyNotifier();
    final dashboardManager = MockDashboardManagerNotifier();
    verifyNotifier = MockInstantVerifyNotifier();
    // No health check module on this router, so the page offers the external
    // speed tests instead.
    when(dashboardHome.build())
        .thenReturn(DashboardHomeState.fromMap(dashboardHomeCherry7TestState));
    when(firmware.build())
        .thenReturn(FirmwareUpdateState.fromMap(firmwareUpdateTestData));
    when(deviceManager.build())
        .thenReturn(DeviceManagerState.fromMap(deviceManagerCherry7TestState));
    when(privacy.build())
        .thenReturn(InstantPrivacyState.fromMap(instantPrivacyTestState));
    when(topology.build())
        .thenReturn(TopologyTestData().testTopology2SlavesDaisyState);
    when(verifyNotifier.build())
        .thenReturn(InstantVerifyState.fromMap(instantVerifyTestState));
    when(dashboardManager.build()).thenReturn(
        DashboardManagerState.fromMap(dashboardManagerChrry7TestState));

    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      overrides: [
        dashboardHomeProvider.overrideWith(() => dashboardHome),
        firmwareUpdateProvider.overrideWith(() => firmware),
        deviceManagerProvider.overrideWith(() => deviceManager),
        internetStatusProvider.overrideWith((ref) => InternetStatus.online),
        instantPrivacyProvider.overrideWith(() => privacy),
        instantTopologyProvider.overrideWith(() => topology),
        instantVerifyProvider.overrideWith(() => verifyNotifier),
        dashboardManagerProvider.overrideWith(() => dashboardManager),
        isRemoteLoginProvider.overrideWithValue(false),
      ],
      child: const InstantVerifyView(),
    ));
    await tester.pumpAndSettle();
  }

  Map<String, String?> problemsOf(WidgetTester tester, List<String> ids) =>
      {for (final id in ids) id: identifierProblem(tester, id)};

  // On a desktop platform: the page leaves the refresh button out on a phone.
  testWidgets('the page\'s buttons and tabs, and an external speed test',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpVerify(tester);

    final page = problemsOf(tester, [
      'instant-verify-print',
      'instant-verify-refresh',
      'instant-verify-tab-info',
      'instant-verify-tab-topology',
      'instant-verify-ping',
      'instant-verify-traceroute',
      'instant-verify-speed-test-cloudflare',
      'instant-verify-speed-test-fast',
    ]);
    await tester
        .tap(find.bySemanticsIdentifier('instant-verify-speed-test-fast'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(page.values, everyElement(isNull), reason: '$page');
    expect(openedUrls, ['https://www.fast.com']);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  for (final (tool, stop) in [
    ('ping', (MockInstantVerifyNotifier n) => n.stopPing()),
    ('traceroute', (MockInstantVerifyNotifier n) => n.stopTraceroute()),
  ]) {
    testWidgets('the $tool dialog\'s address and buttons', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpVerify(tester);

      await tester.tap(find.bySemanticsIdentifier('instant-verify-$tool'));
      await tester.pumpAndSettle();
      final dialog = problemsOf(tester, [
        for (var octet = 0; octet < 4; octet++)
          'instant-verify-$tool-ip-octet-$octet',
        'instant-verify-$tool-close',
        'instant-verify-$tool-execute',
      ]);
      await tester
          .tap(find.bySemanticsIdentifier('instant-verify-$tool-close'));
      await tester.pumpAndSettle();
      semantics.dispose();

      expect(dialog.values, everyElement(isNull), reason: '$dialog');
      verify(stop(verifyNotifier)).called(1);
    });
  }
}
