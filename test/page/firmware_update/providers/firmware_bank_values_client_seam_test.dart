import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/admin/services/usp_system_info_data_service.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_image_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_banks_data_provider.dart';
import 'package:privacy_gui/page/firmware_update/services/firmware_banks_data_service.dart';
import 'package:privacy_gui/page/firmware_update/services/usp_firmware_update_service.dart';

import '../../../mocks/test_data/firmware_update_test_data.dart';

class _MockUspClient extends Mock implements UspClient {}

/// A bank row as the router reports it.
typedef _Row = ({
  int i,
  String? alias,
  String status,
  bool available,
  String version
});

/// [rows] as the router's `Device.DeviceInfo.FirmwareImage.{i}.` leaves.
Map<String, dynamic> _leaves(List<_Row> rows) => {
      for (final r in rows) ...{
        if (r.alias != null)
          'Device.DeviceInfo.FirmwareImage.${r.i}.Alias': r.alias,
        'Device.DeviceInfo.FirmwareImage.${r.i}.Name': 'image ${r.i}',
        'Device.DeviceInfo.FirmwareImage.${r.i}.Version': r.version,
        'Device.DeviceInfo.FirmwareImage.${r.i}.Status': r.status,
        'Device.DeviceInfo.FirmwareImage.${r.i}.Available': r.available,
      },
    };

/// fw1 and fw2 as the router names them, with the status [fw2] reports and fw1
/// `Active`.
Map<String, dynamic> _fw2Reports(String fw2) => _leaves([
      (i: 1, alias: 'fw1', status: 'Active', available: true, version: '2.0.1'),
      (i: 2, alias: 'fw2', status: fw2, available: true, version: ''),
      (i: 3, alias: 'ota', status: 'NoImage', available: false, version: ''),
    ]);

/// Each bank as a page reads it: `instance:Status`, `*` when it is the active
/// one, `(ota)` when it is the virtual OTA row.
String _rows(Iterable<FirmwareImageUIModel> banks) => banks
    .map((b) =>
        '${b.instance}:${b.status}${b.isActive ? '*' : ''}${b.isOta ? '(ota)' : ''}')
    .join(' ');

/// What the firmware pages read from the bank table (#2189): the status card's
/// banks and active marker, the OTA card's offer, the banner, the mascot.
String _pageView(FirmwareBanksData d) => [
      'rows ${_rows(d.banks)}',
      'physical ${d.physicalBanks.map((b) => b.instance).join(',')}',
      'ota ${d.otaInstance?.instance}',
      'active ${d.activeBank?.instance}',
      'available ${d.availableBank?.instance}',
      'offer ${d.hasOtaOffer} ${d.otaOfferedVersion}',
    ].join(' | ');

/// Which bank is the OTA one and which is active, from each value the router
/// sends, read through the real services over a mocked [UspClient] (#2189).
/// Pinned on `d671ab46b` before those two readings moved into the services, so
/// the move cannot change a page without failing here.
void main() {
  late _MockUspClient usp;
  late Map<String, dynamic> router;

  setUpAll(() => registerFallbackValue(<String>[]));

  setUp(() {
    usp = _MockUspClient();
    router = {};
    Future<Map<String, dynamic>> answer(Invocation _) async => router;
    when(() => usp.get(any())).thenAnswer(answer);
    when(() => usp.get(any(), priority: any(named: 'priority')))
        .thenAnswer(answer);
  });

  final cases = <String, Map<String, dynamic>>{
    'fw1 active, fw2 spare, no OTA image':
        FirmwareUpdateTestData.threeInstanceResponse(),
    'an OTA offer newer than the active bank':
        FirmwareUpdateTestData.threeInstanceResponse(
            otaAvailable: true, otaVersion: '2.0.2.26120101'),
    'an OTA row carrying the version already running':
        FirmwareUpdateTestData.threeInstanceResponse(
            otaAvailable: true, otaVersion: '2.0.1.26091007'),
    'no Alias at all (no fwup stack)':
        FirmwareUpdateTestData.dualBankResponse(),
    'the banks flipped: fw2 active': _leaves([
      (i: 1, alias: 'fw1', status: 'Available', available: true, version: ''),
      (i: 2, alias: 'fw2', status: 'Active', available: true, version: '2.0.2'),
      (i: 3, alias: 'ota', status: 'NoImage', available: false, version: ''),
    ]),
    'both banks Active': _leaves([
      (i: 1, alias: 'fw1', status: 'Active', available: true, version: '2.0.1'),
      (i: 2, alias: 'fw2', status: 'Active', available: true, version: '2.0.2'),
    ]),
    'Active in lower case': _leaves([
      (i: 1, alias: 'fw1', status: 'active', available: true, version: '2.0.1'),
      (i: 2, alias: 'fw2', status: 'Available', available: true, version: ''),
    ]),
    'the OTA row itself reports Active': _leaves([
      (
        i: 1,
        alias: 'fw1',
        status: 'Available',
        available: true,
        version: '2.0.1'
      ),
      (i: 3, alias: 'ota', status: 'Active', available: true, version: '2.0.2'),
    ]),
    'OTA in upper case': _leaves([
      (i: 1, alias: 'fw1', status: 'Active', available: true, version: '2.0.1'),
      (
        i: 3,
        alias: 'OTA',
        status: 'Available',
        available: true,
        version: '2.0.2'
      ),
    ]),
    'a row with nothing but Alias=ota':
        FirmwareUpdateTestData.otaAliasOnlyResponse(),
    for (final status in const [
      'NoImage',
      'Downloading',
      'Validating',
      'Available',
      'DownloadFailed',
      'ValidationFailed',
      'InstallationFailed',
      'ActivationFailed',
      'Standby',
    ])
      'fw2 reports $status': _fw2Reports(status),
  };

  group('the bank table the firmware pages read', () {
    for (final MapEntry(key: name, value: leaves) in cases.entries) {
      test(name, () async {
        router = leaves;
        final container = ProviderContainer(overrides: [
          firmwareBanksDataServiceProvider
              .overrideWithValue(FirmwareBanksDataService(usp)),
        ]);
        addTearDown(container.dispose);

        final data = await container.read(firmwareBanksDataProvider.future);

        expect(_pageView(data), _tableViews[name]);
      });
    }
  });

  group('the rows the OTA check picks its row from', () {
    for (final MapEntry(key: name, value: leaves) in cases.entries) {
      test(name, () async {
        router = leaves;

        final banks = await UspFirmwareUpdateService(usp).fetchAllBanks();

        expect(_rows(banks), _otaCheckRows[name]);
      });
    }
  });

  group('the admin card, before the bank table has loaded', () {
    for (final MapEntry(key: name, value: leaves) in cases.entries) {
      test(name, () async {
        router = {
          ..._systemInfo,
          ...leaves,
        };

        final info = await UspSystemInfoDataService(usp).fetch();

        expect(
          info.firmwareImages
              .map((f) => '${f.name}:${f.status}${f.isActive ? '*' : ''}')
              .join(' '),
          _adminRows[name],
        );
      });
    }
  });
}

