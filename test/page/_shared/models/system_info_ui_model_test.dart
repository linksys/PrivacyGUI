import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/system_info_ui_model.dart';

SystemInfoUIModel _model({
  String? userDeviceLocation,
  String? friendlyName,
  String? hostName,
  int totalMemory = 0,
  int freeMemory = 0,
  int? memoryUtilization,
}) =>
    SystemInfoUIModel(
      manufacturer: 'Linksys',
      modelName: 'M60',
      serialNumber: 'SN1',
      hardwareVersion: '1.0',
      softwareVersion: '2.0.3',
      uptime: 0,
      totalMemory: totalMemory,
      freeMemory: freeMemory,
      memoryUtilization: memoryUtilization,
      cpuUsage: 0,
      userDeviceLocation: userDeviceLocation,
      friendlyName: friendlyName,
      hostName: hostName,
    );

void main() {
  // #1144: the reporter's M60 read MemTotal 422528 kB and MemFree 88248 kB,
  // and Total − Free made the gauge read 79% by counting reclaimable cache as
  // used. The router's own MemUtilization counts cache as free (63% that
  // boot), and firmware says to derive used memory as MemUtilization × Total
  // / 100.
  group('SystemInfoUIModel memory (#1144)', () {
    test('the percentage is the router\'s MemUtilization, not Total − Free',
        () {
      final model =
          _model(totalMemory: 422528, freeMemory: 88248, memoryUtilization: 63);

      expect(model.memoryPercent, 63);
      expect(model.memoryUsedKb, 266193); // 422528 × 63 / 100
      expect(model.formattedUsedMemory, '260 MB');
    });

    test('a router that does not report MemUtilization reads --', () {
      final model = _model(totalMemory: 422528, freeMemory: 88248);

      expect(model.memoryPercent, isNull);
      expect(model.memoryUsedKb, isNull);
      expect(model.formattedUsedMemory, '--');
    });

    test('a reading outside 0–100 is clamped, as CPU is', () {
      expect(_model(memoryUtilization: 120).memoryPercent, 100);
      expect(_model(memoryUtilization: -5).memoryPercent, 0);
    });

    // `systemInfoDataProvider` only notifies when the model is not equal to
    // the last one, so a new reading has to take part in equality.
    test('MemUtilization takes part in equality', () {
      expect(_model(memoryUtilization: 63),
          isNot(equals(_model(memoryUtilization: 64))));
    });
  });

  // The router's name (#1691) reaches the master node through this model, and
  // `systemInfoDataProvider` only notifies when it is not equal to the last
  // one. So both name fields have to take part in equality, or a rename would
  // be read back and never shown.
  group('SystemInfoUIModel router name (#1691)', () {
    test('the location takes part in equality', () {
      expect(_model(userDeviceLocation: 'Office'),
          equals(_model(userDeviceLocation: 'Office')));
      expect(_model(userDeviceLocation: 'Office'),
          isNot(equals(_model(userDeviceLocation: 'Study'))));
      expect(_model(userDeviceLocation: 'Office'), isNot(equals(_model())));
    });

    test('FriendlyName takes part in equality', () {
      expect(_model(friendlyName: 'Main'),
          isNot(equals(_model(friendlyName: 'Other'))));
    });
    // The controller's name when the user gave none (#1751): equal models
    // would hide a host name that changed or appeared.
    test('the host name takes part in equality', () {
      expect(_model(hostName: 'Linksys12345'),
          isNot(equals(_model(hostName: 'Linksys67890'))));
      expect(_model(hostName: 'Linksys12345'), isNot(equals(_model())));
    });
  });
}
