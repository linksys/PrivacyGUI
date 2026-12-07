import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/cloud/providers/geolocation/geolocation_provider.dart';
import 'package:privacy_gui/core/cloud/providers/geolocation/geolocation_state.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_state.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_state.dart';
import 'package:privacy_gui/core/jnap/providers/firmware_update_provider.dart';
import 'package:privacy_gui/core/jnap/providers/firmware_update_state.dart';
import 'package:privacy_gui/core/jnap/providers/node_wan_status_provider.dart';
import 'package:privacy_gui/core/jnap/providers/polling_provider.dart';
import 'package:privacy_gui/di.dart';
import 'package:privacy_gui/page/dashboard/_dashboard.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_provider.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_state.dart';
import 'package:privacy_gui/page/instant_topology/_instant_topology.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../common/theme_data.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/_index.dart';
import '../../../mocks/gelocation_notifier_mocks.dart';
import '../../../mocks/polling_notifier_mocks.dart';
import '../../../test_data/_index.dart';
import '../../../test_data/geolocation_test_state.dart';

/// A master with two nodes under it, each with a MAC of its own: the shared
/// test topologies give every node the template's.
InstantTopologyState _topology() {
  final template =
      TopologyModel.fromMap(TopologyTestData.topologyModelJsonTemplate);
  final root = OnlineTopologyNode(
      data: const TopologyModel(isOnline: true, location: 'Internet'),
      children: []);
  final master = RouterTopologyNode(
    data: template.copyWith(macAddress: 'A4:83:E7:00:00:01', fwUpToDate: false),
    children: [],
  )..parent = root;
  root.children.add(master);
  for (final (index, mac)
      in ['A4:83:E7:00:00:02', 'A4:83:E7:00:00:03'].indexed) {
    master.children.add(RouterTopologyNode(
      data: template.copyWith(
        deviceId: 'ROUTER-SLAVE-DEVICEID-00000$index',
        location: 'Node $index',
        isMaster: false,
        isWiredConnection: false,
        signalStrength: -44,
        macAddress: mac,
      ),
      children: [],
    )..parent = master);
  }
  return InstantTopologyState(root: root);
}

// E2E tests locate each control of the dashboard by these (constitution 11.2,
// 11.3): on the page they are shown on, so that no two of its controls share
// one.
void main() {
  late MockDashboardHomeNotifier home;
  late MockDashboardManagerNotifier dashboardManager;
  late MockFirmwareUpdateNotifier firmware;
  late MockDeviceManagerNotifier deviceManager;
  late MockInstantPrivacyNotifier privacy;
  late MockInstantTopologyNotifier topology;
  late MockGeolocationNotifier geolocation;
  late MockPollingNotifier polling;

  mockDependencyRegister();
  final serviceHelper = getIt.get<ServiceHelper>();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    home = MockDashboardHomeNotifier();
    dashboardManager = MockDashboardManagerNotifier();
    firmware = MockFirmwareUpdateNotifier();
    deviceManager = MockDeviceManagerNotifier();
    privacy = MockInstantPrivacyNotifier();
    topology = MockInstantTopologyNotifier();
    geolocation = MockGeolocationNotifier();
    polling = MockPollingNotifier();

    when(home.build())
        .thenReturn(DashboardHomeState.fromMap(dashboardHomeCherry7TestState));
    when(dashboardManager.build()).thenReturn(
        DashboardManagerState.fromMap(dashboardManagerChrry7TestState));
    // A firmware update is available, so the firmware status is a link.
    when(firmware.build())
        .thenReturn(FirmwareUpdateState.fromMap(firmwareUpdateTestData));
    when(deviceManager.build())
        .thenReturn(DeviceManagerState.fromMap(deviceManagerCherry7TestState));
    when(privacy.build())
        .thenReturn(InstantPrivacyState.fromMap(instantPrivacyTestState));
    when(topology.build()).thenReturn(_topology());
    when(geolocation.build()).thenAnswer(
        (_) async => GeolocationState.fromMap(geolocationTestState));
    when(serviceHelper.isSupportLedMode()).thenReturn(true);
    when(polling.build()).thenReturn(
        const CoreTransactionData(lastUpdate: 0, isReady: true, data: {}));
  });

  tearDown(() => reset(serviceHelper));

  Future<void> pump(WidgetTester tester) async {
    // Real fonts: under the test font the internet card overflows its fixed
    // height.
    await loadTestFonts();
    await tester.setScreenSize(device1440w);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableRouteShellWidget(
      locale: const Locale('en'),
      overrides: [
        accessPolicyProvider.overrideWithValue(AccessPolicy.full),
        dashboardHomeProvider.overrideWith(() => home),
        dashboardManagerProvider.overrideWith(() => dashboardManager),
        firmwareUpdateProvider.overrideWith(() => firmware),
        deviceManagerProvider.overrideWith(() => deviceManager),
        internetStatusProvider.overrideWith((ref) => InternetStatus.online),
        instantPrivacyProvider.overrideWith(() => privacy),
        instantTopologyProvider.overrideWith(() => topology),
        geolocationProvider.overrideWith(() => geolocation),
        pollingProvider.overrideWith(() => polling),
      ],
      child: const DashboardHomeView(),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('every card\'s controls, and each node by its MAC',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);

    final problems = {
      for (final id in [
        'dashboard-timezone',
        'dashboard-refresh',
        'dashboard-nodes',
        'dashboard-devices',
        'dashboard-firmware-update',
        'topology-node-a483e7000001',
        'topology-node-a483e7000002',
        'topology-node-a483e7000003',
        'dashboard-instant-privacy',
        'dashboard-instant-privacy-enable',
        'dashboard-night-mode-enable',
        'dashboard-wifi-2-4ghz',
        'dashboard-wifi-5ghz',
        'dashboard-wifi-guest',
      ])
        id: identifierProblem(tester, id),
    };
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(problems.values, everyElement(isNull), reason: '$problems');
  },
      // A desktop browser: the internet card offers its refresh button
      // everywhere but on Android and iOS, flutter_test's default.
      variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
