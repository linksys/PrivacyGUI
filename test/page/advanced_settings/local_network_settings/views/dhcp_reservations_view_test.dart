import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/lan_settings.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/dashboard_manager_state.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_provider.dart';
import 'package:privacy_gui/core/jnap/providers/device_manager_state.dart';
import 'package:privacy_gui/page/advanced_settings/_advanced_settings.dart';
import 'package:privacy_gui/page/advanced_settings/local_network_settings/providers/dhcp_reservations_provider.dart';
import 'package:privacy_gui/page/advanced_settings/local_network_settings/providers/dhcp_reservations_state.dart';
import 'package:privacy_gui/page/instant_device/providers/device_filtered_list_provider.dart';
import 'package:privacy_gui/page/instant_device/providers/device_filtered_list_state.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_list_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_state.dart';

import '../../../../common/config.dart';
import '../../../../common/di.dart';
import '../../../../common/screen.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/test_responsive_widget.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/dashboard_manager_notifier_mocks.dart';
import '../../../../mocks/device_filter_config_notifier_mocks.dart';
import '../../../../mocks/device_manager_notifier_mocks.dart';
import '../../../../mocks/dhcp_reservations_notifier_mocks.dart';
import '../../../../mocks/local_network_settings_notifier_mocks.dart';
import '../../../../mocks/wifi_list_notifier_mocks.dart';
import '../../../../test_data/dashboard_manager_test_state.dart';
import '../../../../test_data/device_filter_config_test_state.dart';
import '../../../../test_data/device_manager_test_state.dart';
import '../../../../test_data/dhcp_reservations_test_state.dart';
import '../../../../test_data/local_network_settings_state.dart';
import '../../../../test_data/wifi_list_test_state.dart';

/// The key of the one reserved row, then those of the two devices that are
/// not reserved, in `dhcpReservationTestState`.
const _reserved = 'e6-9c-b4-4a-9e-6e';
const _unreserved = ['a4-83-e7-11-8a-19', 'a4-83-e7-11-88-88'];

/// The fields of the reservation dialog.
const _dialogIds = [
  'dhcp-reservation-name',
  'dhcp-reservation-ip-octet-0',
  'dhcp-reservation-ip-octet-1',
  'dhcp-reservation-ip-octet-2',
  'dhcp-reservation-ip-octet-3',
  'dhcp-reservation-mac',
];

