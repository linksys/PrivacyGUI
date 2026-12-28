import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/services/usp_mesh_contact_service.dart';

class MockUspClient extends Mock implements UspClient {}

void main() {
  const devices = 'Device.WiFi.DataElements.Network.Device.';
  const controllerId = 'Device.WiFi.DataElements.Network.ControllerID';

  late MockUspClient mockUsp;
  late UspMeshContactService service;

  setUp(() {
    mockUsp = MockUspClient();
    service = UspMeshContactService(mockUsp);
  });

  void answers(Map<String, dynamic> values) {
    when(() => mockUsp.get(any(), fresh: any(named: 'fresh')))
        .thenAnswer((_) async => values);
  }

  group('lastContacts', () {
    test('reads the controller, the IDs and last contacts fresh, in one GET',
        () async {
      answers({});

      await service.lastContacts();

      verify(() => mockUsp.get(
            [
              controllerId,
              '$devices*.ID',
              '$devices*.MultiAPDevice.LastContactTime',
            ],
            fresh: true,
          )).called(1);
    });

    test('names the controller by its ID, upper case', () async {
      answers({
        controllerId: 'aa:bb:cc:dd:ee:00',
        '${devices}1.ID': 'aa:bb:cc:dd:ee:00',
      });

      expect((await service.lastContacts()).controllerId, 'AA:BB:CC:DD:EE:00');
    });

    test('no controller named, or an empty one, is null', () async {
      answers({'${devices}1.ID': 'AA:BB:CC:DD:EE:01'});
      expect((await service.lastContacts()).controllerId, isNull);

      answers({controllerId: ' ', '${devices}1.ID': 'AA:BB:CC:DD:EE:01'});
      expect((await service.lastContacts()).controllerId, isNull);
    });

    test('pairs each ID, upper case, with its own instance\'s last contact',
        () async {
      answers({
        '${devices}1.ID': 'aa:bb:cc:dd:ee:01',
        '${devices}4.ID': 'AA:BB:CC:DD:EE:04',
        // The router's own value, with nanoseconds, as 2.0.5 reports it.
        '${devices}4.MultiAPDevice.LastContactTime':
            '2026-12-24T07:18:36.753561107Z',
        '${devices}1.MultiAPDevice.LastContactTime': '2026-12-24T07:18:40Z',
      });

      final contacts = (await service.lastContacts()).lastContacts;

      expect(contacts, {
        'AA:BB:CC:DD:EE:01': DateTime.utc(2026, 12, 24, 7, 18, 40),
        'AA:BB:CC:DD:EE:04': DateTime.utc(2026, 12, 24, 7, 18, 36, 753, 561),
      });
    });

    test('a node with no last contact, or the epoch, is listed with null',
        () async {
      answers({
        '${devices}1.ID': 'AA:BB:CC:DD:EE:01',
        '${devices}2.ID': 'AA:BB:CC:DD:EE:02',
        '${devices}2.MultiAPDevice.LastContactTime': '1970-01-01T00:00:00Z',
        '${devices}3.ID': 'AA:BB:CC:DD:EE:03',
        '${devices}3.MultiAPDevice.LastContactTime': 'not a time',
      });

      final contacts = (await service.lastContacts()).lastContacts;

      expect(contacts, {
        'AA:BB:CC:DD:EE:01': null,
        'AA:BB:CC:DD:EE:02': null,
        'AA:BB:CC:DD:EE:03': null,
      });
    });

    test('an empty ID is not a node', () async {
      answers({
        '${devices}1.ID': '  ',
        '${devices}1.MultiAPDevice.LastContactTime': '2026-12-24T07:18:40Z',
      });

      expect((await service.lastContacts()).lastContacts, isEmpty);
    });

    test('maps a failed read to ServiceError', () async {
      when(() => mockUsp.get(any(), fresh: any(named: 'fresh')))
          .thenThrow('Get failed: Transport error: Connection refused');

      await expectLater(
          service.lastContacts(), throwsA(isA<ConnectivityError>()));
    });
  });

  group('uspMeshContactServiceProvider', () {
    test('without a USP client, reading it throws ServiceNotInitializedError',
        () {
      final container = ProviderContainer(
        overrides: [uspClientProvider.overrideWithValue(null)],
      );
      addTearDown(container.dispose);

      expect(
        () => container.read(uspMeshContactServiceProvider),
        throwsA(isA<ServiceNotInitializedError>()),
      );
    });
  });
}
