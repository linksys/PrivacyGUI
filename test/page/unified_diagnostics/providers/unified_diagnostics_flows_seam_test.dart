// #2170 — characterization of the guided diagnostic flows that ping and look
// up names: the pre-qualifier, Internet, Intermittent, and a cancel mid-run.
//
// THE DECISION GUARDED. #2170 moves the diagnostic session and the Operate
// results out of the notifier: a feature service will hold the session and
// hand back page models instead of `PingResult` / `NsLookupResult`, and the
// DNS client the lookup step reads will be a page model too. What a flow does
// must not change while that moves:
//
//   - the sequence of states it publishes (step, flow, pre-qualifier verdict,
//     each result's severity, the error);
//   - each result in full (type, step, severity, title and description keys,
//     and the values it carries);
//   - the recommendations, and the shared report, byte for byte but its date;
//   - every Operate sent, with its arguments, and the one diagnostic session
//     opened and given back.
//
// WHY THIS TEST TYPE. The router is a mocked `UspClient` answering every read
// from one map of its state, and a mocked `SseOperationAwaiter` answering the
// Operates (`test/util/diagnostics_seam.dart`). The WAN data service, the
// diagnostics service, the executor, the notifier and the report service run
// for real.

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/network_diagnostics_executor.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_result.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_state.dart';
import 'package:privacy_gui/page/unified_diagnostics/providers/unified_diagnostics_notifier.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/diagnostic_report_service.dart';

import '../../../mocks/test_data/internet_settings_test_data.dart';
import '../../../mocks/test_data/local_network_test_data.dart';
import '../../../util/diagnostics_seam.dart';

class _MockUspClient extends Mock implements UspClient {}

const _lan = LocalNetworkTestData.lanPool;

/// Everything the router answers reads with: the WAN on Interface.5 with its
/// default route, the LAN pool with three leases, two DNS servers and the
/// device's uptime.
Map<String, dynamic> routerState({
  String wan = 'Up',
  bool hasDefaultRoute = true,
  int uptime = 86400,
}) =>
    {
      ...InternetSettingsTestData.interfaceAliases(),
      ...InternetSettingsTestData.wanStatus(
        status: wan,
        ipAddress: '203.0.113.50',
        ipv6Enabled: 'true',
      ),
      ...InternetSettingsTestData.routing(hasDefaultRoute: hasDefaultRoute),
      ...LocalNetworkTestData.poolAliases(),
      '${LocalNetworkTestData.guestPool}Interface': 'Device.IP.Interface.6',
      '${_lan}Interface': 'Device.IP.Interface.3',
      ...LocalNetworkTestData.lanPoolResponse(
          minAddress: '192.168.1.100', maxAddress: '192.168.1.109'),
      for (final i in [1, 2, 3]) ...{
        '${_lan}Client.${i + 10}.Chaddr': 'AA:BB:CC:DD:EE:0$i',
        '${_lan}Client.${i + 10}.Active': i == 3 ? 'false' : 'true',
        '${_lan}Client.${i + 10}.IPv4Address.3.IPAddress':
            '192.168.1.${100 + i}',
        '${_lan}Client.${i + 10}.IPv4Address.3.LeaseTimeRemaining':
            '2030-01-01T00:00:00Z',
      },
      'Device.DNS.Client.Enable': 'true',
      'Device.DNS.Client.Status': 'Enabled',
      'Device.DNS.Client.ServerNumberOfEntries': '2',
      for (final (i, server) in [(3, '203.0.113.53'), (6, '1.0.0.1')]) ...{
        'Device.DNS.Client.Server.$i.DNSServer': server,
        'Device.DNS.Client.Server.$i.Type': 'DHCPv4',
        'Device.DNS.Client.Server.$i.Enable': 'true',
        'Device.DNS.Client.Server.$i.Status': 'Enabled',
        'Device.DNS.Client.Server.$i.Alias': 'cpe-$i',
        'Device.DNS.Client.Server.$i.Interface': 'Device.IP.Interface.5.',
      },
      'Device.DeviceInfo.Manufacturer': 'Linksys',
      'Device.DeviceInfo.ModelName': 'M60TB',
      'Device.DeviceInfo.SerialNumber': 'SN-1',
      'Device.DeviceInfo.HardwareVersion': '1.0',
      'Device.DeviceInfo.SoftwareVersion': '1.0.16',
      'Device.DeviceInfo.UpTime': '$uptime',
      'Device.DeviceInfo.MemoryStatus.Total': '1024',
      'Device.DeviceInfo.MemoryStatus.Free': '512',
      'Device.DeviceInfo.ProcessStatus.CPUUsage': '10',
      'Device.DeviceInfo.ActiveFirmwareImage':
          'Device.DeviceInfo.FirmwareImage.1',
      'Device.DeviceInfo.BootFirmwareImage':
          'Device.DeviceInfo.FirmwareImage.1',
    };

