import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'dart:convert';
import 'package:privacy_gui/core/usp/services/active_ipv4_connection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/models/operate_result.dart';
import 'package:privacy_gui/core/usp/services/network_diagnostics_executor.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_result.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/diagnostic_session.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/unified_diagnostics_service.dart';
import 'package:privacy_gui/page/_shared/components/wifi_ui.dart';
import 'package:privacy_gui/page/_shared/models/wan_status_ui_model.dart'
    as wan;
import 'package:privacy_gui/page/internet_settings/services/usp_wan_data_service.dart';

import '../../../mocks/test_data/local_network_test_data.dart';
import '../../../mocks/test_data/internet_settings_test_data.dart';

class MockUspClient extends Mock implements UspClient {}

class MockUspWanDataService extends Mock implements UspWanDataService {}

class _MockExecutor extends Mock implements NetworkDiagnosticsExecutor {}

/// Recording fake [DiagnosticScope] — mocktail can't easily express the
/// inter-call ordering we want for sequential pings, so we wrap a real
/// recording structure but keep the [DiagnosticScope] interface satisfied.
class FakeDiagnosticScope implements DiagnosticScope {
  // Per-test configuration:
  OperateResult? pingResult;
  OperateResult? traceRouteResult;
  OperateResult? nsLookupResult;
  Object? pingError;
  Object? traceRouteError;
  Object? nsLookupError;
  Map<String, OperateResult> resultsByCommand = {};

  // Recorded calls:
  final List<({String command, Map<String, String> args})> calls = [];
  bool released = false;

  void _record(String command, Map<String, String> args) {
    calls.add((command: command, args: args));
  }

  @override
  bool get isReleased => released;

  @override
  Future<void> release() async {
    released = true;
  }

