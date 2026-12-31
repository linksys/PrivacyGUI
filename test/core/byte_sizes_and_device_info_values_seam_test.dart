import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/session/services/session_service.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/devices/views/components/device_data_used_tiles.dart';
import 'package:privacy_gui/page/firmware_update/localizations/firmware_failure_localizations.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_failure.dart';
import 'package:privacy_gui/page/system_log/models/log_file_ui_model.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../mocks/test_data/devices_test_data.dart';
import '../mocks/test_data/system_info_test_data.dart';
import '../util/diagnostics_seam.dart' show screenOf;

class _MockUspClient extends Mock implements UspClient {}

final _theme = AppTheme.create(
  brightness: Brightness.light,
  seedColor: Colors.blue,
  designThemeBuilder: (c) => CustomDesignTheme.fromJson({'style': 'flat'}),
);

/// Byte counts across the unit steps and the one-decimal boundary (below 10
/// of a unit), and past the largest unit.
const _bytes = <int>[
  -1,
  0,
  1,
  9,
  10,
  1023,
  1024,
  1536,
  10239,
  10240,
  10752,
  1048575,
  1048576,
  10433331,
  536870912,
  1073741824,
  1099511627776,
  1125899906842624,
];

/// What the router reports for `Device.DeviceInfo.*` and
/// `Device.LocalAgent.EndpointID`; null leaves the leaf out, and a thrown
/// EndpointID read is `throwEndpoint`.
typedef _Identity = ({
  Map<String, dynamic> deviceInfo,
  Object? endpointId,
  bool throwEndpoint,
});

Map<String, dynamic> _deviceInfo({
  Object? baseMac,
  bool withManufacturer = true,
}) =>
    {
      if (withManufacturer) 'Device.DeviceInfo.Manufacturer': 'Linksys',
      'Device.DeviceInfo.ModelName': 'M60',
      'Device.DeviceInfo.SerialNumber': '65G10M2CE00180',
      'Device.DeviceInfo.HardwareVersion': '1',
      'Device.DeviceInfo.SoftwareVersion': '2.0.4.26120404',
      'Device.DeviceInfo.UpTime': '3600',
      'Device.DeviceInfo.MemoryStatus.Total': '524288',
      'Device.DeviceInfo.MemoryStatus.Free': '262144',
      'Device.DeviceInfo.ProcessStatus.CPUUsage': '12',
      'Device.DeviceInfo.ActiveFirmwareImage':
          'Device.DeviceInfo.FirmwareImage.1',
      'Device.DeviceInfo.BootFirmwareImage':
          'Device.DeviceInfo.FirmwareImage.1',
      if (baseMac != null)
        'Device.DeviceInfo.X_LINKSYS_BaseMACAddress': baseMac,
    };

final _identities = <String, _Identity>{
  'every leaf, lower-case MAC, prefixed UUID': (
    deviceInfo: _deviceInfo(baseMac: '74:12:13:21:55:02'),
    endpointId: 'uuid::0f1e2d3c-4b5a-6978-8796-a5b4c3d2e1f0',
    throwEndpoint: false,
  ),
  'no MAC leaf, UUID without prefix': (
    deviceInfo: _deviceInfo(),
    endpointId: 'ABCDEF',
    throwEndpoint: false,
  ),
  'empty MAC and UUID': (
    deviceInfo: _deviceInfo(baseMac: ''),
    endpointId: '',
    throwEndpoint: false,
  ),
  'the UUID read fails': (
    deviceInfo: _deviceInfo(baseMac: 'AA:BB:CC:DD:EE:FF'),
    endpointId: null,
    throwEndpoint: true,
  ),
  'a required leaf missing': (
    deviceInfo: _deviceInfo(withManufacturer: false),
    endpointId: 'uuid::x',
    throwEndpoint: false,
  ),
};

