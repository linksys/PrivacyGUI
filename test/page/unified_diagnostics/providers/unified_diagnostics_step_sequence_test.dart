import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/services/network_diagnostics_executor.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/device_score.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_probe_ui_models.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_state.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_tool_results.dart';
import 'package:privacy_gui/page/unified_diagnostics/providers/unified_diagnostics_notifier.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/diagnostic_session.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/unified_diagnostics_service.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';

// Characterization lock for #2160: the full sequence of steps each flow walks
// through, start to finish. Written against the code before the speed-test
// removal and run unchanged after it, so it pins that removing the
// never-scheduled `runningSpeedTest` step leaves every flow's step order as it
// was. `unified_diagnostics_notifier_test` asserts result counts and end
// states, not the order of the steps a user watches go by.

class _MockService extends Mock implements UnifiedDiagnosticsService {}

class _MockExecutor extends Mock implements NetworkDiagnosticsExecutor {}

class _MockScope extends Mock implements DiagnosticScope {}

class _FakeScope extends Fake implements DiagnosticScope {}

class _FakeWifiData extends WifiDataNotifier {
  @override
  Future<WifiData> build() async =>
      const WifiData(codegenContext: WifiCodegenContext.empty, radioModels: []);

  @override
  Future<void> refreshUtilizationOrThrow() async {}
}

const _ping = PingResult(
  host: 'h',
  successCount: 3,
  failureCount: 0,
  avgResponseTime: 15,
  minResponseTime: 10,
  maxResponseTime: 20,
  status: 'Complete',
  isComplete: true,
);

