// #2170 — characterization of the guided diagnostic flows that ping, look up
// names or read the Wi-Fi radios: the pre-qualifier, Internet, Intermittent,
// the full diagnostic, Wi-Fi coverage, and a cancel mid-run.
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

/// The Wi-Fi reads: a 5 GHz radio on Radio.2 and a 2.4 GHz one on Radio.10,
/// so an order by path string (`Radio.10.` before `Radio.2.`) shows; access
/// points 1 and 3 on them through SSIDs 1 and 4, and access point 5 on no
/// SSID, whose client lands in no radio. [clients] false associates nobody.
Map<String, dynamic> wifiState({bool clients = true}) {
  Map<String, dynamic> radio(
          int i, String band, int channel, int inUse, String width) =>
      {
        'Device.WiFi.Radio.$i.Enable': 'true',
        'Device.WiFi.Radio.$i.Status': 'Up',
        'Device.WiFi.Radio.$i.Channel': '$channel',
        'Device.WiFi.Radio.$i.ChannelsInUse': '$inUse',
        'Device.WiFi.Radio.$i.OperatingFrequencyBand': band,
        'Device.WiFi.Radio.$i.OperatingChannelBandwidth': width,
        'Device.WiFi.Radio.$i.PossibleChannels': '1-165',
        'Device.WiFi.Radio.$i.OperatingStandards': 'ax',
        'Device.WiFi.Radio.$i.SupportedStandards': 'ax',
        'Device.WiFi.Radio.$i.TransmitPower': '100',
        'Device.WiFi.Radio.$i.MaxBitRate': '1200',
        'Device.WiFi.Radio.$i.AutoChannelEnable': i == 2 ? 'true' : 'false',
        'Device.WiFi.Radio.$i.IEEE80211hEnabled': 'false',
        'Device.WiFi.Radio.$i.SupportedOperatingChannelBandwidths': width,
      };
  Map<String, dynamic> accessPoint(int i, String ssidRef) => {
        'Device.WiFi.AccessPoint.$i.Enable': 'true',
        'Device.WiFi.AccessPoint.$i.Status': 'Up',
        'Device.WiFi.AccessPoint.$i.Security.ModesSupported': 'WPA2',
        'Device.WiFi.AccessPoint.$i.Security.ModeEnabled': 'WPA2',
        'Device.WiFi.AccessPoint.$i.Security.EncryptionMode': 'AES',
        'Device.WiFi.AccessPoint.$i.Security.KeyPassphrase': 'secret',
        'Device.WiFi.AccessPoint.$i.SSIDAdvertisementEnabled': 'true',
        'Device.WiFi.AccessPoint.$i.SSIDReference': ssidRef,
      };
  Map<String, dynamic> ssid(int i, String lowerLayers) => {
        'Device.WiFi.SSID.$i.SSID': 'Home-$i',
        'Device.WiFi.SSID.$i.Enable': 'true',
        'Device.WiFi.SSID.$i.Status': 'Up',
        'Device.WiFi.SSID.$i.BSSID': 'AA:BB:CC:00:00:0$i',
        'Device.WiFi.SSID.$i.LowerLayers': lowerLayers,
      };
  Map<String, dynamic> client(int ap, int dev, int rssi, {bool on = true}) {
    final p = 'Device.WiFi.AccessPoint.$ap.AssociatedDevice.$dev.';
    return {
      '${p}MACAddress': '11:22:33:44:5$ap:0$dev',
      '${p}SignalStrength': '$rssi',
      '${p}Noise': '-90',
      '${p}LastDataDownlinkRate': '100000',
      '${p}LastDataUplinkRate': '50000',
      '${p}Active': on ? 'true' : 'false',
    };
  }

  Map<String, dynamic> host(int i, String mac, String name,
      {required bool wifi, int? rssi, bool on = true}) {
    final p = 'Device.Hosts.Host.$i.';
    return {
      '${p}PhysAddress': mac,
      '${p}IPAddress': '192.168.1.${20 + i}',
      '${p}HostName': name,
      '${p}Active': on ? 'true' : 'false',
      '${p}ActiveLastChange': '2026-05-20T00:00:00Z',
      '${p}Layer1Interface':
          wifi ? 'Device.WiFi.Radio.2.' : 'Device.Ethernet.Interface.1.',
      '${p}Layer3Interface': 'Device.IP.Interface.3.',
      '${p}InterfaceType': wifi ? 'WiFi' : 'Ethernet',
      '${p}AddressSource': 'DHCP',
      '${p}DHCPClient': '',
      '${p}AssociatedDevice': '',
      '${p}DeviceID': 'id-$i',
      '${p}DeviceRole': '',
      '${p}FriendlyName': '',
      '${p}X_LINKSYS_FriendlyName': '',
      '${p}Manufacturer': '',
      '${p}ModelName': '',
      '${p}OperatingSystem': '',
      '${p}ParentNodeID': '',
      '${p}SignalStrength': rssi?.toString() ?? '',
      '${p}LastDataDownlinkRate': '',
      '${p}LastDataUplinkRate': '',
      '${p}IPv4Address.1.IPAddress': '192.168.1.${20 + i}',
      '${p}IPv6Address.1.IPAddress': '',
    };
  }

  return {
    ...radio(2, '5GHz', 36, 40, '80MHz'),
    ...radio(10, '2.4GHz', 6, 6, '20MHz'),
    ...accessPoint(1, 'Device.WiFi.SSID.1.'),
    ...accessPoint(3, 'Device.WiFi.SSID.4'),
    ...accessPoint(5, ''),
    ...ssid(1, 'Device.WiFi.Radio.10'),
    ...ssid(4, 'Device.WiFi.Radio.2.,Device.WiFi.Radio.10.'),
    if (clients) ...{
      ...client(1, 1, -48),
      ...client(1, 2, -71),
      ...client(3, 1, -60),
      ...client(3, 2, -55, on: false),
      ...client(5, 1, -82),
    },
    ...host(1, 'AA:00:00:00:00:01', 'phone', wifi: true, rssi: -48),
    ...host(2, 'AA:00:00:00:00:02', 'laptop', wifi: true, rssi: -78),
    ...host(3, 'AA:00:00:00:00:03', 'nas', wifi: false),
    ...host(4, 'AA:00:00:00:00:04', '', wifi: true, rssi: -90, on: false),
  };
}