/// The rest of `Device.DeviceInfo.` the admin read needs, with image 1 active.
const _systemInfo = <String, dynamic>{
  'Device.DeviceInfo.Manufacturer': 'Linksys',
  'Device.DeviceInfo.ModelName': 'M60TB',
  'Device.DeviceInfo.SerialNumber': 'SN123',
  'Device.DeviceInfo.HardwareVersion': '1.0',
  'Device.DeviceInfo.SoftwareVersion': '2.0.1',
  'Device.DeviceInfo.UpTime': '86400',
  'Device.DeviceInfo.MemoryStatus.Total': '512000',
  'Device.DeviceInfo.MemoryStatus.Free': '256000',
  'Device.DeviceInfo.ProcessStatus.CPUUsage': '25',
  'Device.DeviceInfo.ActiveFirmwareImage': 'Device.DeviceInfo.FirmwareImage.1.',
  'Device.DeviceInfo.BootFirmwareImage': 'Device.DeviceInfo.FirmwareImage.1.',
};

// Read from a run on the base (d671ab46b).
// Each page's reading of every router answer above. A case missing here fails.
const _tableViews = <String, String>{
  "fw1 active, fw2 spare, no OTA image":
      "rows 1:Active* 2:Available 3:NoImage(ota) | physical 1,2 | ota 3 | active 1 | available 2 | offer false null",
  "an OTA offer newer than the active bank":
      "rows 1:Active* 2:Available 3:Available(ota) | physical 1,2 | ota 3 | active 1 | available 2 | offer true 2.0.2.26120101",
  "an OTA row carrying the version already running":
      "rows 1:Active* 2:Available 3:Available(ota) | physical 1,2 | ota 3 | active 1 | available 2 | offer false null",
  "no Alias at all (no fwup stack)":
      "rows 1:Active* 2:Available | physical 1,2 | ota null | active 1 | available 2 | offer false null",
  "the banks flipped: fw2 active":
      "rows 1:Available 2:Active* 3:NoImage(ota) | physical 1,2 | ota 3 | active 2 | available 1 | offer false null",
  "both banks Active":
      "rows 1:Active* 2:Active* | physical 1,2 | ota null | active 1 | available null | offer false null",
  "Active in lower case":
      "rows 1:active 2:Available | physical 1,2 | ota null | active null | available 1 | offer false null",
  "the OTA row itself reports Active":
      "rows 1:Available 3:Active*(ota) | physical 1 | ota 3 | active null | available 1 | offer true 2.0.2",
  "OTA in upper case":
      "rows 1:Active* 3:Available | physical 1,3 | ota null | active 1 | available 3 | offer false null",
  "a row with nothing but Alias=ota":
      "rows 3:(ota) | physical  | ota 3 | active null | available null | offer false null",
  "fw2 reports NoImage":
      "rows 1:Active* 2:NoImage 3:NoImage(ota) | physical 1,2 | ota 3 | active 1 | available 2 | offer false null",
  "fw2 reports Downloading":
      "rows 1:Active* 2:Downloading 3:NoImage(ota) | physical 1,2 | ota 3 | active 1 | available 2 | offer false null",
  "fw2 reports Validating":
      "rows 1:Active* 2:Validating 3:NoImage(ota) | physical 1,2 | ota 3 | active 1 | available 2 | offer false null",
  "fw2 reports Available":
      "rows 1:Active* 2:Available 3:NoImage(ota) | physical 1,2 | ota 3 | active 1 | available 2 | offer false null",
  "fw2 reports DownloadFailed":
      "rows 1:Active* 2:DownloadFailed 3:NoImage(ota) | physical 1,2 | ota 3 | active 1 | available 2 | offer false null",
  "fw2 reports ValidationFailed":
      "rows 1:Active* 2:ValidationFailed 3:NoImage(ota) | physical 1,2 | ota 3 | active 1 | available 2 | offer false null",
  "fw2 reports InstallationFailed":
      "rows 1:Active* 2:InstallationFailed 3:NoImage(ota) | physical 1,2 | ota 3 | active 1 | available 2 | offer false null",
  "fw2 reports ActivationFailed":
      "rows 1:Active* 2:ActivationFailed 3:NoImage(ota) | physical 1,2 | ota 3 | active 1 | available 2 | offer false null",
  "fw2 reports Standby":
      "rows 1:Active* 2:Standby 3:NoImage(ota) | physical 1,2 | ota 3 | active 1 | available 2 | offer false null",
};

