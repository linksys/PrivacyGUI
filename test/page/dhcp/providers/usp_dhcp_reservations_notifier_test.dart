import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/data/data_invalidation_provider.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/dhcp_reservation_ui_model.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/dhcp/providers/usp_dhcp_reservations_notifier.dart';
import 'package:privacy_gui/page/dhcp/services/usp_dhcp_service.dart';
import 'package:privacy_gui/page/local_network/providers/dhcp_data_provider.dart';

class MockUspDhcpService extends Mock implements UspDhcpService {}

void main() {
  late MockUspDhcpService mockService;

  final r1 = DhcpReservationUIModel(
    rowId: uspRowId('Device.DHCPv4.Server.Pool.1.StaticAddress.1.'),
    mac: 'AA:BB:CC:DD:EE:01',
    ip: '192.168.1.100',
    enable: true,
  );
  final r2 = DhcpReservationUIModel(
    rowId: uspRowId('Device.DHCPv4.Server.Pool.1.StaticAddress.2.'),
    mac: 'AA:BB:CC:DD:EE:02',
    ip: '192.168.1.101',
    enable: false,
  );

  setUpAll(() {
    registerFallbackValue(<DhcpReservationUIModel>[]);
    registerFallbackValue(uspRowId('Device.Fallback.1.'));
  });

  setUp(() {
    mockService = MockUspDhcpService();
  });

  ProviderContainer createContainer({Stream<InvalidationEvent>? sse}) {
    final container = ProviderContainer(
      overrides: [
        uspDhcpServiceProvider.overrideWithValue(mockService),
        mutationGateProvider.overrideWithValue(MutationGate()),
        if (sse != null) dataInvalidationProvider.overrideWith((_) => sse),
      ],
    );
    container.listen(uspDhcpReservationsProvider, (_, __) {});
    return container;
  }

  group('UspDhcpReservationsNotifier', () {
    test('build returns initial loading state', () async {
      when(() => mockService.fetchReservations())
          .thenAnswer((_) async => [r1, r2]);
      final container = createContainer();

      final state = container.read(uspDhcpReservationsProvider);
      expect(state.status.isLoading, isTrue);
      expect(state.settings.current.reservations, isEmpty);
      await Future.delayed(Duration.zero);
      container.dispose();
    });

    test('fetch success populates reservations', () async {
      when(() => mockService.fetchReservations())
          .thenAnswer((_) async => [r1, r2]);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final state = container.read(uspDhcpReservationsProvider);
      expect(state.settings.current.reservations, hasLength(2));
      expect(state.settings.current.reservations[0].mac, 'AA:BB:CC:DD:EE:01');
      expect(state.settings.current.reservations[1].enable, isFalse);
      container.dispose();
    });

    test('fetch error sets error status', () async {
      when(() => mockService.fetchReservations())
          .thenThrow(const NetworkError(detail: 'timeout'));
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final state = container.read(uspDhcpReservationsProvider);
      expect(state.status.error, isA<NetworkError>());
      expect(state.settings.current.reservations, isEmpty);
      container.dispose();
    });

    test('performSave calls saveBatch with original and current', () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => [r1]);
      when(() => mockService.saveBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenAnswer((_) async => (added: 1, updated: 0, deleted: 0));

      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspDhcpReservationsProvider.notifier);
      // Add a reservation so state is dirty.
      notifier.addReservation(r2);
      await notifier.save();

      verify(() => mockService.saveBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).called(1);
      container.dispose();
    });

    // A failed save may have written rows: obuspa commits the rest of a
    // refused Set (linksys/FWDEV#211), and since usp-client 0.14.0 a refused
    // Add's row stays when the service cannot delete it. So the dashboard card
    // is refreshed as well. The page's own re-read is in
    // usp_dhcp_reservations_refusal_test.dart.
    test('a failed save refreshes the dashboard card', () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => [r1]);
      when(() => mockService.saveBatch(
                original: any(named: 'original'),
                current: any(named: 'current'),
              ))
          .thenThrow(const UspPartialFailureError(
              summary: 's', successPaths: [], failures: []));

      var dhcpDataInvalidated = false;
      final container = ProviderContainer(
        overrides: [
          uspDhcpServiceProvider.overrideWithValue(mockService),
          mutationGateProvider.overrideWithValue(MutationGate()),
          dhcpDataProvider.overrideWith(() => _TestDhcpDataNotifier(
                onInvalidate: () => dhcpDataInvalidated = true,
              )),
        ],
      );
      container.listen(uspDhcpReservationsProvider, (_, __) {});
      await Future.delayed(Duration.zero);
      final notifier = container.read(uspDhcpReservationsProvider.notifier);
      notifier.addReservation(DhcpReservationUIModel(
          mac: 'AA:BB:CC:DD:EE:03', ip: '192.168.1.102', enable: true));

      await expectLater(
          notifier.save(), throwsA(isA<UspPartialFailureError>()));
      expect(dhcpDataInvalidated, isTrue);
      container.dispose();
    });

    test('addReservation appends to list', () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => [r1]);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspDhcpReservationsProvider.notifier);
      notifier.addReservation(r2);

      final state = container.read(uspDhcpReservationsProvider);
      expect(state.settings.current.reservations, hasLength(2));
      expect(state.settings.current.reservations[1].mac, r2.mac);
      container.dispose();
    });

    test('editReservation replaces by value match', () async {
      when(() => mockService.fetchReservations())
          .thenAnswer((_) async => [r1, r2]);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspDhcpReservationsProvider.notifier);
      final updated = r1.copyWith(ip: '192.168.1.200');
      notifier.editReservation(r1, updated);

      final state = container.read(uspDhcpReservationsProvider);
      expect(state.settings.current.reservations[0].ip, '192.168.1.200');
      expect(state.settings.current.reservations, hasLength(2));
      container.dispose();
    });

    test('toggleReservation flips enable flag', () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => [r1]);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspDhcpReservationsProvider.notifier);
      notifier.toggleReservation(r1, false);

      final state = container.read(uspDhcpReservationsProvider);
      expect(state.settings.current.reservations[0].enable, isFalse);
      container.dispose();
    });

    test('deleteReservation removes from list', () async {
      when(() => mockService.fetchReservations())
          .thenAnswer((_) async => [r1, r2]);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspDhcpReservationsProvider.notifier);
      notifier.deleteReservation(r1);

      final state = container.read(uspDhcpReservationsProvider);
      expect(state.settings.current.reservations, hasLength(1));
      expect(state.settings.current.reservations[0].mac, r2.mac);
      container.dispose();
    });

    test('performSave rethrows ServiceError and clears isSaving', () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => [r1]);
      when(() => mockService.saveBatch(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenThrow(const NetworkError(detail: 'save failed'));

      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspDhcpReservationsProvider.notifier);
      notifier.addReservation(r2);

      await expectLater(notifier.save(), throwsA(isA<ServiceError>()));

      expect(
          container.read(uspDhcpReservationsProvider).status.isSaving, isFalse);
      container.dispose();
    });

    test('isDirty after add, clean after revert', () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => [r1]);
      final container = createContainer();
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspDhcpReservationsProvider.notifier);
      expect(notifier.isDirty(), isFalse);

      notifier.addReservation(r2);
      expect(notifier.isDirty(), isTrue);

      notifier.revert();
      expect(notifier.isDirty(), isFalse);
      expect(
          container
              .read(uspDhcpReservationsProvider)
              .settings
              .current
              .reservations,
          hasLength(1));
      container.dispose();
    });

    // -------------------------------------------------------------------------
    // Immediate mutations (Dashboard card / Device Detail)
    // -------------------------------------------------------------------------

    test('immediateToggle calls service and invalidates dhcpDataProvider',
        () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => [r1]);
      when(() => mockService.immediateToggle(any(), any()))
          .thenAnswer((_) async {});

      var dhcpDataInvalidated = false;
      final container = ProviderContainer(
        overrides: [
          uspDhcpServiceProvider.overrideWithValue(mockService),
          mutationGateProvider.overrideWithValue(MutationGate()),
          dhcpDataProvider.overrideWith(() => _TestDhcpDataNotifier(
                onInvalidate: () => dhcpDataInvalidated = true,
              )),
        ],
      );
      container.listen(uspDhcpReservationsProvider, (_, __) {});
      await Future.delayed(Duration.zero);

      await container
          .read(uspDhcpReservationsProvider.notifier)
          .immediateToggle(r1.rowId!, false);

      verify(() => mockService.immediateToggle(r1.rowId!, false)).called(1);
      expect(dhcpDataInvalidated, isTrue);
      container.dispose();
    });

    test('immediateAdd calls service and invalidates dhcpDataProvider',
        () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => []);
      when(() => mockService.immediateAdd(
            mac: any(named: 'mac'),
            ip: any(named: 'ip'),
            enable: any(named: 'enable'),
          )).thenAnswer((_) async {});

      var dhcpDataInvalidated = false;
      final container = ProviderContainer(
        overrides: [
          uspDhcpServiceProvider.overrideWithValue(mockService),
          mutationGateProvider.overrideWithValue(MutationGate()),
          dhcpDataProvider.overrideWith(() => _TestDhcpDataNotifier(
                onInvalidate: () => dhcpDataInvalidated = true,
              )),
        ],
      );
      container.listen(uspDhcpReservationsProvider, (_, __) {});
      await Future.delayed(Duration.zero);

      await container
          .read(uspDhcpReservationsProvider.notifier)
          .immediateAdd(mac: 'AA:BB:CC:DD:EE:99', ip: '192.168.1.99');

      verify(() => mockService.immediateAdd(
            mac: 'AA:BB:CC:DD:EE:99',
            ip: '192.168.1.99',
            enable: true,
          )).called(1);
      expect(dhcpDataInvalidated, isTrue);
      container.dispose();
    });

    // A failed quick add (the card, Reserve IP on a device) may have written
    // its row: FW keeps the rest of a refused Add (linksys/FWDEV#211), and
    // since usp-client 0.14.0 a refused row the service could not delete
    // stays. So the card's data is refreshed before the error.
    test('a quick add that failed still invalidates dhcpDataProvider',
        () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => []);
      when(() => mockService.immediateAdd(
                mac: any(named: 'mac'),
                ip: any(named: 'ip'),
                enable: any(named: 'enable'),
              ))
          .thenThrow(const UspPartialFailureError(
              summary: 's', successPaths: [], failures: []));

      var dhcpDataInvalidated = false;
      final container = ProviderContainer(
        overrides: [
          uspDhcpServiceProvider.overrideWithValue(mockService),
          mutationGateProvider.overrideWithValue(MutationGate()),
          dhcpDataProvider.overrideWith(() => _TestDhcpDataNotifier(
                onInvalidate: () => dhcpDataInvalidated = true,
              )),
        ],
      );
      container.listen(uspDhcpReservationsProvider, (_, __) {});
      await Future.delayed(Duration.zero);

      await expectLater(
        container
            .read(uspDhcpReservationsProvider.notifier)
            .immediateAdd(mac: 'AA:BB:CC:DD:EE:99', ip: '192.168.2.9'),
        throwsA(isA<UspPartialFailureError>()),
      );
      expect(dhcpDataInvalidated, isTrue);
      container.dispose();
    });

    test('immediateDelete calls service and invalidates dhcpDataProvider',
        () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => [r1]);
      when(() => mockService.immediateDelete(any())).thenAnswer((_) async {});

      var dhcpDataInvalidated = false;
      final container = ProviderContainer(
        overrides: [
          uspDhcpServiceProvider.overrideWithValue(mockService),
          mutationGateProvider.overrideWithValue(MutationGate()),
          dhcpDataProvider.overrideWith(() => _TestDhcpDataNotifier(
                onInvalidate: () => dhcpDataInvalidated = true,
              )),
        ],
      );
      container.listen(uspDhcpReservationsProvider, (_, __) {});
      await Future.delayed(Duration.zero);

      await container
          .read(uspDhcpReservationsProvider.notifier)
          .immediateDelete(r1.rowId!);

      verify(() => mockService.immediateDelete(r1.rowId!)).called(1);
      expect(dhcpDataInvalidated, isTrue);
      container.dispose();
    });

    test('immediateToggle rethrows ServiceError', () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => [r1]);
      when(() => mockService.immediateToggle(any(), any()))
          .thenThrow(const NetworkError(detail: 'toggle failed'));

      final container = createContainer();
      await Future.delayed(Duration.zero);

      await expectLater(
        container
            .read(uspDhcpReservationsProvider.notifier)
            .immediateToggle(r1.rowId!, false),
        throwsA(isA<ServiceError>()),
      );
      container.dispose();
    });

    test('immediateAdd rethrows ServiceError', () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => []);
      when(() => mockService.immediateAdd(
            mac: any(named: 'mac'),
            ip: any(named: 'ip'),
            enable: any(named: 'enable'),
          )).thenThrow(const NetworkError(detail: 'add failed'));

      final container = createContainer();
      await Future.delayed(Duration.zero);

      await expectLater(
        container
            .read(uspDhcpReservationsProvider.notifier)
            .immediateAdd(mac: 'AA:BB:CC:DD:EE:99', ip: '192.168.1.99'),
        throwsA(isA<ServiceError>()),
      );
      container.dispose();
    });

    test('immediateDelete rethrows ServiceError', () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => [r1]);
      when(() => mockService.immediateDelete(any()))
          .thenThrow(const NetworkError(detail: 'delete failed'));

      final container = createContainer();
      await Future.delayed(Duration.zero);

      await expectLater(
        container
            .read(uspDhcpReservationsProvider.notifier)
            .immediateDelete(r1.rowId!),
        throwsA(isA<ServiceError>()),
      );
      container.dispose();
    });

    // -------------------------------------------------------------------------
    // deviceOptions (autocomplete data source)
    // -------------------------------------------------------------------------

    ProviderContainer createContainerWithDevices(DevicesData devicesData) {
      final container = ProviderContainer(
        overrides: [
          uspDhcpServiceProvider.overrideWithValue(mockService),
          mutationGateProvider.overrideWithValue(MutationGate()),
          devicesDataProvider
              .overrideWith(() => _TestDevicesDataNotifier(devicesData)),
        ],
      );
      container.listen(uspDhcpReservationsProvider, (_, __) {});
      return container;
    }

    test('deviceOptions maps client devices to pure data', () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => []);
      final container = createContainerWithDevices(_devicesData(
        clients: [
          _device(
            mac: 'AA:BB:CC:DD:EE:01',
            ip: '192.168.1.10',
            friendlyName: 'Laptop',
            isActive: true,
          ),
        ],
      ));
      // Ensure devicesDataProvider resolves before reading.
      await container.read(devicesDataProvider.future);
      await Future.delayed(Duration.zero);

      final options =
          container.read(uspDhcpReservationsProvider.notifier).deviceOptions();

      expect(options, hasLength(1));
      expect(options[0].name, 'Laptop');
      expect(options[0].mac, 'AA:BB:CC:DD:EE:01');
      expect(options[0].ip, '192.168.1.10');
      expect(options[0].isActive, isTrue);
      container.dispose();
    });

    test('deviceOptions name falls back to hostName then mac', () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => []);
      final container = createContainerWithDevices(_devicesData(
        clients: [
          _device(mac: 'AA:BB:CC:DD:EE:01', ip: '192.168.1.10', hostName: 'pc'),
          _device(mac: 'AA:BB:CC:DD:EE:02', ip: '192.168.1.11'),
        ],
      ));
      await container.read(devicesDataProvider.future);
      await Future.delayed(Duration.zero);

      final options =
          container.read(uspDhcpReservationsProvider.notifier).deviceOptions();

      expect(options[0].name, 'pc');
      expect(options[1].name, 'AA:BB:CC:DD:EE:02');
      container.dispose();
    });

    test('deviceOptions excludes mesh nodes (master/slave)', () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => []);
      // Clients (on master OR on a slave) surface as options; the mesh nodes
      // themselves (master/slave NodeEntity identities) must NOT. Exclusion is
      // structural: nodes live in MeshNetwork.master/.slaves, never in any
      // node's connectedClients, so they can never leak into clientDevices.
      const slaveNodeMac = 'AA:BB:CC:DD:EE:03'; // the slave NODE's own id
      final container = createContainerWithDevices(_devicesData(
        clients: [
          _device(
              mac: 'AA:BB:CC:DD:EE:01', ip: '192.168.1.10'), // master client
        ],
        slaves: [
          SlaveNode(
            deviceId: slaveNodeMac,
            model: 'TestExtender',
            backhaul: const BackhaulInfo(linkType: 'Wi-Fi'),
            // A client connected TO the slave — this IS a client and must surface.
            connectedClients: [
              _device(mac: 'AA:BB:CC:DD:EE:02', ip: '192.168.1.20'),
            ],
          ),
        ],
      ));
      await container.read(devicesDataProvider.future);
      await Future.delayed(Duration.zero);

      final options =
          container.read(uspDhcpReservationsProvider.notifier).deviceOptions();

      final optionMacs = options.map((o) => o.mac).toSet();
      // Both the master client and the slave-connected client surface...
      expect(optionMacs, {'AA:BB:CC:DD:EE:01', 'AA:BB:CC:DD:EE:02'});
      // ...but the slave NODE's own identity must never appear as an option.
      expect(optionMacs, isNot(contains(slaveNodeMac)));
      container.dispose();
    });

    test('deviceOptions returns empty when no devices', () async {
      when(() => mockService.fetchReservations()).thenAnswer((_) async => []);
      final container = createContainerWithDevices(_devicesData());
      await container.read(devicesDataProvider.future);
      await Future.delayed(Duration.zero);

      final options =
          container.read(uspDhcpReservationsProvider.notifier).deviceOptions();

      expect(options, isEmpty);
      container.dispose();
    });
  });
}

