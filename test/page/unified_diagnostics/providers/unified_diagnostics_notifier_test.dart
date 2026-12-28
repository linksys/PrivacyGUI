import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/active_ipv4_connection.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_tool_results.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/services/network_diagnostics_executor.dart';
import 'package:privacy_gui/generated/dns_client.g.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/device_score.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_probe_ui_models.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/speed_test_state.dart';
import 'package:privacy_gui/page/unified_diagnostics/providers/speed_test_notifier.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_result.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_state.dart';
import 'package:privacy_gui/page/unified_diagnostics/providers/unified_diagnostics_notifier.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/diagnostic_report_service.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/unified_diagnostics_service.dart';
import 'package:privacy_gui/page/_shared/models/wifi_radio_ui_model.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';

import '../../../mocks/test_data/wifi_settings_test_data.dart';

class _MockUnifiedDiagnosticsService extends Mock
    implements UnifiedDiagnosticsService {}

class _MockExecutor extends Mock implements NetworkDiagnosticsExecutor {}

class _MockReportService extends Mock implements DiagnosticReportService {}

class _MockScope extends Mock implements DiagnosticScope {}

class _MockUspClient extends Mock implements UspClient {}

/// The session's Wi-Fi data for the congestion step (#1778): [radios] at
/// first, [refreshed] once the utilization re-read has run, a failed Wi-Fi
/// read when [fail] is set, and a failed utilization re-read when
/// [refreshError] is set. Only `refreshUtilizationOrThrow()` is faked, so
/// `refreshUtilization()` keeps its production behaviour around it.
class _FakeWifiDataNotifier extends WifiDataNotifier {
  final List<WifiRadioUIModel> radios;
  final List<WifiRadioUIModel>? refreshed;
  final bool fail;
  final ServiceError? refreshError;
  int refreshCount = 0;

  _FakeWifiDataNotifier(this.radios,
      {this.refreshed, this.fail = false, this.refreshError});

  @override
  Future<WifiData> build() async {
    if (fail) throw StateError('Wi-Fi read failed');
    return WifiData(
        codegenContext: WifiCodegenContext.empty, radioModels: radios);
  }

  @override
  Future<void> refreshUtilizationOrThrow() async {
    refreshCount++;
    final error = refreshError;
    if (error != null) throw error;
    final next = refreshed;
    if (next != null) {
      state = AsyncData(WifiData(
          codegenContext: WifiCodegenContext.empty, radioModels: next));
    }
  }
}