const _otaCheckRows = <String, String>{
  "fw1 active, fw2 spare, no OTA image": "1:Active* 2:Available 3:NoImage(ota)",
  "an OTA offer newer than the active bank":
      "1:Active* 2:Available 3:Available(ota)",
  "an OTA row carrying the version already running":
      "1:Active* 2:Available 3:Available(ota)",
  "no Alias at all (no fwup stack)": "1:Active* 2:Available",
  "the banks flipped: fw2 active": "1:Available 2:Active* 3:NoImage(ota)",
  "both banks Active": "1:Active* 2:Active*",
  "Active in lower case": "1:active 2:Available",
  "the OTA row itself reports Active": "1:Available 3:Active*(ota)",
  "OTA in upper case": "1:Active* 3:Available",
  "a row with nothing but Alias=ota": "3:(ota)",
  "fw2 reports NoImage": "1:Active* 2:NoImage 3:NoImage(ota)",
  "fw2 reports Downloading": "1:Active* 2:Downloading 3:NoImage(ota)",
  "fw2 reports Validating": "1:Active* 2:Validating 3:NoImage(ota)",
  "fw2 reports Available": "1:Active* 2:Available 3:NoImage(ota)",
  "fw2 reports DownloadFailed": "1:Active* 2:DownloadFailed 3:NoImage(ota)",
  "fw2 reports ValidationFailed": "1:Active* 2:ValidationFailed 3:NoImage(ota)",
  "fw2 reports InstallationFailed":
      "1:Active* 2:InstallationFailed 3:NoImage(ota)",
  "fw2 reports ActivationFailed": "1:Active* 2:ActivationFailed 3:NoImage(ota)",
  "fw2 reports Standby": "1:Active* 2:Standby 3:NoImage(ota)",
};

const _adminRows = <String, String>{
  "fw1 active, fw2 spare, no OTA image": "2.0.1:Active* :Available",
  "an OTA offer newer than the active bank": "2.0.1:Active* :Available",
  "an OTA row carrying the version already running": "2.0.1:Active* :Available",
  "no Alias at all (no fwup stack)": "Bank1:Active* Bank2:Available",
  "the banks flipped: fw2 active": "image 1:Available* image 2:Active",
  "both banks Active": "image 1:Active* image 2:Active",
  "Active in lower case": "image 1:active* image 2:Available",
  "the OTA row itself reports Active": "image 1:Available*",
  "OTA in upper case": "image 1:Active* image 3:Available",
  "a row with nothing but Alias=ota": "",
  "fw2 reports NoImage": "image 1:Active* image 2:NoImage",
  "fw2 reports Downloading": "image 1:Active* image 2:Downloading",
  "fw2 reports Validating": "image 1:Active* image 2:Validating",
  "fw2 reports Available": "image 1:Active* image 2:Available",
  "fw2 reports DownloadFailed": "image 1:Active* image 2:DownloadFailed",
  "fw2 reports ValidationFailed": "image 1:Active* image 2:ValidationFailed",
  "fw2 reports InstallationFailed":
      "image 1:Active* image 2:InstallationFailed",
  "fw2 reports ActivationFailed": "image 1:Active* image 2:ActivationFailed",
  "fw2 reports Standby": "image 1:Active* image 2:Standby",
};