// E2E tests locate the reservation list's controls by these (constitution
// 11.2, 11.3). A row is keyed by its MAC address, never by its position.
void main() {
  group('dhcpReservationKey', () {
    test('is the MAC address in lower case, its octets joined by hyphens', () {
      expect(
        dhcpReservationKey(const DHCPReservation(
          macAddress: 'E6:9C:B4:4A:9E:6E',
          ipAddress: '10.175.1.72',
          description: 'Living Room TV',
        )),
        'e6-9c-b4-4a-9e-6e',
      );
    });

    test('stays the same when the name or the address changes', () {
      expect(
        dhcpReservationKey(const DHCPReservation(
          macAddress: 'A4:83:E7:11:8A:19',
          ipAddress: '10.175.1.144',
          description: 'ASTWP-028279',
        )),
        dhcpReservationKey(const DHCPReservation(
          macAddress: 'A4:83:E7:11:8A:19',
          ipAddress: '10.175.1.200',
          description: 'テレビ',
        )),
      );
    });
  });

  group('the reservation list', () {
    late MockLocalNetworkSettingsNotifier mockLocalNetworkSettingsNotifier;
    late MockDHCPReservationsNotifier mockDHCPReservationsNotifier;
    late MockDeviceFilterConfigNotifier mockDeviceFilterConfigNotifier;
    late MockDeviceManagerNotifier mockDeviceManagerNotifier;
    late MockWifiListNotifier mockWifiListNotifier;
    late MockDashboardManagerNotifier mockDashboardManagerNotifier;
    late DHCPReservationState state;

    mockDependencyRegister();

    setUp(() {
      mockLocalNetworkSettingsNotifier = MockLocalNetworkSettingsNotifier();
      mockDHCPReservationsNotifier = MockDHCPReservationsNotifier();
      mockDeviceFilterConfigNotifier = MockDeviceFilterConfigNotifier();
      mockDeviceManagerNotifier = MockDeviceManagerNotifier();
      mockWifiListNotifier = MockWifiListNotifier();
      mockDashboardManagerNotifier = MockDashboardManagerNotifier();

      final devices = DHCPReservationState.fromMap(dhcpReservationTestState);
      state = devices.copyWith(
          reservations: [devices.devices.first.copyWith(reserved: true)]);
      when(mockDHCPReservationsNotifier.build()).thenReturn(state);
      when(mockLocalNetworkSettingsNotifier.build()).thenReturn(
          LocalNetworkSettingsState.fromMap(mockLocalNetworkSettingsState));
      when(mockDeviceFilterConfigNotifier.build()).thenReturn(
          DeviceFilterConfigState.fromMap(deviceFilterConfigTestState));
      when(mockDeviceManagerNotifier.build()).thenReturn(
          DeviceManagerState.fromMap(deviceManagerCherry7TestState));
      when(mockWifiListNotifier.build())
          .thenReturn(WiFiState.fromMap(wifiListTestState));
      when(mockDashboardManagerNotifier.build()).thenReturn(
          DashboardManagerState.fromMap(dashboardManagerChrry7TestState));
      when(mockDeviceManagerNotifier.getBandConnectedBy(any))
          .thenReturn('2.4GHz');
    });

    Future<void> pumpList(WidgetTester tester, ScreenSize size) async {
      await tester.setScreenSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
        locale: const Locale('en'),
        overrides: [
          localNetworkSettingProvider
              .overrideWith(() => mockLocalNetworkSettingsNotifier),
          dhcpReservationProvider
              .overrideWith(() => mockDHCPReservationsNotifier),
          deviceFilterConfigProvider
              .overrideWith(() => mockDeviceFilterConfigNotifier),
          deviceManagerProvider.overrideWith(() => mockDeviceManagerNotifier),
          wifiListProvider.overrideWith(() => mockWifiListNotifier),
          dashboardManagerProvider
              .overrideWith(() => mockDashboardManagerNotifier),
        ],
        child: const DHCPReservationsView(),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('each row is keyed by its MAC; only a reserved one has edit',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpList(tester, device1440w);

      final found = identifierCounts([
        'dhcp-reservation-add',
        'dhcp-reservation-item-$_reserved',
        for (final key in _unreserved) 'dhcp-reservation-item-$key',
        'dhcp-reservation-edit-$_reserved',
        for (final key in _unreserved) 'dhcp-reservation-edit-$key',
        // The filter sits beside the list on a desktop.
        'dhcp-reservation-filter',
      ]);
      semantics.dispose();

      expect(found, {
        'dhcp-reservation-add': 1,
        'dhcp-reservation-item-$_reserved': 1,
        for (final key in _unreserved) 'dhcp-reservation-item-$key': 1,
        'dhcp-reservation-edit-$_reserved': 1,
        for (final key in _unreserved) 'dhcp-reservation-edit-$key': 0,
        'dhcp-reservation-filter': 0,
      });
    });

    testWidgets('a phone opens the filter by its identifier', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpList(tester, device480w);

      final found = identifierCounts(['dhcp-reservation-filter']);
      semantics.dispose();

      expect(found, {'dhcp-reservation-filter': 1});
    });

    testWidgets('a test reserves a device by its row\'s identifier',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpList(tester, device1440w);

      await tester.tap(find
          .bySemanticsIdentifier('dhcp-reservation-item-a4-83-e7-11-8a-19'));
      await tester.pumpAndSettle();
      semantics.dispose();

      final tapped =
          verify(mockDHCPReservationsNotifier.updateReservations(captureAny))
              .captured
              .single as ReservedListItem;
      expect(tapped.data.macAddress, 'A4:83:E7:11:8A:19');
    });

    for (final (action, id) in [
      ('adding', 'dhcp-reservation-add'),
      ('editing', 'dhcp-reservation-edit-$_reserved'),
    ]) {
      testWidgets('the dialog for $action has every field', (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpList(tester, device1440w);

        await tester.tap(find.bySemanticsIdentifier(id));
        await tester.pumpAndSettle();
        final found = identifierCounts(_dialogIds);
        semantics.dispose();

        expect(found.values, everyElement(1), reason: '$found');
      });
    }
  });
}