  @override
  Future<OperateResult> ping({
    required String host,
    int? numberOfRepetitions,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final args = <String, String>{'Host': host};
    if (numberOfRepetitions != null) {
      args['NumberOfRepetitions'] = numberOfRepetitions.toString();
    }
    _record('Device.IP.Diagnostics.IPPing()', args);
    if (pingError != null) throw pingError!;
    if (resultsByCommand.containsKey('Device.IP.Diagnostics.IPPing()')) {
      return resultsByCommand['Device.IP.Diagnostics.IPPing()']!;
    }
    if (pingResult != null) return pingResult!;
    throw StateError('No ping result configured');
  }

  @override
  Future<OperateResult> traceRoute({
    required String host,
    int? maxHopCount,
    Duration timeout = const Duration(seconds: 120),
  }) async {
    final args = <String, String>{'Host': host};
    if (maxHopCount != null) args['MaxHopCount'] = maxHopCount.toString();
    _record('Device.IP.Diagnostics.TraceRoute()', args);
    if (traceRouteError != null) throw traceRouteError!;
    if (traceRouteResult != null) return traceRouteResult!;
    throw StateError('No traceRoute result configured');
  }

  @override
  Future<OperateResult> nsLookup({
    required String hostName,
    String? dnsServer,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final args = <String, String>{'HostName': hostName};
    if (dnsServer != null) args['DNSServer'] = dnsServer;
    _record('Device.DNS.Diagnostics.NSLookupDiagnostics()', args);
    if (nsLookupError != null) throw nsLookupError!;
    if (nsLookupResult != null) return nsLookupResult!;
    throw StateError('No nsLookup result configured');
  }

  @override
  Future<OperateResult> downloadDiagnostic({
    required String downloadUrl,
    String? ethernetPriority,
    String? dscp,
    int? numberOfConnections,
    Duration timeout = const Duration(seconds: 120),
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<OperateResult> uploadDiagnostic({
    required String uploadUrl,
    int? testFileLength,
    String? ethernetPriority,
    String? dscp,
    int? numberOfConnections,
    Duration timeout = const Duration(seconds: 120),
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<OperateResult> udpEcho({
    required String host,
    required int port,
    int? numberOfRepetitions,
    int? echoTimeout,
    int? dataBlockSize,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<OperateResult> serverSelection({
    required String hostList,
    String? protocol,
    int? port,
    int? numberOfRepetitions,
    int? selectionTimeout,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    throw UnimplementedError();
  }
}

void main() {
  late MockUspClient mockUsp;
  late _MockExecutor mockExecutor;
  late FakeDiagnosticScope fakeScope;
  late UnifiedDiagnosticsService service;

  setUp(() {
    mockUsp = MockUspClient();
    mockExecutor = _MockExecutor();
    fakeScope = FakeDiagnosticScope();
    when(() => mockExecutor.acquireScope(
          referencePaths: any(named: 'referencePaths'),
        )).thenAnswer((_) async => fakeScope);
    service = UnifiedDiagnosticsService(mockUsp,
        fetchWan: UspWanDataService(mockUsp).fetch, autoIPoESupported: false);
    service.attachScope(DiagnosticSession(fakeScope));
  });

  // ────────────────────────────────────────────────────────────────────────
  // Test fixtures: full GET response maps satisfying codegen validation.
  // ────────────────────────────────────────────────────────────────────────

  /// A WAN status read answered from one map: the interface aliases plus the
  /// `WanStatus` leaves of the WAN on Interface.5, its address on row 3.
  Map<String, dynamic> wanStatusResponse({
    String status = 'Up',
    String ip = '203.0.113.50',
    String mask = '255.255.255.0',
    String addressing = 'DHCP',
  }) =>
      {
        ...InternetSettingsTestData.interfaceAliases(),
        ...InternetSettingsTestData.wanStatus(
          status: status,
          ipAddress: ip,
          subnetMask: mask,
          addressingType: addressing,
          ipv6Enabled: 'true',
        ),
      };

  Map<String, dynamic> systemInfoResponse({int uptime = 86400}) => {
        'Device.DeviceInfo.Manufacturer': 'Linksys',
        'Device.DeviceInfo.ModelName': 'M60TB',
        'Device.DeviceInfo.SerialNumber': 'SN-1',
        'Device.DeviceInfo.HardwareVersion': '1.0',
        'Device.DeviceInfo.SoftwareVersion': '1.0.16',
        'Device.DeviceInfo.UpTime': uptime.toString(),
        'Device.DeviceInfo.MemoryStatus.Total': '1024',
        'Device.DeviceInfo.MemoryStatus.Free': '512',
        'Device.DeviceInfo.ProcessStatus.CPUUsage': '10',
        'Device.DeviceInfo.ActiveFirmwareImage':
            'Device.DeviceInfo.FirmwareImage.1',
        'Device.DeviceInfo.BootFirmwareImage':
            'Device.DeviceInfo.FirmwareImage.1',
      };

  Map<String, dynamic> dnsClientResponse() => {
        'Device.DNS.Client.Enable': 'true',
        'Device.DNS.Client.Status': 'Enabled',
        'Device.DNS.Client.ServerNumberOfEntries': '2',
        'Device.DNS.Client.Server.1.DNSServer': '8.8.8.8',
        'Device.DNS.Client.Server.1.Type': 'DHCPv4',
        'Device.DNS.Client.Server.1.Enable': 'true',
        'Device.DNS.Client.Server.1.Status': 'Enabled',
        'Device.DNS.Client.Server.1.Alias': 'cpe-google',
        'Device.DNS.Client.Server.1.Interface': 'Device.IP.Interface.2.',
        'Device.DNS.Client.Server.2.DNSServer': '1.1.1.1',
        'Device.DNS.Client.Server.2.Type': 'DHCPv4',
        'Device.DNS.Client.Server.2.Enable': 'true',
        'Device.DNS.Client.Server.2.Status': 'Enabled',
        'Device.DNS.Client.Server.2.Alias': 'cpe-cloudflare',
        'Device.DNS.Client.Server.2.Interface': 'Device.IP.Interface.2.',
      };

  /// Row [fromIdx] of [rows] (whose paths have `.$fromIdx.` after [table]),
  /// moved to [toIdx] with every value blank: the row usp-codegen 0.18
  /// returns where 0.17 dropped it (#1654).
  Map<String, dynamic> blankRow(
          Map<String, dynamic> rows, String table, int fromIdx, int toIdx) =>
      {
        for (final key in rows.keys)
          if (key.startsWith('$table$fromIdx.'))
            key.replaceFirst('$table$fromIdx.', '$table$toIdx.'): '',
      };

  Map<String, dynamic> wifiRadiosResponse() => {
        'Device.WiFi.Radio.1.Enable': 'true',
        'Device.WiFi.Radio.1.Status': 'Up',
        'Device.WiFi.Radio.1.Channel': '6',
        'Device.WiFi.Radio.1.ChannelsInUse': '6',
        'Device.WiFi.Radio.1.OperatingFrequencyBand': '2.4GHz',
        'Device.WiFi.Radio.1.OperatingChannelBandwidth': '20MHz',
        'Device.WiFi.Radio.1.PossibleChannels': '1-11',
        'Device.WiFi.Radio.1.OperatingStandards': 'g,n',
        'Device.WiFi.Radio.1.SupportedStandards': 'b,g,n',
        'Device.WiFi.Radio.1.TransmitPower': '100',
        'Device.WiFi.Radio.1.MaxBitRate': '300',
        'Device.WiFi.Radio.1.AutoChannelEnable': 'true',
        'Device.WiFi.Radio.1.IEEE80211hEnabled': 'false',
        'Device.WiFi.Radio.1.SupportedOperatingChannelBandwidths':
            '20MHz,40MHz',
        'Device.WiFi.Radio.2.Enable': 'true',
        'Device.WiFi.Radio.2.Status': 'Up',
        'Device.WiFi.Radio.2.Channel': '36',
        'Device.WiFi.Radio.2.ChannelsInUse': '36',
        'Device.WiFi.Radio.2.OperatingFrequencyBand': '5GHz',
        'Device.WiFi.Radio.2.OperatingChannelBandwidth': '80MHz',
        'Device.WiFi.Radio.2.PossibleChannels': '36-165',
        'Device.WiFi.Radio.2.OperatingStandards': 'a,n,ac',
        'Device.WiFi.Radio.2.SupportedStandards': 'a,n,ac',
        'Device.WiFi.Radio.2.TransmitPower': '100',
        'Device.WiFi.Radio.2.MaxBitRate': '866',
        'Device.WiFi.Radio.2.AutoChannelEnable': 'true',
        'Device.WiFi.Radio.2.IEEE80211hEnabled': 'true',
        'Device.WiFi.Radio.2.SupportedOperatingChannelBandwidths':
            '20MHz,40MHz,80MHz',
      };

  /// [wifiRadiosResponse] with the 5 GHz radio set to 40 and on 36, as
  /// hostapd's 20/40 MHz coexistence check left it on 2.0.4.26103108 (#1782).
  Map<String, dynamic> swappedRadiosResponse() => {
        ...wifiRadiosResponse(),
        'Device.WiFi.Radio.2.Channel': '40',
        'Device.WiFi.Radio.2.ChannelsInUse': '36',
      };

  Map<String, dynamic> connectedDeviceFields(
    int idx, {
    required String mac,
    required String hostName,
    required bool active,
    String? interfaceType = 'WiFi',
    int? signal,
    int? downlink,
    int? uplink,
    String? friendly,
    String? linksysFriendly,
  }) {
    final p = 'Device.Hosts.Host.$idx.';
    return <String, dynamic>{
      '${p}PhysAddress': mac,
      '${p}IPAddress': '192.168.1.$idx',
      '${p}HostName': hostName,
      '${p}Active': active ? 'true' : 'false',
      '${p}ActiveLastChange': '2026-05-20T00:00:00Z',
      '${p}Layer1Interface': interfaceType == 'WiFi'
          ? 'Device.WiFi.Radio.1.'
          : 'Device.Ethernet.Interface.1.',
      '${p}Layer3Interface': 'Device.IP.Interface.1.',
      '${p}InterfaceType': interfaceType ?? '',
      '${p}AddressSource': 'DHCP',
      '${p}DHCPClient': '',
      '${p}AssociatedDevice': '',
      '${p}DeviceID': 'id-$idx',
      '${p}DeviceRole': '',
      '${p}FriendlyName': friendly ?? '',
      '${p}X_LINKSYS_FriendlyName': linksysFriendly ?? '',
      '${p}Manufacturer': '',
      '${p}ModelName': '',
      '${p}OperatingSystem': '',
      '${p}ParentNodeID': '',
      '${p}SignalStrength': signal?.toString() ?? '',
      '${p}LastDataDownlinkRate': downlink?.toString() ?? '',
      '${p}LastDataUplinkRate': uplink?.toString() ?? '',
      '${p}IPv4Address.1.IPAddress': '192.168.1.$idx',
      '${p}IPv6Address.1.IPAddress': '',
    };
  }

  /// One lease on [pool] (the LAN pool unless given), as client row
  /// `idx + 10` with its address on row 3.
  Map<String, dynamic> dhcpClientFields(int idx,
      {bool active = true, String pool = LocalNetworkTestData.lanPool}) {
    final p = '${pool}Client.${idx + 10}.';
    return <String, dynamic>{
      '${p}Chaddr': 'AA:BB:CC:DD:EE:0$idx',
      '${p}Active': active ? 'true' : 'false',
      '${p}IPv4Address.3.IPAddress': '192.168.1.${100 + idx}',
      '${p}IPv4Address.3.LeaseTimeRemaining': '2030-01-01T00:00:00Z',
    };
  }

  /// The LAN pool reads: the `dhcp-lan` pool on Pool.4 with its range, and
  /// the guest pool on Pool.2 in front of it with a range of its own and two
  /// leases, so a read of the wrong pool shows in every count.
  Map<String, dynamic> lanResponse({
    String min = '192.168.1.100',
    String max = '192.168.1.200',
    String enable = 'true',
  }) =>
      {
        ...LocalNetworkTestData.poolAliases(),
        '${LocalNetworkTestData.guestPool}Interface': 'Device.IP.Interface.6',
        '${LocalNetworkTestData.lanPool}Interface': 'Device.IP.Interface.3',
        ...LocalNetworkTestData.lanPoolResponse(
            dhcpEnabled: enable, minAddress: min, maxAddress: max),
        for (final i in [1, 2])
          ...dhcpClientFields(i, pool: LocalNetworkTestData.guestPool),
      };

  Map<String, dynamic> wifiAccessPointFields(int idx, String ssidRef) {
    final p = 'Device.WiFi.AccessPoint.$idx.';
    return <String, dynamic>{
      '${p}Enable': 'true',
      '${p}Status': 'Up',
      '${p}Security.ModesSupported': 'WPA2',
      '${p}Security.ModeEnabled': 'WPA2',
      '${p}Security.EncryptionMode': 'AES',
      '${p}Security.KeyPassphrase': 'secret',
      '${p}SSIDAdvertisementEnabled': 'true',
      '${p}SSIDReference': ssidRef,
    };
  }

  Map<String, dynamic> wifiSsidFields(int idx, String lowerLayers) {
    final p = 'Device.WiFi.SSID.$idx.';
    return <String, dynamic>{
      '${p}SSID': 'MyWifi-$idx',
      '${p}Enable': 'true',
      '${p}Status': 'Up',
      '${p}BSSID': 'AA:BB:CC:00:00:0$idx',
      '${p}LowerLayers': lowerLayers,
    };
  }

  Map<String, dynamic> wifiClientFields(
    int apIdx,
    int devIdx, {
    required int signalStrength,
    required bool active,
  }) {
    final p = 'Device.WiFi.AccessPoint.$apIdx.AssociatedDevice.$devIdx.';
    return <String, dynamic>{
      '${p}MACAddress': '11:22:33:44:55:0$devIdx',
      '${p}SignalStrength': signalStrength.toString(),
      '${p}Noise': '-90',
      '${p}LastDataDownlinkRate': '100000',
      '${p}LastDataUplinkRate': '50000',
      '${p}Active': active ? 'true' : 'false',
    };
  }

  // ────────────────────────────────────────────────────────────────────────

  for (final supported in [false, true]) {
    test('diagnostics provider injects Auto-IPoE support $supported', () async {
      when(() => mockUsp.get(any())).thenAnswer((_) async => {
            ...wanStatusResponse(),
            ActiveIpv4Connection.path: jsonEncode({
              'apiVersion': 1,
              'available': true,
              'state': 'Up',
              'activeIPv4Route': true,
              'tunnelType': 'DS-Lite',
            }),
          });
      final container = ProviderContainer(overrides: [
        uspClientProvider.overrideWithValue(mockUsp),
        deviceCapabilitiesProvider.overrideWithValue(supported
            ? DeviceCapabilities({DeviceCapability.autoIPoE})
            : DeviceCapabilities.empty),
      ]);
      addTearDown(container.dispose);
      final diagnostics = container.read(unifiedDiagnosticsServiceProvider)!;

      final result = await diagnostics.checkWanStatus();

      expect(result.isUp, isTrue);
      expect(result.hasIp, isTrue);
      expect(result.usesTunnel, supported);
      expect(result.addressingType, supported ? 'DS-Lite' : 'DHCP');
      final requests = verify(() => mockUsp.get(captureAny()))
          .captured
          .cast<List<String>>()
          .expand((paths) => paths);
      expect(requests.contains(ActiveIpv4Connection.path), supported);
    });
  }

  group('WAN provider composition', () {
    const wanStatus = wan.WanStatusUIModel(
      isUp: true,
      ipAddress: '198.51.100.10',
      subnetMask: '255.255.255.0',
      addressingType: 'DHCP',
      mtu: 1500,
      gateway: '198.51.100.254',
    );
    late MockUspWanDataService wanService;
    late ProviderContainer container;

    setUp(() {
      wanService = MockUspWanDataService();
      container = ProviderContainer(overrides: [
        uspClientProvider.overrideWithValue(mockUsp),
        deviceCapabilitiesProvider.overrideWithValue(DeviceCapabilities.empty),
        uspWanDataServiceProvider.overrideWithValue(wanService),
      ]);
      addTearDown(container.dispose);
    });

    test('WAN status and gateway ping use the injected WAN reader', () async {
      when(() => wanService.fetch()).thenAnswer((_) async => wanStatus);
      fakeScope.pingResult = OperateResult(
        commandName: 'IPPing()',
        commandKey: 'k',
        status: 'Complete',
        outputArgs: const {},
      );
      final diagnostics = container.read(unifiedDiagnosticsServiceProvider)!
        ..attachScope(DiagnosticSession(fakeScope));

      final status = await diagnostics.checkWanStatus();
      final gateway = await diagnostics.pingGateway();

      expect(status.ipAddress, wanStatus.ipAddress);
      expect(status.isUp, isTrue);
      expect(gateway?.host, wanStatus.gateway);
      verify(() => wanService.fetch()).called(2);
      verifyZeroInteractions(mockUsp);
    });

    test('replacing the WAN provider fences the previous reader', () async {
      when(() => wanService.fetch()).thenAnswer((_) async => wanStatus);
      final previous = container.read(unifiedDiagnosticsServiceProvider)!;
      final replacement = MockUspWanDataService();
      when(() => replacement.fetch()).thenAnswer((_) async => wanStatus);

      container.updateOverrides([
        uspClientProvider.overrideWithValue(mockUsp),
        deviceCapabilitiesProvider.overrideWithValue(DeviceCapabilities.empty),
        uspWanDataServiceProvider.overrideWithValue(replacement),
      ]);
      final current = container.read(unifiedDiagnosticsServiceProvider)!;

      expect(current, isNot(same(previous)));
      await expectLater(
          previous.checkWanStatus(), throwsA(isA<ResourceNotFoundError>()));
      expect((await current.checkWanStatus()).ipAddress, wanStatus.ipAddress);
      verifyZeroInteractions(wanService);
      verify(() => replacement.fetch()).called(1);
      verifyZeroInteractions(mockUsp);
    });

    test('both callers preserve errors from the injected WAN reader', () async {
      const error = NotAuthenticatedError();
      when(() => wanService.fetch()).thenThrow(error);
      final diagnostics = container.read(unifiedDiagnosticsServiceProvider)!;

      await expectLater(diagnostics.checkWanStatus(), throwsA(same(error)));
      await expectLater(diagnostics.pingGateway(), throwsA(same(error)));
      verify(() => wanService.fetch()).called(2);
      verifyZeroInteractions(mockUsp);
    });
  });

  test(
      'capability loss fences an old service before a fallback connection read',
      () async {
    var supported = true;
    final pending = Completer<Map<String, dynamic>>();
    when(() => mockUsp.get(any())).thenAnswer((_) => pending.future);
    final container = ProviderContainer(overrides: [
      uspClientProvider.overrideWithValue(mockUsp),
      deviceCapabilitiesProvider.overrideWith((_) => supported
          ? DeviceCapabilities({DeviceCapability.autoIPoE})
          : DeviceCapabilities.empty),
    ]);
    addTearDown(container.dispose);
    final diagnostics = container.read(unifiedDiagnosticsServiceProvider)!;
    final gateway = diagnostics.pingGateway();

    supported = false;
    container.invalidate(deviceCapabilitiesProvider);
    container.read(unifiedDiagnosticsServiceProvider);
    pending.complete({});

    await expectLater(gateway, throwsA(isA<ResourceNotFoundError>()));
    await expectLater(
        diagnostics.checkWanStatus(), throwsA(isA<ResourceNotFoundError>()));
    await expectLater(
        diagnostics.pingGateway(), throwsA(isA<ResourceNotFoundError>()));
    verify(() => mockUsp.get([ActiveIpv4Connection.path])).called(1);
    verifyNoMoreInteractions(mockUsp);
  });

  group('checkWanStatus', () {
    test('parses WAN GET response into WanStatusUIModel', () async {
      when(() => mockUsp.get(any()))
          .thenAnswer((_) async => wanStatusResponse(ip: '198.51.100.10'));

      final result = await service.checkWanStatus();

      expect(result.status, 'Up');
      expect(result.ipAddress, '198.51.100.10');
      expect(result.subnetMask, '255.255.255.0');
      expect(result.addressingType, 'DHCP');
      expect(result.isUp, isTrue);
      expect(result.hasIp, isTrue);
    });

    test('marks status as not up when WAN is down', () async {
      when(() => mockUsp.get(any())).thenAnswer((_) async => wanStatusResponse(
            status: 'Down',
            ip: '',
          ));

      final result = await service.checkWanStatus();

      expect(result.isUp, isFalse);
      expect(result.hasIp, isFalse);
    });

    test('maps underlying GET errors to ServiceError', () async {
      when(() => mockUsp.get(any())).thenThrow('Get failed: Transport error');

      expect(service.checkWanStatus(), throwsA(isA<ServiceError>()));
    });
  });

  group('Scope contract', () {
    test('throws when no scope is attached', () async {
      final unsetService = UnifiedDiagnosticsService(mockUsp,
          fetchWan: UspWanDataService(mockUsp).fetch);
      expect(unsetService.ping('8.8.8.8'), throwsA(isA<StateError>()));
    });

    test('throws when scope has been released', () async {
      fakeScope.released = true;
      expect(service.ping('8.8.8.8'), throwsA(isA<StateError>()));
    });
  });

  group('ping', () {
    test('parses successful PingResult and forwards args to scope', () async {
      fakeScope.pingResult = OperateResult(
        commandName: 'IPPing()',
        commandKey: 'k1',
        status: 'Complete',
        outputArgs: const {
          'SuccessCount': '5',
          'FailureCount': '0',
          'AverageResponseTime': '15',
          'MinimumResponseTime': '10',
          'MaximumResponseTime': '20',
        },
      );

      final result = await service.ping('8.8.8.8', repeatCount: 5);

      expect(result.host, '8.8.8.8');
      expect(result.successCount, 5);
      expect(result.failureCount, 0);
      expect(result.avgResponseTime, 15);
      expect(result.minResponseTime, 10);
      expect(result.maxResponseTime, 20);
      expect(result.status, 'Complete');

      final call = fakeScope.calls.single;
      expect(call.command, 'Device.IP.Diagnostics.IPPing()');
      expect(call.args, {'Host': '8.8.8.8', 'NumberOfRepetitions': '5'});
    });

    test('rethrows when scope throws', () async {
      fakeScope.pingError = Exception('SSE timeout');
      expect(service.ping('8.8.8.8'), throwsException);
    });
  });

  group('pingGateway', () {
    for (final gateway in ['203.0.113.254', '']) {
      test(
          gateway.isEmpty
              ? 'unsupported device skips a missing WAN gateway without probing'
              : 'unsupported device uses the actual WAN gateway instead of guessing .1',
          () async {
        final requestedPaths = <String>[];
        when(() => mockUsp.get(any())).thenAnswer((invocation) async {
          final paths = invocation.positionalArguments.first as List<String>;
          requestedPaths.addAll(paths);
          if (paths.any((path) => path.startsWith('Device.Routing.'))) {
            return gateway.isEmpty
                ? InternetSettingsTestData.routing(hasDefaultRoute: false)
                : InternetSettingsTestData.routing(gateway: gateway);
          }
          if (paths.contains('Device.IP.Interface.*.Alias')) {
            return InternetSettingsTestData.interfaceAliases();
          }
          if (paths
              .contains('${InternetSettingsTestData.wanInterface}Enable')) {
            return {'${InternetSettingsTestData.wanInterface}Enable': true};
          }
          if (paths
              .contains('${InternetSettingsTestData.wanInterface}Status')) {
            return wanStatusResponse();
          }
          return <String, dynamic>{}; // No IPv6 addresses in this fixture.
        });
        fakeScope.pingResult = OperateResult(
          commandName: 'IPPing()',
          commandKey: 'k',
          status: 'Complete',
          outputArgs: const {
            'SuccessCount': '3',
            'FailureCount': '0',
            'AverageResponseTime': '5',
            'MinimumResponseTime': '5',
            'MaximumResponseTime': '5',
          },
        );

        final result = await service.pingGateway();

        expect(requestedPaths,
            contains('${InternetSettingsTestData.wanInterface}Status'));
        expect(
            requestedPaths,
            contains(
                'Device.Routing.Router.*.IPv4Forwarding.*.GatewayIPAddress'));
        expect(requestedPaths, isNot(contains(ActiveIpv4Connection.path)));
        if (gateway.isEmpty) {
          expect(result, isNull);
          expect(fakeScope.calls, isEmpty);
        } else {
          expect(result?.host, gateway);
          expect(fakeScope.calls.single.args['Host'], gateway);
        }
      });
    }

    test('uses the kernel next hop, not a guessed .1 gateway', () async {
      service = UnifiedDiagnosticsService(mockUsp,
          fetchWan: UspWanDataService(mockUsp, autoIPoESupported: true).fetch,
          autoIPoESupported: true)
        ..attachScope(DiagnosticSession(fakeScope));
      when(() => mockUsp.get(any())).thenAnswer((_) async => {
            ActiveIpv4Connection.path: jsonEncode({
              'apiVersion': 1,
              'available': true,
              'state': 'Up',
              'activeIPv4Route': true,
              'gateway': '203.0.113.254',
              'protocol': 'dhcp'
            })
          });
      fakeScope.pingResult = OperateResult(
        commandName: 'IPPing()',
        commandKey: 'k',
        status: 'Complete',
        outputArgs: const {
          'SuccessCount': '3',
          'FailureCount': '0',
          'AverageResponseTime': '5',
          'MinimumResponseTime': '5',
          'MaximumResponseTime': '5',
        },
      );

      final result = await service.pingGateway();

      expect(result?.host, '203.0.113.254'); // Actual next hop
      expect(fakeScope.calls.single.args['Host'], '203.0.113.254');
    });

    test('missing gateway is skipped without probing a made-up address',
        () async {
      service = UnifiedDiagnosticsService(mockUsp,
          fetchWan: UspWanDataService(mockUsp, autoIPoESupported: true).fetch,
          autoIPoESupported: true)
        ..attachScope(DiagnosticSession(fakeScope));
      when(() => mockUsp.get(any())).thenAnswer((_) async => {
            ActiveIpv4Connection.path: jsonEncode({
              'apiVersion': 1,
              'available': true,
              'state': 'Up',
              'activeIPv4Route': true,
              'gateway': '',
              'protocol': 'pppoe',
              'pointToPoint': true
            })
          });
      expect(await service.pingGateway(), isNull);
      expect(fakeScope.calls, isEmpty);
    });

    test('throws when WAN has no IP', () async {
      when(() => mockUsp.get(any()))
          .thenAnswer((_) async => wanStatusResponse(status: 'Down', ip: ''));

      expect(service.pingGateway(), throwsA(isA<Exception>()));
    });
  });

  group('pingDns / pingInternet', () {
    test('pingDns defaults to 8.8.8.8', () async {
      fakeScope.pingResult = OperateResult(
        commandName: 'IPPing()',
        commandKey: 'k',
        status: 'Complete',
        outputArgs: const {
          'SuccessCount': '3',
          'FailureCount': '0',
          'AverageResponseTime': '10',
          'MinimumResponseTime': '5',
          'MaximumResponseTime': '15',
        },
      );

      final result = await service.pingDns();

      expect(result.host, '8.8.8.8');
      expect(fakeScope.calls.single.args['Host'], '8.8.8.8');
    });

    test('pingInternet defaults to 1.1.1.1', () async {
      fakeScope.pingResult = OperateResult(
        commandName: 'IPPing()',
        commandKey: 'k',
        status: 'Complete',
        outputArgs: const {
          'SuccessCount': '3',
          'FailureCount': '0',
          'AverageResponseTime': '20',
          'MinimumResponseTime': '15',
          'MaximumResponseTime': '25',
        },
      );

      final result = await service.pingInternet();

      expect(result.host, '1.1.1.1');
      expect(fakeScope.calls.single.args['Host'], '1.1.1.1');
    });
  });

  group('getDnsClient', () {
    test('returns parsed DnsClient with two configured servers', () async {
      when(() => mockUsp.get(any()))
          .thenAnswer((_) async => dnsClientResponse());

      final dns = await service.getDnsClient();

      expect(dns.enabled, isTrue);
      expect(dns.serverCount, 2);
      expect(dns.servers.length, 2);
      expect(dns.servers.first.address, '8.8.8.8');
      expect(dns.servers.last.address, '1.1.1.1');
    });
  });

  group('nsLookup', () {
    test('parses NSLookup result and includes DNSServer arg when provided',
        () async {
      fakeScope.nsLookupResult = OperateResult(
        commandName: 'NSLookupDiagnostics()',
        commandKey: 'k',
        status: 'Complete',
        outputArgs: const {
          'Status': 'Success',
          'SuccessCount': '1',
          'Result.1.Status': 'Success',
          'Result.1.AnswerType': 'A',
          'Result.1.HostNameReturned': 'example.com',
          'Result.1.IPAddresses': '93.184.216.34',
          'Result.1.DNSServerIP': '8.8.8.8',
          'Result.1.ResponseTime': '12',
        },
      );

      final result =
          await service.nsLookup('example.com', dnsServer: '8.8.8.8');

      expect(result.hostName, 'example.com');
      expect(result.successCount, 1);
      expect(result.answers.single.ipAddresses, ['93.184.216.34']);

      final args = fakeScope.calls.single.args;
      expect(args['HostName'], 'example.com');
      expect(args['DNSServer'], '8.8.8.8');
    });

    test('omits DNSServer when not provided', () async {
      fakeScope.nsLookupResult = OperateResult(
        commandName: 'NSLookupDiagnostics()',
        commandKey: 'k',
        status: 'Complete',
        outputArgs: const {'Status': 'Success', 'SuccessCount': '0'},
      );

      await service.nsLookup('example.com');

      expect(fakeScope.calls.single.args.containsKey('DNSServer'), isFalse);
    });

    test('omits DNSServer when empty string passed', () async {
      fakeScope.nsLookupResult = OperateResult(
        commandName: 'NSLookupDiagnostics()',
        commandKey: 'k',
        status: 'Complete',
        outputArgs: const {'Status': 'Success', 'SuccessCount': '0'},
      );

      await service.nsLookup('example.com', dnsServer: '');

      expect(fakeScope.calls.single.args.containsKey('DNSServer'), isFalse);
    });

    test('rethrows when scope throws', () async {
      fakeScope.nsLookupError = Exception('boom');
      expect(service.nsLookup('host'), throwsException);
    });
  });

  group('traceroute', () {
    test('uses scope.traceRoute and parses hops', () async {
      fakeScope.traceRouteResult = OperateResult(
        commandName: 'TraceRoute()',
        commandKey: 'k',
        status: 'Complete',
        outputArgs: const {
          'RouteHops.1.Host': 'gw',
          'RouteHops.1.HostAddress': '192.168.1.1',
          'RouteHops.1.RTTimes': '1,2,3',
          'RouteHops.2.Host': 'isp',
          'RouteHops.2.HostAddress': '10.0.0.1',
          'RouteHops.2.RTTimes': '10,20,15',
        },
      );

      final result = await service.traceroute(host: '8.8.8.8', maxHops: 20);

      expect(result.host, '8.8.8.8');
      expect(result.hops.length, 2);
      expect(result.hops.first.hopNumber, 1);

      // What the service hands the scope. The Operate inputs on the wire,
      // including NumberOfTries / Timeout, are pinned in
      // network_diagnostics_executor_test.dart; FakeScope does not add them.
      final call = fakeScope.calls.single;
      expect(call.command, 'Device.IP.Diagnostics.TraceRoute()');
      expect(call.args, {'Host': '8.8.8.8', 'MaxHopCount': '20'});
    });
  });

  group('checkWifiRadios', () {
    test('a radio row with every value blank is no radio', () async {
      when(() => mockUsp.get(any())).thenAnswer((_) async => {
            ...wifiRadiosResponse(),
            ...blankRow(wifiRadiosResponse(), 'Device.WiFi.Radio.', 1, 9),
          });

      expect(await service.checkWifiRadios(), hasLength(2));
    });

    test('returns list of WiFiRadioUIModel with band/channel fields', () async {
      when(() => mockUsp.get(any()))
          .thenAnswer((_) async => wifiRadiosResponse());

      final radios = await service.checkWifiRadios();

      expect(radios.length, 2);
      expect(radios[0].band, '2.4GHz');
      expect(radios[0].is2_4GHz, isTrue);
      expect(radios[1].band, '5GHz');
      expect(radios[1].is5GHz, isTrue);
      expect(radios[1].is6GHz, isFalse);
    });

    test('carries the channel in use and the configured one apart', () async {
      when(() => mockUsp.get(any()))
          .thenAnswer((_) async => swappedRadiosResponse());

      final radio = (await service.checkWifiRadios())[1];

      expect(radio.channel, 40);
      expect(radio.channelInUse, 36);
    });
  });

  group('checkConnectedDevices', () {
    test('a host row with every value blank is no device', () async {
      final real = connectedDeviceFields(1,
          mac: '00:11:22:33:44:55', hostName: 'Mac', active: true);
      when(() => mockUsp.get(any())).thenAnswer((_) async =>
          {...real, ...blankRow(real, 'Device.Hosts.Host.', 1, 9)});

      expect((await service.checkConnectedDevices()).totalDevices, 1);
    });

    test('returns counts and high-bandwidth devices', () async {
      final response = <String, dynamic>{
        ...connectedDeviceFields(1,
            mac: '00:11:22:33:44:55',
            hostName: 'Mac',
            linksysFriendly: 'Austin MacBook',
            active: true,
            // 60 Mbps downlink → high bandwidth
            downlink: 60000000,
            signal: -50),
        ...connectedDeviceFields(2,
            mac: '66:77:88:99:AA:BB',
            hostName: '',
            active: true,
            // 11 Mbps uplink → high bandwidth (uplink threshold > 10 Mbps)
            uplink: 11000000,
            signal: -55),
        ...connectedDeviceFields(3,
            mac: 'CC:DD:EE:FF:00:11',
            hostName: 'Phone',
            active: false,
            downlink: 1000000),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final result = await service.checkConnectedDevices();

      expect(result.totalDevices, 3);
      expect(result.activeDevices, 2);
      // The firmware's name before the host name (#2104), and 66:77... (no
      // name at all) falls back to its MAC.
      expect(result.highBandwidthDevices,
          containsAll(['Austin MacBook', '66:77:88:99:AA:BB']));
      expect(result.highBandwidthDevices.length, 2);
      expect(result.hasHighBandwidthDevices, isTrue);
      expect(result.hasManyDevices, isFalse);
    });

    test('hasHighBandwidthDevices is false when none qualify', () async {
      final response = <String, dynamic>{
        ...connectedDeviceFields(1,
            mac: '00:11:22:33:44:55',
            hostName: 'Phone',
            active: true,
            downlink: 1000),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final result = await service.checkConnectedDevices();

      expect(result.highBandwidthDevices, isEmpty);
      expect(result.hasHighBandwidthDevices, isFalse);
    });
  });

  group('getDeviceScores', () {
    test('returns wireless/wired classification per active device', () async {
      final response = <String, dynamic>{
        ...connectedDeviceFields(1,
            mac: 'AA:BB:CC:00:00:01',
            hostName: 'Laptop',
            active: true,
            interfaceType: 'WiFi',
            signal: -55,
            downlink: 80000),
        ...connectedDeviceFields(2,
            mac: 'AA:BB:CC:00:00:02',
            hostName: '',
            linksysFriendly: 'Desk-PC',
            active: true,
            interfaceType: 'Ethernet',
            downlink: 1000000),
        ...connectedDeviceFields(3,
            mac: 'AA:BB:CC:00:00:03', hostName: 'Idle', active: false),
        // The bench phone of #2104: the firmware names it, its DHCP host name
        // differs.
        ...connectedDeviceFields(4,
            mac: 'AA:BB:CC:00:00:04',
            hostName: 'jia-hao-de-S24',
            linksysFriendly: 'Android_EC361BSM',
            active: true,
            signal: -45),
        // Only the unprefixed 1.0 leaf: FL-WRT 2.0 does not fill it, so it is
        // not a name (#1693).
        ...connectedDeviceFields(5,
            mac: 'AA:BB:CC:00:00:05',
            hostName: '',
            friendly: 'Old-1.0-Name',
            active: true,
            signal: -60),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final scores = await service.getDeviceScores();

      expect(scores.length, 4);
      final laptop =
          scores.firstWhere((s) => s.macAddress == 'AA:BB:CC:00:00:01');
      expect(laptop.isWireless, isTrue);
      expect(laptop.name, 'Laptop');

      final pc = scores.firstWhere((s) => s.macAddress == 'AA:BB:CC:00:00:02');
      expect(pc.isWireless, isFalse);
      expect(pc.name, 'Desk-PC'); // hostName empty → X_LINKSYS_FriendlyName

      final phone =
          scores.firstWhere((s) => s.macAddress == 'AA:BB:CC:00:00:04');
      expect(phone.name, 'Android_EC361BSM',
          reason: 'the name Devices shows, before the DHCP host name (#2104)');

      final legacy =
          scores.firstWhere((s) => s.macAddress == 'AA:BB:CC:00:00:05');
      expect(legacy.name, 'AA:BB:CC:00:00:05',
          reason: 'the unprefixed FriendlyName takes no part in the order');
    });

    test('getDeviceScore looks up by MAC address', () async {
      final response = <String, dynamic>{
        ...connectedDeviceFields(1,
            mac: 'AA:BB:CC:00:00:01',
            hostName: 'L1',
            active: true,
            signal: -50,
            downlink: 100000),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final found = await service.getDeviceScore('AA:BB:CC:00:00:01');
      expect(found?.name, 'L1');

      final missing = await service.getDeviceScore('99:99:99:99:99:99');
      expect(missing, isNull);
    });
  });

  group('checkDhcpPool', () {
    test('a lease row with every value blank is no lease', () async {
      final real = dhcpClientFields(1, active: true);
      const lan = LocalNetworkTestData.lanPool;
      when(() => mockUsp.get(any())).thenAnswer((_) async => {
            ...lanResponse(),
            ...real,
            ...blankRow(real, '${lan}Client.', 11, 19),
          });

      final pool = await service.checkDhcpPool();
      expect(pool.totalLeases, 1);
      expect(pool.usedLeases, 1);
    });

    test(
        'computes capacity from MinAddress/MaxAddress and counts active leases',
        () async {
      final response = <String, dynamic>{
        ...lanResponse(min: '192.168.1.100', max: '192.168.1.200'),
        ...dhcpClientFields(1, active: true),
        ...dhcpClientFields(2, active: true),
        ...dhcpClientFields(3, active: false),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async {
        // Both LAN + DHCP responses come from get(); merge enables both fetches.
        return response;
      });

      final pool = await service.checkDhcpPool();

      expect(pool.enabled, isTrue);
      expect(pool.capacity, 101); // 200 - 100 + 1
      expect(pool.usedLeases, 2);
      expect(pool.totalLeases, 3);
      expect(pool.usageRatio, closeTo(2 / 101, 1e-6));
      expect(pool.isExhausted, isFalse);
      expect(pool.isNearCapacity, isFalse);
      expect(pool.capacityUnknown, isFalse);
    });

    test('treats malformed Min/Max as unknown capacity', () async {
      final response = <String, dynamic>{
        ...lanResponse(min: 'not-an-ip', max: '192.168.1.200'),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final pool = await service.checkDhcpPool();

      expect(pool.capacity, 0);
      expect(pool.capacityUnknown, isTrue);
      expect(pool.usageRatio, 0);
      expect(pool.isExhausted, isFalse);
    });

    test('treats inverted ranges (max < min) as unknown capacity', () async {
      final response = <String, dynamic>{
        ...lanResponse(min: '192.168.1.200', max: '192.168.1.100'),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final pool = await service.checkDhcpPool();

      expect(pool.capacity, 0);
      expect(pool.capacityUnknown, isTrue);
    });

    test('rejects octets outside 0-255 range', () async {
      final response = <String, dynamic>{
        ...lanResponse(min: '192.168.1.100', max: '192.168.1.999'),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final pool = await service.checkDhcpPool();
      expect(pool.capacity, 0);
    });

    test('reports exhausted pool when used >= capacity', () async {
      final leases = <String, dynamic>{};
      // Capacity = 192.168.1.100 → 192.168.1.101 → size 2. Use 2 active.
      for (int i = 1; i <= 2; i++) {
        leases.addAll(dhcpClientFields(i, active: true));
      }
      final response = <String, dynamic>{
        ...lanResponse(min: '192.168.1.100', max: '192.168.1.101'),
        ...leases,
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final pool = await service.checkDhcpPool();
      expect(pool.capacity, 2);
      expect(pool.usedLeases, 2);
      expect(pool.isExhausted, isTrue);
      expect(pool.isNearCapacity, isTrue);
    });
  });

  group('analyzeWifiCoverage', () {
    test('flags weak signal devices and computes average', () async {
      final response = <String, dynamic>{
        ...wifiRadiosResponse(),
        ...connectedDeviceFields(1,
            mac: 'AA:00:00:00:00:01',
            hostName: 'Strong',
            active: true,
            signal: -50),
        ...connectedDeviceFields(2,
            mac: 'AA:00:00:00:00:02',
            hostName: 'Weak',
            active: true,
            signal: -75),
        ...connectedDeviceFields(
          3,
          mac: 'AA:00:00:00:00:03',
          hostName: 'Wired',
          active: true,
          interfaceType: 'Ethernet',
          // No signalStrength → not wireless
        ),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final coverage = await service.analyzeWifiCoverage();

      expect(coverage.totalWirelessDevices, 2);
      expect(coverage.weakSignalDevices.length, 1);
      expect(coverage.weakSignalDevices.first.name, 'Weak');
      expect(coverage.weakSignalDevices.first.rssiDbm, -75);
      expect(coverage.averageSignalStrength, (-50 + -75) ~/ 2);
      expect(coverage.radios.length, 2);
      expect(coverage.hasWeakSignalDevices, isTrue);
      expect(coverage.hasCoverageIssues, isTrue);
    });

    test('returns 0 average when no wireless devices', () async {
      when(() => mockUsp.get(any()))
          .thenAnswer((_) async => wifiRadiosResponse());

      final coverage = await service.analyzeWifiCoverage();
      expect(coverage.totalWirelessDevices, 0);
      expect(coverage.averageSignalStrength, 0);
      expect(coverage.hasWeakSignalDevices, isFalse);
    });

    test('carries the channel in use and the configured one apart', () async {
      when(() => mockUsp.get(any()))
          .thenAnswer((_) async => swappedRadiosResponse());

      final radio = (await service.analyzeWifiCoverage()).radios[1];

      expect(radio.channel, 40);
      expect(radio.channelInUse, 36);
    });
  });

  group('analyzeWifiSignalPerRadio', () {
    test('joins APs/SSIDs/Radios and aggregates RSSI per radio', () async {
      final response = <String, dynamic>{
        ...wifiRadiosResponse(),
        // AP.1 → SSID.1 → Radio.1 (2.4GHz)
        // AP.2 → SSID.2 → Radio.2 (5GHz)
        ...wifiAccessPointFields(1, 'Device.WiFi.SSID.1.'),
        ...wifiAccessPointFields(2, 'Device.WiFi.SSID.2.'),
        ...wifiSsidFields(1, 'Device.WiFi.Radio.1.'),
        ...wifiSsidFields(2, 'Device.WiFi.Radio.2.'),
        // Two clients on AP.1, one on AP.2
        ...wifiClientFields(1, 1, signalStrength: -50, active: true),
        ...wifiClientFields(1, 2, signalStrength: -70, active: true),
        ...wifiClientFields(2, 1, signalStrength: -45, active: true),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final result = await service.analyzeWifiSignalPerRadio();

      expect(result.radios.length, 2);
      final r1 = result.radios
          .firstWhere((r) => r.instancePath == 'Device.WiFi.Radio.1.');
      expect(r1.clientCount, 2);
      expect(r1.averageRssi, (-50 + -70) ~/ 2);
      expect(r1.minRssi, -70);

      final r2 = result.radios
          .firstWhere((r) => r.instancePath == 'Device.WiFi.Radio.2.');
      expect(r2.clientCount, 1);
      expect(r2.averageRssi, -45);
    });

    test('carries the channel in use and the configured one apart', () async {
      final response = <String, dynamic>{
        ...swappedRadiosResponse(),
        ...wifiAccessPointFields(2, 'Device.WiFi.SSID.2.'),
        ...wifiSsidFields(2, 'Device.WiFi.Radio.2.'),
        ...wifiClientFields(2, 1, signalStrength: -45, active: true),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final r2 = (await service.analyzeWifiSignalPerRadio())
          .radios
          .firstWhere((r) => r.instancePath == 'Device.WiFi.Radio.2.');

      expect(r2.channel, 40);
      expect(r2.channelInUse, 36);
    });

    test('routes clients to unknown bucket when AP→SSID→Radio cannot resolve',
        () async {
      final response = <String, dynamic>{
        ...wifiRadiosResponse(),
        // AP.1 has broken SSIDReference (points to non-existent SSID)
        ...wifiAccessPointFields(1, 'Device.WiFi.SSID.99.'),
        // No SSID entries — join fails entirely
        ...wifiClientFields(1, 1, signalStrength: -60, active: true),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final result = await service.analyzeWifiSignalPerRadio();

      // Two configured radios with 0 clients + unknown bucket appended
      final unknown = result.radios.firstWhere((r) => r.instancePath == '');
      expect(unknown.clientCount, 1);
      expect(unknown.averageRssi, -60);
      expect(unknown.isResolved, isFalse);
      expect(unknown.channelInUse, isNull);
    });

    test('skips inactive clients', () async {
      final response = <String, dynamic>{
        ...wifiRadiosResponse(),
        ...wifiAccessPointFields(1, 'Device.WiFi.SSID.1.'),
        ...wifiSsidFields(1, 'Device.WiFi.Radio.1.'),
        ...wifiClientFields(1, 1, signalStrength: -55, active: false),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final result = await service.analyzeWifiSignalPerRadio();

      // Inactive client must not appear anywhere — all radios have 0 clients,
      // and there should be no unknown bucket added.
      expect(result.radios.every((r) => r.clientCount == 0), isTrue);
    });

    test('handles AP with empty SSIDReference and SSID with empty LowerLayers',
        () async {
      final response = <String, dynamic>{
        ...wifiRadiosResponse(),
        ...wifiAccessPointFields(1, ''),
        ...wifiAccessPointFields(2, 'Device.WiFi.SSID.2.'),
        ...wifiSsidFields(2, ''), // empty LowerLayers
        ...wifiClientFields(1, 1, signalStrength: -50, active: true),
        ...wifiClientFields(2, 1, signalStrength: -55, active: true),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final result = await service.analyzeWifiSignalPerRadio();

      // Both clients should land in "unknown" because joins are broken.
      final unknown = result.radios.firstWhere((r) => r.instancePath == '');
      expect(unknown.clientCount, 2);
    });
  });

  // ────────────────────────────────────────────────────────────────────────
  // Mesh / Backhaul fixtures
  // ────────────────────────────────────────────────────────────────────────

  /// One node's raw `DataElements.Network.Device.{idx}.` paths — the codegen
  /// parser's actual input.
  ///
  /// This is the file's only fixture that has to agree with the **schema**
  /// rather than with an app model, which is why #1555 is visible here at all.
  /// It deliberately writes no `BackhaulMediaType`, `BackhaulPHYRate`,
  /// `BackhaulALID`, `BackhaulMACAddress` or
  /// `MultiAPDevice.AssocIEEE1905DeviceRef`: FL-WRT 2.0's prplMesh defines none
  /// of them, so a fixture that supplies them describes a router that does not
  /// exist and can never reproduce what the field reports.
  ///
  /// [linkType] is the single field that makes a node an agent. Empty (or
  /// `'None'`) means "no backhaul of my own" — the controller — which is exactly
  /// what `hasMeshBackhaulLink` reads in production.
  ///
  /// [rateMbps] feeds `LastData{Up,Down}linkRate` in kbps. It used to be
  /// `phyRate` and to feed `BackhaulPHYRate` as well; grading reads only the
  /// downlink rate, so dropping the PHY path changed no verdict.
  Map<String, dynamic> meshNodeFields(
    int idx, {
    required String id,
    required String linkType,
    required int rateMbps,
    required int signalStrength,
    String operationMode = 'Agent',
    String manufacturerModel = 'Linksys M60TB',
    String? backhaulDeviceId,
  }) {
    final p = 'Device.WiFi.DataElements.Network.Device.$idx.';
    // Mirrors firmware: a node with no upstream link reports the whole Backhaul
    // group empty, not just LinkType.
    final hasBackhaul = linkType.isNotEmpty && linkType != 'None';
    return <String, dynamic>{
      '${p}ID': id,
      '${p}ManufacturerModel': manufacturerModel,
      '${p}Manufacturer': 'Linksys',
      '${p}SerialNumber': 'SN-$idx',
      '${p}SoftwareVersion': '1.0.16',
      // Use a recent timestamp to avoid stale detection (within 5 minutes)
      '${p}MultiAPDevice.LastContactTime':
          DateTime.now().toUtc().toIso8601String(),
      '${p}MultiAPDevice.EasyMeshAgentOperationMode': operationMode,
      '${p}MultiAPDevice.Backhaul.BackhaulDeviceID':
          backhaulDeviceId ?? (hasBackhaul ? 'parent-$idx' : ''),
      '${p}MultiAPDevice.Backhaul.BackhaulMACAddress':
          hasBackhaul ? 'BB:CC:DD:EE:FF:0$idx' : '',
      '${p}MultiAPDevice.Backhaul.LinkType': linkType,
      '${p}MultiAPDevice.Backhaul.MACAddress':
          hasBackhaul ? 'CC:DD:EE:FF:00:0$idx' : '',
      '${p}MultiAPDevice.Backhaul.Stats.PacketsSent': '1000',
      '${p}MultiAPDevice.Backhaul.Stats.PacketsReceived': '1100',
      '${p}MultiAPDevice.Backhaul.Stats.ErrorsSent': '0',
      '${p}MultiAPDevice.Backhaul.Stats.ErrorsReceived': '0',
      '${p}MultiAPDevice.Backhaul.Stats.TimeStamp': '2026-05-21T00:00:00Z',
      // rateMbps is in Mbps, but LastDataUplinkRate/DownlinkRate are in kbps
      '${p}MultiAPDevice.Backhaul.Stats.LastDataUplinkRate':
          (rateMbps * 1000).toString(),
      '${p}MultiAPDevice.Backhaul.Stats.LastDataDownlinkRate':
          (rateMbps * 1000).toString(),
      // signalStrength param is RSSI (dBm), convert to RCPI for firmware format
      '${p}MultiAPDevice.Backhaul.Stats.SignalStrength':
          rssiToRcpi(signalStrength).toString(),
    };
  }

  group('checkMeshBackhaul', () {
    test('a node row with every value blank is no node', () async {
      // A single router plus a blank row is still a single router: no mesh to
      // inspect. Counted as a node, the blank row passes the two-node check,
      // and, with no backhaul of its own, can take the controller's place.
      final controller = meshNodeFields(1,
          id: 'controller',
          linkType: 'Ethernet',
          rateMbps: 1000,
          signalStrength: 0,
          operationMode: 'Controller');
      when(() => mockUsp.get(any())).thenAnswer((_) async => {
            ...controller,
            ...blankRow(
                controller, 'Device.WiFi.DataElements.Network.Device.', 1, 9),
          });

      expect(await service.checkMeshBackhaul(), isEmpty);
    });

    test('returns empty list for single-router (no mesh) deployment', () async {
      // Single node — backhaul concept doesn't apply.
      final response = <String, dynamic>{
        ...meshNodeFields(1,
            id: 'controller',
            linkType: '',
            rateMbps: 0,
            signalStrength: 0,
            operationMode: 'Controller'),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final result = await service.checkMeshBackhaul();

      expect(result, isEmpty);
    });

    test('returns empty list when no nodes report any data', () async {
      // All zeros / empty trigger codegen "drop empty row" filter.
      when(() => mockUsp.get(any())).thenAnswer((_) async => <String, dynamic>{
            // No mesh keys at all.
          });

      final result = await service.checkMeshBackhaul();
      expect(result, isEmpty);
    });

    test('classifies wired (Ethernet) backhaul as healthy regardless of RSSI',
        () async {
      final response = <String, dynamic>{
        ...meshNodeFields(1,
            id: 'controller',
            linkType: '',
            rateMbps: 0,
            signalStrength: 0,
            operationMode: 'Controller'),
        ...meshNodeFields(2,
            id: 'agent-A',
            linkType: 'Ethernet',
            rateMbps: 1000,
            signalStrength: 0), // wired — RSSI not meaningful
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final result = await service.checkMeshBackhaul();

      expect(result, hasLength(1));
      final node = result.single;
      expect(node.nodeId, 'agent-A');
      expect(node.severity, MeshBackhaulSeverity.healthy);
      expect(node.linkType, 'Ethernet');
    });

    test('the wired test is case-insensitive, and keeps firmware spelling',
        () async {
      // Since #1555 the four medium tests in the app share one predicate
      // (`isMeshBackhaulEthernet`), which case-folds. The RSSI below is what makes
      // this row worth having: a wired link is healthy whatever it reads, but a
      // node misread as wireless is graded on it — and −85 dBm grades **poor**. So
      // a build spelling the value `ethernet` would report a failing extender on a
      // healthy cable, and recommend moving it.
      //
      // Only the classification folds case: the record keeps what firmware sent,
      // because that string is what the tile prints.
      when(() => mockUsp.get(any())).thenAnswer((_) async => <String, dynamic>{
            ...meshNodeFields(1,
                id: 'controller',
                linkType: '',
                rateMbps: 0,
                signalStrength: 0,
                operationMode: 'Controller'),
            ...meshNodeFields(2,
                id: 'agent-A',
                linkType: 'ethernet',
                rateMbps: 1000,
                signalStrength: -85),
          });

      final node = (await service.checkMeshBackhaul()).single;
      expect(node.severity, MeshBackhaulSeverity.healthy);
      expect(node.linkType, 'ethernet');
    });

    test('classifies low-PHY wireless backhaul as poor', () async {
      final response = <String, dynamic>{
        ...meshNodeFields(1,
            id: 'controller',
            linkType: '',
            rateMbps: 0,
            signalStrength: 0,
            operationMode: 'Controller'),
        ...meshNodeFields(2,
            id: 'agent-A',
            linkType: 'Wi-Fi',
            rateMbps: 50,
            signalStrength: -80), // poor RSSI
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final result = await service.checkMeshBackhaul();
      expect(result.single.severity, MeshBackhaulSeverity.poor);
    });

    test('classifies marginal wireless backhaul as weak', () async {
      final response = <String, dynamic>{
        ...meshNodeFields(1,
            id: 'controller',
            linkType: '',
            rateMbps: 0,
            signalStrength: 0,
            operationMode: 'Controller'),
        ...meshNodeFields(2,
            id: 'agent-A',
            linkType: 'Wi-Fi',
            rateMbps: 200,
            signalStrength: -70), // marginal RSSI
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final result = await service.checkMeshBackhaul();
      expect(result.single.severity, MeshBackhaulSeverity.weak);
    });

    test('classifies strong wireless backhaul as healthy', () async {
      final response = <String, dynamic>{
        ...meshNodeFields(1,
            id: 'controller',
            linkType: '',
            rateMbps: 0,
            signalStrength: 0,
            operationMode: 'Controller'),
        ...meshNodeFields(2,
            id: 'agent-A',
            linkType: 'Wi-Fi',
            rateMbps: 900,
            signalStrength: -55), // good RSSI
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final result = await service.checkMeshBackhaul();
      expect(result.single.severity, MeshBackhaulSeverity.healthy);
    });

    test('excludes the controller node from results', () async {
      final response = <String, dynamic>{
        ...meshNodeFields(1,
            id: 'controller',
            linkType: '',
            rateMbps: 0,
            signalStrength: 0,
            operationMode: 'Controller'),
        ...meshNodeFields(2,
            id: 'agent-A',
            linkType: 'Wi-Fi',
            rateMbps: 800,
            signalStrength: -50), // excellent RSSI
        ...meshNodeFields(3,
            id: 'agent-B',
            linkType: 'Ethernet',
            rateMbps: 1000,
            signalStrength: 0),
      };
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final result = await service.checkMeshBackhaul();
      expect(result.map((n) => n.nodeId), ['agent-A', 'agent-B']);
      expect(result.every((n) => !n.isController), isTrue);
    });

    // -----------------------------------------------------------------------
    // #1688 review — ControllerID decides "controller" when it can
    // -----------------------------------------------------------------------
    //
    // An agent that has just joined has no LinkType and no parent yet, which
    // by backhaul alone also describes the controller. The topology keeps it
    // an extender by ControllerID; diagnostics must too, or it skips that
    // agent's backhaul as "the router" — the one link most worth checking.

    test('with ControllerID an agent with no backhaul yet is still checked',
        () async {
      // MAC-shaped IDs, unlike the cases above: ControllerID is compared as a
      // MAC, and a non-MAC ID would only match by how its hex letters happen
      // to normalize.
      const controller = 'AA:BB:CC:DD:EE:01';
      const joiningAgent = 'AA:BB:CC:DD:EE:02';
      when(() => mockUsp.get(any())).thenAnswer((inv) async {
        final paths = inv.positionalArguments[0] as List<String>;
        if (paths.any((p) => p.endsWith('Network.ControllerID'))) {
          return {'Device.WiFi.DataElements.Network.ControllerID': controller};
        }
        return <String, dynamic>{
          ...meshNodeFields(1,
              id: controller,
              linkType: 'None',
              rateMbps: 0,
              signalStrength: 0,
              operationMode: 'Controller'),
          ...meshNodeFields(2,
              id: joiningAgent, linkType: '', rateMbps: 0, signalStrength: 0),
        };
      });

      final result = await service.checkMeshBackhaul();

      expect(result.map((n) => n.nodeId), [joiningAgent]);
      expect(result.single.isController, isFalse);
    });

    // -----------------------------------------------------------------------
    // #1555 — which field decides "controller"
    // -----------------------------------------------------------------------
    //
    // The old answer was `BackhaulMediaType`/`BackhaulALID`/`BackhaulPHYRate`,
    // none of which prplMesh defines. These three cases are the same table
    // `mesh_backhaul_link_test.dart` asserts against `hasMeshBackhaulLink`
    // directly, pumped through the real service so the two cannot drift: the
    // topology builder and diagnostics calling different nodes "the controller"
    // is how one node became an extender on one screen and the gateway on the
    // other.

    test('LinkType None with no parent is the controller, not an agent',
        () async {
      when(() => mockUsp.get(any())).thenAnswer((_) async => <String, dynamic>{
            ...meshNodeFields(1,
                id: 'controller',
                linkType: 'None',
                rateMbps: 0,
                signalStrength: 0,
                operationMode: 'Controller',
                backhaulDeviceId: ''),
            ...meshNodeFields(2,
                id: 'agent-A',
                linkType: 'Wi-Fi',
                rateMbps: 800,
                signalStrength: -50),
          });

      final result = await service.checkMeshBackhaul();
      expect(
        result.map((n) => n.nodeId),
        ['agent-A'],
        reason: 'firmware spells "I have no backhaul" as LinkType=None, and a '
            'literal match on it is what keeps the controller out of the '
            'results',
      );
    });

    test(
        'a non-empty BackhaulDeviceID makes a node an agent even with no '
        'LinkType', () async {
      when(() => mockUsp.get(any())).thenAnswer((_) async => <String, dynamic>{
            ...meshNodeFields(1,
                id: 'controller',
                linkType: '',
                rateMbps: 0,
                signalStrength: 0,
                operationMode: 'Controller'),
            // The medium is unreported but the parent is not: positive evidence
            // of an uplink outranks a missing medium string.
            ...meshNodeFields(2,
                id: 'agent-A',
                linkType: '',
                rateMbps: 800,
                signalStrength: -50,
                backhaulDeviceId: 'controller'),
          });

      final result = await service.checkMeshBackhaul();
      expect(result.map((n) => n.nodeId), ['agent-A']);
      expect(result.single.linkType, isNull,
          reason: 'the link is real but its medium is not reported, and the '
              'record must not name one: an earlier revision defaulted this to '
              '"Wi-Fi", which both diagnostics surfaces then printed as fact for '
              'a node whose medium firmware never sent. Null is what lets the '
              'views render `unknown`');
      expect(result.single.parentLabel, isNotNull,
          reason:
              'the parent it was identified by must also resolve to a label');
    });

    test('two nodes reporting neither LinkType nor a parent yield no agents',
        () async {
      when(() => mockUsp.get(any())).thenAnswer((_) async => <String, dynamic>{
            ...meshNodeFields(1,
                id: 'node-1',
                linkType: '',
                rateMbps: 0,
                signalStrength: 0,
                operationMode: 'Controller'),
            ...meshNodeFields(2,
                id: 'node-2',
                linkType: '',
                rateMbps: 0,
                signalStrength: 0,
                operationMode: 'Controller'),
          });

      final result = await service.checkMeshBackhaul();
      expect(
        result,
        isEmpty,
        reason: 'absent evidence is not evidence of a backhaul — grading a '
            'node whose uplink was never reported invents a verdict',
      );
    });

    test('blank string fields read as absent, not as blank values (#1555)',
        () async {
      // A DataElements string leaf that was never set arrives as `""`, not as a
      // missing key, so the two places this service reads one need the same
      // guard `MeshTopologyBuilder` uses on the very same field — `nonEmpty`,
      // shared, because a `parentNodeId` of `''` here and null there is the two
      // graders disagreeing about whether the node has a parent.
      when(() => mockUsp.get(any())).thenAnswer((_) async => <String, dynamic>{
            ...meshNodeFields(1,
                id: 'controller',
                linkType: '',
                rateMbps: 0,
                signalStrength: 0,
                operationMode: 'Controller'),
            ...meshNodeFields(2,
                id: 'agent-A',
                linkType: 'Wi-Fi',
                rateMbps: 800,
                signalStrength: -50,
                backhaulDeviceId: '   ',
                manufacturerModel: '  '),
          });

      final result = await service.checkMeshBackhaul();

      expect(result, hasLength(1));
      expect(result.single.parentNodeId, isNull,
          reason: 'a blank parent is no parent — a `""` here becomes a parent '
              'lookup that can never resolve');
      expect(result.single.parentLabel, isNull);
      expect(result.single.label, 'agent-A',
          reason: 'a blank model must fall through to the node ID, not become '
              'a whitespace label');
    });

    test('a response carrying none of the four removed paths still parses',
        () async {
      // The regression #1555 is: pre-fix, `DataElementsNetwork.fetch` declared
      // BackhaulALID / BackhaulMACAddress / BackhaulMediaType / BackhaulPHYRate
      // required, so a FL-WRT 2.0 response threw `9998` before a single record
      // was built and every mesh surface read as "not a mesh". The fixture above
      // writes none of the four, so this asserts the parse itself.
      final response = <String, dynamic>{
        ...meshNodeFields(1,
            id: 'controller',
            linkType: 'None',
            rateMbps: 0,
            signalStrength: 0,
            operationMode: 'Controller'),
        ...meshNodeFields(2,
            id: 'agent-A',
            linkType: 'Wi-Fi',
            rateMbps: 800,
            signalStrength: -50),
      };
      expect(
        response.keys.where((k) =>
            k.endsWith('.BackhaulALID') ||
            k.endsWith('.Device.1.BackhaulMACAddress') ||
            k.endsWith('.Device.2.BackhaulMACAddress') ||
            k.endsWith('.BackhaulMediaType') ||
            k.endsWith('.BackhaulPHYRate')),
        isEmpty,
        reason: 'the fixture must not resupply the paths prplMesh deleted, or '
            'this test passes for a router nobody ships',
      );
      when(() => mockUsp.get(any())).thenAnswer((_) async => response);

      final result = await service.checkMeshBackhaul();
      expect(result, hasLength(1),
          reason: 'the agent must survive the parse — a required-field throw '
              'here is the whole bug');
      expect(result.single.label, 'Linksys M60TB',
          reason: 'and the row must be populated, not merely present');
    });
  });

  group('checkIntermittent', () {
    test('aggregates 5 ping samples into latency/jitter/loss metrics',
        () async {
      // Stable latencies: 10,12,14,16,18 → avg 14, jitter 2
      service.attachScope(
          DiagnosticSession(_SequentialPingScope(const [10, 12, 14, 16, 18])));

      when(() => mockUsp.get(any()))
          .thenAnswer((_) async => systemInfoResponse(uptime: 86400));

      final result = await service.checkIntermittent();

      expect(result.uptimeSeconds, 86400);
      expect(result.pingSuccessRate, 1.0);
      expect(result.averageLatencyMs, 14);
      expect(result.jitterMs, 2);
      expect(result.hasHighJitter, isFalse);
      expect(result.hasPacketLoss, isFalse);
      expect(result.recentReboot, isFalse);
      expect(result.hasIssues, isFalse);
      // unused but exercised getter
      expect(result.uptimeFormatted, isNotEmpty);
    });

    test('flags packet loss when pings return zero successes', () async {
      service.attachScope(
          DiagnosticSession(_SequentialPingScope(const [], successRate: 0)));
      when(() => mockUsp.get(any()))
          .thenAnswer((_) async => systemInfoResponse(uptime: 100));

      final result = await service.checkIntermittent();

      expect(result.pingSuccessRate, 0.0);
      expect(result.hasPacketLoss, isTrue);
      expect(result.recentReboot, isTrue); // uptime < 300
    });

    test('handles scope exception per ping (counts as failure)', () async {
      service.attachScope(DiagnosticSession(_ThrowingPingScope()));
      when(() => mockUsp.get(any()))
          .thenAnswer((_) async => systemInfoResponse(uptime: 86400));

      final result = await service.checkIntermittent();

      expect(result.pingSuccessRate, 0.0);
      expect(result.hasPacketLoss, isTrue);
    });

    test('reports high jitter when latency varies > 50ms', () async {
      // Wide swings: 10, 100, 10, 100, 10 → avg ≈ 46, jitter = 90
      service.attachScope(DiagnosticSession(
          _SequentialPingScope(const [10, 100, 10, 100, 10])));
      when(() => mockUsp.get(any()))
          .thenAnswer((_) async => systemInfoResponse(uptime: 86400));

      final result = await service.checkIntermittent();

      expect(result.jitterMs, 90);
      expect(result.hasHighJitter, isTrue);
      expect(result.hasIssues, isTrue);
    });
  });
}

/// Scope that returns ping latencies from a fixed list, one per call.
/// When the list is exhausted, returns the last value.
class _SequentialPingScope implements DiagnosticScope {
  _SequentialPingScope(this.latencies, {this.successRate = 1});
  final List<int> latencies;
  final int successRate;
  int _idx = 0;

  @override
  bool get isReleased => false;

  @override
  Future<void> release() async {}

  @override
  Future<OperateResult> ping({
    required String host,
    int? numberOfRepetitions,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final i = _idx++;
    final v =
        latencies.isNotEmpty ? latencies[i.clamp(0, latencies.length - 1)] : 0;
    return OperateResult(
      commandName: 'IPPing()',
      commandKey: 'k$i',
      status: 'Complete',
      outputArgs: {
        'SuccessCount': successRate.toString(),
        'FailureCount': (1 - successRate).toString(),
        'AverageResponseTime': v.toString(),
        'MinimumResponseTime': v.toString(),
        'MaximumResponseTime': v.toString(),
      },
    );
  }

  @override
  Future<OperateResult> traceRoute({
    required String host,
    int? maxHopCount,
    Duration timeout = const Duration(seconds: 120),
  }) async =>
      throw UnimplementedError();

  @override
  Future<OperateResult> nsLookup({
    required String hostName,
    String? dnsServer,
    Duration timeout = const Duration(seconds: 20),
  }) async =>
      throw UnimplementedError();

  @override
  Future<OperateResult> downloadDiagnostic({
    required String downloadUrl,
    String? ethernetPriority,
    String? dscp,
    int? numberOfConnections,
    Duration timeout = const Duration(seconds: 120),
  }) async =>
      throw UnimplementedError();

  @override
  Future<OperateResult> uploadDiagnostic({
    required String uploadUrl,
    int? testFileLength,
    String? ethernetPriority,
    String? dscp,
    int? numberOfConnections,
    Duration timeout = const Duration(seconds: 120),
  }) async =>
      throw UnimplementedError();

  @override
  Future<OperateResult> udpEcho({
    required String host,
    required int port,
    int? numberOfRepetitions,
    int? echoTimeout,
    int? dataBlockSize,
    Duration timeout = const Duration(seconds: 60),
  }) async =>
      throw UnimplementedError();

  @override
  Future<OperateResult> serverSelection({
    required String hostList,
    String? protocol,
    int? port,
    int? numberOfRepetitions,
    int? selectionTimeout,
    Duration timeout = const Duration(seconds: 60),
  }) async =>
      throw UnimplementedError();
}

/// Scope where every ping throws — exercises the catch-and-continue branch
/// in checkIntermittent.
class _ThrowingPingScope implements DiagnosticScope {
  @override
  bool get isReleased => false;

  @override
  Future<void> release() async {}

  @override
  Future<OperateResult> ping({
    required String host,
    int? numberOfRepetitions,
    Duration timeout = const Duration(seconds: 30),
  }) async =>
      throw Exception('SSE timeout');

  @override
  Future<OperateResult> traceRoute({
    required String host,
    int? maxHopCount,
    Duration timeout = const Duration(seconds: 120),
  }) async =>
      throw UnimplementedError();

  @override
  Future<OperateResult> nsLookup({
    required String hostName,
    String? dnsServer,
    Duration timeout = const Duration(seconds: 20),
  }) async =>
      throw UnimplementedError();

  @override
  Future<OperateResult> downloadDiagnostic({
    required String downloadUrl,
    String? ethernetPriority,
    String? dscp,
    int? numberOfConnections,
    Duration timeout = const Duration(seconds: 120),
  }) async =>
      throw UnimplementedError();

  @override
  Future<OperateResult> uploadDiagnostic({
    required String uploadUrl,
    int? testFileLength,
    String? ethernetPriority,
    String? dscp,
    int? numberOfConnections,
    Duration timeout = const Duration(seconds: 120),
  }) async =>
      throw UnimplementedError();

  @override
  Future<OperateResult> udpEcho({
    required String host,
    required int port,
    int? numberOfRepetitions,
    int? echoTimeout,
    int? dataBlockSize,
    Duration timeout = const Duration(seconds: 60),
  }) async =>
      throw UnimplementedError();

  @override
  Future<OperateResult> serverSelection({
    required String hostList,
    String? protocol,
    int? port,
    int? numberOfRepetitions,
    int? selectionTimeout,
    Duration timeout = const Duration(seconds: 60),
  }) async =>
      throw UnimplementedError();
}