/// Test notifier that returns a fixed [DevicesData].
class _TestDevicesDataNotifier extends DevicesDataNotifier {
  final DevicesData _data;

  _TestDevicesDataNotifier(this._data);

  @override
  Future<DevicesData> build() async => _data;
}

ClientDevice _device({
  required String mac,
  required String ip,
  String hostName = '',
  String? friendlyName,
  bool isActive = true,
}) {
  return ClientDevice(
    mac: mac,
    ip: ip,
    hostName: hostName,
    isActive: isActive,
    connectionType: ConnectionType.wired,
    friendlyName: friendlyName,
  );
}

/// Wraps client devices (and optional mesh nodes) into a [DevicesData] backed
/// by a [MeshNetwork]. Client devices are attached to the master node so they
/// surface via `devicesData.clientDevices`; mesh nodes are NOT clients and thus
/// are never offered as reservation options.
DevicesData _devicesData({
  List<ClientDevice> clients = const [],
  List<SlaveNode> slaves = const [],
}) {
  return DevicesData(
    meshNetwork: MeshNetwork(
      master: MasterNode(
        deviceId: 'GATEWAY',
        model: 'TestRouter',
        connectedClients: clients,
      ),
      slaves: slaves,
    ),
  );
}

/// Test notifier that tracks invalidation.
class _TestDhcpDataNotifier extends DhcpDataNotifier {
  final void Function()? onInvalidate;

  _TestDhcpDataNotifier({this.onInvalidate});

  @override
  Future<DhcpData> build() async {
    ref.onDispose(() {
      // onDispose is called when invalidated
      onInvalidate?.call();
    });
    return const DhcpData(clientModels: [], reservationModels: []);
  }
}
