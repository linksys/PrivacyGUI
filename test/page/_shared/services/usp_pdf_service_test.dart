import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/page/_shared/models/wifi_band.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/models/system_info_ui_model.dart';
import 'package:privacy_gui/page/_shared/models/wifi_radio_ui_model.dart';
import 'package:privacy_gui/page/_shared/services/usp_pdf_service.dart';
import 'package:privacy_gui/page/admin/providers/system_info_data_provider.dart';
import 'package:privacy_gui/page/dmz/models/dmz_ui_model.dart';

import '../../../mocks/test_data/devices_test_data.dart';
import '../../../mocks/test_data/firmware_update_test_data.dart';

class MockUspClient extends Mock implements UspClient {}

/// First tests for [UspPdfService]. The subject is the firmware-image list on
/// page 1 of the support report: it prints one row per
/// `SystemInfoUIModel.firmwareImages` entry unconditionally, so a virtual `ota`
/// instance reaching that model would be printed as a third firmware image with
/// the upgradeable version in the version column.
void main() {
  final systemInfoResponse = <String, dynamic>{
    'Device.DeviceInfo.Manufacturer': 'Linksys',
    'Device.DeviceInfo.ModelName': 'M60TB',
    'Device.DeviceInfo.SerialNumber': 'SN123',
    'Device.DeviceInfo.HardwareVersion': '1.0',
    'Device.DeviceInfo.SoftwareVersion': '2.0.1.26091007',
    'Device.DeviceInfo.UpTime': '86400',
    'Device.DeviceInfo.MemoryStatus.Total': '512000',
    'Device.DeviceInfo.MemoryStatus.Free': '256000',
    'Device.DeviceInfo.ProcessStatus.CPUUsage': '25',
    'Device.DeviceInfo.ActiveFirmwareImage':
        'Device.DeviceInfo.FirmwareImage.1.',
    'Device.DeviceInfo.BootFirmwareImage': 'Device.DeviceInfo.FirmwareImage.1.',
  };

  group('firmwareImageRows', () {
    test('prints one row per image, labelled by name', () {
      final rows = UspPdfService.firmwareImageRows([
        FirmwareImageUIModel(
          rowId: uspRowId('Device.DeviceInfo.FirmwareImage.1.'),
          name: '2.0.1',
          version: '2.0.1.26091007',
          status: 'Active',
          available: true,
          isActive: true,
          isBootTarget: true,
        ),
      ]);

      expect(rows, hasLength(1));
      expect(rows.single.label, '  2.0.1');
      expect(rows.single.value, '2.0.1.26091007 (Active, Boot)');
    });

    test('falls back to the instance path when the image has no name', () {
      final rows = UspPdfService.firmwareImageRows([
        FirmwareImageUIModel(
          rowId: uspRowId('Device.DeviceInfo.FirmwareImage.2.'),
          name: '',
          version: '',
          status: 'Available',
          available: true,
        ),
      ]);

      expect(rows.single.label, '  Device.DeviceInfo.FirmwareImage.2.');
    });

    test('an empty version is printed as a normal state, not a failure', () {
      // A non-active bank cannot report its version — confirmed with firmware,
      // so the report must not read as a read error.
      final rows = UspPdfService.firmwareImageRows([
        FirmwareImageUIModel(
          rowId: uspRowId('Device.DeviceInfo.FirmwareImage.2.'),
          name: 'fw2',
          version: '',
          status: 'Available',
          available: true,
        ),
      ]);

      expect(rows, hasLength(1));
      expect(rows.single.value, isEmpty);
    });
  });

  group('firmware list on a three-instance router', () {
    late MockUspClient mockUsp;

    setUp(() {
      mockUsp = MockUspClient();
      when(() => mockUsp.get(any())).thenAnswer((_) async {
        final paths = _.positionalArguments[0] as List;
        if (paths.any((p) => p.toString().contains('Manufacturer'))) {
          return systemInfoResponse;
        } else if (paths
            .any((p) => p.toString().contains('FirmwareImage.*.'))) {
          return FirmwareUpdateTestData.threeInstanceResponse(
            otaAvailable: true,
            otaVersion: '2.0.1.26091009',
          );
        }
        return <String, dynamic>{};
      });
    });

    test('the report lists 2 firmware images, not 3', () async {
      final container = ProviderContainer(
        overrides: [uspClientProvider.overrideWithValue(mockUsp)],
      );
      addTearDown(container.dispose);

      final data = await container.read(systemInfoDataProvider.future);
      final rows = UspPdfService.firmwareImageRows(data.model.firmwareImages);

      expect(rows, hasLength(2));
      expect(
        rows.map((r) => r.value).join('\n'),
        isNot(contains('2.0.1.26091009')),
        reason: 'the version the router could update to is not a firmware '
            'image the router holds',
      );
    });
  });

  // #1838: a device with no IPv4 prints the app's placeholder.
  group('deviceTableRows', () {
    test('a device with no IPv4 prints "-" in the IP column', () {
      final rows = UspPdfService.deviceTableRows([
        DevicesTestData.createWifiClient(mac: DevicesTestData.clientMac1),
        DevicesTestData.createWifiClient(
            mac: DevicesTestData.clientMac2, ip: ''),
      ], isOnline: true);

      expect(rows.map((r) => r[2]).toList(), [DevicesTestData.clientIp1, '-']);
    });

    test('so does an offline one', () {
      final rows = UspPdfService.deviceTableRows([
        DevicesTestData.createWiredClient(
            mac: DevicesTestData.clientMac2, ip: ''),
      ], isOnline: false);

      expect(rows.single, hasLength(3));
      expect(rows.single[2], '-');
    });
  });

  // #1121: a node's client list holds offline clients too. The PDF printed
  // its length, so the Devices column over-reported against the active-only
  // count the report used before PR #1068.
  group('meshTopologyRows', () {
    test('the Devices column counts online clients only', () {
      final rows = UspPdfService.meshTopologyRows([
        DevicesTestData.createMaster(
          friendlyName: 'Living Room',
          connectedClients: [
            DevicesTestData.createWifiClient(mac: DevicesTestData.clientMac1),
            DevicesTestData.createWiredClient(mac: DevicesTestData.clientMac2),
            DevicesTestData.createOfflineClient(
                mac: DevicesTestData.clientMac3),
          ],
        ),
        DevicesTestData.createWifiSlave(
          friendlyName: 'Office',
          connectedClients: [
            DevicesTestData.createOfflineClient(
                mac: DevicesTestData.clientMac4),
          ],
        ),
      ]);

      expect(rows.map((r) => r.last).toList(), ['2', '0'],
          reason: 'two of the master\'s three clients are online, and none of '
              'the extender\'s one');
    });

    test('prints name, role, model and firmware beside the count', () {
      final rows = UspPdfService.meshTopologyRows([
        DevicesTestData.createMaster(friendlyName: 'Living Room'),
        // Online: a DataElements ID. Without one, `livenessKnown: true` makes
        // the builder's slave the offline shape.
        DevicesTestData.createWifiSlave(
          friendlyName: 'Office',
          dataElementsId: DevicesTestData.slaveMac1,
        ),
      ]);

      expect(rows.first, [
        'Living Room',
        'Master',
        DevicesTestData.defaultModel,
        DevicesTestData.defaultSoftwareVersion,
        '0',
      ]);
      expect(rows.last[1], 'Extender');
    });

    // #1443: the table has no status column, so an offline extender says so in
    // its role; otherwise its empty model and firmware read as a node that
    // reports nothing rather than one that is not there.
    test('an offline extender says so in its role (#1443)', () {
      final rows = UspPdfService.meshTopologyRows([
        DevicesTestData.createMaster(friendlyName: 'Living Room'),
        DevicesTestData.createOfflineSlave(friendlyName: 'Office'),
      ]);

      expect(rows.last[0], 'Office');
      expect(rows.last[1], 'Extender (Offline)');
    });
  });

  // #1775: a DMZ host given by MAC leaves DestIP empty, so a report that
  // printed the IP alone showed an empty destination.
  group('dmzRows', () {
    List<(String, String)> rowsOf(DmzUIModel dmz) =>
        UspPdfService.dmzRows(dmz).map((r) => (r.label, r.value)).toList();

    test('a DMZ host given by MAC is printed as the destination MAC', () {
      expect(
        rowsOf(const DmzUIModel(
          isEnabled: true,
          destinationType: DmzDestinationType.mac,
          destIp: '',
          destMac: 'AA:BB:CC:DD:EE:01',
          sourceType: DmzSourceType.any,
          sourcePrefix: '',
        )),
        [
          ('Status', 'Enabled'),
          ('Destination MAC', 'AA:BB:CC:DD:EE:01'),
          ('Source', 'Any'),
        ],
      );
    });

    test('a DMZ host given by IP is printed as the destination IP', () {
      expect(
        rowsOf(const DmzUIModel(
          isEnabled: true,
          destIp: '192.168.1.50',
          sourceType: DmzSourceType.cidr,
          sourcePrefix: '10.0.0.0/8',
        )),
        [
          ('Status', 'Enabled'),
          ('Destination IP', '192.168.1.50'),
          ('Source', '10.0.0.0/8'),
        ],
      );
    });

    test('a disabled DMZ prints its status alone', () {
      expect(rowsOf(const DmzUIModel.disabled()), [('Status', 'Disabled')]);
    });
  });

  // #1782: the 5 GHz radio is set to 40 and hostapd's 20/40 MHz coexistence
  // check moved it to 36. The report says where the radio is.
  group('wifiRadioRows', () {
    WifiRadioUIModel radio({int? channelInUse}) => WifiRadioUIModel(
          rowId: uspRowId('Device.WiFi.Radio.2.'),
          band: '5GHz',
          wifiBand: WifiBand.ghz5,
          enable: true,
          transmitPower: -1,
          maxBitRate: 2400,
          channel: 40,
          channelInUse: channelInUse,
          autoChannelEnable: false,
          channelBandwidth: '80MHz',
          supportedStandards: 'a,n,ac,ax',
        );

    String channelRow(WifiRadioUIModel r) => UspPdfService.wifiRadioRows(r)
        .singleWhere((row) => row.label == 'Channel')
        .value;

    test('the Channel row is the channel the radio is on', () {
      expect(channelRow(radio(channelInUse: 36)), '36');
    });

    test('an unknown channel in use is "--", not the configured one', () {
      expect(channelRow(radio(channelInUse: null)), '--');
    });
  });
}
