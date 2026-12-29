import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/data/data_invalidation_provider.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/local_network/providers/dhcp_data_provider.dart';

import '../../../mocks/test_data/local_network_test_data.dart';

class MockUspClient extends Mock implements UspClient {}

void main() {
  late MockUspClient mockUsp;

  /// DhcpClients codegen response: two leases on the LAN pool (Pool.4) and
  /// one on the guest pool (Pool.2) in front of it, which must not show.
  final dhcpClientsResponse = <String, dynamic>{
    ...LocalNetworkTestData.poolRows(),
    '${LocalNetworkTestData.guestPool}Client.4.Chaddr': 'GG:GG:GG:GG:GG:01',
    '${LocalNetworkTestData.guestPool}Client.4.Active': true,
    '${LocalNetworkTestData.guestPool}Client.4.IPv4Address.3.IPAddress':
        '192.168.3.101',
    '${LocalNetworkTestData.guestPool}Client.4.IPv4Address.3.LeaseTimeRemaining':
        '2030-01-01T00:00:00Z',
    '${LocalNetworkTestData.lanPool}Client.6.Chaddr': 'AA:BB:CC:DD:EE:01',
    '${LocalNetworkTestData.lanPool}Client.6.Active': true,
    '${LocalNetworkTestData.lanPool}Client.6.IPv4Address.3.IPAddress':
        '192.168.1.101',
    '${LocalNetworkTestData.lanPool}Client.6.IPv4Address.3.LeaseTimeRemaining':
        '2030-01-01T00:00:00Z',
    '${LocalNetworkTestData.lanPool}Client.9.Chaddr': 'AA:BB:CC:DD:EE:02',
    '${LocalNetworkTestData.lanPool}Client.9.Active': false,
    '${LocalNetworkTestData.lanPool}Client.9.IPv4Address.3.IPAddress':
        '192.168.1.102',
    '${LocalNetworkTestData.lanPool}Client.9.IPv4Address.3.LeaseTimeRemaining':
        '2020-01-01T00:00:00Z',
  };

  /// DhcpReservations codegen response: one LAN reservation, one guest one.
  final dhcpReservationsResponse = LocalNetworkTestData.reservationsResponse(
      [('AA:BB:CC:DD:EE:01', '192.168.1.50', true)]);

  setUp(() {
    mockUsp = MockUspClient();
    // DhcpClients.fetch + DhcpReservations.fetch both call usp.get()
    when(() => mockUsp.get(any())).thenAnswer((_) async {
      final paths = _.positionalArguments[0] as List;
      if (paths.any((p) => p.toString().contains('StaticAddress'))) {
        return dhcpReservationsResponse;
      }
      return dhcpClientsResponse;
    });
    when(() => mockUsp.set(any())).thenAnswer((_) async => {
          'overallSuccess': true,
          'hasAnySuccess': true,
          'hasErrors': false,
          'results': []
        });
    when(() => mockUsp.add(any())).thenAnswer((_) async => {
          'overallSuccess': true,
          'hasAnySuccess': true,
          'hasErrors': false,
          'results': [
            {
              'requestedPath': '${LocalNetworkTestData.lanPool}StaticAddress.',
              'success': true,
              'createdInstances': [
                {
                  'affectedPath':
                      '${LocalNetworkTestData.lanPool}StaticAddress.5.',
                  'initialParams': {}
                }
              ]
            }
          ]
        });
    when(() => mockUsp.delete(any())).thenAnswer((_) async => {
          'overallSuccess': true,
          'hasAnySuccess': true,
          'hasErrors': false,
          'results': []
        });
  });

  ProviderContainer createContainer({
    DevicesData? devicesData,
  }) {
    return ProviderContainer(
      overrides: [
        uspClientProvider.overrideWithValue(mockUsp),
        mutationGateProvider.overrideWithValue(MutationGate()),
        devicesDataProvider.overrideWith(
          () => _TestDevicesDataNotifier(devicesData ?? _emptyDevicesData()),
        ),
      ],
    );
  }

  group('DhcpDataNotifier', () {
    test('build fetches clients and reservations', () async {
      final container = createContainer();
      final data = await container.read(dhcpDataProvider.future);

      expect(data.clientModels, hasLength(2));
      expect(data.reservationModels, hasLength(1));

      // Verify client fields
      expect(data.clientModels[0].mac, 'AA:BB:CC:DD:EE:01');
      expect(data.clientModels[0].ip, '192.168.1.101');
      expect(data.clientModels[0].leaseActive, isTrue);
      expect(data.clientModels[1].leaseActive, isFalse);

      // Verify reservation fields
      expect(data.reservationModels[0].mac, 'AA:BB:CC:DD:EE:01');
      expect(data.reservationModels[0].ip, '192.168.1.50');
      expect(data.reservationModels[0].enable, isTrue);
      container.dispose();
    });

    test('every lease and reservation field reaches its UI model', () async {
      final container = createContainer();
      final data = await container.read(dhcpDataProvider.future);

      final lease = data.clientModels[0];
      expect(lease.mac, 'AA:BB:CC:DD:EE:01');
      expect(lease.ip, '192.168.1.101');
      expect(lease.leaseActive, isTrue);
      expect(lease.leaseExpiry, DateTime.utc(2030));
      expect(data.clientModels[1].leaseExpiry, DateTime.utc(2020));

      final reservation = data.reservationModels.single;
      // The row's own path: what a later edit or delete writes to.
      expect(
          reservation.rowId?.serviceValue,
          matches(
              r'^Device\.DHCPv4\.Server\.Pool\.\d+\.StaticAddress\.\d+\.$'));
      expect(reservation.mac, 'AA:BB:CC:DD:EE:01');
      expect(reservation.ip, '192.168.1.50');
      expect(reservation.enable, isTrue);
      container.dispose();
    });

    test('a lease or reservation row with every value blank is not listed',
        () async {
      // usp-codegen 0.18 returns such rows where 0.17 dropped them (#1654).
      const lan = LocalNetworkTestData.lanPool;
      when(() => mockUsp.get(any())).thenAnswer((invocation) async {
        final paths = invocation.positionalArguments[0] as List;
        if (paths.any((p) => p.toString().contains('StaticAddress'))) {
          return {
            ...dhcpReservationsResponse,
            '${lan}StaticAddress.9.Enable': false,
            '${lan}StaticAddress.9.Chaddr': '',
            '${lan}StaticAddress.9.Yiaddr': '',
          };
        }
        return {
          ...dhcpClientsResponse,
          '${lan}Client.12.Chaddr': '',
          '${lan}Client.12.Active': false,
        };
      });

      final container = createContainer();
      final data = await container.read(dhcpDataProvider.future);

      expect(data.clientModels, hasLength(2));
      expect(data.reservationModels, hasLength(1));
      container.dispose();
    });

    test('hostname enrichment from devicesData', () async {
      final container = createContainer(
        devicesData: _emptyDevicesData(
          hostNameByMac: {'AA:BB:CC:DD:EE:01': 'MyLaptop'},
        ),
      );
      // Ensure devicesDataProvider resolves before dhcpDataProvider reads it.
      await container.read(devicesDataProvider.future);
      final data = await container.read(dhcpDataProvider.future);

      expect(data.clientModels[0].hostName, 'MyLaptop');
      expect(data.clientModels[0].displayName, 'MyLaptop');
      // Client 2 has no hostname entry
      expect(data.clientModels[1].hostName, isEmpty);
      container.dispose();
    });

    test('isOnline enrichment from devicesData client devices', () async {
      final container = createContainer(
        devicesData: DevicesData(
          hostNameByMac: const {'AA:BB:CC:DD:EE:01': 'MyLaptop'},
          meshNetwork: MeshNetwork(
            master: MasterNode(
              deviceId: 'GATEWAY',
              model: 'TestRouter',
              connectedClients: [
                ClientDevice(
                  mac: 'AA:BB:CC:DD:EE:01',
                  ip: '192.168.1.101',
                  hostName: 'MyLaptop',
                  isActive: true,
                  connectionType: ConnectionType.wifi,
                ),
                ClientDevice(
                  mac: 'AA:BB:CC:DD:EE:02',
                  ip: '192.168.1.102',
                  hostName: '',
                  isActive: false,
                  connectionType: ConnectionType.wired,
                ),
              ],
            ),
          ),
        ),
      );
      await container.read(devicesDataProvider.future);
      final data = await container.read(dhcpDataProvider.future);

      // Client 1: online (from Hosts.Active)
      expect(data.clientModels[0].isOnline, isTrue);
      // Client 2: offline (from Hosts.Active)
      expect(data.clientModels[1].isOnline, isFalse);
      container.dispose();
    });

    test('isOnline is null when no matching device in devicesData', () async {
      // No client devices - no Hosts data available
      final container = createContainer(
        devicesData: _emptyDevicesData(),
      );
      await container.read(devicesDataProvider.future);
      final data = await container.read(dhcpDataProvider.future);

      // No matching device, isOnline should be null
      expect(data.clientModels[0].isOnline, isNull);
      expect(data.clientModels[1].isOnline, isNull);
      container.dispose();
    });

    test('build throws when usp is null', () async {
      final container = ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(null),
          devicesDataProvider.overrideWith(
            () => _TestDevicesDataNotifier(_emptyDevicesData()),
          ),
        ],
      );

      expect(
        container.read(dhcpDataProvider.future),
        throwsA(isA<ServiceNotInitializedError>()),
      );
      container.dispose();
    });

    // Mutation tests (toggleReservation, addReservation, updateReservation,
    // deleteReservation) moved to usp_dhcp_reservations_notifier_test.dart
    // as immediate* methods on L2 Provider.

    test('empty clients and reservations', () async {
      when(() => mockUsp.get(any()))
          .thenAnswer((_) async => <String, dynamic>{});

      final container = createContainer();
      final data = await container.read(dhcpDataProvider.future);

      expect(data.clientModels, isEmpty);
      expect(data.reservationModels, isEmpty);
      container.dispose();
    });

    test('DhcpData equality via DiagnosticLoggable namedProps', () async {
      final container = createContainer();
      final data1 = await container.read(dhcpDataProvider.future);
      final data2 = await container.read(dhcpDataProvider.future);

      expect(data1, equals(data2));
      expect(data1.clientModels.length, 2);
      expect(data1.reservationModels.length, 1);
      // props is derived from namedProps.values (DiagnosticLoggable mixin).
      expect(data1.props, [data1.clientModels, data1.reservationModels]);
      container.dispose();
    });

    // -----------------------------------------------------------------------
    // linksys/PrivacyGUI#1615 — does the re-fetch survive WITHOUT a listener?
    //
    // THIS PROVIDER IS THE ONE THAT WAS ACTUALLY BROKEN IN PRODUCTION, and the reason
    // is worth stating precisely. The SSE tests below hold
    // `container.listen(dhcpDataProvider, …)` for the whole test, which supplies the
    // subscriber the old `invalidateSelf()` silently needed: that call only SCHEDULED a
    // rebuild, and riverpod runs `build()` again when something READS the provider.
    //
    // Production supplied no such reader. The only dashboard consumer of this provider
    // is the `dhcp_reservations` card, which appears in the `professional` preset ALONE
    // (`usp_dashboard_preset.dart`) — so on the default `standard` preset, once the user
    // navigated away from Local Network, nothing watched it. The first `dhcpClients` or
    // `dhcpReservations` notification then did worse than miss a refresh: the two
    // `ref.listen` calls live INSIDE `build()`, so not re-running it left them
    // unregistered and every later notification unreachable.
    //
    // Measured before the fix: with a listener 2 fetches -> 4 after a `dhcpClients`
    // event; without one, 2 -> 2.
    // -----------------------------------------------------------------------
    test('#1615: dhcpClients re-fetches with NO listener held on the provider',
        () {
      fakeAsync((async) {
        final sseController = StreamController<InvalidationEvent>.broadcast();

        final container = ProviderContainer(
          overrides: [
            uspClientProvider.overrideWithValue(mockUsp),
            mutationGateProvider.overrideWithValue(MutationGate()),
            devicesDataProvider.overrideWith(
              () => _TestDevicesDataNotifier(_emptyDevicesData()),
            ),
            dataInvalidationProvider
                .overrideWith((ref) => sseController.stream),
          ],
        );

        // A one-shot read rather than a listen: deliberately what a widget that has
        // since stopped watching looks like. It still constructs the notifier, so
        // build()'s two `ref.listen` calls are registered.
        container.read(dhcpDataProvider);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 1));
        async.flushMicrotasks();

        // Asserting on the VALUE rather than a call count, because mocktail's verify
        // CONSUMES the calls it matches — counting here would leave nothing for the
        // assertion that matters.
        expect(container.read(dhcpDataProvider).hasValue, isTrue,
            reason:
                'build() must have completed, or this test asserts nothing');

        clearInteractions(mockUsp);

        sseController.add((domain: InvalidationDomain.dhcpClients, seq: 0));
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 500));
        async.flushMicrotasks();

        verify(() => mockUsp.get(any())).called(greaterThanOrEqualTo(1));

        sseController.close();
        container.dispose();
      });
    });

    test('SSE dhcpReservations domain triggers debounced re-fetch', () {
      fakeAsync((async) {
        final sseController = StreamController<InvalidationEvent>.broadcast();

        final container = ProviderContainer(
          overrides: [
            uspClientProvider.overrideWithValue(mockUsp),
            mutationGateProvider.overrideWithValue(MutationGate()),
            devicesDataProvider.overrideWith(
              () => _TestDevicesDataNotifier(_emptyDevicesData()),
            ),
            dataInvalidationProvider
                .overrideWith((ref) => sseController.stream),
          ],
        );

        container.listen(dhcpDataProvider, (_, __) {});
        async.flushMicrotasks();
        clearInteractions(mockUsp);

        // Emit SSE for dhcpReservations
        sseController
            .add((domain: InvalidationDomain.dhcpReservations, seq: 0));
        async.flushMicrotasks();

        // Timer pending — no re-fetch yet
        verifyNever(() => mockUsp.get(any()));

        // Advance past 500ms debounce
        async.elapse(const Duration(milliseconds: 500));
        async.flushMicrotasks();

        verify(() => mockUsp.get(any())).called(greaterThanOrEqualTo(1));

        sseController.close();
        container.dispose();
      });
    });

    test('SSE dhcpClients domain also triggers re-fetch', () {
      fakeAsync((async) {
        final sseController = StreamController<InvalidationEvent>.broadcast();

        final container = ProviderContainer(
          overrides: [
            uspClientProvider.overrideWithValue(mockUsp),
            mutationGateProvider.overrideWithValue(MutationGate()),
            devicesDataProvider.overrideWith(
              () => _TestDevicesDataNotifier(_emptyDevicesData()),
            ),
            dataInvalidationProvider
                .overrideWith((ref) => sseController.stream),
          ],
        );

        container.listen(dhcpDataProvider, (_, __) {});
        async.flushMicrotasks();
        clearInteractions(mockUsp);

        // Emit SSE for dhcpClients (second OR-gate branch)
        sseController.add((domain: InvalidationDomain.dhcpClients, seq: 0));
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 500));
        async.flushMicrotasks();

        verify(() => mockUsp.get(any())).called(greaterThanOrEqualTo(1));

        sseController.close();
        container.dispose();
      });
    });

    test('SSE unrelated domain does not trigger re-fetch', () {
      fakeAsync((async) {
        final sseController = StreamController<InvalidationEvent>.broadcast();

        final container = ProviderContainer(
          overrides: [
            uspClientProvider.overrideWithValue(mockUsp),
            mutationGateProvider.overrideWithValue(MutationGate()),
            devicesDataProvider.overrideWith(
              () => _TestDevicesDataNotifier(_emptyDevicesData()),
            ),
            dataInvalidationProvider
                .overrideWith((ref) => sseController.stream),
          ],
        );

        container.listen(dhcpDataProvider, (_, __) {});
        async.flushMicrotasks();
        clearInteractions(mockUsp);

        sseController.add((domain: InvalidationDomain.wifiSsids, seq: 0));
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 600));
        async.flushMicrotasks();

        verifyNever(() => mockUsp.get(any()));

        sseController.close();
        container.dispose();
      });
    });

    // The tests above emit one event each, and the earlier pair uses *different*
    // domains — so none of them can see a same-domain repeat being collapsed.
    // That collapse is what riverpod 3.x's `==`-based updateShouldNotify would
    // cause without the `seq` tag on `InvalidationEvent` (#1501 AC-B1), and it
    // is what this test pins.
    //
    // The two events are spaced past the 500ms debounce window on purpose:
    // inside it they are *meant* to merge into one refresh, so a repeat asserted
    // there could not tell a real collapse from the debouncer doing its job.
    test('two dhcpReservations events past the debounce window re-fetch twice',
        () {
      fakeAsync((async) {
        final sseController = StreamController<InvalidationEvent>.broadcast();

        final container = ProviderContainer(
          overrides: [
            uspClientProvider.overrideWithValue(mockUsp),
            mutationGateProvider.overrideWithValue(MutationGate()),
            devicesDataProvider.overrideWith(
              () => _TestDevicesDataNotifier(_emptyDevicesData()),
            ),
            dataInvalidationProvider
                .overrideWith((ref) => sseController.stream),
          ],
        );

        container.listen(dhcpDataProvider, (_, __) {});
        async.flushMicrotasks();
        clearInteractions(mockUsp);

        // First reservation added elsewhere.
        sseController
            .add((domain: InvalidationDomain.dhcpReservations, seq: 0));
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 600));
        async.flushMicrotasks();
        verify(() => mockUsp.get(any())).called(greaterThanOrEqualTo(1));
        clearInteractions(mockUsp);

        // A second one, well after the first refresh settled. Same domain, so
        // `seq` is the only thing that differs between the two events.
        sseController
            .add((domain: InvalidationDomain.dhcpReservations, seq: 1));
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 600));
        async.flushMicrotasks();
        verify(() => mockUsp.get(any())).called(greaterThanOrEqualTo(1));

        sseController.close();
        container.dispose();
      });
    });
  });
}

/// Test override for DevicesDataNotifier.
class _TestDevicesDataNotifier extends DevicesDataNotifier {
  final DevicesData _data;

  _TestDevicesDataNotifier(this._data);

  @override
  Future<DevicesData> build() async => _data;
}

/// Creates an empty DevicesData for testing.
DevicesData _emptyDevicesData({Map<String, String>? hostNameByMac}) {
  return DevicesData(
    meshNetwork: MeshNetwork(
      master: MasterNode(deviceId: 'GATEWAY', model: 'TestRouter'),
    ),
    hostNameByMac: hostNameByMac ?? const {},
  );
}