/// Everything the router answers reads with: the WAN on Interface.5 with its
/// default route, the LAN pool with three leases, two DNS servers and the
/// device's uptime.
Map<String, dynamic> routerState({
  String wan = 'Up',
  bool hasDefaultRoute = true,
  int uptime = 86400,
  Map<String, dynamic> wifi = const {},
}) =>
    {
      ...wifi,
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
          '${r.titleKey} / ${r.descriptionKey} '
          // A Wi-Fi signal result's radios are listed below, without the
          // TR-181 path each one is keyed by; that key is not shown anywhere.
          '${jsonEncode(Map.of(r.rawData)..remove('radios'))}',
      // The flags the result card reads, which rawData does not carry.
      if (r is IntermittentCheckUIModel)
        'jitter=${r.hasHighJitter} loss=${r.hasPacketLoss} '
            'reboot=${r.recentReboot} uptime=${r.uptimeFormatted}',
      if (r is WifiSignalCheckUIModel)
        for (final x in r.radios)
          '| ${x.band} ch=${x.channel} inUse=${x.channelInUse} ${x.status} '
              'clients=${x.clientCount} avg=${x.averageRssi} '
              'min=${x.minRssi} resolved=${x.isResolved}',
      if (r is WifiCoverageCheckUIModel)
        for (final x in r.radios)
          '| ${x.band} ch=${x.channel} inUse=${x.channelInUse} '
              'width=${x.channelBandwidth} power=${x.transmitPower} '
              '${x.status} auto=${x.autoChannel}',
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
  Future<Seen> full() => runFlow((n) => n.runFullDiagnostic());
  Future<Seen> wifiCoverage() =>
      runFlow((n) => n.selectFlow(DiagnosticFlow.wifiCoverage));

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

  group('full diagnostic', () {
    test('every check passes, with clients on both radios and one on none',
        () async {
      state = routerState(wifi: wifiState());
      answer();
      final r = await full();
      expect(r.seen, [
        'idle []',
        'checkingWanStatus []',
        'checkingWanStatus []',
        'checkingWanStatus [checkingWanStatus:ok]',
        'pingGateway [checkingWanStatus:ok]',
        'pingGateway [checkingWanStatus:ok pingGateway:ok]',
        'pingDns [checkingWanStatus:ok pingGateway:ok]',
        'pingDns [checkingWanStatus:ok pingGateway:ok pingDns:ok]',
        'dnsLookup [checkingWanStatus:ok pingGateway:ok pingDns:ok]',
        'dnsLookup [checkingWanStatus:ok pingGateway:ok pingDns:ok dnsLookup:ok]',
        'pingInternet [checkingWanStatus:ok pingGateway:ok pingDns:ok dnsLookup:ok]',
        'pingInternet [checkingWanStatus:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok]',
        'checkingWifiSignal [checkingWanStatus:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok]',
        'checkingWifiSignal [checkingWanStatus:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok checkingWifiSignal:warning]',
        'checkingDhcpPool [checkingWanStatus:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok checkingWifiSignal:warning]',
        'checkingDhcpPool [checkingWanStatus:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok checkingWifiSignal:warning checkingDhcpPool:ok]',
        'checkingMeshBackhaul [checkingWanStatus:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok checkingWifiSignal:warning checkingDhcpPool:ok]',
        'checkingMeshBackhaul [checkingWanStatus:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok checkingWifiSignal:warning checkingDhcpPool:ok checkingMeshBackhaul:skipped]',
        'checkingConnectedDevices [checkingWanStatus:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok checkingWifiSignal:warning checkingDhcpPool:ok checkingMeshBackhaul:skipped]',
        'checkingConnectedDevices [checkingWanStatus:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok checkingWifiSignal:warning checkingDhcpPool:ok checkingMeshBackhaul:skipped checkingConnectedDevices:ok]',
        'analyzing [checkingWanStatus:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok checkingWifiSignal:warning checkingDhcpPool:ok checkingMeshBackhaul:skipped checkingConnectedDevices:ok]',
        'showingResults [checkingWanStatus:ok pingGateway:ok pingDns:ok dnsLookup:ok pingInternet:ok checkingWifiSignal:warning checkingDhcpPool:ok checkingMeshBackhaul:skipped checkingConnectedDevices:ok]',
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
        'PingCheckUIModel pingGateway ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"203.0.113.254","successCount":3,"failureCount":0,"avgResponseTime":4}',
        'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
        'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
        'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
        'WifiSignalCheckUIModel checkingWifiSignal warning diagnostics_wifi_weak / diagnostics_wifi_weak_desc {"rssi":-65,"channel":6,"channelInUse":6,"band":"2.4GHz","connectedDevices":4} | 2.4GHz ch=6 inUse=6 Up clients=2 avg=-59 min=-71 resolved=true | 5GHz ch=36 inUse=40 Up clients=1 avg=-60 min=-60 resolved=true | Unknown ch=0 inUse=null Unknown clients=1 avg=-82 min=-82 resolved=false',
        'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
        'MeshBackhaulCheckUIModel checkingMeshBackhaul skipped diagnostics_mesh_backhaul_single_node / diagnostics_mesh_backhaul_single_node_desc {"nodeCount":0,"poorCount":0,"weakCount":0}',
        'ConnectedDevicesCheckUIModel checkingConnectedDevices ok diagnostics_devices_ok / diagnostics_devices_ok_desc {"totalDevices":4,"activeDevices":3,"highBandwidthDevices":[]}',
      ]);
      expect(r.recs, []);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: Full Diagnostic',
        '',
        '--- Diagnostic Results ---',
        '[OK] WAN Status',
        '    Status: Up, IP: 203.0.113.50, Type: DHCP',
        '[OK] Gateway Ping',
        '    Host: 203.0.113.254, Latency: 4ms, Success: 3/3',
        '[OK] DNS Ping',
        '    Host: 8.8.8.8, Latency: 18ms, Success: 3/3',
        '[OK] DNS Lookup',
        '    Host: www.google.com, Resolved: 142.250.72.4, 142.250.72.5',
        '[OK] Internet Connectivity',
        '    Host: 1.1.1.1, Latency: 21ms, Success: 3/3',
        '[WARN] WiFi Signal',
        '    RSSI: -65dBm, Band: 2.4GHz, Clients: 4',
        '[OK] DHCP Pool',
        '    Used: 2/10 (20%)',
        '[SKIP] checkingMeshBackhaul',
        '[OK] Connected Devices',
        '    Total: 4, Active: 3',
        '',
        '=== End of Report ===',
        '',
      ]);
    });

    test('no wireless clients', () async {
      state = routerState(wifi: wifiState(clients: false));
      answer();
      final r = await full();
      expect(r.results, [
        'WanStatusCheckUIModel checkingWanStatus ok diagnostics_wan_ok / diagnostics_wan_ok_desc {"status":"Up","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
        'PingCheckUIModel pingGateway ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"203.0.113.254","successCount":3,"failureCount":0,"avgResponseTime":4}',
        'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
        'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
        'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
        'WifiSignalCheckUIModel checkingWifiSignal ok diagnostics_wifi_no_clients / diagnostics_wifi_no_clients_desc {"rssi":0,"channel":6,"channelInUse":6,"band":"2.4GHz","connectedDevices":0} | 2.4GHz ch=6 inUse=6 Up clients=0 avg=0 min=0 resolved=true | 5GHz ch=36 inUse=40 Up clients=0 avg=0 min=0 resolved=true',
        'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
        'MeshBackhaulCheckUIModel checkingMeshBackhaul skipped diagnostics_mesh_backhaul_single_node / diagnostics_mesh_backhaul_single_node_desc {"nodeCount":0,"poorCount":0,"weakCount":0}',
        'ConnectedDevicesCheckUIModel checkingConnectedDevices ok diagnostics_devices_ok / diagnostics_devices_ok_desc {"totalDevices":4,"activeDevices":3,"highBandwidthDevices":[]}',
      ]);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: Full Diagnostic',
        '',
        '--- Diagnostic Results ---',
        '[OK] WAN Status',
        '    Status: Up, IP: 203.0.113.50, Type: DHCP',
        '[OK] Gateway Ping',
        '    Host: 203.0.113.254, Latency: 4ms, Success: 3/3',
        '[OK] DNS Ping',
        '    Host: 8.8.8.8, Latency: 18ms, Success: 3/3',
        '[OK] DNS Lookup',
        '    Host: www.google.com, Resolved: 142.250.72.4, 142.250.72.5',
        '[OK] Internet Connectivity',
        '    Host: 1.1.1.1, Latency: 21ms, Success: 3/3',
        '[OK] WiFi Signal',
        '    RSSI: 0dBm, Band: 2.4GHz, Clients: 0',
        '[OK] DHCP Pool',
        '    Used: 2/10 (20%)',
        '[SKIP] checkingMeshBackhaul',
        '[OK] Connected Devices',
        '    Total: 4, Active: 3',
        '',
        '=== End of Report ===',
        '',
      ]);
    });

    test('no Wi-Fi reads at all, the WAN down and the pings failing', () async {
      state = routerState(wan: 'Down');
      answer(
        dns: pingAnswer(count: 3, lost: 3),
        lookup: const TimedOut(),
        internet: const Refused(code: '7004'),
      );
      final r = await full();
      expect(r.seen, [
        'idle []',
        'checkingWanStatus []',
        'checkingWanStatus []',
        'checkingWanStatus [checkingWanStatus:error]',
        'pingGateway [checkingWanStatus:error]',
        'pingGateway [checkingWanStatus:error pingGateway:error]',
        'pingDns [checkingWanStatus:error pingGateway:error]',
        'pingDns [checkingWanStatus:error pingGateway:error pingDns:error]',
        'dnsLookup [checkingWanStatus:error pingGateway:error pingDns:error]',
        'dnsLookup [checkingWanStatus:error pingGateway:error pingDns:error dnsLookup:error]',
        'pingInternet [checkingWanStatus:error pingGateway:error pingDns:error dnsLookup:error]',
        'pingInternet [checkingWanStatus:error pingGateway:error pingDns:error dnsLookup:error pingInternet:error]',
        'checkingWifiSignal [checkingWanStatus:error pingGateway:error pingDns:error dnsLookup:error pingInternet:error]',
        'checkingWifiSignal [checkingWanStatus:error pingGateway:error pingDns:error dnsLookup:error pingInternet:error checkingWifiSignal:ok]',
        'checkingDhcpPool [checkingWanStatus:error pingGateway:error pingDns:error dnsLookup:error pingInternet:error checkingWifiSignal:ok]',
        'checkingDhcpPool [checkingWanStatus:error pingGateway:error pingDns:error dnsLookup:error pingInternet:error checkingWifiSignal:ok checkingDhcpPool:ok]',
        'checkingMeshBackhaul [checkingWanStatus:error pingGateway:error pingDns:error dnsLookup:error pingInternet:error checkingWifiSignal:ok checkingDhcpPool:ok]',
        'checkingMeshBackhaul [checkingWanStatus:error pingGateway:error pingDns:error dnsLookup:error pingInternet:error checkingWifiSignal:ok checkingDhcpPool:ok checkingMeshBackhaul:skipped]',
        'checkingConnectedDevices [checkingWanStatus:error pingGateway:error pingDns:error dnsLookup:error pingInternet:error checkingWifiSignal:ok checkingDhcpPool:ok checkingMeshBackhaul:skipped]',
        'checkingConnectedDevices [checkingWanStatus:error pingGateway:error pingDns:error dnsLookup:error pingInternet:error checkingWifiSignal:ok checkingDhcpPool:ok checkingMeshBackhaul:skipped checkingConnectedDevices:ok]',
        'analyzing [checkingWanStatus:error pingGateway:error pingDns:error dnsLookup:error pingInternet:error checkingWifiSignal:ok checkingDhcpPool:ok checkingMeshBackhaul:skipped checkingConnectedDevices:ok]',
        'showingResults [checkingWanStatus:error pingGateway:error pingDns:error dnsLookup:error pingInternet:error checkingWifiSignal:ok checkingDhcpPool:ok checkingMeshBackhaul:skipped checkingConnectedDevices:ok] recs=4',
      ]);
      expect(r.calls, [
        'start Device.IP.Diagnostics. Device.DNS.Diagnostics.',
        'IPPing() Host=8.8.8.8 NumberOfRepetitions=3 timeout=20s',
        'NSLookupDiagnostics() HostName=www.google.com timeout=20s',
        'IPPing() Host=1.1.1.1 NumberOfRepetitions=3 timeout=20s',
      ]);
      expect(r.results, [
        'WanStatusCheckUIModel checkingWanStatus error diagnostics_wan_down / diagnostics_wan_down_desc {"status":"Down","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
        'DiagnosticStepUIModel pingGateway error diagnostics_step_error / diagnostics_step_error_desc {"error":"Connectivity error: WAN is down"}',
        'PingCheckUIModel pingDns error diagnostics_ping_fail / diagnostics_ping_fail_desc {"host":"8.8.8.8","successCount":0,"failureCount":3,"avgResponseTime":12}',
        'DiagnosticStepUIModel dnsLookup error diagnostics_step_error / diagnostics_step_error_desc {"error":"Timeout: OperationComplete not received within 20s for Device.DNS.Diagnostics.NSLookupDiagnostics()"}',
        'PingCheckUIModel pingInternet error diagnostics_ping_fail / diagnostics_ping_fail_desc {"host":"1.1.1.1","successCount":0,"failureCount":0,"avgResponseTime":0}',
        'WifiSignalCheckUIModel checkingWifiSignal ok diagnostics_wifi_no_clients / diagnostics_wifi_no_clients_desc {"rssi":0,"channel":0,"channelInUse":null,"band":"Unknown","connectedDevices":0}',
        'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
        'MeshBackhaulCheckUIModel checkingMeshBackhaul skipped diagnostics_mesh_backhaul_single_node / diagnostics_mesh_backhaul_single_node_desc {"nodeCount":0,"poorCount":0,"weakCount":0}',
        'ConnectedDevicesCheckUIModel checkingConnectedDevices ok diagnostics_devices_ok / diagnostics_devices_ok_desc {"totalDevices":0,"activeDevices":0,"highBandwidthDevices":[]}',
      ]);
      expect(r.recs, [
        '0 wan_down diagnostics_rec_wan_down_title / diagnostics_rec_wan_down_desc action=restartModem',
        '2 gateway_unreachable diagnostics_rec_gateway_title / diagnostics_rec_gateway_desc action=checkCable',
        '3 dns_fail diagnostics_rec_dns_fail_title / diagnostics_rec_dns_fail_desc action=changeDns',
        '4 internet_unreachable diagnostics_rec_internet_title / diagnostics_rec_internet_desc action=contactIsp',
      ]);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: Full Diagnostic',
        '',
        '--- Diagnostic Results ---',
        '[FAIL] WAN Status',
        '    Status: Down, IP: 203.0.113.50, Type: DHCP',
        '[FAIL] Gateway Ping',
        '[FAIL] DNS Ping',
        '    Host: 8.8.8.8, Latency: 12ms, Success: 0/3',
        '[FAIL] DNS Lookup',
        '[FAIL] Internet Connectivity',
        '    Host: 1.1.1.1, Latency: 0ms, Success: 0/0',
        '[OK] WiFi Signal',
        '    RSSI: 0dBm, Band: Unknown, Clients: 0',
        '[OK] DHCP Pool',
        '    Used: 2/10 (20%)',
        '[SKIP] checkingMeshBackhaul',
        '[OK] Connected Devices',
        '    Total: 0, Active: 0',
        '',
        '--- Recommendations ---',
        '• WAN Connection Down',
        '  Check your modem connection and restart if needed.',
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
  });

  group('Wi-Fi coverage', () {
    test('radios and clients as the router reports them', () async {
      state = routerState(wifi: wifiState());
      final r = await wifiCoverage();
      expect(r.seen, [
        'idle []',
        'idle flow=wifiCoverage []',
        'checkingWifiSignal flow=wifiCoverage []',
        'checkingWifiSignal flow=wifiCoverage [checkingWifiSignal:error]',
        'checkingChannelCongestion flow=wifiCoverage [checkingWifiSignal:error]',
        'checkingChannelCongestion flow=wifiCoverage [checkingWifiSignal:error checkingChannelCongestion:error]',
        'analyzing flow=wifiCoverage [checkingWifiSignal:error checkingChannelCongestion:error]',
        'showingResults flow=wifiCoverage [checkingWifiSignal:error checkingChannelCongestion:error]',
      ]);
      expect(r.calls, []);
      expect(r.results, [
        'WifiCoverageCheckUIModel checkingWifiSignal error diagnostics_wifi_coverage / diagnostics_wifi_coverage_desc {"totalWirelessDevices":2,"weakSignalDevices":["laptop (-78 dBm)"],"averageSignalStrength":-63} | 5GHz ch=36 inUse=40 width=80MHz power=100 Up auto=true | 2.4GHz ch=6 inUse=6 width=20MHz power=100 Up auto=false',
        'DiagnosticStepUIModel checkingChannelCongestion error diagnostics_step_error / diagnostics_step_error_desc {"error":"Network error: DataElements utilization read returned no radio"}',
      ]);
      expect(r.recs, []);
      expect(r.report, [
        '=== Linksys Network Diagnostics Report ===',
        'Date: <now>',
        'Flow: WiFi Coverage',
        '',
        '--- Diagnostic Results ---',
        '[FAIL] WiFi Signal',
        '[FAIL] Channel Congestion',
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
  // #2189 — each WAN Status the router reports, and each status of the DNS
  // lookup's answer, before "up" and "answered" move from the page models into
  // the services. The pre-qualifier's verdict and the Internet flow's steps
  // are pinned.
  group('#2189 — each status the router reports', () {
    for (final wan in _wanStatuses) {
      test('WAN Status "$wan": the pre-qualifier', () async {
        state = routerState(wan: wan);
        answer();
        final r = await preQualify();
        expect(r.seen.where((s) => s.startsWith('selectFlow')).toList(),
            _flows['pre $wan']);
      });

      test('WAN Status "$wan": the Internet flow', () async {
        state = routerState(wan: wan);
        answer();
        final r = await internet();
        expect(r.results, _flows['internet $wan']);
      });
    }

    for (final first in _answerStatuses) {
      test('the lookup\'s first answer has Status "$first"', () async {
        answer(
            lookup: Ran({
          'Status': 'Complete',
          'SuccessCount': '2',
          'ResultNumberOfEntries': '2',
          'Result.1.Status': first,
          'Result.1.AnswerType': 'NonAuthoritative',
          'Result.1.HostNameReturned': 'www.google.com',
          'Result.1.IPAddresses': '142.250.72.4',
          'Result.1.DNSServerIP': '192.168.1.1',
          'Result.1.ResponseTime': '23',
          'Result.2.Status': 'Success',
          'Result.2.AnswerType': 'NonAuthoritative',
          'Result.2.HostNameReturned': 'www.google.com',
          'Result.2.IPAddresses': '142.250.72.5',
          'Result.2.DNSServerIP': '192.168.1.2',
          'Result.2.ResponseTime': '31',
        }));
        final r = await internet();
        expect(r.results.where((l) => l.contains('dnsLookup')).toList(),
            _flows['lookup $first']);
      });
    }
  });
}

/// TR-181's `IP.Interface.{i}.Status` values, one in the wrong case, and an
/// empty one.
const _wanStatuses = [
  'Up',
  'Down',
  'Unknown',
  'Dormant',
  'NotPresent',
  'LowerLayerDown',
  'Error',
  'up',
  '',
];

/// Statuses of an NSLookup answer.
const _answerStatuses = [
  'Success',
  'Error_HostNameNotResolved',
  'Error_Timeout',
  'success',
  '',
];

// Read from a run on the base (1f8098526). A case missing here fails.
const _flows = <String, List<String>>{
  'pre Up': [
    'selectFlow pre=internetOk []',
  ],
  'internet Up': [
    'WanStatusCheckUIModel checkingWanStatus ok diagnostics_wan_ok / diagnostics_wan_ok_desc {"status":"Up","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
    'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
    'PingCheckUIModel pingGateway ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"203.0.113.254","successCount":3,"failureCount":0,"avgResponseTime":4}',
    'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
    'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
  ],
  'pre Down': [
    'selectFlow pre=wanDownNoIp []',
    'selectFlow flow=internet pre=wanDownNoIp []',
  ],
  'internet Down': [
    'WanStatusCheckUIModel checkingWanStatus error diagnostics_wan_down / diagnostics_wan_down_desc {"status":"Down","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
    'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
    'DiagnosticStepUIModel pingGateway error diagnostics_step_error / diagnostics_step_error_desc {"error":"Connectivity error: WAN is down"}',
    'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
    'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
  ],
  'pre Unknown': [
    'selectFlow pre=wanDownNoIp []',
    'selectFlow flow=internet pre=wanDownNoIp []',
  ],
  'internet Unknown': [
    'WanStatusCheckUIModel checkingWanStatus error diagnostics_wan_down / diagnostics_wan_down_desc {"status":"Down","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
    'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
    'DiagnosticStepUIModel pingGateway error diagnostics_step_error / diagnostics_step_error_desc {"error":"Connectivity error: WAN is down"}',
    'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
    'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
  ],
  'pre Dormant': [
    'selectFlow pre=wanDownNoIp []',
    'selectFlow flow=internet pre=wanDownNoIp []',
  ],
  'internet Dormant': [
    'WanStatusCheckUIModel checkingWanStatus error diagnostics_wan_down / diagnostics_wan_down_desc {"status":"Down","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
    'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
    'DiagnosticStepUIModel pingGateway error diagnostics_step_error / diagnostics_step_error_desc {"error":"Connectivity error: WAN is down"}',
    'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
    'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
  ],
  'pre NotPresent': [
    'selectFlow pre=wanDownNoIp []',
    'selectFlow flow=internet pre=wanDownNoIp []',
  ],
  'internet NotPresent': [
    'WanStatusCheckUIModel checkingWanStatus error diagnostics_wan_down / diagnostics_wan_down_desc {"status":"Down","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
    'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
    'DiagnosticStepUIModel pingGateway error diagnostics_step_error / diagnostics_step_error_desc {"error":"Connectivity error: WAN is down"}',
    'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
    'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
  ],
  'pre LowerLayerDown': [
    'selectFlow pre=wanDownNoIp []',
    'selectFlow flow=internet pre=wanDownNoIp []',
  ],
  'internet LowerLayerDown': [
    'WanStatusCheckUIModel checkingWanStatus error diagnostics_wan_down / diagnostics_wan_down_desc {"status":"Down","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
    'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
    'DiagnosticStepUIModel pingGateway error diagnostics_step_error / diagnostics_step_error_desc {"error":"Connectivity error: WAN is down"}',
    'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
    'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
  ],
  'pre Error': [
    'selectFlow pre=wanDownNoIp []',
    'selectFlow flow=internet pre=wanDownNoIp []',
  ],
  'internet Error': [
    'WanStatusCheckUIModel checkingWanStatus error diagnostics_wan_down / diagnostics_wan_down_desc {"status":"Down","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
    'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
    'DiagnosticStepUIModel pingGateway error diagnostics_step_error / diagnostics_step_error_desc {"error":"Connectivity error: WAN is down"}',
    'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
    'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
  ],
  'pre up': [
    'selectFlow pre=internetOk []',
  ],
  'internet up': [
    'WanStatusCheckUIModel checkingWanStatus ok diagnostics_wan_ok / diagnostics_wan_ok_desc {"status":"Up","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
    'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
    'PingCheckUIModel pingGateway ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"203.0.113.254","successCount":3,"failureCount":0,"avgResponseTime":4}',
    'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
    'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
  ],
  'pre ': [
    'selectFlow pre=wanDownNoIp []',
    'selectFlow flow=internet pre=wanDownNoIp []',
  ],
  'internet ': [
    'WanStatusCheckUIModel checkingWanStatus error diagnostics_wan_down / diagnostics_wan_down_desc {"status":"Down","ipAddress":"203.0.113.50","addressingType":"DHCP"}',
    'DhcpPoolCheckUIModel checkingDhcpPool ok diagnostics_dhcp_pool_ok / diagnostics_dhcp_pool_ok_desc {"dhcpEnabled":true,"minAddress":"192.168.1.100","maxAddress":"192.168.1.109","capacity":10,"usedLeases":2,"totalLeases":3}',
    'DiagnosticStepUIModel pingGateway error diagnostics_step_error / diagnostics_step_error_desc {"error":"Connectivity error: WAN is down"}',
    'PingCheckUIModel pingDns ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"8.8.8.8","successCount":3,"failureCount":0,"avgResponseTime":18}',
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4","142.250.72.5"],"dnsServerUsed":"203.0.113.53","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
    'PingCheckUIModel pingInternet ok diagnostics_ping_ok / diagnostics_ping_ok_desc {"host":"1.1.1.1","successCount":3,"failureCount":0,"avgResponseTime":21}',
  ],
  'lookup Success': [
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.4"],"dnsServerUsed":"192.168.1.1","responseTimeMs":23,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
  ],
  'lookup Error_HostNameNotResolved': [
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.5"],"dnsServerUsed":"192.168.1.2","responseTimeMs":31,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
  ],
  'lookup Error_Timeout': [
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.5"],"dnsServerUsed":"192.168.1.2","responseTimeMs":31,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
  ],
  'lookup success': [
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.5"],"dnsServerUsed":"192.168.1.2","responseTimeMs":31,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
  ],
  'lookup ': [
    'DnsLookupCheckUIModel dnsLookup ok diagnostics_dns_lookup_ok / diagnostics_dns_lookup_ok_desc {"hostName":"www.google.com","resolvedIps":["142.250.72.5"],"dnsServerUsed":"192.168.1.2","responseTimeMs":31,"configuredDnsServers":["203.0.113.53","1.0.0.1"]}',
  ],
};
