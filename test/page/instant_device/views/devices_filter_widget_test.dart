import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_state.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_state.dart';
import 'package:privacy_gui/page/instant_device/_instant_device.dart';
import 'package:privacy_gui/page/instant_device/providers/device_filtered_list_state.dart';
import 'package:privacy_gui/page/instant_device/views/devices_filter_widget.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_list_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_state.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/dashboard_manager_notifier_mocks.dart';
import '../../../mocks/device_filter_config_notifier_mocks.dart';
import '../../../mocks/device_manager_notifier_mocks.dart';
import '../../../mocks/wifi_list_notifier_mocks.dart';
import '../../../test_data/_index.dart';

void main() {
  group('connectionFilterIdentifierKey', () {
    test('is online or offline', () {
      expect(connectionFilterIdentifierKey(true), 'online');
      expect(connectionFilterIdentifierKey(false), 'offline');
    });
  });

  // E2E tests locate the filters by these (constitution 11.2, 11.3), whichever
  // page shows them: a chip by its data, never by its translated name.
  group('identifiers', () {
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
      when(filterNotifier.build()).thenReturn(
          DeviceFilterConfigState.fromMap(deviceFilterConfigTestState));
      when(deviceManagerNotifier.build()).thenReturn(
          DeviceManagerState.fromMap(deviceManagerCherry7TestState));
      when(deviceManagerNotifier.getBandConnectedBy(any)).thenReturn('2.4GHz');
      when(wifiListNotifier.build())
          .thenReturn(WiFiState.fromMap(wifiListTestState));
      when(dashboardManagerNotifier.build()).thenReturn(
          DashboardManagerState.fromMap(dashboardManagerChrry7TestState));
    });

    // The fixture's three nodes, by their MACs 80:69:1A:BB:46:CC,
    // 8A:69:1A:13:0B:F0 and 86:69:1A:BB:46:96; its two Wi-Fi names; and its
    // bands.
    const ids = [
      'device-filter-status-online',
      'device-filter-status-offline',
      'device-filter-node-80691abb46cc',
      'device-filter-node-8a691a130bf0',
      'device-filter-node-86691abb4696',
      'device-filter-wifi-linksys03041',
      'device-filter-wifi-linksys03041-guest',
      'device-filter-band-2-4ghz',
      'device-filter-band-5ghz',
      'device-filter-band-ethernet',
      'device-filter-reset',
    ];

    testWidgets('each chip by its data, and the reset button', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.setScreenSize(device1440w);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
        locale: const Locale('en'),
        overrides: [
          deviceFilterConfigProvider.overrideWith(() => filterNotifier),
          deviceManagerProvider.overrideWith(() => deviceManagerNotifier),
          wifiListProvider.overrideWith(() => wifiListNotifier),
          dashboardManagerProvider.overrideWith(() => dashboardManagerNotifier),
        ],
        child: const Scaffold(body: DevicesFilterWidget()),
      ));
      await tester.pumpAndSettle();

      final problems = {
        for (final id in ids) id: identifierProblem(tester, id)
      };
      // 5GHz is selected in the fixture, so a tap deselects it.
      await tester.tap(find.bySemanticsIdentifier('device-filter-band-5ghz'));
      await tester.pumpAndSettle();
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(problems.values, everyElement(isNull), reason: '$problems');
      verify(filterNotifier.updateBandFilter(['2.4GHz', 'Ethernet'])).called(1);
    });
  });
}