/// Byte sizes as the pages print them, and the device identity a session
/// reads, through entry points that stay as they are while the formatter
/// stops wrapping the codegen and the identity mapping leaves the model
/// (#2220): the system info model's figures, a log file's size, the firmware
/// file-size failures, a device's data-used tiles, and `SessionService`
/// over a mocked [UspClient].
///
/// Pinned on `f164885a9`.
void main() {
  setUpAll(() => registerFallbackValue(<String>[]));

  group('byte sizes', () {
    test('the system info model: total memory', () {
      pin('bytes', 'system info', [
        for (final b in _bytes)
          '$b: ${SystemInfoTestData.create(totalMemoryBytes: b).formattedTotalMemory}',
      ]);
    });

    test('a log file: its size', () {
      pin('bytes', 'log file', [
        for (final b in _bytes)
          '$b: ${LogFileUIModel(rowId: uspRowId('Device.DeviceInfo.VendorLogFile.1.'), name: 'log', maximumSize: b, persistent: false).formattedSize}',
      ]);
    });

    testWidgets('the firmware file-size failures', (tester) async {
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(builder: (c) {
          context = c;
          return const SizedBox();
        }),
      ));
      pin('bytes', 'firmware', [
        for (final b in _bytes) ...[
          '$b small: ${localizeFirmwareFailure(context, FirmwareFailure.fileTooSmall(sizeBytes: b))}',
          '$b large: ${localizeFirmwareFailure(context, FirmwareFailure.fileTooLarge(sizeBytes: b))}',
        ],
      ]);
    });

    testWidgets('a device\'s data-used tiles, per interface', (tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final out = <String>[];
      for (final (i, b) in _bytes.indexed) {
        final device = DevicesTestData.createMultiInterfaceClient(
          additionalInterfaces: [
            DevicesTestData.createWiredInterface(
                bytesReceived: b, bytesSent: i.isEven ? null : 1),
          ],
        ).copyWith(bytesReceived: 1024, bytesSent: b);
        // A new tree each time, so no popup stays open from the last one.
        await tester.pumpWidget(MaterialApp(
          key: ValueKey(i),
          theme: _theme,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
                child: DeviceDataUsedTiles(device: device)),
          ),
        ));
        await tester.pumpAndSettle();
        // Each interface's own figures open from the (i) on tap.
        await tester.tap(find.byIcon(Icons.info_outline));
        await tester.pumpAndSettle();
        out.add(
            '$b: ${screenOf(tester, find.byType(Overlay).first).join(' | ')}');
      }
      pin('bytes', 'data used', out);
    });
  });

  group('device identity', () {
    for (final MapEntry(key: name, value: c) in _identities.entries) {
      test('SessionService: $name', () async {
        final usp = _MockUspClient();
        when(() => usp.isAuthenticated).thenReturn(true);
        when(() => usp.get(any())).thenAnswer((inv) async {
          final paths = inv.positionalArguments[0] as List<String>;
          if (paths.length == 1 &&
              paths.single == 'Device.LocalAgent.EndpointID') {
            if (c.throwEndpoint) throw Exception('no such path');
            return {
              if (c.endpointId != null)
                'Device.LocalAgent.EndpointID': c.endpointId,
            };
          }
          return c.deviceInfo;
        });
        final String result;
        try {
          final info = await SessionService(usp).forceFetchDeviceInfo();
          result = jsonEncode(info.toJson());
        } catch (e) {
          pin('identity', name, ['${e.runtimeType}: $e']);
          return;
        }
        pin('identity', name, [result]);
      });
    }
  });
}

/// Compares [actual] with what the base showed for [kind] / [name].
void pin(String kind, String name, List<String> actual) {
  final expected = _expected[kind]?[name];
  expect(expected, isNotNull, reason: 'no expectation for $kind / $name');
  expect(actual, expected);
}