void main() {
  late _MockService svc;
  late _MockExecutor executor;

  setUpAll(() => registerFallbackValue(DiagnosticSession(_FakeScope())));

  setUp(() {
    svc = _MockService();
    executor = _MockExecutor();
    final scope = _MockScope();
    when(() =>
            executor.acquireScope(referencePaths: any(named: 'referencePaths')))
        .thenAnswer((_) async {
      return scope;
    });
    when(() => scope.isReleased).thenReturn(false);
    when(() => scope.release()).thenAnswer((_) async {});
    when(() => svc.attachScope(any())).thenReturn(null);
    when(() => svc.checkWanStatus())
        .thenAnswer((_) async => const WanStatusUIModel(
              status: 'Up',
              ipAddress: '192.168.1.100',
              subnetMask: '255.255.255.0',
              addressingType: 'DHCP',
              isUp: true,
            ));
    when(() => svc.checkDhcpPool()).thenAnswer((_) async =>
        const DhcpPoolUsageUIModel(
            enabled: true,
            minAddress: '192.168.1.100',
            maxAddress: '192.168.1.149',
            capacity: 50,
            usedLeases: 5,
            totalLeases: 5));
    when(() => svc.pingGateway(repeatCount: any(named: 'repeatCount')))
        .thenAnswer((_) async => _ping);
    when(() => svc.pingDns(
        host: any(named: 'host'),
        repeatCount: any(named: 'repeatCount'))).thenAnswer((_) async => _ping);
    when(() => svc.pingInternet(
        host: any(named: 'host'),
        repeatCount: any(named: 'repeatCount'))).thenAnswer((_) async => _ping);
    when(() => svc.nsLookup(any()))
        .thenAnswer((_) async => const NsLookupResult(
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
              isComplete: true,
            ));
    // A DNS client with no servers (#2170: the service hands the notifier
    // their addresses).
    when(() => svc.configuredDnsServers()).thenAnswer((_) async => []);
    when(() => svc.analyzeWifiSignalPerRadio())
        .thenAnswer((_) async => const WifiSignalPerRadioUIModel(radios: []));
    when(() => svc.checkMeshBackhaul()).thenAnswer((_) async => const []);
    when(() => svc.checkConnectedDevices()).thenAnswer((_) async =>
        const ConnectedDevicesUIModel(
            totalDevices: 5, activeDevices: 5, highBandwidthDevices: []));
    when(() => svc.getDeviceScores()).thenAnswer((_) async => const [
          DeviceScoreUIModel(
              macAddress: 'AA:BB:CC:DD:EE:FF',
              name: 'phone',
              rssiDbm: -55,
              downlinkKbps: 100000,
              isWireless: true),
        ]);
    when(() => svc.analyzeWifiCoverage()).thenAnswer((_) async =>
        const WifiCoverageUIModel(
            totalWirelessDevices: 4,
            weakSignalDevices: [],
            averageSignalStrength: -55,
            radios: []));
    when(() => svc.checkIntermittent()).thenAnswer((_) async =>
        const IntermittentUIModel(
            uptimeSeconds: 86400,
            pingSuccessRate: 1.0,
            averageLatencyMs: 12,
            jitterMs: 2,
            hasHighJitter: false,
            hasPacketLoss: false,
            recentReboot: false));
  });

  /// Runs [start] and returns every step the state passed through, in order,
  /// with consecutive repeats collapsed.
  Future<List<DiagnosticStep>> steps(
      Future<void> Function(UnifiedDiagnosticsNotifier n) start) async {
    final container = ProviderContainer(overrides: [
      unifiedDiagnosticsServiceProvider.overrideWithValue(svc),
      networkDiagnosticsExecutorProvider.overrideWithValue(executor),
      wifiDataProvider.overrideWith(_FakeWifiData.new),
    ]);
    addTearDown(container.dispose);
    final seen = <DiagnosticStep>[];
    container.listen<UnifiedDiagnosticsState>(unifiedDiagnosticsProvider,
        (_, next) {
      if (seen.isEmpty || seen.last != next.step) seen.add(next.step);
    }, fireImmediately: true);
    await start(container.read(unifiedDiagnosticsProvider.notifier));
    await Future<void>.delayed(Duration.zero);
    return seen;
  }

  group('#2160 step-sequence lock', () {
    test('internet flow', () async {
      expect(
        await steps((n) => n.selectFlow(DiagnosticFlow.internet)),
        const [
          DiagnosticStep.idle,
          DiagnosticStep.checkingWanStatus,
          DiagnosticStep.checkingDhcpPool,
          DiagnosticStep.pingGateway,
          DiagnosticStep.pingDns,
          DiagnosticStep.dnsLookup,
          DiagnosticStep.pingInternet,
          DiagnosticStep.analyzing,
          DiagnosticStep.showingResults,
        ],
      );
    });

    test('full diagnostic', () async {
      expect(
        await steps((n) => n.runFullDiagnostic()),
        const [
          DiagnosticStep.idle,
          DiagnosticStep.checkingWanStatus,
          DiagnosticStep.pingGateway,
          DiagnosticStep.pingDns,
          DiagnosticStep.dnsLookup,
          DiagnosticStep.pingInternet,
          DiagnosticStep.checkingWifiSignal,
          DiagnosticStep.checkingDhcpPool,
          DiagnosticStep.checkingMeshBackhaul,
          DiagnosticStep.checkingConnectedDevices,
          DiagnosticStep.analyzing,
          DiagnosticStep.showingResults,
        ],
      );
    });

    test('device issues flow', () async {
      expect(
        await steps((n) => n.selectFlow(DiagnosticFlow.deviceIssues)),
        const [
          DiagnosticStep.idle,
          DiagnosticStep.checkingConnectedDevices,
          DiagnosticStep.analyzing,
          DiagnosticStep.showingResults,
        ],
      );
    });

    test('wifi coverage flow', () async {
      expect(
        await steps((n) => n.selectFlow(DiagnosticFlow.wifiCoverage)),
        const [
          DiagnosticStep.idle,
          DiagnosticStep.checkingWifiSignal,
          DiagnosticStep.checkingChannelCongestion,
          DiagnosticStep.analyzing,
          DiagnosticStep.showingResults,
        ],
      );
    });

    test('mesh backhaul flow', () async {
      expect(
        await steps((n) => n.selectFlow(DiagnosticFlow.meshBackhaul)),
        const [
          DiagnosticStep.idle,
          DiagnosticStep.checkingMeshBackhaul,
          DiagnosticStep.analyzing,
          DiagnosticStep.showingResults,
        ],
      );
    });

    test('intermittent flow', () async {
      expect(
        await steps((n) => n.selectFlow(DiagnosticFlow.intermittent)),
        const [
          DiagnosticStep.idle,
          DiagnosticStep.pingInternet,
          DiagnosticStep.analyzing,
          DiagnosticStep.showingResults,
        ],
      );
    });
  });
}
