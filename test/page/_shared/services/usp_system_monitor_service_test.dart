import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/services/usp_system_monitor_service.dart';

import '../../../mocks/test_data/system_monitor_test_data.dart';

class MockUspClient extends Mock implements UspClient {}

void main() {
  late MockUspClient mockUsp;
  late UspSystemMonitorService svc;

  setUp(() {
    mockUsp = MockUspClient();
    svc = UspSystemMonitorService(mockUsp);
  });

  // ---------------------------------------------------------------------------
  // Helper
  // ---------------------------------------------------------------------------

  void stubSystemInfo({
    int cpuUsage = 25,
    int totalMemory = 512000,
    int freeMemory = 256000,
    int? memoryUtilization,
    Map<String, String> sensors = const {},
  }) {
    when(() => mockUsp.get(any(), priority: any(named: 'priority')))
        .thenAnswer((_) async => {
              ...sensors,
              'Device.DeviceInfo.Manufacturer': 'Linksys',
              'Device.DeviceInfo.ModelName': 'MX5300',
              'Device.DeviceInfo.SerialNumber': 'ABC123',
              'Device.DeviceInfo.HardwareVersion': '1.0',
              'Device.DeviceInfo.SoftwareVersion': '2.0.0',
              'Device.DeviceInfo.UpTime': '86400',
              'Device.DeviceInfo.MemoryStatus.Total': totalMemory.toString(),
              'Device.DeviceInfo.MemoryStatus.Free': freeMemory.toString(),
              if (memoryUtilization != null)
                'Device.DeviceInfo.MemoryStatus.MemoryMonitor.MemUtilization':
                    memoryUtilization.toString(),
              'Device.DeviceInfo.ProcessStatus.CPUUsage': cpuUsage.toString(),
              'Device.DeviceInfo.ActiveFirmwareImage': 'Device.Firmware.1.',
              'Device.DeviceInfo.BootFirmwareImage': 'Device.Firmware.1.',
            });
  }

  // ---------------------------------------------------------------------------
  // fetchSnapshot
  // ---------------------------------------------------------------------------

  group('UspSystemMonitorService — fetchSnapshot', () {
    test('returns SystemSnapshot with correct cpuPercent', () async {
      stubSystemInfo(cpuUsage: 45);

      final result = await svc.fetchSnapshot();

      expect(result.cpuPercent, 45);
    });

    test('clamps cpuPercent to 0-100 range', () async {
      stubSystemInfo(cpuUsage: 150);
      var result = await svc.fetchSnapshot();
      expect(result.cpuPercent, 100);

      stubSystemInfo(cpuUsage: -10);
      result = await svc.fetchSnapshot();
      expect(result.cpuPercent, 0);
    });

    // #1144, the reporter's M60: MemTotal 422528 kB and MemFree 88248 kB made
    // Total − Free read 79%, counting reclaimable cache as used. The router's
    // MemUtilization counts it as free: 63% that boot. Used memory is
    // MemUtilization × Total / 100, as firmware says.
    test('memoryPercent is the router\'s MemUtilization, not Total − Free',
        () async {
      stubSystemInfo(
          totalMemory: 422528, freeMemory: 88248, memoryUtilization: 63);

      final result = await svc.fetchSnapshot();

      expect(result.memoryPercent, 63);
      expect(result.usedMemoryKb, 266193); // 422528 × 63 / 100
      expect(result.totalMemoryKb, 422528);
      expect(result.freeMemoryKb, 88248);
    });

    test('clamps memoryPercent to 0-100 range', () async {
      stubSystemInfo(memoryUtilization: 120);
      expect((await svc.fetchSnapshot()).memoryPercent, 100);

      stubSystemInfo(memoryUtilization: -5);
      expect((await svc.fetchSnapshot()).memoryPercent, 0);
    });

    test('a router that does not report MemUtilization has no memory reading',
        () async {
      stubSystemInfo(totalMemory: 422528, freeMemory: 88248);

      final result = await svc.fetchSnapshot();

      expect(result.memoryPercent, isNull);
      expect(result.usedMemoryKb, isNull);
    });

    test('includes timestamp in snapshot', () async {
      stubSystemInfo();
      final before = DateTime.now();

      final result = await svc.fetchSnapshot();

      final after = DateTime.now();
      expect(result.timestamp.isAfter(before.subtract(Duration(seconds: 1))),
          isTrue);
      expect(
          result.timestamp.isBefore(after.add(Duration(seconds: 1))), isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // error handling — mapped to ServiceError (constitution Article XIII, #1212)
  // ---------------------------------------------------------------------------

  group('UspSystemMonitorService — error handling', () {
    // The poller counts a ServiceError; a raw string it never counted.
    test('fetchSnapshot maps a lost read to NetworkError', () async {
      when(() => mockUsp.get(any(), priority: any(named: 'priority')))
          .thenThrow('Get failed: Transport error: HTTP error: HTTP 503');

      await expectLater(svc.fetchSnapshot(), throwsA(isA<NetworkError>()));
    });
  });

  // ---------------------------------------------------------------------------
  // CPU temperature (#1926)
  // ---------------------------------------------------------------------------

  group('UspSystemMonitorService — CPU temperature (#1926)', () {
    test('is the cpu-top-thermal row, picked by Name', () async {
      stubSystemInfo(sensors: SystemMonitorTestData.benchTemperatureSensors());

      final result = await svc.fetchSnapshot();

      expect(result.cpuTemperatureCelsius, 50);
    });

    // -274 is below absolute zero: TR-181's "no reading", not a temperature.
    test('is null when the row reads -274', () async {
      stubSystemInfo(
          sensors:
              SystemMonitorTestData.benchTemperatureSensors(cpuValue: '-274'));

      final result = await svc.fetchSnapshot();

      expect(result.cpuTemperatureCelsius, isNull);
    });

    test('is null when no row is named cpu-top-thermal', () async {
      stubSystemInfo(sensors: SystemMonitorTestData.wifiChipSensorOnly());

      final result = await svc.fetchSnapshot();

      expect(result.cpuTemperatureCelsius, isNull);
      expect(result.cpuPercent, 25, reason: 'the rest of the snapshot reads');
    });
  });
}