// Read from a run on the base (f164885a9). A case missing here fails.
const _expected = <String, Map<String, List<String>>>{
  'bytes': {
    'system info': [
      '-1: -1.0 B',
      '0: 0.0 B',
      '1: 1.0 B',
      '9: 9.0 B',
      '10: 10 B',
      '1023: 1023 B',
      '1024: 1.0 KB',
      '1536: 1.5 KB',
      '10239: 10.0 KB',
      '10240: 10 KB',
      '10752: 11 KB',
      '1048575: 1024 KB',
      '1048576: 1.0 MB',
      '10433331: 9.9 MB',
      '536870912: 512 MB',
      '1073741824: 1.0 GB',
      '1099511627776: 1.0 TB',
      '1125899906842624: 1024 TB',
    ],
    'log file': [
      '-1: Unknown',
      '0: Unknown',
      '1: 1.0 B',
      '9: 9.0 B',
      '10: 10 B',
      '1023: 1023 B',
      '1024: 1.0 KB',
      '1536: 1.5 KB',
      '10239: 10.0 KB',
      '10240: 10 KB',
      '10752: 11 KB',
      '1048575: 1024 KB',
      '1048576: 1.0 MB',
      '10433331: 9.9 MB',
      '536870912: 512 MB',
      '1073741824: 1.0 GB',
      '1099511627776: 1.0 TB',
      '1125899906842624: 1024 TB',
    ],
    'firmware': [
      '-1 small: That file is only -1.0 B, too small to be a firmware image.',
      '-1 large: That file is -1.0 B, too large to be a firmware image.',
      '0 small: That file is only 0.0 B, too small to be a firmware image.',
      '0 large: That file is 0.0 B, too large to be a firmware image.',
      '1 small: That file is only 1.0 B, too small to be a firmware image.',
      '1 large: That file is 1.0 B, too large to be a firmware image.',
      '9 small: That file is only 9.0 B, too small to be a firmware image.',
      '9 large: That file is 9.0 B, too large to be a firmware image.',
      '10 small: That file is only 10 B, too small to be a firmware image.',
      '10 large: That file is 10 B, too large to be a firmware image.',
      '1023 small: That file is only 1023 B, too small to be a firmware image.',
      '1023 large: That file is 1023 B, too large to be a firmware image.',
      '1024 small: That file is only 1.0 KB, too small to be a firmware image.',
      '1024 large: That file is 1.0 KB, too large to be a firmware image.',
      '1536 small: That file is only 1.5 KB, too small to be a firmware image.',
      '1536 large: That file is 1.5 KB, too large to be a firmware image.',
      '10239 small: That file is only 10.0 KB, too small to be a firmware image.',
      '10239 large: That file is 10.0 KB, too large to be a firmware image.',
      '10240 small: That file is only 10 KB, too small to be a firmware image.',
      '10240 large: That file is 10 KB, too large to be a firmware image.',
      '10752 small: That file is only 11 KB, too small to be a firmware image.',
      '10752 large: That file is 11 KB, too large to be a firmware image.',
      '1048575 small: That file is only 1024 KB, too small to be a firmware image.',
      '1048575 large: That file is 1024 KB, too large to be a firmware image.',
      '1048576 small: That file is only 1.0 MB, too small to be a firmware image.',
      '1048576 large: That file is 1.0 MB, too large to be a firmware image.',
      '10433331 small: That file is only 9.9 MB, too small to be a firmware image.',
      '10433331 large: That file is 9.9 MB, too large to be a firmware image.',
      '536870912 small: That file is only 512 MB, too small to be a firmware image.',
      '536870912 large: That file is 512 MB, too large to be a firmware image.',
      '1073741824 small: That file is only 1.0 GB, too small to be a firmware image.',
      '1073741824 large: That file is 1.0 GB, too large to be a firmware image.',
      '1099511627776 small: That file is only 1.0 TB, too small to be a firmware image.',
      '1099511627776 large: That file is 1.0 TB, too large to be a firmware image.',
      '1125899906842624 small: That file is only 1024 TB, too small to be a firmware image.',
      '1125899906842624 large: That file is 1024 TB, too large to be a firmware image.',
    ],
    'data used': [
      '-1: icon:arrow_downward | Download | 1023 B | icon:arrow_upward | Upload | -1.0 B | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | -1.0 B | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | -1.0 B | icon:arrow_upward | —',
      '0: icon:arrow_downward | Download | 1.0 KB | icon:arrow_upward | Upload | 1.0 B | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 0.0 B | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 0.0 B | icon:arrow_upward | 1.0 B',
      '1: icon:arrow_downward | Download | 1.0 KB | icon:arrow_upward | Upload | 1.0 B | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 1.0 B | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 1.0 B | icon:arrow_upward | —',
      '9: icon:arrow_downward | Download | 1.0 KB | icon:arrow_upward | Upload | 10 B | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 9.0 B | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 9.0 B | icon:arrow_upward | 1.0 B',
      '10: icon:arrow_downward | Download | 1.0 KB | icon:arrow_upward | Upload | 10 B | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 10 B | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 10 B | icon:arrow_upward | —',
      '1023: icon:arrow_downward | Download | 2.0 KB | icon:arrow_upward | Upload | 1.0 KB | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 1023 B | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 1023 B | icon:arrow_upward | 1.0 B',
      '1024: icon:arrow_downward | Download | 2.0 KB | icon:arrow_upward | Upload | 1.0 KB | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 1.0 KB | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 1.0 KB | icon:arrow_upward | —',
      '1536: icon:arrow_downward | Download | 2.5 KB | icon:arrow_upward | Upload | 1.5 KB | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 1.5 KB | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 1.5 KB | icon:arrow_upward | 1.0 B',
      '10239: icon:arrow_downward | Download | 11 KB | icon:arrow_upward | Upload | 10.0 KB | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 10.0 KB | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 10.0 KB | icon:arrow_upward | —',
      '10240: icon:arrow_downward | Download | 11 KB | icon:arrow_upward | Upload | 10 KB | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 10 KB | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 10 KB | icon:arrow_upward | 1.0 B',
      '10752: icon:arrow_downward | Download | 12 KB | icon:arrow_upward | Upload | 11 KB | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 11 KB | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 11 KB | icon:arrow_upward | —',
      '1048575: icon:arrow_downward | Download | 1.0 MB | icon:arrow_upward | Upload | 1.0 MB | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 1024 KB | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 1024 KB | icon:arrow_upward | 1.0 B',
      '1048576: icon:arrow_downward | Download | 1.0 MB | icon:arrow_upward | Upload | 1.0 MB | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 1.0 MB | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 1.0 MB | icon:arrow_upward | —',
      '10433331: icon:arrow_downward | Download | 10.0 MB | icon:arrow_upward | Upload | 10.0 MB | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 9.9 MB | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 9.9 MB | icon:arrow_upward | 1.0 B',
      '536870912: icon:arrow_downward | Download | 512 MB | icon:arrow_upward | Upload | 512 MB | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 512 MB | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 512 MB | icon:arrow_upward | —',
      '1073741824: icon:arrow_downward | Download | 1.0 GB | icon:arrow_upward | Upload | 1.0 GB | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 1.0 GB | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 1.0 GB | icon:arrow_upward | 1.0 B',
      '1099511627776: icon:arrow_downward | Download | 1.0 TB | icon:arrow_upward | Upload | 1.0 TB | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 1.0 TB | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 1.0 TB | icon:arrow_upward | —',
      '1125899906842624: icon:arrow_downward | Download | 1024 TB | icon:arrow_upward | Upload | 1024 TB | icon:e531 | Since the router last restarted | icon:info_outline | WiFi · 11:22:33:44:55:04 | icon:arrow_downward | 1.0 KB | icon:arrow_upward | 1024 TB | Ethernet · 11:22:33:44:55:FE | icon:arrow_downward | 1024 TB | icon:arrow_upward | 1.0 B',
    ],
  },
  'identity': {
    'every leaf, lower-case MAC, prefixed UUID': [
      '{"modelNumber":"M60","firmwareVersion":"2.0.4.26120404","description":"","firmwareDate":"","manufacturer":"Linksys","serialNumber":"65G10M2CE00180","hardwareVersion":"1","baseMacAddress":"74:12:13:21:55:02","deviceUuid":"0F1E2D3C-4B5A-6978-8796-A5B4C3D2E1F0"}',
    ],
    'no MAC leaf, UUID without prefix': [
      '{"modelNumber":"M60","firmwareVersion":"2.0.4.26120404","description":"","firmwareDate":"","manufacturer":"Linksys","serialNumber":"65G10M2CE00180","hardwareVersion":"1","deviceUuid":"ABCDEF"}',
    ],
    'empty MAC and UUID': [
      '{"modelNumber":"M60","firmwareVersion":"2.0.4.26120404","description":"","firmwareDate":"","manufacturer":"Linksys","serialNumber":"65G10M2CE00180","hardwareVersion":"1"}',
    ],
    'the UUID read fails': [
      '{"modelNumber":"M60","firmwareVersion":"2.0.4.26120404","description":"","firmwareDate":"","manufacturer":"Linksys","serialNumber":"65G10M2CE00180","hardwareVersion":"1","baseMacAddress":"AA:BB:CC:DD:EE:FF"}',
    ],
    'a required leaf missing': [
      'ConnectivityError: Connectivity error: Get failed: Validation error: Required fields missing from response: Device.DeviceInfo.Manufacturer (code: 9998)',
    ],
  },
};