void main() {
  late _MockUnifiedDiagnosticsService mockService;
  late _MockExecutor mockExecutor;
  late _MockScope mockScope;

  setUp(() {
    mockService = _MockUnifiedDiagnosticsService();
    mockExecutor = _MockExecutor();
    mockScope = _MockScope();

    // Default scope lifecycle stubs
    when(() => mockExecutor.acquireScope(
          referencePaths: any(named: 'referencePaths'),
        )).thenAnswer((_) async => mockScope);
    when(() => mockScope.isReleased).thenReturn(false);
    when(() => mockScope.release()).thenAnswer((_) async {});

    // attachScope is invoked by the notifier whenever a scope is acquired
    when(() => mockService.attachScope(any())).thenReturn(null);

    // Default DNS stubs for flows that include DNS lookup
    when(() => mockService.nsLookup(any())).thenAnswer(
      (_) async => const NsLookupResult(
        hostName: 'www.google.com',
        status: 'Complete',
        successCount: 1,
        answers: [
          NsLookupAnswer(
            index: 1,
            status: 'Success',
            answerType: 'A',
            hostNameReturned: 'www.google.com',
            ipAddresses: ['142.250.80.46'],
            dnsServerIp: '8.8.8.8',
            responseTimeMs: 15,
          ),
        ],
      ),
    );
    when(() => mockService.getDnsClient()).thenAnswer(
      (_) async => const DnsClient(
        enabled: true,
        status: 'Enabled',
        serverCount: 1,
        servers: [
          DnsServer(
            instancePath: 'Device.DNS.Client.Server.1.',
            address: '8.8.8.8',
            type: 'DHCPv4',
            enabled: true,
            status: 'Enabled',
            alias: '',
            interface_: '',
          ),
        ],
      ),
    );

    // Default DHCP pool stub for internet flow
    when(() => mockService.checkDhcpPool()).thenAnswer(
      (_) async => const DhcpPoolUsageUIModel(
        enabled: true,
        minAddress: '192.168.1.100',
        maxAddress: '192.168.1.149',
        capacity: 50,
        usedLeases: 5,
        totalLeases: 5,
      ),
    );
  });

  setUpAll(() {
    registerFallbackValue(_FakeScope());
    registerFallbackValue(const UnifiedDiagnosticsState());
  });

  ProviderContainer createContainer({_FakeWifiDataNotifier? wifiData}) {
    final container = ProviderContainer(
      overrides: [
        unifiedDiagnosticsServiceProvider.overrideWithValue(mockService),
        networkDiagnosticsExecutorProvider.overrideWithValue(mockExecutor),
        // Override speed test provider to avoid real network calls
        speedTestProvider.overrideWith(() => _MockSpeedTestNotifier()),
        wifiDataProvider
            .overrideWith(() => wifiData ?? _FakeWifiDataNotifier(const [])),
      ],
    );
    // Keep AutoDispose provider alive for the duration of each test.
    container.listen(unifiedDiagnosticsProvider, (_, __) {});
    return container;
  }

  group('UnifiedDiagnosticsNotifier', () {
    test('initial state is idle', () {
      final container = createContainer();
      final state = container.read(unifiedDiagnosticsProvider);

      expect(state.step, DiagnosticStep.idle);
      expect(state.flow, isNull);
      expect(state.results, isEmpty);
      container.dispose();
    });

    test('cancel() resets state and releases scope if acquired', () async {
      final container = createContainer();
      final notifier = container.read(unifiedDiagnosticsProvider.notifier);

      await notifier.cancel();

      final state = container.read(unifiedDiagnosticsProvider);
      expect(state.step, DiagnosticStep.idle);
      // No scope was acquired in this flow, so release() must NOT be called.
      verifyNever(() => mockScope.release());
      container.dispose();
    });

    group('No Internet Flow', () {
      test('runs WAN → DHCP → Gateway → DNS → Internet sequence', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        // Mock successful WAN check
        when(() => mockService.checkWanStatus()).thenAnswer(
          (_) async => const WanStatusUIModel(
            status: 'Up',
            ipAddress: '192.168.1.100',
            subnetMask: '255.255.255.0',
            addressingType: 'DHCP',
          ),
        );

        // Mock successful ping operations
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => _createPingResult('192.168.1.1'));
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));

        await notifier.selectFlow(DiagnosticFlow.internet);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.step, DiagnosticStep.showingResults);
        // WAN, DHCP Pool, Gateway, DNS Ping, DNS Lookup, Internet.
        // Speed test disabled: blocked by FW support (#857).
        expect(state.results.length, 6);
        expect(state.results.every((r) => r.isOk), isTrue);
        container.dispose();
      });

      test('skips an inapplicable tunnel gateway and still checks Internet',
          () async {
        final container = createContainer();
        addTearDown(container.dispose);
        when(() => mockService.checkWanStatus()).thenAnswer(
          (_) async => const WanStatusUIModel(
            status: 'Up',
            ipAddress: '',
            subnetMask: '',
            addressingType: 'DS-Lite',
            usesTunnel: true,
          ),
        );
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => null);
        when(() => mockService.pingDns(
                host: any(named: 'host'),
                repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
                host: any(named: 'host'),
                repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => _createPingResult('1.1.1.1'));
        await container
            .read(unifiedDiagnosticsProvider.notifier)
            .selectFlow(DiagnosticFlow.internet);
        await Future.delayed(Duration.zero);
        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.step, DiagnosticStep.showingResults);
        expect(
            state.results
                .singleWhere((r) => r.step == DiagnosticStep.checkingWanStatus)
                .isOk,
            isTrue);
        expect(
            state.results
                .singleWhere((r) => r.step == DiagnosticStep.pingGateway)
                .isSkipped,
            isTrue);
        expect(
            state.results
                .singleWhere((r) => r.step == DiagnosticStep.pingInternet)
                .isOk,
            isTrue);
        expect(
            state.recommendations.any((r) => r.id == 'gateway_fail'), isFalse);
      });

      test('records WAN error result and continues flow', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkWanStatus()).thenAnswer(
          (_) async => const WanStatusUIModel(
            status: 'Down',
            ipAddress: '',
            subnetMask: '',
            addressingType: 'DHCP',
          ),
        );
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => _createFailedPingResult('192.168.1.1'));
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createFailedPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createFailedPingResult('1.1.1.1'));

        await notifier.selectFlow(DiagnosticFlow.internet);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.step, DiagnosticStep.showingResults);
        // Flow no longer early-stops; all checks run and the WAN-down result
        // is preserved in the results list.
        final wanResult = state.results.firstWhere(
          (r) => r.step == DiagnosticStep.checkingWanStatus,
        );
        expect(wanResult.isError, isTrue);
        expect(state.recommendations, isNotEmpty);
        container.dispose();
      });

      test('skips DHCP for static IP', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkWanStatus()).thenAnswer(
          (_) async => const WanStatusUIModel(
            status: 'Up',
            ipAddress: '192.168.1.100',
            subnetMask: '255.255.255.0',
            addressingType: 'Static',
          ),
        );

        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => _createPingResult('192.168.1.1'));
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));

        await notifier.selectFlow(DiagnosticFlow.internet);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        // New flow no longer probes DHCP lease — only checks the LAN-side DHCP
        // pool, which is independent of WAN addressing type.
        expect(
          state.results.any((r) => r.step == DiagnosticStep.checkingDhcp),
          isFalse,
        );
        expect(
          state.results.any((r) => r.step == DiagnosticStep.checkingDhcpPool),
          isTrue,
        );
        container.dispose();
      });

      test('generates gateway recommendation on ping failure', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkWanStatus()).thenAnswer(
          (_) async => const WanStatusUIModel(
            status: 'Up',
            ipAddress: '192.168.1.100',
            subnetMask: '255.255.255.0',
            addressingType: 'DHCP',
          ),
        );

        // Gateway ping fails
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => _createFailedPingResult('192.168.1.1'));
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));

        await notifier.selectFlow(DiagnosticFlow.internet);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        expect(
          state.recommendations.any((r) => r.id == 'gateway_unreachable'),
          isTrue,
        );
        container.dispose();
      });
    });

    group('Capability lifecycle', () {
      test('capability loss stops the run before another connection read',
          () async {
        final client = _MockUspClient();
        final connection = Completer<Map<String, dynamic>>();
        var supported = true;
        when(() => client.get(any(), priority: any(named: 'priority')))
            .thenAnswer((_) => connection.future);
        final container = ProviderContainer(overrides: [
          uspClientProvider.overrideWithValue(client),
          deviceCapabilitiesProvider.overrideWith((_) => supported
              ? DeviceCapabilities({DeviceCapability.autoIPoE})
              : DeviceCapabilities.empty),
          networkDiagnosticsExecutorProvider.overrideWithValue(mockExecutor),
        ]);
        addTearDown(container.dispose);
        container.listen(unifiedDiagnosticsProvider, (_, __) {});
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);
        final run = notifier.runFullDiagnostic();
        await Future<void>.delayed(Duration.zero);

        supported = false;
        container.invalidate(deviceCapabilitiesProvider);
        await container.pump();
        expect(container.read(unifiedDiagnosticsProvider).step,
            DiagnosticStep.idle);
        connection.complete({
          ActiveIpv4Connection.path: jsonEncode({
            'apiVersion': 1,
            'available': true,
            'state': 'Up',
            'activeIPv4Route': true,
            'tunnelType': 'DS-Lite',
          }),
        });
        await run;
        await notifier.teardownDone;

        final requests = verify(() =>
                client.get(captureAny(), priority: any(named: 'priority')))
            .captured;
        expect(requests, [
          [ActiveIpv4Connection.path]
        ]);
        verifyNever(() => mockExecutor.acquireScope(
            referencePaths: any(named: 'referencePaths')));
        expect(container.read(unifiedDiagnosticsProvider).step,
            DiagnosticStep.idle);
      });

      test('capability loss retires an acquiring scope before a fresh run',
          () async {
        final replacementService = _MockUnifiedDiagnosticsService();
        final replacementScope = _MockScope();
        final acquiring = Completer<DiagnosticScope>();
        var supported = true;
        var acquisitions = 0;
        when(() => replacementScope.isReleased).thenReturn(false);
        when(() => replacementScope.release()).thenAnswer((_) async {});
        when(() => mockExecutor.acquireScope(
              referencePaths: any(named: 'referencePaths'),
            )).thenAnswer((_) {
          acquisitions++;
          return acquisitions == 1
              ? acquiring.future
              : Future.value(replacementScope);
        });
        for (final service in [mockService, replacementService]) {
          when(() => service.checkWanStatus())
              .thenAnswer((_) async => const WanStatusUIModel(
                    status: 'Up',
                    ipAddress: '192.0.2.1',
                    subnetMask: '255.255.255.0',
                    addressingType: 'DHCP',
                  ));
          when(() => service.attachScope(any())).thenReturn(null);
          when(() => service.pingInternet(
                host: any(named: 'host'),
                repeatCount: any(named: 'repeatCount'),
              )).thenAnswer((_) async => _createPingResult('1.1.1.1'));
        }
        final container = ProviderContainer(overrides: [
          deviceCapabilitiesProvider.overrideWith((_) => supported
              ? DeviceCapabilities({DeviceCapability.autoIPoE})
              : DeviceCapabilities.empty),
          unifiedDiagnosticsServiceProvider.overrideWith((ref) => ref
                  .watch(deviceCapabilitiesProvider)
                  .has(DeviceCapability.autoIPoE)
              ? mockService
              : replacementService),
          networkDiagnosticsExecutorProvider.overrideWithValue(mockExecutor),
        ]);
        addTearDown(container.dispose);
        container.listen(unifiedDiagnosticsProvider, (_, __) {});
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);
        final staleRun = notifier.startWithPreQualifier();
        await Future<void>.delayed(Duration.zero);
        expect(acquisitions, 1);

        supported = false;
        container.invalidate(deviceCapabilitiesProvider);
        await container.pump();
        expect(container.read(unifiedDiagnosticsProvider).step,
            DiagnosticStep.idle);
        acquiring.complete(mockScope);
        await staleRun;
        await notifier.teardownDone;

        verify(() => mockScope.release()).called(1);
        verifyNever(() => mockService.attachScope(any()));
        verifyNever(() => replacementService.attachScope(any()));
        verifyNever(() => mockService.pingInternet(
            host: any(named: 'host'), repeatCount: any(named: 'repeatCount')));

        await notifier.startWithPreQualifier();

        verifyInOrder([
          () => replacementService.attachScope(replacementScope),
          () => replacementService.pingInternet(repeatCount: 1),
        ]);
        expect(acquisitions, 2);
        expect(container.read(unifiedDiagnosticsProvider).preQualifierResult,
            PreQualifierResult.internetOk);
        await notifier.cancel();
        await notifier.teardownDone;
        verify(() => replacementScope.release()).called(1);
      });
    });

    group('Scope Lifecycle', () {
      test('acquires scope and attaches to service before ping operations',
          () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkWanStatus()).thenAnswer(
          (_) async => const WanStatusUIModel(
            status: 'Up',
            ipAddress: '192.168.1.100',
            subnetMask: '255.255.255.0',
            addressingType: 'DHCP',
          ),
        );
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => _createPingResult('192.168.1.1'));
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));

        await notifier.selectFlow(DiagnosticFlow.internet);
        await Future.delayed(Duration.zero);

        // Scope acquired exactly once (lazy-cached) and attached to service.
        verify(() => mockExecutor.acquireScope(
              referencePaths: any(named: 'referencePaths'),
            )).called(1);
        verify(() => mockService.attachScope(mockScope)).called(1);
        container.dispose();
      });

      test('reuses scope across multiple flow runs (restart)', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkWanStatus()).thenAnswer(
          (_) async => const WanStatusUIModel(
            status: 'Up',
            ipAddress: '192.168.1.100',
            subnetMask: '255.255.255.0',
            addressingType: 'DHCP',
          ),
        );
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => _createPingResult('192.168.1.1'));
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));

        await notifier.selectFlow(DiagnosticFlow.internet);
        await Future.delayed(Duration.zero);

        await notifier.restart();
        await Future.delayed(Duration.zero);

        // Scope cached after first ensure — never re-acquired.
        verify(() => mockExecutor.acquireScope(
              referencePaths: any(named: 'referencePaths'),
            )).called(1);
        verify(() => mockService.checkWanStatus()).called(2);
        container.dispose();
      });

      test('disposing container releases scope', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkWanStatus()).thenAnswer(
          (_) async => const WanStatusUIModel(
            status: 'Up',
            ipAddress: '192.168.1.100',
            subnetMask: '255.255.255.0',
            addressingType: 'DHCP',
          ),
        );
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => _createPingResult('192.168.1.1'));
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));

        await notifier.selectFlow(DiagnosticFlow.internet);
        await Future.delayed(Duration.zero);

        container.dispose();
        // Drain microtasks so async ref.onDispose callback fires.
        await Future<void>.delayed(Duration.zero);

        verify(() => mockScope.release()).called(1);
      });

      test('release scope even when ping throws mid-flow', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkWanStatus()).thenAnswer(
          (_) async => const WanStatusUIModel(
            status: 'Up',
            ipAddress: '192.168.1.100',
            subnetMask: '255.255.255.0',
            addressingType: 'DHCP',
          ),
        );
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenThrow(Exception('Network error'));
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));

        await notifier.selectFlow(DiagnosticFlow.internet);
        await Future.delayed(Duration.zero);

        container.dispose();
        await Future<void>.delayed(Duration.zero);

        // Even though gateway ping threw, the scope must still be released
        // exactly once on dispose.
        verify(() => mockScope.release()).called(1);
      });
    });

    group('Mesh / Backhaul Flow', () {
      test('marks step as skipped when no mesh nodes exist', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkMeshBackhaul())
            .thenAnswer((_) async => const []);

        await notifier.selectFlow(DiagnosticFlow.meshBackhaul);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.step, DiagnosticStep.showingResults);
        expect(state.results.length, 1);
        expect(state.results.first, isA<MeshBackhaulCheckUIModel>());
        expect(state.results.first.isSkipped, isTrue);
        container.dispose();
      });

      test('reports ok severity when all nodes are healthy', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkMeshBackhaul()).thenAnswer((_) async => [
              const MeshBackhaulNodeRecord(
                nodeId: 'agent-A',
                label: 'Linksys M60TB',
                linkType: 'Ethernet',
                lastUplinkRateKbps: 1000,
                lastDownlinkRateKbps: 1000,
                signalStrengthDbm: 0,
                isController: false,
                severity: MeshBackhaulSeverity.healthy,
              ),
            ]);

        await notifier.selectFlow(DiagnosticFlow.meshBackhaul);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.step, DiagnosticStep.showingResults);
        final result = state.results.single as MeshBackhaulCheckUIModel;
        expect(result.severity, DiagnosticSeverity.ok);
        expect(result.nodes.single.severity, MeshBackhaulSeverity.healthy);
        // Healthy backhaul → no recommendations.
        expect(state.recommendations, isEmpty);
        container.dispose();
      });

      // The seam between the service and the two tiles that print the medium.
      // The service leaves `linkType` null for a link whose medium firmware never
      // reported (#1555); if this mapping substituted anything the views would
      // print it as fact, which is what an earlier revision of that change did
      // with `'Wi-Fi'`.
      test('an unreported medium stays null through the mapping', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkMeshBackhaul()).thenAnswer((_) async => [
              const MeshBackhaulNodeRecord(
                nodeId: 'agent-A',
                label: 'Linksys M60TB',
                linkType: null,
                lastUplinkRateKbps: 800,
                lastDownlinkRateKbps: 800,
                signalStrengthDbm: -50,
                isController: false,
                severity: MeshBackhaulSeverity.healthy,
              ),
            ]);

        await notifier.selectFlow(DiagnosticFlow.meshBackhaul);
        await Future.delayed(Duration.zero);

        final result = container.read(unifiedDiagnosticsProvider).results.single
            as MeshBackhaulCheckUIModel;
        expect(result.nodes.single.linkType, isNull);
        expect(result.nodes.single.isWired, isFalse,
            reason: 'an unknown medium is not a claim of a cable');
        container.dispose();
      });

      test('emits warning + reposition recommendation when any node is weak',
          () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkMeshBackhaul()).thenAnswer((_) async => [
              const MeshBackhaulNodeRecord(
                nodeId: 'agent-A',
                label: 'Linksys M60TB',
                linkType: 'Wi-Fi',
                lastUplinkRateKbps: 200,
                lastDownlinkRateKbps: 200,
                signalStrengthDbm: -70,
                isController: false,
                severity: MeshBackhaulSeverity.weak,
              ),
            ]);

        await notifier.selectFlow(DiagnosticFlow.meshBackhaul);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        final result = state.results.single as MeshBackhaulCheckUIModel;
        expect(result.severity, DiagnosticSeverity.warning);
        expect(result.weakCount, 1);
        expect(result.poorCount, 0);
        expect(state.recommendations.any((r) => r.id == 'mesh_backhaul_weak'),
            isTrue);
        container.dispose();
      });

      test(
          'emits error + ethernet-backhaul recommendation when any node is poor',
          () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkMeshBackhaul()).thenAnswer((_) async => [
              const MeshBackhaulNodeRecord(
                nodeId: 'agent-A',
                label: 'Linksys M60TB',
                linkType: 'Wi-Fi',
                lastUplinkRateKbps: 50,
                lastDownlinkRateKbps: 50,
                signalStrengthDbm: -80,
                isController: false,
                severity: MeshBackhaulSeverity.poor,
              ),
              const MeshBackhaulNodeRecord(
                nodeId: 'agent-B',
                label: 'Linksys M60TB',
                linkType: 'Wi-Fi',
                lastUplinkRateKbps: 200,
                lastDownlinkRateKbps: 200,
                signalStrengthDbm: -70,
                isController: false,
                severity: MeshBackhaulSeverity.weak,
              ),
            ]);

        await notifier.selectFlow(DiagnosticFlow.meshBackhaul);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        final result = state.results.single as MeshBackhaulCheckUIModel;
        expect(result.severity, DiagnosticSeverity.error);
        expect(result.poorCount, 1);
        expect(result.weakCount, 1);
        // When any node is poor, only the poor recommendation is added —
        // weak is suppressed because the poor case dominates.
        expect(state.recommendations.any((r) => r.id == 'mesh_backhaul_poor'),
            isTrue);
        expect(state.recommendations.any((r) => r.id == 'mesh_backhaul_weak'),
            isFalse);
        container.dispose();
      });

      test('captures error result when service.checkMeshBackhaul throws',
          () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkMeshBackhaul())
            .thenThrow(Exception('USP failed'));

        await notifier.selectFlow(DiagnosticFlow.meshBackhaul);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.step, DiagnosticStep.showingResults);
        expect(state.results.single.isError, isTrue);
        expect(state.results.single.step, DiagnosticStep.checkingMeshBackhaul);
        container.dispose();
      });
    });

    group('Device Issues Flow', () {
      test('runs getDeviceScores and reports ok severity for healthy fleet',
          () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.getDeviceScores())
            .thenAnswer((_) async => const [
                  DeviceScoreUIModel(
                    macAddress: 'AA:BB:CC:DD:EE:FF',
                    name: 'iPhone',
                    rssiDbm: -55,
                    downlinkKbps: 100000,
                    isWireless: true,
                  ),
                ]);

        await notifier.selectFlow(DiagnosticFlow.deviceIssues);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.step, DiagnosticStep.showingResults);
        expect(state.results.single, isA<DeviceIssuesCheckUIModel>());
        expect(state.results.single.severity, DiagnosticSeverity.ok);
        container.dispose();
      });

      test('captures error result when getDeviceScores throws', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.getDeviceScores())
            .thenThrow(Exception('USP failed'));

        await notifier.selectFlow(DiagnosticFlow.deviceIssues);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.step, DiagnosticStep.showingResults);
        expect(state.results.single.isError, isTrue);
        container.dispose();
      });
    });

    group('WiFi Coverage Flow', () {
      test('reports ok severity when coverage is healthy', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.analyzeWifiCoverage())
            .thenAnswer((_) async => const WifiCoverageUIModel(
                  totalWirelessDevices: 4,
                  weakSignalDevices: [],
                  averageSignalStrength: -55,
                  radios: [],
                ));

        await notifier.selectFlow(DiagnosticFlow.wifiCoverage);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.step, DiagnosticStep.showingResults);
        expect(state.results.first, isA<WifiCoverageCheckUIModel>());
        expect(state.results.first.severity, DiagnosticSeverity.ok);
        expect(state.results.last, isA<ChannelCongestionCheckUIModel>());
        container.dispose();
      });

      group('channel congestion step (#1778)', () {
        setUp(() {
          when(() => mockService.analyzeWifiCoverage())
              .thenAnswer((_) async => const WifiCoverageUIModel(
                    totalWirelessDevices: 4,
                    weakSignalDevices: [],
                    averageSignalStrength: -55,
                    radios: [],
                  ));
        });

        Future<UnifiedDiagnosticsState> run(
            _FakeWifiDataNotifier wifiData) async {
          final container = createContainer(wifiData: wifiData);
          addTearDown(container.dispose);
          await container
              .read(unifiedDiagnosticsProvider.notifier)
              .selectFlow(DiagnosticFlow.wifiCoverage);
          await Future.delayed(Duration.zero);
          return container.read(unifiedDiagnosticsProvider);
        }

        WifiRadioUIModel radio(String band, int? utilization,
                {int channel = 6}) =>
            WifiSettingsTestData.createRadioUIModel(
                instancePath: 'Device.WiFi.Radio.${band == '5GHz' ? 2 : 1}.',
                band: band,
                channel: channel,
                utilization: utilization);

        test('warns and recommends Channel Finder when a channel is busy',
            () async {
          final state = await run(_FakeWifiDataNotifier(
              [radio('2.4GHz', 40), radio('5GHz', 140, channel: 48)]));

          final step = state.results.last as ChannelCongestionCheckUIModel;
          expect(step.severity, DiagnosticSeverity.warning);
          expect(step.busiest?.band, '5GHz');
          final rec =
              state.recommendations.singleWhere((r) => r.id == 'busy_channel');
          expect(rec.actionId, RecommendationUIModel.openChannelFinder);
        });

        test('is ok and recommends nothing when every channel is below half',
            () async {
          final state = await run(
              _FakeWifiDataNotifier([radio('2.4GHz', 40), radio('5GHz', 127)]));

          expect(state.results.last.severity, DiagnosticSeverity.ok);
          expect(state.recommendations.where((r) => r.id == 'busy_channel'),
              isEmpty);
        });

        test('judges the utilization read just now, not the cached one',
            () async {
          final wifiData = _FakeWifiDataNotifier(
            [radio('5GHz', 20)],
            refreshed: [radio('5GHz', 200)],
          );
          final state = await run(wifiData);

          expect(wifiData.refreshCount, 1);
          expect(state.results.last.severity, DiagnosticSeverity.warning);
        });

        test(
            'a utilization re-read that fails is an error step, not a judgement '
            'of the cached reading', () async {
          // The cached 200 would warn; the re-read that should replace it
          // failed, so the step must not judge it.
          final state = await run(_FakeWifiDataNotifier(
            [radio('5GHz', 200)],
            refreshError: const NetworkError(detail: 'timeout'),
          ));

          expect(state.results.last.step,
              DiagnosticStep.checkingChannelCongestion);
          expect(state.results.last.isError, isTrue);
          expect(state.recommendations.where((r) => r.id == 'busy_channel'),
              isEmpty);
        });

        test('is skipped when no radio has a reading', () async {
          final state = await run(_FakeWifiDataNotifier([radio('5GHz', null)]));

          expect(state.results.last.severity, DiagnosticSeverity.skipped);
        });

        test('a failed Wi-Fi read is an error step, and the flow still ends',
            () async {
          final state = await run(_FakeWifiDataNotifier(const [], fail: true));

          expect(state.step, DiagnosticStep.showingResults);
          expect(state.results.last.step,
              DiagnosticStep.checkingChannelCongestion);
          expect(state.results.last.isError, isTrue);
        });
      });
    });

    group('Intermittent Flow', () {
      test('reports ok severity when no jitter / loss / reboot', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkIntermittent())
            .thenAnswer((_) async => const IntermittentUIModel(
                  uptimeSeconds: 86400,
                  pingSuccessRate: 1.0,
                  averageLatencyMs: 12,
                  jitterMs: 2,
                  hasHighJitter: false,
                  hasPacketLoss: false,
                  recentReboot: false,
                ));

        await notifier.selectFlow(DiagnosticFlow.intermittent);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.step, DiagnosticStep.showingResults);
        expect(state.results.single, isA<IntermittentCheckUIModel>());
        expect(state.results.single.severity, DiagnosticSeverity.ok);
        container.dispose();
      });

      test('reports error severity on packet loss', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkIntermittent())
            .thenAnswer((_) async => const IntermittentUIModel(
                  uptimeSeconds: 3600,
                  pingSuccessRate: 0.5,
                  averageLatencyMs: 12,
                  jitterMs: 2,
                  hasHighJitter: false,
                  hasPacketLoss: true,
                  recentReboot: false,
                ));

        await notifier.selectFlow(DiagnosticFlow.intermittent);
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.results.single.severity, DiagnosticSeverity.error);
        container.dispose();
      });
    });

    group('Full Diagnostic Flow', () {
      test('runs all checks and shows results when everything succeeds',
          () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkWanStatus())
            .thenAnswer((_) async => const WanStatusUIModel(
                  status: 'Up',
                  ipAddress: '192.168.1.100',
                  subnetMask: '255.255.255.0',
                  addressingType: 'DHCP',
                ));
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => _createPingResult('192.168.1.1'));
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));
        when(() => mockService.analyzeWifiSignalPerRadio()).thenAnswer(
            (_) async => const WifiSignalPerRadioUIModel(radios: []));
        when(() => mockService.checkConnectedDevices())
            .thenAnswer((_) async => const ConnectedDevicesUIModel(
                  totalDevices: 5,
                  activeDevices: 5,
                  highBandwidthDevices: [],
                ));
        when(() => mockService.checkMeshBackhaul())
            .thenAnswer((_) async => const []);

        await notifier.runFullDiagnostic();
        await Future.delayed(Duration.zero);

        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.step, DiagnosticStep.showingResults);
        expect(state.results, isNotEmpty);
        // Verify the major checks all ran.
        verify(() => mockService.checkWanStatus()).called(1);
        verify(() => mockService.pingGateway(
              repeatCount: any(named: 'repeatCount'),
            )).called(1);
        verify(() => mockService.checkMeshBackhaul()).called(1);
        verify(() => mockService.checkConnectedDevices()).called(1);
        container.dispose();
      });
    });

    group('WiFi signal summary', () {
      // #1782: the 5 GHz radio is set to 40 and on 36 (hostapd's 20/40 MHz
      // coexistence swap, 2.0.4.26103108). The summary names where it is.
      test('names the channel the busiest radio is on, not the configured one',
          () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkWanStatus())
            .thenAnswer((_) async => const WanStatusUIModel(
                  status: 'Up',
                  ipAddress: '192.168.1.100',
                  subnetMask: '255.255.255.0',
                  addressingType: 'DHCP',
                ));
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => _createPingResult('192.168.1.1'));
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));
        when(() => mockService.analyzeWifiSignalPerRadio())
            .thenAnswer((_) async => const WifiSignalPerRadioUIModel(radios: [
                  RadioSignalStatsUIModel(
                    instancePath: 'Device.WiFi.Radio.2.',
                    band: '5GHz',
                    channel: 40,
                    channelInUse: 36,
                    status: 'Up',
                    clientCount: 2,
                    averageRssi: -50,
                    minRssi: -55,
                  ),
                ]));
        when(() => mockService.checkConnectedDevices())
            .thenAnswer((_) async => const ConnectedDevicesUIModel(
                  totalDevices: 2,
                  activeDevices: 2,
                  highBandwidthDevices: [],
                ));
        when(() => mockService.checkMeshBackhaul())
            .thenAnswer((_) async => const []);

        await notifier.runFullDiagnostic();
        await Future.delayed(Duration.zero);

        final wifi = container
            .read(unifiedDiagnosticsProvider)
            .results
            .whereType<WifiSignalCheckUIModel>()
            .single;
        expect(wifi.channelInUse, 36);
        container.dispose();
      });
    });

    group('Cancellation', () {
      test('cancel awaits the in-flight run and releases scope', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkWanStatus())
            .thenAnswer((_) async => const WanStatusUIModel(
                  status: 'Up',
                  ipAddress: '192.168.1.100',
                  subnetMask: '255.255.255.0',
                  addressingType: 'DHCP',
                ));
        // Hang the gateway ping so we can interleave a cancel().
        final gatewayCompleter = Completer<PingResult>();
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) => gatewayCompleter.future);
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));

        final runFuture = notifier.selectFlow(DiagnosticFlow.internet);
        await Future.delayed(Duration.zero);

        // Concurrently cancel; cancel must await in-flight before releasing.
        final cancelFuture = notifier.cancel();
        gatewayCompleter.complete(_createPingResult('192.168.1.1'));
        await runFuture;
        await cancelFuture;

        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.step, DiagnosticStep.idle);
        // Scope was acquired once during the run and released exactly once.
        verify(() => mockScope.release()).called(1);
        container.dispose();
      });

      // Regression for #1148: pressing "Cancel Diagnostics" mid-flow must
      // short-circuit the remaining sequential steps at the next step
      // boundary, not run every check to completion first. We hang the
      // gateway ping, fire cancel() while it's in-flight, then release the
      // ping — the subsequent steps (DNS ping, DNS lookup, internet ping,
      // speed test) must NOT be invoked.
      test('cancel mid-flow skips subsequent diagnostic steps (#1148)',
          () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkWanStatus())
            .thenAnswer((_) async => const WanStatusUIModel(
                  status: 'Up',
                  ipAddress: '192.168.1.100',
                  subnetMask: '255.255.255.0',
                  addressingType: 'DHCP',
                ));
        // Hang the gateway ping so we can interleave a cancel() before the
        // remaining steps run.
        final gatewayCompleter = Completer<PingResult>();
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) => gatewayCompleter.future);
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));

        final runFuture = notifier.selectFlow(DiagnosticFlow.internet);
        await Future.delayed(Duration.zero);

        // Cancel while the gateway ping is still in-flight, then let it
        // resolve. The next step boundary must observe _cancelled and bail.
        final cancelFuture = notifier.cancel();
        gatewayCompleter.complete(_createPingResult('192.168.1.1'));
        await runFuture;
        await cancelFuture;

        // Steps after the cancelled gateway ping must never have executed.
        verifyNever(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            ));
        verifyNever(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            ));

        final state = container.read(unifiedDiagnosticsProvider);
        expect(state.step, DiagnosticStep.idle);
        container.dispose();
      });

      // Regression for the cancel→restart clobber race (PR #1175 review):
      // a runner suspended on a long await must NOT overwrite a *newer* run's
      // state when it revives. Run A hangs on the gateway ping; we cancel, then
      // start Run B which completes fully; only then do we release Run A's ping.
      // With the old shared `_cancelled` bool (reset to false by Run B), the
      // revived Run A saw _cancelled==false and clobbered B's state. The
      // per-run generation guard must make A's post-await writes no-ops.
      test('revived run after cancel+restart does not clobber new run (#1175)',
          () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        // Fingerprint the two runs so a clobber is detectable: Run A's WAN
        // check reports Down (error), Run B's reports Up (ok). If revived Run A
        // clobbers state, the final WAN result would be an error and the
        // results list would collapse to Run A's short accumulation.
        var wanCalls = 0;
        when(() => mockService.checkWanStatus()).thenAnswer((_) async {
          wanCalls++;
          return wanCalls == 1
              ? const WanStatusUIModel(
                  status: 'Down',
                  ipAddress: '',
                  subnetMask: '',
                  addressingType: 'DHCP',
                )
              : const WanStatusUIModel(
                  status: 'Up',
                  ipAddress: '192.168.1.100',
                  subnetMask: '255.255.255.0',
                  addressingType: 'DHCP',
                );
        });
        // First gateway ping (Run A) hangs; every later call (Run B) resolves
        // immediately so B can run to completion while A is suspended.
        final runAGateway = Completer<PingResult>();
        var gatewayCalls = 0;
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) {
          gatewayCalls++;
          return gatewayCalls == 1
              ? runAGateway.future
              : Future.value(_createPingResult('192.168.1.1'));
        });
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));

        // Run A — suspends at the hung gateway ping.
        final runAFuture = notifier.selectFlow(DiagnosticFlow.internet);
        await Future.delayed(Duration.zero);

        // Cancel Run A, then immediately start Run B and let it finish.
        final cancelFuture = notifier.cancel();
        final runBFuture = notifier.selectFlow(DiagnosticFlow.internet);
        await runBFuture;
        await Future.delayed(Duration.zero);

        // Snapshot Run B's completed state before reviving A.
        final afterB = container.read(unifiedDiagnosticsProvider);
        expect(afterB.step, DiagnosticStep.showingResults);
        expect(afterB.results.length, 6);
        final wanB = afterB.results
            .firstWhere((r) => r.step == DiagnosticStep.checkingWanStatus);
        expect(wanB.isError, isFalse); // Run B saw WAN Up.

        // Revive Run A — its post-await writes must be rejected by the
        // generation guard and leave Run B's state untouched.
        runAGateway.complete(_createPingResult('192.168.1.1'));
        await runAFuture;
        await cancelFuture;
        await Future.delayed(Duration.zero);

        final finalState = container.read(unifiedDiagnosticsProvider);
        expect(finalState.step, DiagnosticStep.showingResults);
        // Run A must NOT have clobbered: length and WAN verdict stay Run B's.
        expect(finalState.results.length, 6);
        final finalWan = finalState.results
            .firstWhere((r) => r.step == DiagnosticStep.checkingWanStatus);
        expect(finalWan.isError, isFalse,
            reason: 'revived Run A (WAN Down) must not clobber Run B (WAN Up)');
        container.dispose();
      });

      // Regression for the residual clobber race on the Intermittent flow
      // (PR #1175 review). Unlike the Internet flow above, this runner suspends
      // on the *scope acquisition* await (`_ensureScope()`), and the bare
      // `state = copyWith(step: pingInternet)` write that follows it was the one
      // flow missing an `_isCurrent(gen)` recheck. We hang Run A on
      // acquireScope, cancel (resetting to idle), let Run B finish, then revive
      // Run A: without the guard it re-stamps step=pingInternet over Run B's
      // showingResults, stranding the view on a spinner. The guard makes the
      // stale write a no-op.
      test(
          'revived intermittent run after cancel+restart does not clobber step (#1175)',
          () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        // First scope acquisition (Run A) hangs; later calls (Run B, after
        // cancel nulls the cached scope) resolve immediately.
        final runAScope = Completer<DiagnosticScope>();
        var acquireCalls = 0;
        when(() => mockExecutor.acquireScope(
              referencePaths: any(named: 'referencePaths'),
            )).thenAnswer((_) {
          acquireCalls++;
          return acquireCalls == 1 ? runAScope.future : Future.value(mockScope);
        });
        when(() => mockService.checkIntermittent())
            .thenAnswer((_) async => const IntermittentUIModel(
                  uptimeSeconds: 86400,
                  pingSuccessRate: 1.0,
                  averageLatencyMs: 12,
                  jitterMs: 2,
                  hasHighJitter: false,
                  hasPacketLoss: false,
                  recentReboot: false,
                ));

        // Run A — suspends inside _ensureScope on the hung acquireScope.
        final runAFuture = notifier.selectFlow(DiagnosticFlow.intermittent);
        await Future.delayed(Duration.zero);

        // Cancel Run A (resets state to idle), then start Run B and let it
        // complete while A is still suspended on scope acquisition.
        final cancelFuture = notifier.cancel();
        final runBFuture = notifier.selectFlow(DiagnosticFlow.intermittent);
        await runBFuture;
        await Future.delayed(Duration.zero);

        final afterB = container.read(unifiedDiagnosticsProvider);
        expect(afterB.step, DiagnosticStep.showingResults);

        // Revive Run A: its post-await `step=pingInternet` write must be
        // rejected by the generation guard, leaving Run B's terminal state.
        runAScope.complete(mockScope);
        await runAFuture;
        await cancelFuture;
        await Future.delayed(Duration.zero);

        final finalState = container.read(unifiedDiagnosticsProvider);
        expect(finalState.step, DiagnosticStep.showingResults,
            reason:
                'revived Run A must not re-stamp step=pingInternet over Run B');
        container.dispose();
      });

      // Regression for the preQualifying-back state-clobber (PR #1175 review).
      // Back is a live affordance during preQualifying: the spinner view wires
      // onBackTap -> goBack(), which returns handledInternally==true so the
      // AutoDispose notifier survives with the same generation. Before the fix,
      // goBack()'s preQualifying case reset state to idle WITHOUT bumping
      // _generation (unlike cancel() and the running case), so a
      // startWithPreQualifier runner suspended on checkWanStatus would revive,
      // still pass _isCurrent(gen), and either _publish stale selectFlow state
      // over the idle start screen or fire an unsolicited selectFlow on
      // WAN-down. Here Run A's WAN check hangs and reports Down; we press Back,
      // then release the WAN check. The generation bump in goBack must make the
      // revived runner's post-await writes no-ops, leaving the idle screen and
      // NOT auto-launching the internet flow.
      test('back during preQualifying does not clobber idle screen (#1175)',
          () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        // Hang the WAN check so we can interleave a goBack() while the
        // pre-qualifier runner is suspended on it.
        final wanCompleter = Completer<WanStatusUIModel>();
        when(() => mockService.checkWanStatus())
            .thenAnswer((_) => wanCompleter.future);
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => _createPingResult('192.168.1.1'));
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));

        // Start the pre-qualifier; it suspends on the hung WAN check.
        final preQualFuture = notifier.startWithPreQualifier();
        await Future.delayed(Duration.zero);
        expect(container.read(unifiedDiagnosticsProvider).step,
            DiagnosticStep.preQualifying);

        // User presses Back — handled internally, state resets to idle.
        final handled = notifier.goBack();
        expect(handled, isTrue);
        expect(container.read(unifiedDiagnosticsProvider).step,
            DiagnosticStep.idle);

        // Revive the suspended WAN check with a WAN-down result. Without the
        // generation bump this would _publish selectFlow(wanDownNoIp) over the
        // idle screen AND auto-launch selectFlow(DiagnosticFlow.internet).
        wanCompleter.complete(const WanStatusUIModel(
          status: 'Down',
          ipAddress: '',
          subnetMask: '',
          addressingType: 'DHCP',
        ));
        await preQualFuture;
        await Future.delayed(Duration.zero);

        final finalState = container.read(unifiedDiagnosticsProvider);
        expect(finalState.step, DiagnosticStep.idle,
            reason:
                'revived pre-qualifier must not clobber the idle start screen');
        expect(finalState.flow, isNull,
            reason: 'no unsolicited flow may be launched after Back');
        // The auto-select internet flow (which would ping the gateway) must
        // never have fired.
        verifyNever(() =>
            mockService.pingGateway(repeatCount: any(named: 'repeatCount')));
        container.dispose();
      });

      // Regression for the preQualifying-back scope-release gap (PR #1175
      // review, W-6). startWithPreQualifier acquires the scope via
      // _ensureScope() right before its pingInternet step; if the user presses
      // Back while that ping is in flight, goBack()'s preQualifying case must
      // run the full teardown invariant like cancel() and the running case:
      // null the live _scope (so a re-entry acquires a fresh one instead of
      // reusing a scope with an in-flight op) and drain + release it via
      // _teardownFuture (so teardownDone reflects real completion). Before the
      // fix this branch only bumped the generation, leaking the scope. Here we
      // pass WAN, hang on pingInternet, press Back, then release the ping and
      // assert the captured scope was released and teardownDone resolves.
      test('back during preQualifying releases the acquired scope (#1175)',
          () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        // WAN passes so the runner proceeds to acquire the scope and then
        // suspends on the hung pingInternet.
        when(() => mockService.checkWanStatus()).thenAnswer(
          (_) async => const WanStatusUIModel(
            status: 'Up',
            ipAddress: '192.168.1.100',
            subnetMask: '255.255.255.0',
            addressingType: 'DHCP',
          ),
        );
        final pingCompleter = Completer<PingResult>();
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) => pingCompleter.future);

        // Start the pre-qualifier; it acquires the scope, then suspends on the
        // hung internet ping.
        final preQualFuture = notifier.startWithPreQualifier();
        await Future.delayed(Duration.zero);
        expect(container.read(unifiedDiagnosticsProvider).step,
            DiagnosticStep.preQualifying);
        verify(() => mockExecutor.acquireScope(
              referencePaths: any(named: 'referencePaths'),
            )).called(1);

        // User presses Back while the scope is live with an in-flight ping.
        final handled = notifier.goBack();
        expect(handled, isTrue);
        expect(container.read(unifiedDiagnosticsProvider).step,
            DiagnosticStep.idle);

        // Release the in-flight ping so the teardown drain can complete.
        pingCompleter.complete(_createPingResult('1.1.1.1'));
        await preQualFuture;
        await notifier.teardownDone;
        await Future.delayed(Duration.zero);

        // The scope captured by goBack() must have been released, and the
        // teardown future must resolve (not report a misleading "already done").
        verify(() => mockScope.release()).called(1);
        container.dispose();
      });

      // Regression for H-1 (PR #1175 review). startWithPreQualifier acquires the
      // scope before its pingInternet step but — unlike runFullDiagnostic and
      // selectFlow — used to assign no _runFuture. cancel()'s teardown drains
      // `_runFuture` before calling scope.release(), so a null _runFuture made
      // it release the scope WHILE the ping was still in flight (the
      // unsubscribe-DELETE vs next-subscribe-POST overlap the PR exists to
      // prevent). With the fix, startWithPreQualifier registers its future, so
      // cancel() drains the in-flight ping before releasing the scope. We assert
      // the scope is NOT released until the hung ping completes.
      test(
          'cancel during preQualifier ping drains it before scope release '
          '(#1175 H-1)', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        // WAN up so the runner acquires the scope, then suspends on the hung
        // internet ping.
        when(() => mockService.checkWanStatus()).thenAnswer(
          (_) async => const WanStatusUIModel(
            status: 'Up',
            ipAddress: '192.168.1.100',
            subnetMask: '255.255.255.0',
            addressingType: 'DHCP',
          ),
        );
        final pingCompleter = Completer<PingResult>();
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) => pingCompleter.future);

        final preQualFuture = notifier.startWithPreQualifier();
        await Future.delayed(Duration.zero);
        expect(container.read(unifiedDiagnosticsProvider).step,
            DiagnosticStep.preQualifying);
        verify(() => mockExecutor.acquireScope(
              referencePaths: any(named: 'referencePaths'),
            )).called(1);

        // Cancel while the ping is in flight. State resets immediately, but the
        // scope must NOT be released yet — the teardown has to drain the
        // in-flight ping first (which requires _runFuture to be registered).
        final cancelFuture = notifier.cancel();
        await Future.delayed(Duration.zero);
        expect(container.read(unifiedDiagnosticsProvider).step,
            DiagnosticStep.idle);
        verifyNever(() => mockScope.release());

        // Complete the ping — only now may the scope be released.
        pingCompleter.complete(_createPingResult('1.1.1.1'));
        await preQualFuture;
        await cancelFuture;
        await notifier.teardownDone;
        await Future.delayed(Duration.zero);
        verify(() => mockScope.release()).called(1);
        container.dispose();
      });

      // Regression for H-3 (PR #1175 review). _ensureScope() was the only
      // post-await mutation without a generation guard: after `await
      // acquireScope()` it unconditionally wrote `_scope = scope`. A stale
      // runner revived inside acquireScope would therefore overwrite the live
      // run's _scope with its own, orphaning the live scope (nothing releases
      // it → the shared SSE ref-count never returns to 0). This is the acquire
      // -side mirror of the release-side sink fixed in 37d28891. Here Run A
      // hangs inside acquireScope (returning a DISTINCT scopeA); we cancel, let
      // Run B acquire scopeB and finish, then revive Run A. The guard must make
      // Run A release scopeA and leave scopeB as the live _scope.
      test(
          'revived run releases its own scope instead of orphaning the live '
          "run's (#1175 H-3)", () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        final scopeA = _MockScope();
        when(() => scopeA.isReleased).thenReturn(false);
        when(() => scopeA.release()).thenAnswer((_) async {});

        // Run A's scope acquisition hangs and yields a distinct scopeA; Run B
        // (after cancel nulls the cached scope) gets the default mockScope.
        final runAScope = Completer<DiagnosticScope>();
        var acquireCalls = 0;
        when(() => mockExecutor.acquireScope(
              referencePaths: any(named: 'referencePaths'),
            )).thenAnswer((_) {
          acquireCalls++;
          return acquireCalls == 1 ? runAScope.future : Future.value(mockScope);
        });
        when(() => mockService.checkIntermittent())
            .thenAnswer((_) async => const IntermittentUIModel(
                  uptimeSeconds: 86400,
                  pingSuccessRate: 1.0,
                  averageLatencyMs: 12,
                  jitterMs: 2,
                  hasHighJitter: false,
                  hasPacketLoss: false,
                  recentReboot: false,
                ));

        // Run A — suspends inside _ensureScope on the hung acquireScope.
        final runAFuture = notifier.selectFlow(DiagnosticFlow.intermittent);
        await Future.delayed(Duration.zero);

        // Cancel Run A, then start Run B (acquires scopeB) and let it finish.
        final cancelFuture = notifier.cancel();
        final runBFuture = notifier.selectFlow(DiagnosticFlow.intermittent);
        await runBFuture;
        await Future.delayed(Duration.zero);
        expect(container.read(unifiedDiagnosticsProvider).step,
            DiagnosticStep.showingResults);

        // Revive Run A: _ensureScope resumes and sees the run is stale, so it
        // must release scopeA (the scope it just acquired) and NOT overwrite
        // the live _scope. Without the fix, `_scope = scopeA` orphans scopeB.
        runAScope.complete(scopeA);
        await runAFuture;
        await cancelFuture;
        await Future.delayed(Duration.zero);

        // Stale Run A released its own scope immediately.
        verify(() => scopeA.release()).called(1);

        // The live run's scope (scopeB == mockScope) must still be the one held
        // by the notifier — proven by it being released on dispose. Without the
        // fix it was orphaned by scopeA and would never be released.
        container.dispose();
        await Future.delayed(Duration.zero);
        verify(() => mockScope.release()).called(1);
      });
    });

    group('Restart', () {
      test('restart() re-runs same problem type', () async {
        final container = createContainer();
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);

        when(() => mockService.checkWanStatus()).thenAnswer(
          (_) async => const WanStatusUIModel(
            status: 'Up',
            ipAddress: '192.168.1.100',
            subnetMask: '255.255.255.0',
            addressingType: 'DHCP',
          ),
        );
        when(() =>
                mockService.pingGateway(repeatCount: any(named: 'repeatCount')))
            .thenAnswer((_) async => _createPingResult('192.168.1.1'));
        when(() => mockService.pingDns(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('8.8.8.8'));
        when(() => mockService.pingInternet(
              host: any(named: 'host'),
              repeatCount: any(named: 'repeatCount'),
            )).thenAnswer((_) async => _createPingResult('1.1.1.1'));

        await notifier.selectFlow(DiagnosticFlow.internet);
        await Future.delayed(Duration.zero);

        // Restart
        await notifier.restart();
        await Future.delayed(Duration.zero);

        // Should have run twice
        verify(() => mockService.checkWanStatus()).called(2);
        container.dispose();
      });
    });

    group('shareReport', () {
      test('shares the report of the state the user is looking at', () async {
        final reportService = _MockReportService();
        when(() => reportService.share(any())).thenAnswer((_) async {});
        final container = ProviderContainer(
          overrides: [
            unifiedDiagnosticsServiceProvider.overrideWithValue(mockService),
            networkDiagnosticsExecutorProvider.overrideWithValue(mockExecutor),
            diagnosticReportServiceProvider.overrideWithValue(reportService),
          ],
        );
        container.listen(unifiedDiagnosticsProvider, (_, __) {});
        final notifier = container.read(unifiedDiagnosticsProvider.notifier);
        notifier.state = const UnifiedDiagnosticsState(
          step: DiagnosticStep.showingResults,
          flow: DiagnosticFlow.internet,
        );

        await notifier.shareReport();

        final shared = verify(() => reportService.share(captureAny()))
            .captured
            .single as UnifiedDiagnosticsState;
        expect(shared.step, DiagnosticStep.showingResults);
        expect(shared.flow, DiagnosticFlow.internet);
        container.dispose();
      });
    });
  });
}

