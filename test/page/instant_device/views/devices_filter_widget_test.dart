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

  group('nodeFilterIdentifierKey', () {
    test('is the node\'s MAC through macIdentifierKey', () {
      expect(
        nodeFilterIdentifierKey(
            '6c73112b-b6d1-4bfd-9a8c-80691abb46cc', '80:69:1A:BB:46:CC'),
        '80691abb46cc',
      );
    });

    // An old router that does not support GetDevices3 may report no MAC.
    test('is the node\'s ID, in lower case, for a node with no MAC', () {
      expect(
        nodeFilterIdentifierKey('9D3F1A2B-0C4E-4F5A-8B6C-7D8E9F0A1B2C', ''),
        '9d3f1a2b-0c4e-4f5a-8b6c-7d8e9f0a1b2c',
      );
    });

    // The chip of the devices whose node is not known stands for no node.
    test('is unknown for the chip with no node', () {
      expect(nodeFilterIdentifierKey('', ''), 'unknown');
    });
  });

  group('wifiFilterIdentifierKey', () {
    test('is an ASCII Wi-Fi name in kebab case', () {
      expect(wifiFilterIdentifierKey('Linksys03041'), 'linksys03041');
      expect(
          wifiFilterIdentifierKey('Linksys03041-guest'), 'linksys03041-guest');
      expect(wifiFilterIdentifierKey('My Wi-Fi 5G!'), 'my-wi-fi-5g');
    });

    // Kebab case would keep only the Latin letters and digits of a name with
    // other characters, and two such names on one router can share those.
    test('is the name\'s UTF-8 bytes in hex when it has a non-ASCII character',
        () {
      expect(wifiFilterIdentifierKey('家裡'), 'e5aeb6e8a3a1');
      expect(wifiFilterIdentifierKey('陳家_WiFi'), 'e999b3e5aeb65f57694669');
      expect(wifiFilterIdentifierKey('訪客_WiFi'), 'e8a8aae5aea25f57694669');
      expect(wifiFilterIdentifierKey('家裡5G'), 'e5aeb6e8a3a13547');
      expect(wifiFilterIdentifierKey('客廳5G'), 'e5aea2e5bbb33547');
    });

    test('is the name\'s UTF-8 bytes in hex when kebab case leaves nothing',
        () {
      expect(wifiFilterIdentifierKey('___'), '5f5f5f');
    });

    // A router that reports no guest network leaves its name empty.
    test('is none for no name at all', () {
      expect(wifiFilterIdentifierKey(''), 'none');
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
