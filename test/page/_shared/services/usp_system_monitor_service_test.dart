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

    test('calculates memoryPercent from total and free', () async {
      // 512000 total, 256000 free => 50% used
      stubSystemInfo(totalMemory: 512000, freeMemory: 256000);

      final result = await svc.fetchSnapshot();

      expect(result.memoryPercent, 50);
      expect(result.totalMemoryBytes, 512000 * 1024);
      expect(result.freeMemoryBytes, 256000 * 1024);
    });

    test('handles zero totalMemory gracefully', () async {
      stubSystemInfo(totalMemory: 0, freeMemory: 0);

      final result = await svc.fetchSnapshot();

      expect(result.memoryPercent, 0);
    });

    test('clamps memoryPercent to 0-100 range', () async {
      // Edge case: freeMemory > totalMemory (shouldn't happen, but handle it)
      stubSystemInfo(totalMemory: 100, freeMemory: 200);

      final result = await svc.fetchSnapshot();

      expect(result.memoryPercent, 0); // Clamped to 0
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
