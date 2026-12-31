import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/providers/sse_invalidation_provider.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/generated/connected_devices.g.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/models/system_info_ui_model.dart';
import 'package:privacy_gui/page/_shared/models/wifi_client_ui_model.dart';
import 'package:privacy_gui/page/_shared/models/mesh_topology_info.dart';
import 'package:privacy_gui/page/_shared/models/client_connection_detail.dart';
import 'package:privacy_gui/page/admin/providers/system_info_data_provider.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/devices/services/usp_devices_data_service.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';

class MockUspClient extends Mock implements UspClient {}

class MockUspDevicesDataService extends Mock implements UspDevicesDataService {}

void main() {
  late MockUspClient mockUsp;
  late MockUspDevicesDataService mockDevicesSvc;

  final sampleClients = [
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
      isActive: true,
      connectionType: ConnectionType.wired,
    ),
  ];

  final sampleMeshNetwork = MeshNetwork(
    master: MasterNode(
      deviceId: 'GATEWAY',
      model: 'M60TB',
      connectedClients: sampleClients,
    ),
  );

  late DevicesDataFetchResult sampleFetchResult;

  setUp(() {
    mockUsp = MockUspClient();
    mockDevicesSvc = MockUspDevicesDataService();

    sampleFetchResult = DevicesDataFetchResult(
      codegenContext: DevicesCodegenContext.empty,
      hostNameByMac: {'AA:BB:CC:DD:EE:01': 'MyLaptop'},
      meshNetwork: sampleMeshNetwork,
    );

    when(() => mockDevicesSvc.fetch(
          wifiClientMap: any(named: 'wifiClientMap'),
          connectionDetailMap: any(named: 'connectionDetailMap'),
          gatewayName: any(named: 'gatewayName'),
          systemInfo: any(named: 'systemInfo'),
        )).thenAnswer((_) async => sampleFetchResult);

    when(() => mockDevicesSvc.fetchMeshTopology())
        .thenAnswer((_) async => MeshTopologyInfo.empty);

    when(() => mockDevicesSvc.rebuildWithWifiData(
          context: any(named: 'context'),
          wifiClientMap: any(named: 'wifiClientMap'),
          connectionDetailMap: any(named: 'connectionDetailMap'),
          meshTopology: any(named: 'meshTopology'),
          gatewayName: any(named: 'gatewayName'),
          systemInfo: any(named: 'systemInfo'),
        )).thenReturn(sampleMeshNetwork);

    when(() => mockDevicesSvc.rebuildWithMesh(
          context: any(named: 'context'),
          wifiClientMap: any(named: 'wifiClientMap'),
          connectionDetailMap: any(named: 'connectionDetailMap'),
          meshTopology: any(named: 'meshTopology'),
          gatewayName: any(named: 'gatewayName'),
          systemInfo: any(named: 'systemInfo'),
        )).thenReturn(sampleMeshNetwork);
  });

  setUpAll(() {
    registerFallbackValue(DevicesCodegenContext.empty);
    registerFallbackValue(const MeshTopologyInfo(
      nodes: [],
      clientToNodeMap: {},
    ));
    registerFallbackValue(const SystemInfoUIModel(
      manufacturer: '',
      modelName: '',
      serialNumber: '',
      hardwareVersion: '',
      softwareVersion: '',
      uptime: 0,
      totalMemory: 0,
      freeMemory: 0,
      cpuUsage: 0,
    ));
    registerFallbackValue(<String, WifiClientUIModel>{});
    registerFallbackValue(<String, ClientConnectionDetail>{});
    registerFallbackValue(<ClientDevice>[]);
  });

  ProviderContainer createContainer({
    SystemInfoData? sysInfoData,
  }) {
    return ProviderContainer(
      overrides: [
        uspClientProvider.overrideWithValue(mockUsp),
        uspDevicesDataServiceProvider.overrideWithValue(mockDevicesSvc),
        wifiDataProvider.overrideWith(() => _TestWifiDataNotifier()),
        systemInfoDataProvider.overrideWith(
          () => _TestSystemInfoDataNotifier(sysInfoData),
        ),
      ],
    );
  }

  group('DevicesDataNotifier', () {
    test('build fetches devices and builds UI models', () async {
      final container = createContainer();
      final data = await container.read(devicesDataProvider.future);

      expect(data.clientDevices, hasLength(2));
      expect(data.nodes, hasLength(1));
      verify(() => mockDevicesSvc.fetch(
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            gatewayName: any(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          )).called(1);
      container.dispose();
    });

    // #1688 review (W1). Since #1688 the nodes come only from DataElements,
    // and `svc.fetch` builds with an empty topology. A refresh or a retry runs
    // build() again with a topology already known; publishing fetch()'s network
    // as-is would drop every agent until the background read returns — and for
    // good if that read fails. build() must rebuild against the known topology,
    // as `_refetchPreservingMesh` does.
    test('a refresh keeps the agents the known topology already has', () async {
      final agent = SlaveNode(
        deviceId: 'AA:BB:CC:DD:EE:09',
        model: 'M60',
        backhaul: const BackhaulInfo(linkType: 'Wi-Fi'),
      );
      final knownTopology = MeshTopologyInfo(
        nodes: [MasterNode(deviceId: 'GATEWAY', model: 'M60TB'), agent],
        clientToNodeMap: const {},
      );
      final withAgent = MeshNetwork(
        master: MasterNode(deviceId: 'GATEWAY', model: 'M60TB'),
        slaves: [agent],
      );

      // First build: no topology yet, then the background read supplies it.
      when(() => mockDevicesSvc.fetchMeshTopology(
              bssidToBandMap: any(named: 'bssidToBandMap')))
          .thenAnswer((_) async => knownTopology);
      when(() => mockDevicesSvc.rebuildWithMesh(
            context: any(named: 'context'),
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            meshTopology: knownTopology,
            gatewayName: any(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          )).thenReturn(withAgent);

      final container = createContainer();
      await container.read(devicesDataProvider.future);
      // Let the fire-and-forget DataElements read land.
      await pumpEventQueue();
      expect(container.read(devicesDataProvider).value!.slaves, hasLength(1));

      // The refresh's own background read never returns, so what is asserted
      // is exactly what build() published.
      when(() => mockDevicesSvc.fetchMeshTopology(
              bssidToBandMap: any(named: 'bssidToBandMap')))
          .thenAnswer((_) => Completer<MeshTopologyInfo>().future);
      container.refresh(devicesDataProvider);
      final refreshed = await container.read(devicesDataProvider.future);

      expect(refreshed.slaves.map((s) => s.deviceId), ['AA:BB:CC:DD:EE:09']);
      expect(refreshed.meshTopology, knownTopology);
      container.dispose();
    });

    test('hostNameByMac is populated from fetch result', () async {
      final container = createContainer();
      final data = await container.read(devicesDataProvider.future);

      expect(data.hostNameByMac, contains('AA:BB:CC:DD:EE:01'));
      expect(data.hostNameByMac['AA:BB:CC:DD:EE:01'], 'MyLaptop');
      container.dispose();
    });

    test('build throws when usp is null', () async {
      final container = ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(null),
          wifiDataProvider.overrideWith(() => _TestWifiDataNotifier()),
          systemInfoDataProvider.overrideWith(
            () => _TestSystemInfoDataNotifier(null),
          ),
        ],
      );

      expect(
        container.read(devicesDataProvider.future),
        throwsA(isA<ServiceNotInitializedError>()),
      );
      container.dispose();
    });

    test('wifi data timeout falls back to empty WifiData', () async {
      final container = ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(mockUsp),
          uspDevicesDataServiceProvider.overrideWithValue(mockDevicesSvc),
          wifiDataProvider
              .overrideWith(() => _TestWifiDataNotifier(shouldThrow: true)),
          systemInfoDataProvider.overrideWith(
            () => _TestSystemInfoDataNotifier(null),
          ),
        ],
      );

      final data = await container.read(devicesDataProvider.future);
      expect(data.clientDevices, isNotEmpty);

      verify(() => mockDevicesSvc.fetch(
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            gatewayName: any(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          )).called(1);
      container.dispose();
    });

    test('DevicesData copyWith works', () {
      final data = DevicesData(
        meshNetwork: MeshNetwork(
          master: MasterNode(deviceId: 'GATEWAY', model: 'Test'),
        ),
      );
      final updated = data.copyWith(
        hostNameByMac: {'AA:BB': 'Test'},
      );
      expect(updated.hostNameByMac, {'AA:BB': 'Test'});
      expect(updated.clientDevices, isEmpty);
    });

    test('DevicesData props for equality', () {
      final a = DevicesData(
        meshNetwork: MeshNetwork(
          master: MasterNode(deviceId: 'GATEWAY', model: 'Test'),
        ),
      );
      final b = DevicesData(
        meshNetwork: MeshNetwork(
          master: MasterNode(deviceId: 'GATEWAY', model: 'Test'),
        ),
      );
      expect(a, equals(b));

      final c = DevicesData(
        meshNetwork: MeshNetwork(
          master: MasterNode(deviceId: 'GATEWAY', model: 'Test'),
        ),
        hostNameByMac: {'AA:BB': 'Test'},
      );
      expect(a, isNot(equals(c)));
    });

    test('SSE connectedDevices domain triggers debounced re-fetch', () {
      fakeAsync((async) {
        final sseController = StreamController<InvalidationEvent>.broadcast();

        final container = ProviderContainer(
          overrides: [
            uspClientProvider.overrideWithValue(mockUsp),
            uspDevicesDataServiceProvider.overrideWithValue(mockDevicesSvc),
            wifiDataProvider.overrideWith(() => _TestWifiDataNotifier()),
            systemInfoDataProvider.overrideWith(
              () => _TestSystemInfoDataNotifier(null),
            ),
            sseInvalidationProvider.overrideWith((ref) => sseController.stream),
          ],
        );

        container.listen(devicesDataProvider, (_, __) {});
        async.flushMicrotasks();
        clearInteractions(mockDevicesSvc);

        sseController
            .add((domain: InvalidationDomain.connectedDevices, seq: 0));
        async.flushMicrotasks();

        // Timer pending — no re-fetch yet
        verifyNever(() => mockDevicesSvc.fetch(
              wifiClientMap: any(named: 'wifiClientMap'),
              connectionDetailMap: any(named: 'connectionDetailMap'),
              gatewayName: any(named: 'gatewayName'),
              systemInfo: any(named: 'systemInfo'),
            ));

        async.elapse(const Duration(milliseconds: 500));
        async.flushMicrotasks();

        verify(() => mockDevicesSvc.fetch(
              wifiClientMap: any(named: 'wifiClientMap'),
              connectionDetailMap: any(named: 'connectionDetailMap'),
              gatewayName: any(named: 'gatewayName'),
              systemInfo: any(named: 'systemInfo'),
            )).called(1);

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
            uspDevicesDataServiceProvider.overrideWithValue(mockDevicesSvc),
            wifiDataProvider.overrideWith(() => _TestWifiDataNotifier()),
            systemInfoDataProvider.overrideWith(
              () => _TestSystemInfoDataNotifier(null),
            ),
            sseInvalidationProvider.overrideWith((ref) => sseController.stream),
          ],
        );

        container.listen(devicesDataProvider, (_, __) {});
        async.flushMicrotasks();
        clearInteractions(mockDevicesSvc);

        sseController.add((domain: InvalidationDomain.dmz, seq: 0));
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 600));
        async.flushMicrotasks();

        verifyNever(() => mockDevicesSvc.fetch(
              wifiClientMap: any(named: 'wifiClientMap'),
              connectionDetailMap: any(named: 'connectionDetailMap'),
              gatewayName: any(named: 'gatewayName'),
              systemInfo: any(named: 'systemInfo'),
            ));

        sseController.close();
        container.dispose();
      });
    });

    // The two tests above emit one event each, so neither can see a same-domain
    // repeat being collapsed. That collapse is what riverpod 3.x's `==`-based
    // updateShouldNotify would cause without the `seq` tag on
    // `InvalidationEvent` (#1501 AC-B1), and it is what this test pins.
    //
    // The two events are spaced past the 500ms debounce window on purpose:
    // inside it they are *meant* to merge into one refresh, so a repeat asserted
    // there could not tell a real collapse from the debouncer doing its job.
    test('two connectedDevices events past the debounce window re-fetch twice',
        () {
      fakeAsync((async) {
        final sseController = StreamController<InvalidationEvent>.broadcast();

        final container = ProviderContainer(
          overrides: [
            uspClientProvider.overrideWithValue(mockUsp),
            uspDevicesDataServiceProvider.overrideWithValue(mockDevicesSvc),
            wifiDataProvider.overrideWith(() => _TestWifiDataNotifier()),
            systemInfoDataProvider.overrideWith(
              () => _TestSystemInfoDataNotifier(null),
            ),
            sseInvalidationProvider.overrideWith((ref) => sseController.stream),
          ],
        );

        container.listen(devicesDataProvider, (_, __) {});
        async.flushMicrotasks();
        clearInteractions(mockDevicesSvc);

        void expectOneFetch() {
          verify(() => mockDevicesSvc.fetch(
                wifiClientMap: any(named: 'wifiClientMap'),
                connectionDetailMap: any(named: 'connectionDetailMap'),
                gatewayName: any(named: 'gatewayName'),
                systemInfo: any(named: 'systemInfo'),
              )).called(1);
        }

        // A device joins.
        sseController
            .add((domain: InvalidationDomain.connectedDevices, seq: 0));
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 600));
        async.flushMicrotasks();
        expectOneFetch();

        // Another one joins, well after the first refresh settled. Same domain,
        // so `seq` is the only thing that differs between the two events — and
        // if the second is dropped the new device never appears in the list.
        sseController
            .add((domain: InvalidationDomain.connectedDevices, seq: 1));
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 600));
        async.flushMicrotasks();
        expectOneFetch();

        sseController.close();
        container.dispose();
      });
    });

    test('gatewayName uses modelName from sysData', () async {
      final sysData = SystemInfoData(
        model: SystemInfoUIModel(
          manufacturer: 'Linksys',
          modelName: 'M60TB',
          serialNumber: 'SN',
          hardwareVersion: '1.0',
          softwareVersion: '1.0.16',
          uptime: 0,
          totalMemory: 0,
          freeMemory: 0,
          cpuUsage: 0,
        ),
      );
      final container = createContainer(sysInfoData: sysData);
      await container.read(systemInfoDataProvider.future);
      await container.read(devicesDataProvider.future);

      final captured = verify(() => mockDevicesSvc.fetch(
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            gatewayName: captureAny(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          )).captured;
      expect(captured.first, 'M60TB');
      container.dispose();
    });
  });

  // -------------------------------------------------------------------------
  // The wifiDataProvider listener rebuilds the mesh once per upstream settle,
  // not once per notification.
  //
  // Re-running an AsyncNotifier that already holds a value emits
  // AsyncData(isLoading: true, value: prev) via copyWithPrevious before the
  // fresh value. Without the isLoading guard the listener rebuilt the mesh from
  // that stale WifiData and assigned an extra state — an emission this
  // provider's own downstream listeners then saw as well. See
  // doc/riverpod/listen_site_audit.md (#1502 AC-4).
  // -------------------------------------------------------------------------
  // The detail page's save (#1691): write through the service, then read the
  // devices back so the page shows what the router now holds.
  group('DevicesDataNotifier — updateIdentity', () {
    void stubUpdate(Future<void> Function() answer) {
      when(() => mockDevicesSvc.updateIdentity(
            macs: any(named: 'macs'),
            name: any(named: 'name'),
            userTypeCode: any(named: 'userTypeCode'),
          )).thenAnswer((_) => answer());
    }

    int fetchCount() => verify(() => mockDevicesSvc.fetch(
          wifiClientMap: any(named: 'wifiClientMap'),
          connectionDetailMap: any(named: 'connectionDetailMap'),
          gatewayName: any(named: 'gatewayName'),
          systemInfo: any(named: 'systemInfo'),
        )).callCount;

    test('writes through the service, then reads the devices back', () async {
      stubUpdate(() async {});
      final container = createContainer();
      await container.read(devicesDataProvider.future);
      fetchCount(); // resets the count: build's own fetch

      await container.read(devicesDataProvider.notifier).updateIdentity(
        macs: ['AA:BB:CC:DD:EE:03', 'AA:BB:CC:DD:EE:07'],
        name: 'Living room TV',
        userTypeCode: '4',
      );

      // Every row of a merged device reaches the service (#1719).
      verify(() => mockDevicesSvc.updateIdentity(
            macs: ['AA:BB:CC:DD:EE:03', 'AA:BB:CC:DD:EE:07'],
            name: 'Living room TV',
            userTypeCode: '4',
          )).called(1);
      expect(fetchCount(), 1);
      container.dispose();
    });

    // Constitution Art. IV Rule 3: the WASM USP client takes one mutation at a
    // time, so the Set runs inside the shared lock; the read-back does not.
    test('writes inside the USP mutation lock', () async {
      final container = createContainer();
      await container.read(devicesDataProvider.future);
      final lock = container.read(uspMutationLockProvider);
      bool? lockedDuringWrite;
      stubUpdate(() async => lockedDuringWrite = lock.isLocked);

      await container.read(devicesDataProvider.notifier).updateIdentity(
        macs: ['AA:BB:CC:DD:EE:03'],
        name: 'x',
        userTypeCode: '1',
      );

      expect(lockedDuringWrite, isTrue);
      expect(lock.isLocked, isFalse);
      container.dispose();
    });

    test('a refused write is thrown and nothing is read back', () async {
      stubUpdate(() async => throw const UspCompleteFailureError(
            summary: 'refused',
            failures: [],
          ));
      final container = createContainer();
      await container.read(devicesDataProvider.future);
      fetchCount();

      await expectLater(
        container.read(devicesDataProvider.notifier).updateIdentity(
          macs: ['AA:BB:CC:DD:EE:03'],
          name: 'x',
          userTypeCode: '1',
        ),
        throwsA(isA<UspCompleteFailureError>()),
      );
      verifyNever(() => mockDevicesSvc.fetch(
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            gatewayName: any(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          ));
      container.dispose();
    });
  });

  group('DevicesDataNotifier — wifi data re-notification', () {
    test('a wifi refetch rebuilds the mesh exactly once', () async {
      // The listener early-returns on DevicesCodegenContext.empty, so the fetch
      // result must carry a non-empty context.
      sampleFetchResult = DevicesDataFetchResult(
        codegenContext: DevicesCodegenContext(ConnectedDevices(items: [
          ConnectedDevice(
            instancePath: 'Device.Hosts.Host.1.',
            macAddress: 'AA:BB:CC:DD:EE:01',
            ipAddress: '192.168.1.101',
            hostName: 'MyLaptop',
            isActive: true,
            interface_: 'Device.WiFi.SSID.1.',
            ipv4Addresses: const [],
            ipv6Addresses: const [],
          ),
        ])),
        hostNameByMac: {'AA:BB:CC:DD:EE:01': 'MyLaptop'},
        meshNetwork: sampleMeshNetwork,
      );

      final container = createContainer();
      addTearDown(container.dispose);

      // A permanent subscription keeps the notifier — and therefore its
      // ref.listen on wifiDataProvider — alive, so the invalidate below
      // rebuilds eagerly instead of being deferred to the next read.
      container.listen(devicesDataProvider, (_, __) {});
      await container.read(devicesDataProvider.future);

      // Boot goes through fetch(), not the wifi listener: at the listener's
      // first firing the notifier has no state yet, so it early-returns. That
      // makes the count below attributable entirely to the refetch.
      verifyNever(() => mockDevicesSvc.rebuildWithWifiData(
            context: any(named: 'context'),
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            meshTopology: any(named: 'meshTopology'),
            gatewayName: any(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          ));

      container.invalidate(wifiDataProvider);
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      // Two listener firings (loading-with-previous, then the fresh value),
      // one mesh rebuild. Without the isLoading guard this is 2.
      verify(() => mockDevicesSvc.rebuildWithWifiData(
            context: any(named: 'context'),
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            meshTopology: any(named: 'meshTopology'),
            gatewayName: any(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          )).called(1);
    });
  });

  // -------------------------------------------------------------------------
  // linksys/PrivacyGUI#1631 — three publish sites, no ordering guard.
  //
  // This provider never used `invalidateSelf()`, so it never had riverpod's coalescing:
  // two overlapping refreshes have always resolved in COMPLETION order rather than in the
  // order the device was read. `connectedDevices` is the highest-frequency domain the app
  // subscribes to, and `_refetchPreservingMesh` awaits WifiData with a 5s timeout before
  // it even calls `fetch()`, so two events landing inside one window is the ordinary case
  // on a busy network — not a race that needs contriving.
  //
  // Both tests below make the OLDER read finish LAST, which is the case that used to
  // publish stale data with nothing to correct it.
  // -------------------------------------------------------------------------
  group('DevicesDataNotifier — #1631 ordering guard', () {
    test('an older refresh finishing last does not publish', () async {
      final sseController = StreamController<InvalidationEvent>.broadcast();
      addTearDown(sseController.close);

      // Three fetches: build()'s, then one per push. The two pushes are resolved OUT OF
      // ORDER by hand — the older one completes last, which is the case that used to win.
      final older = Completer<DevicesDataFetchResult>();
      final newer = Completer<DevicesDataFetchResult>();
      var calls = 0;
      when(() => mockDevicesSvc.fetch(
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            gatewayName: any(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          )).thenAnswer((_) {
        calls++;
        if (calls == 1) return Future.value(_tagged('build'));
        if (calls == 2) return older.future;
        if (calls == 3) return newer.future;
        return Future.value(_tagged('unexpected'));
      });

      final container = ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(mockUsp),
          uspDevicesDataServiceProvider.overrideWithValue(mockDevicesSvc),
          wifiDataProvider.overrideWith(() => _TestWifiDataNotifier()),
          systemInfoDataProvider.overrideWith(
            () => _TestSystemInfoDataNotifier(null),
          ),
          sseInvalidationProvider.overrideWith((ref) => sseController.stream),
        ],
      );
      addTearDown(container.dispose);

      container.listen(devicesDataProvider, (_, __) {});
      await container.read(devicesDataProvider.future);

      // Two pushes, each past the debounce window, so both refreshes really start and
      // both are in flight together.
      sseController.add((domain: InvalidationDomain.connectedDevices, seq: 0));
      await Future.delayed(const Duration(milliseconds: 600));
      sseController.add((domain: InvalidationDomain.connectedDevices, seq: 1));
      await Future.delayed(const Duration(milliseconds: 600));

      expect(calls, 3, reason: 'both pushes must have started a fetch');

      // Newer completes first, then the older one — the inversion this pins.
      newer.complete(_tagged('newer'));
      await Future.delayed(Duration.zero);
      older.complete(_tagged('older'));
      await Future.delayed(Duration.zero);

      expect(container.read(devicesDataProvider).valueOrNull?.hostNameByMac,
          {'TAG': 'newer'},
          reason:
              'the newer read must survive the older one finishing after it');
    });

    test('a superseded refresh\'s mesh update does not publish either',
        () async {
      // WHY THIS IS SEPARATE. The other two tests exercise the guard in
      // `_refetchPreservingMesh`. `_fetchMeshAndUpdate` has its own, and the shared mock
      // returns `MeshTopologyInfo.empty` — which that method treats as "nothing to do" and
      // returns on, before reaching its write. So the mesh guard was uncovered: removing it
      // left every test green. Measured, not assumed.
      //
      // It is the more dangerous of the two, because it is fire-and-forget: nothing awaits
      // it, so a stale mesh publishing has no caller to notice.
      final sseController = StreamController<InvalidationEvent>.broadcast();
      addTearDown(sseController.close);

      final meshHeld = Completer<MeshTopologyInfo>();
      var meshCalls = 0;
      when(() => mockDevicesSvc.fetchMeshTopology(
            bssidToBandMap: any(named: 'bssidToBandMap'),
          )).thenAnswer((_) {
        meshCalls++;
        // The first mesh fetch (build()'s) is held open; later ones resolve empty so they
        // return early and cannot themselves publish.
        return meshCalls == 1
            ? meshHeld.future
            : Future.value(MeshTopologyInfo.empty);
      });
      when(() => mockDevicesSvc.rebuildWithMesh(
            context: any(named: 'context'),
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            meshTopology: any(named: 'meshTopology'),
            gatewayName: any(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          )).thenAnswer((_) => MeshNetwork(
            master: MasterNode(deviceId: 'GATEWAY', model: 'MESH-REBUILD'),
          ));

      var fetchCalls = 0;
      when(() => mockDevicesSvc.fetch(
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            gatewayName: any(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          )).thenAnswer((_) {
        fetchCalls++;
        return Future.value(_tagged(fetchCalls == 1 ? 'build' : 'newer'));
      });

      final container = ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(mockUsp),
          uspDevicesDataServiceProvider.overrideWithValue(mockDevicesSvc),
          wifiDataProvider.overrideWith(() => _TestWifiDataNotifier()),
          systemInfoDataProvider.overrideWith(
            () => _TestSystemInfoDataNotifier(null),
          ),
          sseInvalidationProvider.overrideWith((ref) => sseController.stream),
        ],
      );
      addTearDown(container.dispose);

      container.listen(devicesDataProvider, (_, __) {});
      await container.read(devicesDataProvider.future);

      // A push refresh runs to completion, superseding build()'s generation.
      sseController.add((domain: InvalidationDomain.connectedDevices, seq: 0));
      await Future.delayed(const Duration(milliseconds: 600));
      expect(container.read(devicesDataProvider).valueOrNull?.hostNameByMac,
          {'TAG': 'newer'});

      // NOW build()'s mesh fetch finally returns, with a non-empty topology so it reaches
      // its write. It belongs to a generation that has been superseded.
      // Non-empty only so `_fetchMeshAndUpdate` gets past its `isEmpty` early return and
      // reaches the write this test is about.
      meshHeld.complete(MeshTopologyInfo(
        nodes: [MasterNode(deviceId: 'GATEWAY', model: 'M60TB')],
        clientToNodeMap: const {},
      ));
      await Future.delayed(Duration.zero);

      // ASSERT ON THE MESH, NOT ON hostNameByMac. The superseded publish would be
      // `cur.copyWith(meshTopology:, meshNetwork:)` where `cur` is already the newer
      // value — so `hostNameByMac` reads `newer` either way, and an assertion on it
      // cannot tell the guard from its absence. Measured: with the guard removed, the tag
      // assertion still passed while the mesh had been overwritten.
      final finalData = container.read(devicesDataProvider).valueOrNull!;
      expect(finalData.meshTopology.isEmpty, isTrue,
          reason:
              'the superseded mesh update must not have published its topology');
      expect(
          finalData.nodes.map((n) => n.model), isNot(contains('MESH-REBUILD')),
          reason: 'nor the MeshNetwork it rebuilt from it');
    });

    test('a rebuild supersedes a refresh already in flight', () async {
      final sseController = StreamController<InvalidationEvent>.broadcast();
      addTearDown(sseController.close);

      final inFlight = Completer<DevicesDataFetchResult>();
      var call = 0;
      when(() => mockDevicesSvc.fetch(
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            gatewayName: any(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          )).thenAnswer((_) {
        call++;
        // 1: build(). 2: the push refresh, held open. 3: the rebuild.
        if (call == 2) return inFlight.future;
        return Future.value(_tagged(call == 1 ? 'build' : 'rebuild'));
      });

      final container = ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(mockUsp),
          uspDevicesDataServiceProvider.overrideWithValue(mockDevicesSvc),
          wifiDataProvider.overrideWith(() => _TestWifiDataNotifier()),
          systemInfoDataProvider.overrideWith(
            () => _TestSystemInfoDataNotifier(null),
          ),
          sseInvalidationProvider.overrideWith((ref) => sseController.stream),
        ],
      );
      addTearDown(container.dispose);

      container.listen(devicesDataProvider, (_, __) {});
      await container.read(devicesDataProvider.future);

      // A push refresh starts and blocks inside `fetch()`.
      sseController.add((domain: InvalidationDomain.connectedDevices, seq: 0));
      await Future.delayed(const Duration(milliseconds: 600));

      // THE CASE THIS PINS: a pull-to-refresh or a post-save invalidate while that push
      // is still awaiting. `build()` bumps the generation, so the push must not publish
      // when it finally returns — otherwise the user pulls to refresh and gets the value
      // from before the pull.
      final rebuilt = await container.refresh(devicesDataProvider.future);
      expect(rebuilt.hostNameByMac, {'TAG': 'rebuild'});

      inFlight.complete(_tagged('older'));
      await Future.delayed(Duration.zero);

      expect(container.read(devicesDataProvider).valueOrNull?.hostNameByMac,
          {'TAG': 'rebuild'},
          reason: 'the rebuild wins; the superseded push must not republish');
    });
  });

  // -------------------------------------------------------------------------
  // #1828: a node joining or leaving DataElements re-reads the mesh on its own.
  // Before it, a departed node stayed on screen until an unrelated Hosts push.
  //
  // Every test runs under fakeAsync: the debounce is a 500 ms Timer, and a
  // real-time wait just past it races a loaded machine.
  // -------------------------------------------------------------------------
  group('DevicesDataNotifier — meshNodes push (#1828)', () {
    final controller = MasterNode(deviceId: 'GATEWAY', model: 'M60TB');
    final agent = SlaveNode(
      deviceId: 'AA:BB:CC:DD:EE:09',
      model: 'M60',
      backhaul: const BackhaulInfo(linkType: 'Wi-Fi'),
    );
    final withAgent = MeshTopologyInfo(
      nodes: [controller, agent],
      clientToNodeMap: const {},
    );
    final controllerOnly = MeshTopologyInfo(
      nodes: [controller],
      clientToNodeMap: const {},
    );

    late StreamController<InvalidationEvent> sse;

    setUp(() {
      sse = StreamController<InvalidationEvent>.broadcast();
      // Each topology rebuilds into the network it describes, so a test can read
      // the agent's presence off the published value.
      when(() => mockDevicesSvc.rebuildWithMesh(
            context: any(named: 'context'),
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            meshTopology: any(named: 'meshTopology'),
            gatewayName: any(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          )).thenAnswer((invocation) {
        final topology =
            invocation.namedArguments[#meshTopology] as MeshTopologyInfo;
        return MeshNetwork(
          master: controller,
          slaves: topology.nodes.whereType<SlaveNode>().toList(),
        );
      });
    });

    tearDown(() => sse.close());

    /// Builds the provider and lets build() and its background mesh read land.
    ProviderContainer start(FakeAsync async) {
      final container = ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(mockUsp),
          uspDevicesDataServiceProvider.overrideWithValue(mockDevicesSvc),
          wifiDataProvider.overrideWith(() => _TestWifiDataNotifier()),
          systemInfoDataProvider.overrideWith(
            () => _TestSystemInfoDataNotifier(null),
          ),
          sseInvalidationProvider.overrideWith((ref) => sse.stream),
        ],
      );
      container.listen(devicesDataProvider, (_, __) {});
      async.flushMicrotasks();
      return container;
    }

    /// Past the 500 ms debounce, with the read it starts allowed to land.
    void pastDebounce(FakeAsync async) =>
        async.elapse(const Duration(milliseconds: 600));

    MeshTopologyInfo topologyOf(ProviderContainer container) =>
        container.read(devicesDataProvider).value!.meshTopology;

    // The answers below are taken in order. A read beyond them throws a
    // StateError inside the mock, which the provider's own catch turns into a log
    // line; the tests that care about an extra read count the reads instead.
    void stubMeshReads(List<Future<MeshTopologyInfo> Function()> reads) {
      var call = 0;
      when(() => mockDevicesSvc.fetchMeshTopology(
            bssidToBandMap: any(named: 'bssidToBandMap'),
          )).thenAnswer((_) {
        if (call >= reads.length) {
          throw StateError('unexpected DataElements read ${call + 1}');
        }
        return reads[call++]();
      });
    }

    void stubDeviceReads(
        List<Future<DevicesDataFetchResult> Function()> reads) {
      var call = 0;
      when(() => mockDevicesSvc.fetch(
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            gatewayName: any(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          )).thenAnswer((_) {
        if (call >= reads.length) {
          throw StateError('unexpected device read ${call + 1}');
        }
        return reads[call++]();
      });
    }

    void verifyMeshReads(int count) {
      verify(() => mockDevicesSvc.fetchMeshTopology(
            bssidToBandMap: any(named: 'bssidToBandMap'),
          )).called(count);
    }

    void verifyNoDeviceRead() {
      verifyNever(() => mockDevicesSvc.fetch(
            wifiClientMap: any(named: 'wifiClientMap'),
            connectionDetailMap: any(named: 'connectionDetailMap'),
            gatewayName: any(named: 'gatewayName'),
            systemInfo: any(named: 'systemInfo'),
          ));
    }

    test('a burst of pushes re-reads DataElements once, and not the devices',
        () {
      fakeAsync((async) {
        when(() => mockDevicesSvc.fetchMeshTopology(
              bssidToBandMap: any(named: 'bssidToBandMap'),
            )).thenAnswer((_) async => withAgent);

        final container = start(async);
        clearInteractions(mockDevicesSvc);

        // Several node events inside the debounce window.
        sse.add((domain: InvalidationDomain.meshNodes, seq: 0));
        sse.add((domain: InvalidationDomain.meshNodes, seq: 1));
        async.elapse(const Duration(milliseconds: 200));
        sse.add((domain: InvalidationDomain.meshNodes, seq: 2));
        async.flushMicrotasks();
        verifyNever(() => mockDevicesSvc.fetchMeshTopology(
              bssidToBandMap: any(named: 'bssidToBandMap'),
            ));

        async.elapse(const Duration(milliseconds: 500));
        async.flushMicrotasks();

        verifyMeshReads(1);
        verifyNoDeviceRead();
        container.dispose();
      });
    });

    // What keeps the Live map moving (#2145): the Hosts pushes that come while
    // any device passes traffic are the only reads of DataElements, and
    // DataElements is where every client's signal and rate come from.
    test('a Hosts push re-reads DataElements and publishes what it read', () {
      fakeAsync((async) {
        const phone = '11:22:33:44:55:01';
        final before = MeshTopologyInfo(
          nodes: [controller],
          clientToNodeMap: const {phone: 'GATEWAY'},
          clientSignalMap: const {phone: -60},
        );
        final after = MeshTopologyInfo(
          nodes: [controller],
          clientToNodeMap: const {phone: 'GATEWAY'},
          clientSignalMap: const {phone: -42},
        );
        stubMeshReads([
          () async => before, // build()'s background read
          () async => after, // after the Hosts push's device read
        ]);

        final container = start(async);
        expect(topologyOf(container).clientSignalMap[phone], -60);

        sse.add((domain: InvalidationDomain.connectedDevices, seq: 0));
        pastDebounce(async);

        expect(topologyOf(container).clientSignalMap[phone], -42);
        verify(() => mockDevicesSvc.rebuildWithMesh(
              context: any(named: 'context'),
              wifiClientMap: any(named: 'wifiClientMap'),
              connectionDetailMap: any(named: 'connectionDetailMap'),
              meshTopology: after,
              gatewayName: any(named: 'gatewayName'),
              systemInfo: any(named: 'systemInfo'),
            )).called(1);
        container.dispose();
      });
    });

    // A cached or in-flight read from before the node change would answer a read
    // after it with the old topology. The service calls are logged in the order
    // they are made.
    List<String> logCalls() {
      final calls = <String>[];
      when(() => mockDevicesSvc.dropSharedReads())
          .thenAnswer((_) => calls.add('drop'));
      return calls;
    }

    Future<MeshTopologyInfo> Function() loggedRead(
            List<String> calls, MeshTopologyInfo topology) =>
        () async {
          calls.add('read');
          return topology;
        };

    test(
        'a meshNodes push drops the shared reads as it arrives; a Hosts push '
        'does not', () {
      fakeAsync((async) {
        final calls = logCalls();
        stubMeshReads([
          loggedRead(calls, withAgent), // build()'s background read
          loggedRead(calls, withAgent), // after the Hosts push's device read
          loggedRead(calls, controllerOnly), // the meshNodes push's read
        ]);

        final container = start(async);

        sse.add((domain: InvalidationDomain.connectedDevices, seq: 0));
        pastDebounce(async);
        expect(calls, ['read', 'read']);

        sse.add((domain: InvalidationDomain.meshNodes, seq: 1));
        async.flushMicrotasks();
        expect(calls, ['read', 'read', 'drop'],
            reason: 'dropped as the push arrives, before the debounce');

        pastDebounce(async);
        expect(calls, ['read', 'read', 'drop', 'read']);
        expect(topologyOf(container), controllerOnly);
        container.dispose();
      });
    });

    test(
        'a rebuild that cancels a pending push reads the mesh after the shared '
        'reads were dropped', () {
      fakeAsync((async) {
        // The push's own read never runs; the rebuild's mesh read stands in for
        // it, and must not be answered from before the node change either.
        final calls = logCalls();
        stubMeshReads([
          loggedRead(calls, withAgent), // build()'s background read
          loggedRead(calls, controllerOnly), // the rebuild's own read
        ]);

        final container = start(async);

        sse.add((domain: InvalidationDomain.meshNodes, seq: 0));
        async.elapse(const Duration(milliseconds: 100));
        container.refresh(devicesDataProvider);
        async.flushMicrotasks();
        pastDebounce(async);

        expect(calls, ['read', 'drop', 'read']);
        expect(topologyOf(container), controllerOnly);
        container.dispose();
      });
    });

    test('a node DataElements dropped leaves the topology', () {
      fakeAsync((async) {
        stubMeshReads([
          () async => withAgent, // build()'s background read
          () async => controllerOnly, // the push's read
        ]);

        final container = start(async);
        expect(container.read(devicesDataProvider).value!.slaves, hasLength(1));
        clearInteractions(mockDevicesSvc);

        sse.add((domain: InvalidationDomain.meshNodes, seq: 0));
        pastDebounce(async);

        final data = container.read(devicesDataProvider).value!;
        expect(data.slaves, isEmpty);
        expect(data.meshTopology, controllerOnly);
        verifyNoDeviceRead();
        container.dispose();
      });
    });

    test('a node DataElements added appears in the topology', () {
      fakeAsync((async) {
        stubMeshReads([
          () async => controllerOnly,
          () async => withAgent,
        ]);

        final container = start(async);
        expect(container.read(devicesDataProvider).value!.slaves, isEmpty);

        sse.add((domain: InvalidationDomain.meshNodes, seq: 0));
        pastDebounce(async);

        final data = container.read(devicesDataProvider).value!;
        expect(data.slaves.map((s) => s.deviceId), ['AA:BB:CC:DD:EE:09']);
        expect(data.meshTopology, withAgent);
        container.dispose();
      });
    });

    test('an older mesh read finishing last does not replace a newer one', () {
      fakeAsync((async) {
        // The case the mesh number exists for. A Hosts push's mesh read starts
        // first and is held; the node then leaves, its push's read starts second
        // and returns first. The first read, still holding the node, returns last.
        final older = Completer<MeshTopologyInfo>();
        final newer = Completer<MeshTopologyInfo>();
        stubMeshReads([
          () async => withAgent, // build()'s background read
          () => older.future, // after the Hosts push's device read
          () => newer.future, // the meshNodes push's read
        ]);

        final container = start(async);

        sse.add((domain: InvalidationDomain.connectedDevices, seq: 0));
        pastDebounce(async);
        sse.add((domain: InvalidationDomain.meshNodes, seq: 1));
        pastDebounce(async);

        newer.complete(controllerOnly);
        async.flushMicrotasks();
        expect(container.read(devicesDataProvider).value!.slaves, isEmpty);

        older.complete(withAgent);
        async.flushMicrotasks();

        expect(topologyOf(container), controllerOnly,
            reason:
                'the read that started first must not publish over the newer');
        expect(container.read(devicesDataProvider).value!.slaves, isEmpty);
        container.dispose();
      });
    });

    test(
        'a held mesh re-read does not replace a newer mesh a device read '
        'published', () {
      fakeAsync((async) {
        // The push's mesh read is held, holding the node; a Hosts push then reads
        // the devices and the mesh again, which starts later, returns first
        // without the node, and publishes. The push's read returns last.
        final pushRead = Completer<MeshTopologyInfo>();
        stubMeshReads([
          () async => withAgent, // build()'s background read
          () => pushRead.future, // the meshNodes push's read
          () async => controllerOnly, // after the Hosts push's device read
        ]);

        final container = start(async);

        sse.add((domain: InvalidationDomain.meshNodes, seq: 0));
        pastDebounce(async);
        sse.add((domain: InvalidationDomain.connectedDevices, seq: 1));
        pastDebounce(async);
        expect(topologyOf(container), controllerOnly);

        pushRead.complete(withAgent);
        async.flushMicrotasks();

        expect(topologyOf(container), controllerOnly,
            reason: 'the older mesh read must not publish over the newer');
        container.dispose();
      });
    });

    test('a rebuild cancels a pending push', () {
      fakeAsync((async) {
        when(() => mockDevicesSvc.fetchMeshTopology(
              bssidToBandMap: any(named: 'bssidToBandMap'),
            )).thenAnswer((_) async => withAgent);

        final container = start(async);

        sse.add((domain: InvalidationDomain.meshNodes, seq: 0));
        async.elapse(const Duration(milliseconds: 100));
        clearInteractions(mockDevicesSvc);

        // A pull-to-refresh inside the window: the rebuild reads the mesh itself.
        container.refresh(devicesDataProvider);
        async.flushMicrotasks();
        pastDebounce(async);

        verifyMeshReads(1);
        container.dispose();
      });
    });

    test(
        'a rebuild that returns after a newer device read leaves its mesh alone',
        () {
      fakeAsync((async) {
        // A pull-to-refresh whose device fetch is slow, and a Hosts push whose
        // device read overtakes it. The rebuild belongs to a superseded
        // generation when it returns; it must not keep the newer device read's
        // mesh from publishing.
        final rebuildFetch = Completer<DevicesDataFetchResult>();
        final pushMesh = Completer<MeshTopologyInfo>();
        stubDeviceReads([
          () async => _tagged('build'),
          () => rebuildFetch.future, // the pull-to-refresh
          () async => _tagged('push'), // the Hosts push
        ]);
        stubMeshReads([
          () async => withAgent, // build()'s background read
          () => pushMesh.future, // after the Hosts push's device read
        ]);

        final container = start(async);

        container.refresh(devicesDataProvider);
        async.flushMicrotasks();
        sse.add((domain: InvalidationDomain.connectedDevices, seq: 0));
        pastDebounce(async);

        rebuildFetch.complete(_tagged('rebuild'));
        async.flushMicrotasks();
        pushMesh.complete(controllerOnly);
        async.flushMicrotasks();

        expect(topologyOf(container), controllerOnly,
            reason: 'the newer device read\'s mesh must publish');
        // build()'s and the Hosts push's. A third would be the superseded rebuild
        // reading the mesh it can only drop.
        verifyMeshReads(2);
        container.dispose();
      });
    });

    test('a newer mesh read that fails does not stop an older one', () {
      fakeAsync((async) {
        // `fetchMeshTopology` turns a faulted read into an empty topology. The
        // push's read faults; the Hosts push's read, started earlier, still
        // succeeds and must publish.
        final older = Completer<MeshTopologyInfo>();
        stubMeshReads([
          () async => withAgent, // build()'s background read
          () => older.future, // after the Hosts push's device read
          () async => MeshTopologyInfo.empty, // the meshNodes push's, faulted
        ]);

        final container = start(async);

        sse.add((domain: InvalidationDomain.connectedDevices, seq: 0));
        pastDebounce(async);
        sse.add((domain: InvalidationDomain.meshNodes, seq: 1));
        pastDebounce(async);

        older.complete(controllerOnly);
        async.flushMicrotasks();

        expect(topologyOf(container), controllerOnly);
        container.dispose();
      });
    });

    test(
        'a device read keeps the topology a mesh read published while it waited',
        () {
      fakeAsync((async) {
        // The Hosts push's device read is held in its fetch while the meshNodes
        // push's read publishes the node leaving. The device read's first pass
        // must build on that topology, not on the one from before it awaited.
        final pushFetch = Completer<DevicesDataFetchResult>();
        stubDeviceReads([
          () async => _tagged('build'),
          () => pushFetch.future, // the Hosts push
        ]);
        stubMeshReads([
          () async => withAgent, // build()'s background read
          () async => controllerOnly, // the meshNodes push's read
          () => Completer<MeshTopologyInfo>().future, // the Hosts push's
        ]);

        final container = start(async);

        sse.add((domain: InvalidationDomain.connectedDevices, seq: 0));
        pastDebounce(async);
        sse.add((domain: InvalidationDomain.meshNodes, seq: 1));
        pastDebounce(async);
        expect(topologyOf(container), controllerOnly);

        pushFetch.complete(_tagged('push'));
        async.flushMicrotasks();

        final data = container.read(devicesDataProvider).value!;
        expect(data.hostNameByMac, {'TAG': 'push'});
        expect(data.meshTopology, controllerOnly,
            reason: 'the first pass must not put the departed node back');
        container.dispose();
      });
    });

    // The push's read belongs to no device read. A device read that starts while
    // it is in flight and ends without a topology must not take the node change
    // down with it.
    test(
        'a mesh re-read is kept when a device read that starts meanwhile fails',
        () {
      fakeAsync((async) {
        final pushRead = Completer<MeshTopologyInfo>();
        stubDeviceReads([
          () async => _tagged('build'),
          () => Future.error(Exception('fetch failed')), // the Hosts push
        ]);
        stubMeshReads([
          () async => withAgent, // build()'s background read
          () => pushRead.future, // the meshNodes push's read
        ]);

        final container = start(async);

        sse.add((domain: InvalidationDomain.meshNodes, seq: 0));
        pastDebounce(async);
        sse.add((domain: InvalidationDomain.connectedDevices, seq: 1));
        pastDebounce(async);

        pushRead.complete(controllerOnly);
        async.flushMicrotasks();

        expect(topologyOf(container), controllerOnly);
        container.dispose();
      });
    });

    test('a mesh re-read is kept when a newer device read\'s mesh read faults',
        () {
      fakeAsync((async) {
        final pushRead = Completer<MeshTopologyInfo>();
        stubMeshReads([
          () async => withAgent, // build()'s background read
          () => pushRead.future, // the meshNodes push's read
          () async => MeshTopologyInfo.empty, // the Hosts push's, faulted
        ]);

        final container = start(async);

        sse.add((domain: InvalidationDomain.meshNodes, seq: 0));
        pastDebounce(async);
        sse.add((domain: InvalidationDomain.connectedDevices, seq: 1));
        pastDebounce(async);

        pushRead.complete(controllerOnly);
        async.flushMicrotasks();

        expect(topologyOf(container), controllerOnly);
        container.dispose();
      });
    });

    test('a mesh re-read does not publish while a rebuild is loading', () {
      fakeAsync((async) {
        // Publishing would end the pull-to-refresh early with the devices from
        // before it. The rebuild reads the mesh itself after its fetch.
        final rebuildFetch = Completer<DevicesDataFetchResult>();
        stubDeviceReads([
          () async => _tagged('build'),
          () => rebuildFetch.future, // the pull-to-refresh
        ]);
        stubMeshReads([
          () async => withAgent, // build()'s background read
          () async => controllerOnly, // the meshNodes push's read
          () async => controllerOnly, // the rebuild's own read
        ]);

        final container = start(async);

        container.refresh(devicesDataProvider);
        async.flushMicrotasks();
        sse.add((domain: InvalidationDomain.meshNodes, seq: 0));
        pastDebounce(async);

        final during = container.read(devicesDataProvider);
        expect(during.isLoading, isTrue,
            reason: 'the push read must not end the rebuild\'s loading');
        expect(during.value!.meshTopology, withAgent);

        rebuildFetch.complete(_tagged('rebuild'));
        async.flushMicrotasks();

        final data = container.read(devicesDataProvider).value!;
        expect(data.hostNameByMac, {'TAG': 'rebuild'});
        expect(data.meshTopology, controllerOnly);
        container.dispose();
      });
    });

    test('a mesh re-read does not replace a failed rebuild\'s error', () {
      fakeAsync((async) {
        // The Retry view shows the error; the old list must not come back over it.
        final pushRead = Completer<MeshTopologyInfo>();
        stubDeviceReads([
          () async => _tagged('build'),
          () => Future.error(Exception('fetch failed')), // the pull-to-refresh
        ]);
        stubMeshReads([
          () async => withAgent, // build()'s background read
          () => pushRead.future, // the meshNodes push's read
        ]);

        final container = start(async);

        sse.add((domain: InvalidationDomain.meshNodes, seq: 0));
        pastDebounce(async);
        container.refresh(devicesDataProvider);
        async.flushMicrotasks();
        expect(container.read(devicesDataProvider).hasError, isTrue);

        pushRead.complete(controllerOnly);
        async.flushMicrotasks();

        expect(container.read(devicesDataProvider).hasError, isTrue);
        container.dispose();
      });
    });

    // A push's read that lands during a rebuild waits for it rather than leaving
    // the node change to the rebuild's own mesh read, which the rebuild may not
    // have.
    test(
        'a mesh re-read that lands during a rebuild publishes after it when the '
        'rebuild\'s mesh read faults', () {
      fakeAsync((async) {
        final rebuildFetch = Completer<DevicesDataFetchResult>();
        stubDeviceReads([
          () async => _tagged('build'),
          () => rebuildFetch.future, // the pull-to-refresh
        ]);
        stubMeshReads([
          () async => withAgent, // build()'s background read
          () async => controllerOnly, // the meshNodes push's read
          () async => MeshTopologyInfo.empty, // the rebuild's own, faulted
        ]);

        final container = start(async);

        container.refresh(devicesDataProvider);
        async.flushMicrotasks();
        sse.add((domain: InvalidationDomain.meshNodes, seq: 0));
        pastDebounce(async);
        expect(container.read(devicesDataProvider).isLoading, isTrue);

        rebuildFetch.complete(_tagged('rebuild'));
        async.flushMicrotasks();

        final data = container.read(devicesDataProvider).value!;
        expect(data.hostNameByMac, {'TAG': 'rebuild'});
        expect(data.meshTopology, controllerOnly);
        container.dispose();
      });
    });

    test(
        'a mesh re-read that lands during a rebuild publishes after it when a '
        'device read supersedes the rebuild and fails', () {
      fakeAsync((async) {
        // The superseded rebuild does not read the mesh, and the device read that
        // superseded it fails before it does.
        final rebuildFetch = Completer<DevicesDataFetchResult>();
        stubDeviceReads([
          () async => _tagged('build'),
          () => rebuildFetch.future, // the pull-to-refresh
          () => Future.error(Exception('fetch failed')), // the Hosts push
        ]);
        stubMeshReads([
          () async => withAgent, // build()'s background read
          () async => controllerOnly, // the meshNodes push's read
        ]);

        final container = start(async);

        container.refresh(devicesDataProvider);
        async.flushMicrotasks();
        sse.add((domain: InvalidationDomain.meshNodes, seq: 0));
        pastDebounce(async);
        sse.add((domain: InvalidationDomain.connectedDevices, seq: 1));
        pastDebounce(async);

        rebuildFetch.complete(_tagged('rebuild'));
        async.flushMicrotasks();

        expect(topologyOf(container), controllerOnly);
        // build()'s and the push's: the superseded rebuild does not read the mesh.
        verifyMeshReads(2);
        container.dispose();
      });
    });
  });
}

/// A fetch result carrying nothing but a label, so a test can say WHICH read a published
/// value came from. Counting clients would need a whole `MeshNetwork` per variant and
/// would still only distinguish them by size.
DevicesDataFetchResult _tagged(String tag) => DevicesDataFetchResult(
      codegenContext: DevicesCodegenContext.empty,
      hostNameByMac: {'TAG': tag},
      meshNetwork: MeshNetwork(
        master: MasterNode(deviceId: 'GATEWAY', model: 'M60TB'),
      ),
    );

/// Test override for WifiDataNotifier.
class _TestWifiDataNotifier extends WifiDataNotifier {
  final bool shouldThrow;

  _TestWifiDataNotifier({this.shouldThrow = false});

  @override
  Future<WifiData> build() async {
    if (shouldThrow) throw Exception('wifi fetch failed');
    return const WifiData.empty();
  }
}

/// Test override for SystemInfoDataNotifier.
class _TestSystemInfoDataNotifier extends SystemInfoDataNotifier {
  final SystemInfoData? _data;

  _TestSystemInfoDataNotifier(this._data);

  @override
  Future<SystemInfoData> build() async {
    if (_data == null) throw Exception('no system info');
    return _data;
  }
}