/// An NSLookup answer for www.google.com through the router's DNS.
Ran resolved({int responseTime = 23}) => Ran({
      'Status': 'Complete',
      'SuccessCount': '1',
      'Result.1.Status': 'Success',
      'Result.1.AnswerType': 'NonAuthoritative',
      'Result.1.HostNameReturned': 'www.google.com',
      'Result.1.IPAddresses': '142.250.72.4,142.250.72.5',
      'Result.1.DNSServerIP': '203.0.113.53',
      'Result.1.ResponseTime': '$responseTime',
    });

String describe(UnifiedDiagnosticsState s) => [
      s.step.name,
      if (s.flow != null) 'flow=${s.flow!.name}',
      if (s.preQualifierResult != null) 'pre=${s.preQualifierResult!.name}',
      '[${s.results.map((r) => '${r.step.name}:${r.severity.name}').join(' ')}]',
      if (s.recommendations.isNotEmpty) 'recs=${s.recommendations.length}',
      if (s.error != null) 'error=${s.error}',
    ].join(' ');

String describeResult(DiagnosticStepUIModel r) => [
      '${r.runtimeType} ${r.step.name} ${r.severity.name} '
          '${r.titleKey} / ${r.descriptionKey} ${jsonEncode(r.rawData)}',
      // The flags the result card reads, which rawData does not carry.
      if (r is IntermittentCheckUIModel)
        'jitter=${r.hasHighJitter} loss=${r.hasPacketLoss} '
            'reboot=${r.recentReboot} uptime=${r.uptimeFormatted}',
    ].join(' ');

String describeRecommendation(RecommendationUIModel r) =>
    '${r.priority} ${r.id} ${r.titleKey} / ${r.descriptionKey} '
    'action=${r.actionId}';

/// The shared report, with its date masked.
List<String> reportOf(UnifiedDiagnosticsState s) =>
    const DiagnosticReportService()
        .buildTextReport(s)
        .replaceFirst(RegExp(r'Date: .*'), 'Date: <now>')
        .split('\n');

/// What one run left behind.
typedef Seen = ({
  List<String> seen,
  List<String> calls,
  List<String> results,
  List<String> recs,
  List<String> report,
});

