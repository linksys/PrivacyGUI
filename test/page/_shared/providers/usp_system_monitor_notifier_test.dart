import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/models/system_monitor_state.dart';
import 'package:privacy_gui/page/_shared/providers/usp_system_monitor_notifier.dart';
import 'package:privacy_gui/page/_shared/services/usp_system_monitor_service.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_domain_ready_provider.dart';

class MockUspClient extends Mock implements UspClient {}

class MockUspSystemMonitorService extends Mock
    implements UspSystemMonitorService {}

class _AlwaysAuthenticatedNotifier extends AppConnectionStateNotifier {
  @override
  AppConnectionState build() => AppConnectionState.authenticated;
}

/// Counts reports of a failed poll — the signal three in a row should send.
class _CountingConnection extends AppConnectionStateNotifier {
  var reports = 0;
  @override
  AppConnectionState build() => AppConnectionState.authenticated;
  @override
  void reportConnectivityFailure() => reports++;
}

class _LoggedOutNotifier extends AppConnectionStateNotifier {
  @override
  AppConnectionState build() => AppConnectionState.loggedOut;
}

void main() {
  late MockUspClient mockUsp;

  final systemInfoResponse = <String, dynamic>{
    'Device.DeviceInfo.Manufacturer': 'Linksys',
    'Device.DeviceInfo.ModelName': 'M60TB',
    'Device.DeviceInfo.SerialNumber': 'ABC123',
    'Device.DeviceInfo.HardwareVersion': '1.0',
    'Device.DeviceInfo.SoftwareVersion': '1.0.16',
    'Device.DeviceInfo.UpTime': '3600',
    'Device.DeviceInfo.MemoryStatus.Total': '1000000',
    'Device.DeviceInfo.MemoryStatus.Free': '400000',
    // Below (Total − Free) / Total = 60%: it counts cache as free (#1144).
    'Device.DeviceInfo.MemoryStatus.MemoryMonitor.MemUtilization': '48',
    'Device.DeviceInfo.ProcessStatus.CPUUsage': '35',
    'Device.DeviceInfo.ActiveFirmwareImage':
        'Device.DeviceInfo.FirmwareImage.1.',
    'Device.DeviceInfo.BootFirmwareImage': 'Device.DeviceInfo.FirmwareImage.1.',
  };

  setUp(() {
    mockUsp = MockUspClient();
    when(() => mockUsp.isAuthenticated).thenReturn(true);
    when(() => mockUsp.get(any())).thenAnswer((_) async => systemInfoResponse);
  });

  ProviderContainer createContainer() {
    return ProviderContainer(
      overrides: [
        uspClientProvider.overrideWithValue(mockUsp),
        appConnectionStateProvider.overrideWith(() {
          return _AlwaysAuthenticatedNotifier();
        }),
      ],
    );
  }

  /// Create container and wait for build microtask + initial fetch.
  Future<ProviderContainer> createAndWait() async {
    final container = createContainer();
    // Trigger provider creation so build() runs and schedules microtask.
    container.read(uspSystemMonitorProvider);
    // Wait for microtask (setRefreshInterval) + async fetch to complete.
    await Future.delayed(Duration.zero);
    await Future.delayed(Duration.zero);
    return container;
  }

  group('UspSystemMonitorNotifier', () {
    test('build auto-starts with 30s default interval', () async {
      final container = await createAndWait();

      final state = container.read(uspSystemMonitorProvider);
      expect(state.refreshInterval, const Duration(seconds: 30));
      container.dispose();
    });

    test('pushSnapshot appends to history', () async {
      final container = await createAndWait();

      final notifier = container.read(uspSystemMonitorProvider.notifier);
      notifier.setRefreshInterval(null); // Stop auto-timer.
      final snapshot = SystemSnapshot(
        timestamp: DateTime(2026, 1, 1),
        cpuPercent: 50,
        memoryPercent: 60,
        totalMemoryKb: 1000,
        freeMemoryKb: 400,
        uptimeSeconds: 3600,
      );
      notifier.pushSnapshot(snapshot);

      final state = container.read(uspSystemMonitorProvider);
      expect(state.history.last.cpuPercent, 50);
      container.dispose();
    });

    test('pushSnapshot respects maxHistory ring buffer', () async {
      final container = await createAndWait();

      final notifier = container.read(uspSystemMonitorProvider.notifier);
      notifier.setRefreshInterval(null); // Stop auto-timer.
      // Push more than maxHistory snapshots.
      for (int i = 0; i < SystemMonitorState.maxHistory + 5; i++) {
        notifier.pushSnapshot(SystemSnapshot(
          timestamp: DateTime(2026, 1, 1, 0, i),
          cpuPercent: i,
          memoryPercent: i,
          totalMemoryKb: 1000,
          freeMemoryKb: 500,
          uptimeSeconds: 3600 + i * 60,
        ));
      }

      final state = container.read(uspSystemMonitorProvider);
      expect(state.history.length, SystemMonitorState.maxHistory);
      // Oldest should have been dropped; the first should be index 5.
      expect(state.history.first.cpuPercent, 5);
      container.dispose();
    });

    test('setRefreshInterval(null) stops timer', () async {
      final container = await createAndWait();

      final notifier = container.read(uspSystemMonitorProvider.notifier);
      notifier.setRefreshInterval(null);

      final state = container.read(uspSystemMonitorProvider);
      expect(state.refreshInterval, isNull);
      container.dispose();
    });

    test('fetchNow returns early when usp is null', () async {
      final container = ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(null),
          appConnectionStateProvider.overrideWith(() {
            return _AlwaysAuthenticatedNotifier();
          }),
        ],
      );
      // Trigger build + wait for microtask.
      container.read(uspSystemMonitorProvider);
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspSystemMonitorProvider.notifier);
      await notifier.fetchNow();

      verifyNever(() => mockUsp.get(any()));
      container.dispose();
    });

    test('fetchNow returns early when not authenticated', () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      final container = ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(mockUsp),
          appConnectionStateProvider.overrideWith(() {
            return _LoggedOutNotifier();
          }),
        ],
      );
      // Trigger build + wait for microtask (auto-timer won't start since not authenticated)
      container.read(uspSystemMonitorProvider);
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);
      // Clear any interactions from setup
      clearInteractions(mockUsp);

      final notifier = container.read(uspSystemMonitorProvider.notifier);
      notifier.setRefreshInterval(null);
      await notifier.fetchNow();

      verifyNever(() => mockUsp.get(any()));
      container.dispose();
    });

    test('fetchNow computes CPU and memory percentages', () async {
      final container = await createAndWait();

      final notifier = container.read(uspSystemMonitorProvider.notifier);
      notifier.setRefreshInterval(null);
      await notifier.fetchNow();

      final state = container.read(uspSystemMonitorProvider);
      final latest = state.latest;
      expect(latest, isNotNull);
      expect(latest!.cpuPercent, 35);
      // Memory: the router's MemUtilization, not (Total − Free) / Total.
      expect(latest.memoryPercent, 48);
      expect(latest.totalMemoryKb, 1000000);
      expect(latest.freeMemoryKb, 400000);
      container.dispose();
    });

    // #1212: a lost read, as UspClient throws it once it decodes the
    // envelope. It reached the poller as a raw string and was never counted.
    test('three failed polls in a row are reported', () async {
      final connection = _CountingConnection();
      final container = ProviderContainer(overrides: [
        uspClientProvider.overrideWithValue(mockUsp),
        appConnectionStateProvider.overrideWith(() => connection),
      ]);
      addTearDown(container.dispose);
      container.read(uspSystemMonitorProvider);
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);
      final notifier = container.read(uspSystemMonitorProvider.notifier);
      notifier.setRefreshInterval(null);

      when(() => mockUsp.get(any()))
          .thenThrow('Get failed: Transport error: HTTP error: HTTP 503');
      await notifier.fetchNow();
      await notifier.fetchNow();
      expect(connection.reports, 0);
      await notifier.fetchNow();

      expect(connection.reports, 1);
    });

    test('fetchNow handles error gracefully', () async {
      when(() => mockUsp.get(any())).thenThrow(Exception('fetch error'));
      final container = await createAndWait();

      final notifier = container.read(uspSystemMonitorProvider.notifier);
      notifier.setRefreshInterval(null);
      await notifier.fetchNow();

      final state = container.read(uspSystemMonitorProvider);
      expect(state.isFetching, isFalse);
      container.dispose();
    });

    test('starts timer when dashboardDomainReadyProvider already resolved',
        () async {
      final container = ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(mockUsp),
          appConnectionStateProvider.overrideWith(() {
            return _AlwaysAuthenticatedNotifier();
          }),
          dashboardDomainReadyProvider.overrideWith((ref) async {}),
        ],
      );
      // Wait for dashboardDomainReadyProvider to resolve BEFORE reading the monitor.
      await container.read(dashboardDomainReadyProvider.future);

      // Now read the monitor provider — it should detect already-resolved state.
      container.read(uspSystemMonitorProvider);
      // Wait for microtask + initial fetch.
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final state = container.read(uspSystemMonitorProvider);
      expect(state.refreshInterval, const Duration(seconds: 30));
      // Timer started and fetched data.
      verify(() => mockUsp.get(any())).called(greaterThan(0));
      container.dispose();
    });

    test(
        'does not start timer when dashboardDomainReadyProvider resolved but not authenticated',
        () async {
      final container = ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(mockUsp),
          appConnectionStateProvider.overrideWith(() {
            return _LoggedOutNotifier();
          }),
          dashboardDomainReadyProvider.overrideWith((ref) async {}),
        ],
      );
      // Wait for dashboardDomainReadyProvider to resolve BEFORE reading the monitor.
      await container.read(dashboardDomainReadyProvider.future);

      // Now read the monitor provider.
      container.read(uspSystemMonitorProvider);
      // Wait for microtask.
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      // Timer should not have started (no fetch calls).
      verifyNever(() => mockUsp.get(any()));
      container.dispose();
    });
  });

  // -------------------------------------------------------------------------
  // The dashboardDomainReadyProvider listener restarts the polling timer once
  // per settle, not once per notification.
  //
  // `is AsyncData` alone is not an edge trigger: re-running a FutureProvider
  // that already holds a value emits AsyncData(isLoading: true, value: prev)
  // via copyWithPrevious before the fresh value, and that frame satisfies
  // `is AsyncData` too — so the unguarded listener called setRefreshInterval
  // twice, each time cancelling the timer and firing an extra off-cadence
  // fetch. See doc/riverpod/listen_site_audit.md (#1502 AC-4).
  // -------------------------------------------------------------------------
  group('UspSystemMonitorNotifier — domain-ready re-notification', () {
    test('a domain-ready refetch triggers exactly one extra fetch', () async {
      final mockSvc = MockUspSystemMonitorService();
      when(() => mockSvc.fetchSnapshot())
          .thenAnswer((_) async => SystemSnapshot(
                timestamp: DateTime(2026, 1, 1),
                cpuPercent: 10,
                memoryPercent: 20,
                totalMemoryKb: 1000,
                freeMemoryKb: 800,
                uptimeSeconds: 60,
              ));

      final container = ProviderContainer(
        overrides: [
          uspClientProvider.overrideWithValue(mockUsp),
          appConnectionStateProvider
              .overrideWith(() => _AlwaysAuthenticatedNotifier()),
          uspSystemMonitorServiceProvider.overrideWithValue(mockSvc),
          dashboardDomainReadyProvider.overrideWith((ref) async {}),
        ],
      );
      addTearDown(container.dispose);

      // A permanent subscription keeps the notifier — and therefore its
      // ref.listen on dashboardDomainReadyProvider — alive, so the invalidate
      // below rebuilds eagerly instead of being deferred to the next read.
      container.listen(uspSystemMonitorProvider, (_, __) {});
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      // Consume the boot fetch so the next verify counts only what follows.
      verify(() => mockSvc.fetchSnapshot()).called(1);

      container.invalidate(dashboardDomainReadyProvider);
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      // Two listener firings (loading-with-previous, then the fresh value),
      // one fetch. Without the isLoading guard this is 2.
      verify(() => mockSvc.fetchSnapshot()).called(1);
    });
  });
}
