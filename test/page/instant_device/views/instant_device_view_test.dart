import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_state.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_state.dart';
import 'package:privacy_gui/page/instant_device/_instant_device.dart';
import 'package:privacy_gui/page/instant_device/providers/device_filtered_list_state.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_list_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_state.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/screen.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/dashboard_manager_notifier_mocks.dart';
import '../../../mocks/device_filter_config_notifier_mocks.dart';
import '../../../mocks/device_manager_notifier_mocks.dart';
import '../../../mocks/wifi_list_notifier_mocks.dart';
import '../../../test_data/_index.dart';

/// One device on Wi-Fi, which is the only kind the page offers to deauth.
const _phone = DeviceListItem(
  deviceId: 'd1',
  name: 'Phone',
  macAddress: 'A4:83:E7:0B:1C:2D',
  ipv4Address: '192.168.1.20',
  isOnline: true,
);

// E2E tests locate the page's controls by these (constitution 11.2, 11.3). The
// list and the filters it shows carry their own, tested with their widgets.
void main() {
  late MockDeviceFilterConfigNotifier filterNotifier;
  late MockDeviceManagerNotifier deviceManagerNotifier;
  late MockWifiListNotifier wifiListNotifier;
  late MockDashboardManagerNotifier dashboardManagerNotifier;

  mockDependencyRegister();

  setUp(() {
    filterNotifier = MockDeviceFilterConfigNotifier();
    deviceManagerNotifier = MockDeviceManagerNotifier();
    wifiListNotifier = MockWifiListNotifier();
    dashboardManagerNotifier = MockDashboardManagerNotifier();
    when(deviceManagerNotifier.build())
        .thenReturn(DeviceManagerState.fromMap(deviceManagerCherry7TestState));
    when(deviceManagerNotifier.getBandConnectedBy(any)).thenReturn('2.4GHz');
    when(wifiListNotifier.build())
        .thenReturn(WiFiState.fromMap(wifiListTestState));
    when(dashboardManagerNotifier.build()).thenReturn(
        DashboardManagerState.fromMap(dashboardManagerChrry7TestState));
    when(serviceHelper.isSupportClientDeauth()).thenReturn(true);
  });

  tearDown(() => reset(serviceHelper));

  /// The page with the connection filter on [online] or offline devices.
  Future<void> pumpPage(
    WidgetTester tester,
    ScreenSize screen, {
    required bool online,
  }) async {
    when(filterNotifier.build()).thenReturn(DeviceFilterConfigState(
      connectionFilter: online,
      nodeFilter: const [],
      wifiFilter: const [],
      bandFilter: const [],
    ));
    await tester.setScreenSize(screen);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [
        accessPolicyProvider.overrideWithValue(AccessPolicy.full),
        deviceFilterConfigProvider.overrideWith(() => filterNotifier),
        deviceManagerProvider.overrideWith(() => deviceManagerNotifier),
        filteredDeviceListProvider.overrideWith((ref) => const [_phone]),
        wifiListProvider.overrideWith(() => wifiListNotifier),
        dashboardManagerProvider.overrideWith(() => dashboardManagerNotifier),
      ],
      child: const InstantDeviceView(),
    ));
    await tester.pumpAndSettle();
  }

  Map<String, String?> problemsOf(WidgetTester tester, List<String> ids) =>
      {for (final id in ids) id: identifierProblem(tester, id)};

  testWidgets('online devices: refresh, select all, and a deauth\'s dialog',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester, device1440w, online: true);

    final page = problemsOf(tester, ['device-refresh', 'device-select-all']);
    await tester
        .tap(find.bySemanticsIdentifier('device-list-deauth-a483e70b1c2d'));
    await tester.pumpAndSettle();
    final dialog =
        problemsOf(tester, ['device-deauth-cancel', 'device-deauth-confirm']);
    await tester.tap(find.bySemanticsIdentifier('device-deauth-confirm'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(page.values, everyElement(isNull), reason: '$page');
    expect(dialog.values, everyElement(isNull), reason: '$dialog');
    verify(deviceManagerNotifier.deauthClient(macAddress: 'A4:83:E7:0B:1C:2D'))
        .called(1);
  });

  testWidgets('offline devices: a selected device is deleted from the bar',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester, device1440w, online: false);

    await tester.tap(
        find.bySemanticsIdentifier('device-list-item-a483e70b1c2d-select'));
    await tester.pumpAndSettle();
    final bar = identifierProblem(tester, 'device-delete');
    await tester.tap(find.bySemanticsIdentifier('device-delete'));
    await tester.pumpAndSettle();
    final dialog =
        problemsOf(tester, ['device-delete-cancel', 'device-delete-confirm']);
    await tester.tap(find.bySemanticsIdentifier('device-delete-confirm'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(bar, isNull);
    expect(dialog.values, everyElement(isNull), reason: '$dialog');
    verify(deviceManagerNotifier.deleteDevices(deviceIds: ['d1'])).called(1);
  });

  testWidgets('on a phone, the filters open from their own button',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester, device480w, online: true);

    final button = identifierProblem(tester, 'device-filters');
    await tester.tap(find.bySemanticsIdentifier('device-filters'));
    await tester.pumpAndSettle();
    final sheet = identifierProblem(tester, 'device-filter-reset');
    semantics.dispose();

    expect(button, isNull);
    expect(sheet, isNull);
  });
}