void main() {
  late DiagnosticsRouter router;
  late _MockUspClient usp;
  late Map<String, dynamic> state;
  late List<String> seen;

  setUp(() {
    router = DiagnosticsRouter();
    usp = _MockUspClient();
    state = routerState();
    seen = [];
    when(() => usp.get(any())).thenAnswer((_) async => state);
  });

  ProviderContainer containerFor({bool disposeAtEnd = true}) {
    final c = ProviderContainer(overrides: [
      uspClientProvider.overrideWithValue(usp),
      deviceCapabilitiesProvider.overrideWithValue(DeviceCapabilities.empty),
      networkDiagnosticsExecutorProvider
          .overrideWithValue(NetworkDiagnosticsExecutor(router.awaiter)),
    ]);
    if (disposeAtEnd) addTearDown(c.dispose);
    c.listen<UnifiedDiagnosticsState>(
      unifiedDiagnosticsProvider,
      (_, next) => seen.add(describe(next)),
      fireImmediately: true,
    );
    return c;
  }

  Future<Seen> runFlow(
      Future<void> Function(UnifiedDiagnosticsNotifier n) start) async {
    final c = containerFor();
    await start(c.read(unifiedDiagnosticsProvider.notifier));
    final last = c.read(unifiedDiagnosticsProvider);
    return (
      seen: List.of(seen),
      calls: List.of(router.calls),
      results: last.results.map(describeResult).toList(),
      recs: last.recommendations.map(describeRecommendation).toList(),
      report: reportOf(last),
    );
  }

  Future<Seen> preQualify() => runFlow((n) => n.startWithPreQualifier());
  Future<Seen> internet() =>
      runFlow((n) => n.selectFlow(DiagnosticFlow.internet));
  Future<Seen> intermittent() =>
      runFlow((n) => n.selectFlow(DiagnosticFlow.intermittent));

  /// How the router answers each ping and the lookup; a default for any
  /// left out.
  void answer({
    OperateAnswer? gateway,
    OperateAnswer? dns,
    OperateAnswer? internet,
    OperateAnswer? lookup,
  }) {
    router.answer = (command, args) => switch ((command, args['Host'])) {
          ('IPPing()', '203.0.113.254') => gateway ?? pingAnswer(avg: 4),
          ('IPPing()', '8.8.8.8') => dns ?? pingAnswer(avg: 18),
          ('IPPing()', '1.1.1.1') => internet ?? pingAnswer(avg: 21),
          ('NSLookupDiagnostics()', _) => lookup ?? resolved(),
          _ => throw StateError('unexpected $command $args'),
        };
  }

  group('pre-qualifier', () {
    test('the internet answers quickly', () async {
      answer();
      final r = await preQualify();
      expect(r.seen, [
        'idle []',
        'preQualifying []',
        'selectFlow pre=internetOk []',
      ]);
      expect(r.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
      ]);
      expect(r.results, []);
    });

    test('the internet answers slowly', () async {
      answer(internet: pingAnswer(count: 1, avg: 640));
      final r = await preQualify();
      expect(r.seen, [
        'idle []',
        'preQualifying []',
        'selectFlow pre=internetSlow []',
      ]);
      expect(r.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
      ]);
    });

    test('the internet does not answer', () async {
      answer(internet: pingAnswer(count: 1, lost: 1));
      final r = await preQualify();
      expect(r.seen, [
        'idle []',
        'preQualifying []',
        'selectFlow pre=dnsFailure []',
      ]);
      expect(r.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
      ]);
    });

    test('the ping times out', () async {
      answer(internet: const TimedOut());
      final r = await preQualify();
      expect(r.seen, [
        'idle []',
        'preQualifying []',
        'selectFlow pre=dnsFailure []',
      ]);
      expect(r.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
      ]);
    });

    test('the router refuses the ping', () async {
      answer(internet: const Refused(code: '7004', message: 'Invalid Host'));
      final r = await preQualify();
      expect(r.seen, [
        'idle []',
        'preQualifying []',
        'selectFlow pre=dnsFailure []',
      ]);
      expect(r.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
      ]);
    });

    test('the WAN is down, so the Internet flow runs by itself', () async {
      state = routerState(wan: 'Down');
      answer();
      final r = await preQualify();
      expect(r.seen, [
        'idle []',
        'preQualifying []',
        'selectFlow pre=wanDownNoIp []',
        'selectFlow flow=internet pre=wanDownNoIp []',
        'checkingWanStatus flow=internet pre=wanDownNoIp []',
        'checkingWanStatus flow=internet pre=wanDownNoIp [checkingWanStatus:error]',
        'checkingDhcpPool flow=internet pre=wanDownNoIp [checkingWanStatus:error]',
        'checkingDhcpPool flow=internet pre=wanDownNoIp [checkingWanStatus:error checkingDhcpPool:ok]',
        'pingGateway flow=internet pre=wanDownNoIp [checkingWanStatus:error checkingDhcpPool:ok]',
        'pingGateway flow=internet pre=wanDownNoIp [checkingWanStatus:error checkingDhcpPool:ok pingGateway:error]',
        'pingDns flow=internet pre=wanDownNoIp [checkingWanStatus:error checkingDhcpPool:ok pingGateway:error]',
        'pingDns flow=internet pre=wanDownNoIp [checkingWanStatus:error checkingDhcpPool:ok pingGateway:error pingDns:ok]',
        'dnsLookup flow=internet pre=wanDownNoIp [checkingWanStatus:error checkingDhcpPool:ok pingGateway:error pingDns:ok]',
        'dnsLookup flow=internet pre=wanDownNoIp [checkingWanStatus:error checkingDhcpPool:ok pingGateway:error pingDns:ok dnsLookup:ok]',
        'pingInternet flow=internet pre=wanDownNoIp [checkingWanStatus:error checkingDhcpPool:ok pingGateway:error pingDns:ok dnsLookup:ok]',
        'pingInternet flow=internet pre=wanDownNoIp [checkingWanStatus:error checkingDhcpPool:ok pingGateway:error pingDns:ok dnsLookup:ok pingInternet:ok]',
        'analyzing flow=internet pre=wanDownNoIp [checkingWanStatus:error checkingDhcpPool:ok pingGateway:error pingDns:ok dnsLookup:ok pingInternet:ok]',
        'showingResults flow=internet pre=wanDownNoIp [checkingWanStatus:error checkingDhcpPool:ok pingGateway:error pingDns:ok dnsLookup:ok pingInternet:ok] recs=2',
      ]);
      expect(r.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'IPPing() Host=8.8.8.8 NumberOfRepetitions=3 timeout=20s',
        'NSLookupDiagnostics() HostName=www.google.com timeout=20s',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=3 timeout=20s',
      ]);
      expect(r.results, [
        'WanStatusCheckUIModel checkingWanStatus error diagnostics_wan_down / diagnostics_wan_down_desc {"status":"Down","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
        'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
        'DiagnosticStepUIModel pingGateway error diagnostics_step_error / diagnostics_step_error_desc {"error":"Connectivity error: WAN is down"}',
        'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
        'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
        'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
      ]);
      expect(r.recs, [
        '0 wan_down diagnostics_rec_wan_down_title / diagnostics_rec_wan_down_desc action=restartModem',
        '2 gateway_unreachable diagnostics_rec_gateway_title / diagnostics_rec_gateway_desc action=checkCable',
      ]);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: Internet Diagnostics',
        '',
        '--- Diagnostic Results ---',
        '[FAIL] WAN Status',
        '    Status: Down, IP: 203.0.113.50, Type: DHCP',
        '[OK] DHCP Pool',
        '    Used: 2/10 (20%)',
        '[FAIL] Gateway Ping',
        '[OK] DNS Ping',
        '    Host: 8.8.8.8, Latency: 18ms, Success: 3/3',
        '[OK] DNS Lookup',
        '    Host: www.google.com, Resolved: 142.250.72.4, 142.250.72.5',
        '[OK] Internet Connectivity',
        '    Host: 1.1.1.1, Latency: 21ms, Success: 3/3',
        '',
        '--- Recommendations ---',
        '• WAN Connection Down',
        '  Check your modem connection and restart if needed.',
        '• Gateway Unreachable',
        '  Check cable connections between router and modem.',
        '',
        '=== End of Report ===',
        '',
      ]);
    });
  });

  group('Internet flow', () {
    test('every check passes', () async {
      answer();
      final r = await internet();
      expect(r.seen, [
        'idle []',
        'idle flow=internet []',
        'checkingWanStatus flow=internet []',
        'checkingWanStatus flow=internet [checkingWanStatus:ok]',
        'checkingDhcpPool flow=internet [checkingWanStatus:ok]',
        'checkingDhcpPool flow=internet [checkingWanStatus:ok checkingDhcpPool:ok]',
        'pingGateway flow=internet [checkingWanStatus:ok checkingDhcpPool:ok]',
        'pingGateway flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:ok]',
        'pingDns flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:ok]',
        'pingDns flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:ok pingDns:ok]',
        'dnsLookup flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:ok pingDns:ok]',
        'dnsLookup flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:ok pingDns:ok dnsLookup:ok]',
        'pingInternet flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:ok pingDns:ok dnsLookup:ok]',
        'pingInternet flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok]',
        'analyzing flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok]',
        'showingResults flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok]',
      ]);
      expect(r.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'IPPing() Host=203.0.113.254 NumberOfRepetitions=3 timeout=20s',
        'IPPing() Host=8.8.8.8 NumberOfRepetitions=3 timeout=20s',
        'NSLookupDiagnostics() HostName=www.google.com timeout=20s',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=3 timeout=20s',
      ]);
      expect(r.results, [
        'WanStatusCheckUIModel checkingWanStatus ok diagnostics_wan_ok / diagnostics_wan_ok_desc {"status":"Up","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
        'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
        'PingCheckUIModel pingGateway ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"203.0.113.254","successCount":3,"failureCount":0,"avgResponseTime":4}',
        'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
        'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
        'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
      ]);
      expect(r.recs, []);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: Internet Diagnostics',
        '',
        '--- Diagnostic Results ---',
        '[OK] WAN Status',
        '    Status: Up, IP: 203.0.113.50, Type: DHCP',
        '[OK] DHCP Pool',
        '    Used: 2/10 (20%)',
        '[OK] Gateway Ping',
        '    Host: 203.0.113.254, Latency: 4ms, Success: 3/3',
        '[OK] DNS Ping',
        '    Host: 8.8.8.8, Latency: 18ms, Success: 3/3',
        '[OK] DNS Lookup',
        '    Host: www.google.com, Resolved: 142.250.72.4, 142.250.72.5',
        '[OK] Internet Connectivity',
        '    Host: 1.1.1.1, Latency: 21ms, Success: 3/3',
        '',
        '=== End of Report ===',
        '',
      ]);
    });

    test('slow and lossy pings, and a slow lookup', () async {
      answer(
        gateway: pingAnswer(avg: 140),
        dns: pingAnswer(count: 3, lost: 1, avg: 30),
        internet: pingAnswer(count: 3, lost: 3),
        lookup: resolved(responseTime: 820),
      );
      final r = await internet();
      expect(r.seen, [
        'idle []',
        'idle flow=internet []',
        'checkingWanStatus flow=internet []',
        'checkingWanStatus flow=internet [checkingWanStatus:ok]',
        'checkingDhcpPool flow=internet [checkingWanStatus:ok]',
        'checkingDhcpPool flow=internet [checkingWanStatus:ok checkingDhcpPool:ok]',
        'pingGateway flow=internet [checkingWanStatus:ok checkingDhcpPool:ok]',
        'pingGateway flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:warning]',
        'pingDns flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:warning]',
        'pingDns flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:warning pingDns:warning]',
        'dnsLookup flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:warning pingDns:warning]',
        'dnsLookup flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:warning pingDns:warning dnsLookup:warning]',
        'pingInternet flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:warning pingDns:warning dnsLookup:warning]',
        'pingInternet flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:warning pingDns:warning dnsLookup:warning pingInternet:error]',
        'analyzing flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:warning pingDns:warning dnsLookup:warning pingInternet:error]',
        'showingResults flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:warning pingDns:warning dnsLookup:warning pingInternet:error] recs=3',
      ]);
      expect(r.results, [
        'WanStatusCheckUIModel checkingWanStatus ok diagnostics_wan_ok / diagnostics_wan_ok_desc {"status":"Up","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
        'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
        'PingCheckUIModel pingGateway warning diagnostics_ping_slow / diagnostics_ping_slow_desc {"host":"203.0.113.254","successCount":3,"failureCount":0,"avgResponseTime":140}',
        'PingCheckUIModel pingDns warning diagnostics_ping_partial / diagnostics_ping_partial_desc {"host":"8.8.8.8","successCount":2,"failureCount":1,"avgResponseTime":30}',
        'DnsLookupCheckUIModel dnsLookup warning diagnostics_dns_lookup_slow / diagnostics_dns_lookup_slow_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":820,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
        'PingCheckUIModel pingInternet error diagnostics_ping_fail / diagnostics_ping_fail_desc {"host":"1.1.1.1","successCount":0,"failureCount":3,"avgResponseTime":12}',
      ]);
      expect(r.recs, [
        '2 gateway_unreachable diagnostics_rec_gateway_title / diagnostics_rec_gateway_desc action=checkCable',
        '3 dns_fail diagnostics_rec_dns_fail_title / diagnostics_rec_dns_fail_desc action=changeDns',
        '4 internet_unreachable diagnostics_rec_internet_title / diagnostics_rec_internet_desc action=contactIsp',
      ]);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: Internet Diagnostics',
        '',
        '--- Diagnostic Results ---',
        '[OK] WAN Status',
        '    Status: Up, IP: 203.0.113.50, Type: DHCP',
        '[OK] DHCP Pool',
        '    Used: 2/10 (20%)',
        '[WARN] Gateway Ping',
        '    Host: 203.0.113.254, Latency: 140ms, Success: 3/3',
        '[WARN] DNS Ping',
        '    Host: 8.8.8.8, Latency: 30ms, Success: 2/3',
        '[WARN] DNS Lookup',
        '    Host: www.google.com, Resolved: 142.250.72.4, 142.250.72.5',
        '[FAIL] Internet Connectivity',
        '    Host: 1.1.1.1, Latency: 12ms, Success: 0/3',
        '',
        '--- Recommendations ---',
        '• Gateway Unreachable',
        '  Check cable connections between router and modem.',
        '• DNS Not Responding',
        '  Try using alternate DNS servers like 8.8.8.8.',
        '• Internet Unreachable',
        '  Contact your ISP — the issue may be on their end.',
        '',
        '=== End of Report ===',
        '',
      ]);
    });

    test('refusals and timeouts', () async {
      answer(
        gateway: const TimedOut(),
        dns: const Refused(code: '7004', message: 'Invalid Host'),
        lookup: const Refused(message: 'not permitted'),
        internet: const TimedOut(),
      );
      final r = await internet();
      expect(r.seen, [
        'idle []',
        'idle flow=internet []',
        'checkingWanStatus flow=internet []',
        'checkingWanStatus flow=internet [checkingWanStatus:ok]',
        'checkingDhcpPool flow=internet [checkingWanStatus:ok]',
        'checkingDhcpPool flow=internet [checkingWanStatus:ok checkingDhcpPool:ok]',
        'pingGateway flow=internet [checkingWanStatus:ok checkingDhcpPool:ok]',
        'pingGateway flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:error]',
        'pingDns flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:error]',
        'pingDns flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:error pingDns:error]',
        'dnsLookup flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:error pingDns:error]',
        'dnsLookup flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:error pingDns:error dnsLookup:error]',
        'pingInternet flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:error pingDns:error dnsLookup:error]',
        'pingInternet flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:error pingDns:error dnsLookup:error pingInternet:error]',
        'analyzing flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:error pingDns:error dnsLookup:error pingInternet:error]',
        'showingResults flow=internet [checkingWanStatus:ok checkingDhcpPool:ok pingGateway:error pingDns:error dnsLookup:error pingInternet:error] recs=4',
      ]);
      expect(r.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'IPPing() Host=203.0.113.254 NumberOfRepetitions=3 timeout=20s',
        'IPPing() Host=8.8.8.8 NumberOfRepetitions=3 timeout=20s',
        'NSLookupDiagnostics() HostName=www.google.com timeout=20s',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=3 timeout=20s',
      ]);
      expect(r.results, [
        'WanStatusCheckUIModel checkingWanStatus ok diagnostics_wan_ok / diagnostics_wan_ok_desc {"status":"Up","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
        'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
        'DiagnosticStepUIModel pingGateway error diagnostics_step_error / diagnostics_step_error_desc {"error":"Timeout: OperationComplete not received within 20s for Device.IP.Diagnostics.IPPing()"}',
        'PingCheckUIModel pingDns error diagnostics_ping_fail / diagnostics_ping_fail_desc {"host":"8.8.8.8","successCount":0,"failureCount":0,"avgResponseTime":0}',
        'DnsLookupCheckUIModel dnsLookup error diagnostics_dns_lookup_fail / diagnostics_dns_lookup_fail_desc {"hostName":"www.google.com","resolvedIps":[],"dnsServerUsed":"","responseTimeMs":0,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
        'DiagnosticStepUIModel pingInternet error diagnostics_step_error / diagnostics_step_error_desc {"error":"Timeout: OperationComplete not received within 20s for Device.IP.Diagnostics.IPPing()"}',
      ]);
      expect(r.recs, [
        '2 gateway_unreachable diagnostics_rec_gateway_title / diagnostics_rec_gateway_desc action=checkCable',
        '3 dns_fail diagnostics_rec_dns_fail_title / diagnostics_rec_dns_fail_desc action=changeDns',
        '3 dns_lookup_fail diagnostics_rec_dns_lookup_fail_title / diagnostics_rec_dns_lookup_fail_desc action=changeDns',
        '4 internet_unreachable diagnostics_rec_internet_title / diagnostics_rec_internet_desc action=contactIsp',
      ]);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: Internet Diagnostics',
        '',
        '--- Diagnostic Results ---',
        '[OK] WAN Status',
        '    Status: Up, IP: 203.0.113.50, Type: DHCP',
        '[OK] DHCP Pool',
        '    Used: 2/10 (20%)',
        '[FAIL] Gateway Ping',
        '[FAIL] DNS Ping',
        '    Host: 8.8.8.8, Latency: 0ms, Success: 0/0',
        '[FAIL] DNS Lookup',
        '    Host: www.google.com, Resolved: ',
        '[FAIL] Internet Connectivity',
        '',
        '--- Recommendations ---',
        '• Gateway Unreachable',
        '  Check cable connections between router and modem.',
        '• DNS Not Responding',
        '  Try using alternate DNS servers like 8.8.8.8.',
        '• DNS Resolution Failed',
        '  DNS servers reachable but cannot resolve names. Try alternate DNS like 8.8.8.8 or 1.1.1.1.',
        '• Internet Unreachable',
        '  Contact your ISP — the issue may be on their end.',
        '',
        '=== End of Report ===',
        '',
      ]);
    });

    test('a lookup that resolves nothing', () async {
      answer(
        lookup: const Ran({
          'Status': 'Error_HostNameNotResolved',
          'SuccessCount': '0',
          'Result.1.Status': 'Error_HostNameNotResolved',
          'Result.1.IPAddresses': '',
          'Result.1.DNSServerIP': '203.0.113.53',
          'Result.1.ResponseTime': '4',
        }),
      );
      final r = await internet();
      expect(r.results, [
        'WanStatusCheckUIModel checkingWanStatus ok diagnostics_wan_ok / diagnostics_wan_ok_desc {"status":"Up","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
        'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
        'PingCheckUIModel pingGateway ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"203.0.113.254","successCount":3,"failureCount":0,"avgResponseTime":4}',
        'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
        'DnsLookupCheckUIModel dnsLookup error diagnostics_dns_lookup_fail / diagnostics_dns_lookup_fail_desc {"hostName":"www.google.com","resolvedIps":[],"dnsServerUsed":"203.0.113.53","responseTimeMs":4,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
        'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
      ]);
      expect(r.recs, [
        '3 dns_lookup_fail diagnostics_rec_dns_lookup_fail_title / diagnostics_rec_dns_lookup_fail_desc action=changeDns',
      ]);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: Internet Diagnostics',
        '',
        '--- Diagnostic Results ---',
        '[OK] WAN Status',
        '    Status: Up, IP: 203.0.113.50, Type: DHCP',
        '[OK] DHCP Pool',
        '    Used: 2/10 (20%)',
        '[OK] Gateway Ping',
        '    Host: 203.0.113.254, Latency: 4ms, Success: 3/3',
        '[OK] DNS Ping',
        '    Host: 8.8.8.8, Latency: 18ms, Success: 3/3',
        '[FAIL] DNS Lookup',
        '    Host: www.google.com, Resolved: ',
        '[OK] Internet Connectivity',
        '    Host: 1.1.1.1, Latency: 21ms, Success: 3/3',
        '',
        '--- Recommendations ---',
        '• DNS Resolution Failed',
        '  DNS servers reachable but cannot resolve names. Try alternate DNS like 8.8.8.8 or 1.1.1.1.',
        '',
        '=== End of Report ===',
        '',
      ]);
    });

    test('a lookup that times out', () async {
      answer(lookup: const TimedOut());
      final r = await internet();
      expect(r.results, [
        'WanStatusCheckUIModel checkingWanStatus ok diagnostics_wan_ok / diagnostics_wan_ok_desc {"status":"Up","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
        'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
        'PingCheckUIModel pingGateway ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"203.0.113.254","successCount":3,"failureCount":0,"avgResponseTime":4}',
        'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
        'DiagnosticStepUIModel dnsLookup error diagnostics_step_error / diagnostics_step_error_desc {"error":"Timeout: OperationComplete not received within 20s for Device.DNS.Diagnostics.NSLookupDiagnostics()"}',
        'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
      ]);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: Internet Diagnostics',
        '',
        '--- Diagnostic Results ---',
        '[OK] WAN Status',
        '    Status: Up, IP: 203.0.113.50, Type: DHCP',
        '[OK] DHCP Pool',
        '    Used: 2/10 (20%)',
        '[OK] Gateway Ping',
        '    Host: 203.0.113.254, Latency: 4ms, Success: 3/3',
        '[OK] DNS Ping',
        '    Host: 8.8.8.8, Latency: 18ms, Success: 3/3',
        '[FAIL] DNS Lookup',
        '[OK] Internet Connectivity',
        '    Host: 1.1.1.1, Latency: 21ms, Success: 3/3',
        '',
        '=== End of Report ===',
        '',
      ]);
    });

    test('no default route, so no gateway to ping', () async {
      state = routerState(hasDefaultRoute: false);
      answer();
      final r = await internet();
      expect(r.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'IPPing() Host=8.8.8.8 NumberOfRepetitions=3 timeout=20s',
        'NSLookupDiagnostics() HostName=www.google.com timeout=20s',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=3 timeout=20s',
      ]);
      expect(r.results, [
        'WanStatusCheckUIModel checkingWanStatus ok diagnostics_wan_ok / diagnostics_wan_ok_desc {"status":"Up","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
        'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
        'DiagnosticStepUIModel pingGateway skipped Gateway / Not applicable: this connection has no conventional IPv4 gateway. Internet reachability is tested separately. {}',
        'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
        'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
        'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
      ]);
      expect(r.recs, []);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: Internet Diagnostics',
        '',
        '--- Diagnostic Results ---',
        '[OK] WAN Status',
        '    Status: Up, IP: 203.0.113.50, Type: DHCP',
        '[OK] DHCP Pool',
        '    Used: 2/10 (20%)',
        '[SKIP] Gateway Ping',
        '[OK] DNS Ping',
        '    Host: 8.8.8.8, Latency: 18ms, Success: 3/3',
        '[OK] DNS Lookup',
        '    Host: www.google.com, Resolved: 142.250.72.4, 142.250.72.5',
        '[OK] Internet Connectivity',
        '    Host: 1.1.1.1, Latency: 21ms, Success: 3/3',
        '',
        '=== End of Report ===',
        '',
      ]);
    });

    test('the DNS client cannot be read', () async {
      state = {...routerState()}
        ..removeWhere((k, _) => k.startsWith('Device.DNS.Client.'));
      answer();
      final r = await internet();
      expect(r.results, [
        'WanStatusCheckUIModel checkingWanStatus ok diagnostics_wan_ok / diagnostics_wan_ok_desc {"status":"Up","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
        'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
        'PingCheckUIModel pingGateway ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"203.0.113.254","successCount":3,"failureCount":0,"avgResponseTime":4}',
        'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
        'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":[]}',
        'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
      ]);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: Internet Diagnostics',
        '',
        '--- Diagnostic Results ---',
        '[OK] WAN Status',
        '    Status: Up, IP: 203.0.113.50, Type: DHCP',
        '[OK] DHCP Pool',
        '    Used: 2/10 (20%)',
        '[OK] Gateway Ping',
        '    Host: 203.0.113.254, Latency: 4ms, Success: 3/3',
        '[OK] DNS Ping',
        '    Host: 8.8.8.8, Latency: 18ms, Success: 3/3',
        '[OK] DNS Lookup',
        '    Host: www.google.com, Resolved: 142.250.72.4, 142.250.72.5',
        '[OK] Internet Connectivity',
        '    Host: 1.1.1.1, Latency: 21ms, Success: 3/3',
        '',
        '=== End of Report ===',
        '',
      ]);
    });
  });

  group('Intermittent flow', () {
    test('five steady answers', () async {
      final latencies = [10, 12, 14, 16, 18];
      router.answer =
          (command, args) => pingAnswer(count: 1, avg: latencies.removeAt(0));
      final r = await intermittent();
      expect(r.seen, [
        'idle []',
        'idle flow=intermittent []',
        'pingInternet flow=intermittent []',
        'pingInternet flow=intermittent [pingInternet:ok]',
        'analyzing flow=intermittent [pingInternet:ok]',
        'showingResults flow=intermittent [pingInternet:ok]',
      ]);
      expect(r.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
      ]);
      expect(r.results, [
        'IntermittentCheckUIModel pingInternet ok diagnostics_intermittent / diagnostics_intermittent_desc {"uptimeSeconds":86400,"pingSuccessRate":1.0,"averageLatencyMs":14,"jitterMs":2} jitter=false loss=false reboot=false uptime=1d 0h',
      ]);
      expect(r.recs, []);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: Intermittent Connection',
        '',
        '--- Diagnostic Results ---',
        '[OK] Internet Connectivity',
        '',
        '=== End of Report ===',
        '',
      ]);
    });

    test('jitter, a lost echo, a timeout and a recent reboot', () async {
      state = routerState(uptime: 120);
      final answers = <OperateAnswer>[
        pingAnswer(count: 1, avg: 10),
        pingAnswer(count: 1, avg: 190),
        pingAnswer(count: 1, lost: 1),
        const TimedOut(),
        pingAnswer(count: 1, avg: 20),
      ];
      router.answer = (command, args) => answers.removeAt(0);
      final r = await intermittent();
      expect(r.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=1 timeout=20s',
      ]);
      expect(r.results, [
        'IntermittentCheckUIModel pingInternet error diagnostics_intermittent / diagnostics_intermittent_desc {"uptimeSeconds":120,"pingSuccessRate":0.6,"averageLatencyMs":73,"jitterMs":175} jitter=true loss=true reboot=true uptime=2m',
      ]);
      expect(r.recs, [
        '4 internet_unreachable diagnostics_rec_internet_title / diagnostics_rec_internet_desc action=contactIsp',
      ]);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: Intermittent Connection',
        '',
        '--- Diagnostic Results ---',
        '[FAIL] Internet Connectivity',
        '',
        '--- Recommendations ---',
        '• Internet Unreachable',
        '  Contact your ISP — the issue may be on their end.',
        '',
        '=== End of Report ===',
        '',
      ]);
    });
  });

  test('the session is held after a flow, and given back when the page closes',
      () async {
    answer();
    final c = containerFor(disposeAtEnd: false);
    await c
        .read(unifiedDiagnosticsProvider.notifier)
        .selectFlow(DiagnosticFlow.internet);
    final afterRun = router.calls.length;
    c.dispose();
    await pumpEventQueue();
    expect(router.calls.sublist(afterRun - 1), [
      'IPPing() Host=1.1.1.1 NumberOfRepetitions=3 timeout=20s',
      'end',
    ]);
  });

  test(
      'a cancel mid-ping resets, gives the session back, and ignores the '
      'late answer', () async {
    final held = Held();
    router.answer = (command, args) =>
        args['Host'] == '203.0.113.254' ? held : pingAnswer();
    final c = containerFor();
    final notifier = c.read(unifiedDiagnosticsProvider.notifier);
    final run = notifier.selectFlow(DiagnosticFlow.internet);
    await pumpEventQueue();
    expect(List.of(seen), [
      'idle []',
      'idle flow=internet []',
      'checkingWanStatus flow=internet []',
      'checkingWanStatus flow=internet [checkingWanStatus:ok]',
      'checkingDhcpPool flow=internet [checkingWanStatus:ok]',
      'checkingDhcpPool flow=internet [checkingWanStatus:ok checkingDhcpPool:ok]',
      'pingGateway flow=internet [checkingWanStatus:ok checkingDhcpPool:ok]',
    ]);
    final cancelled = notifier.cancel();
    held.release(pingAnswer(avg: 4));
    await cancelled;
    await notifier.teardownDone;
    await run;
    await pumpEventQueue();
    expect(seen, [
      'idle []',
      'idle flow=internet []',
      'checkingWanStatus flow=internet []',
      'checkingWanStatus flow=internet [checkingWanStatus:ok]',
      'checkingDhcpPool flow=internet [checkingWanStatus:ok]',
      'checkingDhcpPool flow=internet [checkingWanStatus:ok checkingDhcpPool:ok]',
      'pingGateway flow=internet [checkingWanStatus:ok checkingDhcpPool:ok]',
      'idle []',
    ]);
    expect(router.calls, [
      'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
      'IPPing() Host=203.0.113.254 NumberOfRepetitions=3 timeout=20s',
      'end',
    ]);
    expect([
      describe(c.read(unifiedDiagnosticsProvider))
    ], [
      'idle []',
    ]);
  });
}