PingResult _createPingResult(String host) {
  return PingResult(
    host: host,
    successCount: 3,
    failureCount: 0,
    avgResponseTime: 15,
    minResponseTime: 10,
    maxResponseTime: 20,
    status: 'Complete',
  );
}

PingResult _createFailedPingResult(String host) {
  return PingResult(
    host: host,
    successCount: 0,
    failureCount: 3,
    avgResponseTime: 0,
    minResponseTime: 0,
    maxResponseTime: 0,
    status: 'Complete',
  );
}

class _FakeScope extends Fake implements DiagnosticScope {}

class _MockSpeedTestNotifier extends AutoDisposeAsyncNotifier<SpeedTestState>
    implements SpeedTestNotifier {
  @override
  Future<SpeedTestState> build() async => const SpeedTestState();

  @override
  void selectServer(SpeedTestServer server) {}

  @override
  Future<void> runSpeedTest() async {
    state = AsyncData(state.requireValue.copyWith(
      step: SpeedTestStep.completed,
      result: const SpeedTestResult(
        serverHost: 'Test Server',
        latencyMs: 20,
        downloadStatus: 'Complete',
        downloadBps: 100000000, // 100 Mbps
        downloadBytes: 100000000,
        downloadDurationMs: 8000,
        uploadStatus: 'NotSupported',
      ),
    ));
  }

  @override
  void reset() {
    state = const AsyncData(SpeedTestState());
  }

  @override
  Future<void> cancel() async {
    state = const AsyncData(SpeedTestState());
  }
}
