import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/instant_verify/models/diagnostic_client.dart';
import 'package:privacy_gui/page/instant_verify/models/device_score.dart';
import 'package:privacy_gui/page/instant_verify/models/mesh_node_info.dart';
import 'package:privacy_gui/page/instant_verify/models/verdict.dart';

// ── Test helpers ─────────────────────────────────────────────────────────────

/// Baseline "all good" inputs — override individual fields per test.
Verdict _compute({
  bool? gatewayReachable = true,
  bool? wanConnected = true,
  String? wanIpAddress = '98.137.11.163',
  bool? dnsWorking = true,
  double? downloadMbps = 100,
  int? latencyMs = 20,
  bool? firmwareUpdateAvailable = false,
  String? firmwareVersion,
  int? uptimeSeconds = 86400, // 1 day
  List<DeviceScore> deviceScores = const [],
  List<DiagnosticClient> clients = const [],
  List<MeshNodeInfo> meshNodes = const [],
  double? planSpeedMbps,
  bool? isWifiScheduleBlocking,
  bool? isInstantPrivacyOn,
  bool? isInstantPauseActive,
  int? cpuLoadPct,
  int? cpuLoadPctStart,
  int? memoryLoadPct,
  int? wifiSnrDb,
  bool? isPmfRequired,
  bool? isBandSteeringMissteer,
  bool? hasEthernetNoLink,
  bool? hasZombieMeshNode,
  int? dhcpPoolUtilizationPct,
  bool? isDeviceInApMode,
  List<String>? dnsServers,
}) {
  return VerdictEngine.compute(
    gatewayReachable: gatewayReachable,
    wanConnected: wanConnected,
    wanIpAddress: wanIpAddress,
    dnsWorking: dnsWorking,
    downloadMbps: downloadMbps,
    latencyMs: latencyMs,
    firmwareUpdateAvailable: firmwareUpdateAvailable,
    firmwareVersion: firmwareVersion,
    uptimeSeconds: uptimeSeconds,
    deviceScores: deviceScores,
    clients: clients,
    meshNodes: meshNodes,
    planSpeedMbps: planSpeedMbps,
    isWifiScheduleBlocking: isWifiScheduleBlocking,
    isInstantPrivacyOn: isInstantPrivacyOn,
    isInstantPauseActive: isInstantPauseActive,
    cpuLoadPct: cpuLoadPct,
    cpuLoadPctStart: cpuLoadPctStart,
    memoryLoadPct: memoryLoadPct,
    wifiSnrDb: wifiSnrDb,
    isPmfRequired: isPmfRequired,
    isBandSteeringMissteer: isBandSteeringMissteer,
    hasEthernetNoLink: hasEthernetNoLink,
    hasZombieMeshNode: hasZombieMeshNode,
    dhcpPoolUtilizationPct: dhcpPoolUtilizationPct,
    isDeviceInApMode: isDeviceInApMode,
    dnsServers: dnsServers,
  );
}

DiagnosticClient _client({
  String mac = 'AA:BB:CC:DD:EE:FF',
  String? hostname,
  String band = '5GHz',
  int? signal,
  int? txRate,
  int? rxRate,
  bool wireless = true,
}) {
  return DiagnosticClient(
    macAddress: mac,
    hostname: hostname,
    band: band,
    signalDecibels: signal,
    txRateMbps: txRate,
    rxRateMbps: rxRate,
    isWireless: wireless,
  );
}

DeviceScore _weakDevice({
  String mac = 'AA:BB:CC:DD:EE:FF',
  String? hostname,
  int signal = -80,
  int txRate = 5,
}) {
  final client = _client(
    mac: mac,
    hostname: hostname,
    signal: signal,
    txRate: txRate,
    rxRate: txRate,
  );
  return DeviceScore.compute(client);
}

DeviceScore _goodDevice({
  String mac = '11:22:33:44:55:66',
  String? hostname,
}) {
  final client = _client(
    mac: mac,
    hostname: hostname,
    signal: -50,
    txRate: 866,
    rxRate: 866,
  );
  return DeviceScore.compute(client);
}

MeshNodeInfo _satellite({
  String name = 'Living Room',
  int? rssi,
  String backhaulType = 'Wireless',
}) {
  return MeshNodeInfo(
    deviceId: 'sat-1',
    name: name,
    isController: false,
    backhaulType: backhaulType,
    backhaulRssi: rssi,
  );
}

void main() {
  // ── Checks behind the findings ────────────────────────────────────────────

  group('Verdict — every finding traces to a recorded check', () {
    test('each additional check that ran is recorded with its result', () {
      final v = _compute(
        cpuLoadPct: 88,
        memoryLoadPct: 90,
        hasEthernetNoLink: true,
        isPmfRequired: false,
        uptimeSeconds: 45 * 86400,
      );
      String? result(String label) =>
          v.checks.where((c) => c.label == label).firstOrNull?.result;
      VerdictCheckStatus? status(String label) =>
          v.checks.where((c) => c.label == label).firstOrNull?.status;

      expect(result('Router load'), 'Processor 88% · Memory 90%');
      expect(status('Router load'), VerdictCheckStatus.warning);
      expect(status('Wired connections'), VerdictCheckStatus.warning);
      expect(result('Smart home compatibility'), 'Compatible');
      expect(status('Smart home compatibility'), VerdictCheckStatus.pass);
      expect(result('Time since restart'), '45 days');
      expect(status('Time since restart'), VerdictCheckStatus.notice);
    });

    test('a check that did not run is not recorded', () {
      final v = _compute();
      expect(v.checks.map((c) => c.label),
          isNot(contains('Router load')));
      expect(v.checks.map((c) => c.label), isNot(contains('Wired connections')));
    });

    test('a clean result is recorded as a pass', () {
      final v = _compute(cpuLoadPct: 20, memoryLoadPct: 40);
      final load = v.checks.firstWhere((c) => c.label == 'Router load');
      expect(load.status, VerdictCheckStatus.pass);
      expect(v.findings.where((f) => f.headline.contains('load')), isEmpty);
    });
  });

  // ── Verdict model ─────────────────────────────────────────────────────────

  group('Verdict — model properties', () {
    test('empty findings → isAllClear', () {
      const v = Verdict(findings: [], checksRun: 5);
      expect(v.isAllClear, isTrue);
      expect(v.overallPriority, VerdictPriority.allClear);
      expect(v.primaryFinding, isNull);
      expect(v.visibleFindings, isEmpty);
      expect(v.hiddenFindings, isEmpty);
    });

    test('all-clear findings → isAllClear', () {
      const v = Verdict(findings: [
        VerdictFinding(
          priority: VerdictPriority.allClear,
          headline: 'All good',
          explanation: 'Everything is fine.',
        ),
      ]);
      expect(v.isAllClear, isTrue);
    });

    test('visibleFindings caps at 2, rest in hiddenFindings', () {
      const findings = [
        VerdictFinding(
            priority: VerdictPriority.critical,
            headline: 'A',
            explanation: ''),
        VerdictFinding(
            priority: VerdictPriority.warning,
            headline: 'B',
            explanation: ''),
        VerdictFinding(
            priority: VerdictPriority.info,
            headline: 'C',
            explanation: ''),
      ];
      const v = Verdict(findings: findings);
      expect(v.visibleFindings.length, 2);
      expect(v.hiddenFindings.length, 1);
      expect(v.hiddenFindings.first.headline, 'C');
    });

    test('primaryFinding returns first finding', () {
      const v = Verdict(findings: [
        VerdictFinding(
            priority: VerdictPriority.warning,
            headline: 'First',
            explanation: ''),
      ]);
      expect(v.primaryFinding?.headline, 'First');
    });

    test('isPreliminary always false for base Verdict', () {
      const v = Verdict(findings: []);
      expect(v.isPreliminary, isFalse);
    });
  });

  // ── VerdictFinding ────────────────────────────────────────────────────────

  group('VerdictFinding — hasAutoFix', () {
    test('with actionKey → hasAutoFix true', () {
      const f = VerdictFinding(
        priority: VerdictPriority.critical,
        headline: 'Test',
        explanation: '',
        actionKey: 'restart_router',
      );
      expect(f.hasAutoFix, isTrue);
    });

    test('without actionKey → hasAutoFix false', () {
      const f = VerdictFinding(
        priority: VerdictPriority.warning,
        headline: 'Test',
        explanation: '',
      );
      expect(f.hasAutoFix, isFalse);
    });
  });

  // ── Check 1: Gateway reachable ────────────────────────────────────────────

  group('VerdictEngine — Check 1: gateway reachable', () {
    test('gateway unreachable → critical, early return', () {
      final v = _compute(gatewayReachable: false);
      expect(v.findings.length, 1);
      expect(v.findings.first.priority, VerdictPriority.critical);
      expect(v.findings.first.headline, contains('router'));
      expect(v.findings.first.actionKey, VerdictEngine.actionRestartRouter);
      expect(v.findings.first.checkNumber, 1);
      expect(v.checksRun, 1);
    });

    test('gateway unreachable → has post-restart escalation', () {
      final v = _compute(gatewayReachable: false);
      expect(v.findings.first.postRestartEscalation, isNotNull);
      expect(v.findings.first.postRestartEscalation,
          contains('Linksys support'));
    });

    test('gateway null → skipped, no finding', () {
      final v = _compute(gatewayReachable: null);
      expect(v.findings.where((f) => f.checkNumber == 1), isEmpty);
    });

    test('gateway reachable → no finding', () {
      final v = _compute(gatewayReachable: true);
      expect(v.findings.where((f) => f.checkNumber == 1), isEmpty);
    });
  });

  // ── Check 2: WAN connection ───────────────────────────────────────────────

  group('VerdictEngine — Check 2: WAN connection', () {
    test('WAN disconnected → critical, early return', () {
      final v = _compute(wanConnected: false);
      expect(v.findings.length, 1);
      expect(v.findings.first.priority, VerdictPriority.critical);
      expect(v.findings.first.headline, contains('internet'));
      expect(v.findings.first.explanation, contains('modem'));
      expect(v.checksRun, 2); // gateway + WAN
    });

    test('WAN null → skipped', () {
      final v = _compute(wanConnected: null);
      // Should not produce a WAN finding
      expect(
          v.findings.where(
              (f) => f.headline.toLowerCase().contains('no internet')),
          isEmpty);
    });
  });

  // ── Check 3: WAN IP assigned ──────────────────────────────────────────────

  group('VerdictEngine — Check 3: WAN IP assigned', () {
    test('WAN connected but empty IP → critical, early return', () {
      final v = _compute(wanConnected: true, wanIpAddress: '');
      expect(v.findings.length, 1);
      expect(v.findings.first.priority, VerdictPriority.critical);
      expect(v.findings.first.headline, contains('address'));
      expect(v.findings.first.checkNumber, 3);
      expect(v.findings.first.actionKey, VerdictEngine.actionRestartRouter);
    });

    test('WAN connected with valid IP → no finding', () {
      final v = _compute(wanConnected: true, wanIpAddress: '192.168.50.105');
      expect(v.findings.where((f) => f.checkNumber == 3), isEmpty);
    });

    test('WAN disconnected → check 3 skipped (early return at check 2)', () {
      final v = _compute(wanConnected: false, wanIpAddress: '');
      // Should only have check 2 finding, not check 3
      expect(v.findings.length, 1);
      expect(v.findings.first.headline, contains('internet'));
    });
  });

  // ── Check 4: DNS / Internet reachable ─────────────────────────────────────

  group('VerdictEngine — Check 4: DNS/Internet reachable', () {
    test('DNS failing → critical with ISP escalation', () {
      final v = _compute(dnsWorking: false);
      final finding = v.findings.firstWhere((f) => f.checkNumber == 4);
      expect(finding.priority, VerdictPriority.critical);
      expect(finding.headline.toLowerCase(),
          anyOf(contains('website'), contains('internet')));
      // The check list shows what passed; the explanation says what is wrong
      // and what helps, in a few sentences.
      expect(finding.explanation, contains('DNS'));
      expect(finding.explanation, isNot(contains('Verified')));
      expect(finding.explanation, isNot(contains('Possible causes')));
      expect(finding.explanation, isNot(contains('\n')));
      expect(finding.postRestartEscalation, isNotNull);
      expect(finding.postRestartEscalation, contains('websites'));
    });

    test('DNS failing names custom DNS servers, not ISP-assigned ones', () {
      final custom = _compute(
          dnsWorking: false, dnsServers: ['192.168.1.1', '9.9.9.9']);
      expect(custom.findings.firstWhere((f) => f.checkNumber == 4).explanation,
          contains('custom DNS servers (9.9.9.9)'));
      final isp = _compute(dnsWorking: false, dnsServers: ['172.30.1.105']);
      expect(isp.findings.firstWhere((f) => f.checkNumber == 4).explanation,
          isNot(contains('172.30.1.105')));
    });

    test('DNS null → skipped', () {
      final v = _compute(dnsWorking: null);
      expect(v.findings.where((f) => f.checkNumber == 4), isEmpty);
    });

    test('DNS check skipped when WAN disconnected', () {
      final v = _compute(wanConnected: false, dnsWorking: false);
      // Early return at WAN check, so DNS finding should not appear
      expect(v.findings.where((f) => f.checkNumber == 4), isEmpty);
    });
  });

  // ── Check 5: Internet speed ───────────────────────────────────────────────

  group('VerdictEngine — Check 5: Internet speed', () {
    test('very slow (<5 Mbps) → critical', () {
      final v = _compute(downloadMbps: 3);
      final finding = v.findings.firstWhere((f) => f.checkNumber == 5);
      expect(finding.priority, VerdictPriority.critical);
      expect(finding.headline, contains('3 Mbps'));
      expect(finding.headline, contains('very slow'));
      expect(finding.actionKey, VerdictEngine.actionRestartRouter);
    });

    test('slow (<25 Mbps) → warning', () {
      final v = _compute(downloadMbps: 15);
      final finding = v.findings.firstWhere((f) => f.checkNumber == 6);
      expect(finding.priority, VerdictPriority.warning);
      expect(finding.headline, contains('15 Mbps'));
      expect(finding.headline, contains('slower than expected'));
    });

    test('below 50% of plan speed → warning', () {
      final v = _compute(downloadMbps: 40, planSpeedMbps: 100);
      final finding = v.findings.firstWhere((f) => f.checkNumber == 6);
      expect(finding.priority, VerdictPriority.warning);
      expect(finding.headline, contains('100 Mbps'));
    });

    test('good speed → no finding', () {
      final v = _compute(downloadMbps: 100);
      expect(v.findings.where((f) => f.checkNumber == 5), isEmpty);
      expect(v.findings.where((f) => f.checkNumber == 6), isEmpty);
    });

    test('above 50% of plan → no finding', () {
      final v = _compute(downloadMbps: 60, planSpeedMbps: 100);
      expect(v.findings.where((f) => f.checkNumber == 5), isEmpty);
      expect(v.findings.where((f) => f.checkNumber == 6), isEmpty);
    });

    test('speed null → skipped', () {
      final v = _compute(downloadMbps: null);
      expect(v.findings.where((f) => f.checkNumber == 5), isEmpty);
      expect(v.findings.where((f) => f.checkNumber == 6), isEmpty);
    });

    test('speed check skipped when WAN disconnected', () {
      final v = _compute(wanConnected: false, downloadMbps: 3);
      expect(v.findings.where((f) => f.checkNumber == 5), isEmpty);
    });

    test('speed check skipped when DNS failing', () {
      final v = _compute(dnsWorking: false, downloadMbps: 3);
      expect(v.findings.where((f) => f.checkNumber == 5), isEmpty);
    });

    test('very slow speed has ISP escalation text', () {
      final v = _compute(downloadMbps: 2);
      final finding = v.findings.firstWhere((f) => f.checkNumber == 5);
      expect(finding.postRestartEscalation, isNotNull);
      expect(finding.postRestartEscalation, contains('2 Mbps'));
    });

    test('slow speed includes variance note', () {
      final v = _compute(downloadMbps: 15);
      final finding = v.findings.firstWhere((f) => f.checkNumber == 6);
      expect(finding.explanation, contains('Speed can vary'));
    });
  });

  // ── Weak-WiFi elevation (D-8) ─────────────────────────────────────────────

  group('VerdictEngine — D-8: Weak-WiFi elevation', () {
    test('weak device + slow speed → elevates WiFi finding as primary', () {
      final weak = _weakDevice();
      final v = _compute(downloadMbps: 15, deviceScores: [weak]);
      // Should have a check-7 finding BEFORE the speed finding
      final findings = v.findings;
      final wifiIdx = findings.indexWhere((f) => f.checkNumber == 7);
      expect(wifiIdx, greaterThanOrEqualTo(0));
      expect(findings[wifiIdx].headline, 'WiFi may be affecting the speed test');
      expect(findings[wifiIdx].explanation, contains('cannot tell whether this device is affected'));
    });

    test('weak device + fast speed → no WiFi elevation in speed check', () {
      final weak = _weakDevice();
      final v = _compute(downloadMbps: 100, deviceScores: [weak]);
      // Should not get the "weak WiFi connection" elevation from speed check
      final elevatedWifi = v.findings
          .where((f) =>
              f.checkNumber == 7 && f.headline == 'WiFi may be affecting the speed test')
          .toList();
      expect(elevatedWifi, isEmpty);
    });

    test('no weak devices + slow speed → no WiFi elevation', () {
      final good = _goodDevice();
      final v = _compute(downloadMbps: 15, deviceScores: [good]);
      final elevatedWifi = v.findings
          .where((f) =>
              f.checkNumber == 7 && f.headline == 'WiFi may be affecting the speed test')
          .toList();
      expect(elevatedWifi, isEmpty);
    });
  });

  // ── Check 6: Latency ──────────────────────────────────────────────────────

  group('VerdictEngine — Check 6: Latency', () {
    test('high latency (>100ms) → warning', () {
      final v = _compute(latencyMs: 150);
      final finding = v.findings
          .firstWhere((f) => f.headline.contains('lag'));
      expect(finding.priority, VerdictPriority.warning);
      expect(finding.headline, contains('150'));
    });

    test('normal latency → no finding', () {
      final v = _compute(latencyMs: 50);
      expect(v.findings.where((f) => f.headline.contains('lag')), isEmpty);
    });

    test('latency exactly 100ms → no finding (> not >=)', () {
      final v = _compute(latencyMs: 100);
      expect(v.findings.where((f) => f.headline.contains('lag')), isEmpty);
    });

    test('latency null → skipped', () {
      final v = _compute(latencyMs: null);
      expect(v.findings.where((f) => f.headline.contains('lag')), isEmpty);
    });
  });

  // ── Check 7: Device WiFi quality ──────────────────────────────────────────

  group('VerdictEngine — Check 7: Device WiFi quality', () {
    test('devices with weak signal → warning with count', () {
      final devices = [
        _weakDevice(mac: 'AA:BB:CC:DD:EE:01', hostname: 'iPhone'),
        _weakDevice(mac: 'AA:BB:CC:DD:EE:02', hostname: 'Laptop'),
      ];
      final v = _compute(deviceScores: devices);
      final finding =
          v.findings.firstWhere((f) => f.headline.contains('weak WiFi'));
      expect(finding.priority, VerdictPriority.warning);
      expect(finding.headline, contains('2 devices'));
    });

    test('single weak device → singular "device"', () {
      final devices = [_weakDevice(hostname: 'iPhone')];
      final v = _compute(deviceScores: devices);
      final finding =
          v.findings.firstWhere((f) => f.headline.contains('weak WiFi'));
      expect(finding.headline, contains('1 device'));
    });

    test('3+ weak devices → shows first 2 names + "and X more"', () {
      final devices = [
        _weakDevice(mac: 'AA:BB:CC:DD:EE:01', hostname: 'iPhone'),
        _weakDevice(mac: 'AA:BB:CC:DD:EE:02', hostname: 'Laptop'),
        _weakDevice(mac: 'AA:BB:CC:DD:EE:03', hostname: 'iPad'),
        _weakDevice(mac: 'AA:BB:CC:DD:EE:04', hostname: 'TV'),
      ];
      final v = _compute(deviceScores: devices);
      final finding =
          v.findings.firstWhere((f) => f.headline.contains('weak WiFi'));
      expect(finding.explanation, contains('and 2 more'));
    });

    test('all good devices → no finding', () {
      final devices = [_goodDevice()];
      final v = _compute(deviceScores: devices);
      expect(
          v.findings.where(
              (f) => f.headline.contains('weak WiFi')),
          isEmpty);
    });

    // linksys/linksys-ai-msdm#746: a device with no reported rate is not
    // counted as slow. Two issue devices: one weak-signal with unknown rates,
    // one strong-signal with a 5 Mbps rate. Counting the unknown rate as 0
    // made both "slow" and gave the slow-speeds advice.
    test('unknown data rate is not counted as slow', () {
      final unknownRate = DeviceScore.compute(
          _client(mac: 'AA:BB:CC:DD:EE:01', hostname: 'Tablet', signal: -80));
      final slow = DeviceScore.compute(_client(
          mac: 'AA:BB:CC:DD:EE:02',
          hostname: 'Laptop',
          signal: -60,
          txRate: 5,
          rxRate: 5));
      expect(unknownRate.isIssue, isTrue);
      expect(slow.isIssue, isTrue);
      final v = _compute(deviceScores: [unknownRate, slow]);
      final finding =
          v.findings.firstWhere((f) => f.headline.contains('weak WiFi'));
      expect(finding.explanation, isNot(contains('very slow WiFi speeds')));
    });

    test('empty deviceScores → skipped', () {
      final v = _compute(deviceScores: []);
      expect(
          v.findings.where(
              (f) => f.headline.contains('weak WiFi')),
          isEmpty);
    });
  });

  // ── Check 8: 2.4 GHz overcrowding ────────────────────────────────────────

  group('VerdictEngine — Check 8: 2.4 GHz overcrowding', () {
    test('60%+ on 2.4 GHz with 4+ devices → info finding', () {
      final clients = [
        _client(mac: '01:00:00:00:00:01', band: '2.4GHz'),
        _client(mac: '01:00:00:00:00:02', band: '2.4GHz'),
        _client(mac: '01:00:00:00:00:03', band: '2.4GHz'),
        _client(mac: '01:00:00:00:00:04', band: '2.4GHz'),
        _client(mac: '01:00:00:00:00:05', band: '5GHz'),
      ];
      final v = _compute(clients: clients);
      final finding = v.findings
          .firstWhere((f) => f.headline.contains('2.4 GHz'));
      expect(finding.priority, VerdictPriority.info);
      expect(finding.headline, contains('4 of 5'));
    });

    test('below threshold → no finding', () {
      final clients = [
        _client(mac: '01:00:00:00:00:01', band: '2.4GHz'),
        _client(mac: '01:00:00:00:00:02', band: '5GHz'),
        _client(mac: '01:00:00:00:00:03', band: '5GHz'),
        _client(mac: '01:00:00:00:00:04', band: '5GHz'),
      ];
      final v = _compute(clients: clients);
      expect(
          v.findings.where((f) => f.headline.contains('2.4 GHz')),
          isEmpty);
    });

    test('fewer than 4 wireless clients → skipped', () {
      final clients = [
        _client(mac: '01:00:00:00:00:01', band: '2.4GHz'),
        _client(mac: '01:00:00:00:00:02', band: '2.4GHz'),
        _client(mac: '01:00:00:00:00:03', band: '2.4GHz'),
      ];
      final v = _compute(clients: clients);
      expect(
          v.findings.where((f) => f.headline.contains('2.4 GHz')),
          isEmpty);
    });

    test('wired clients excluded from count', () {
      final clients = [
        _client(mac: '01:00:00:00:00:01', band: '2.4GHz'),
        _client(mac: '01:00:00:00:00:02', band: '2.4GHz'),
        _client(mac: '01:00:00:00:00:03', band: '2.4GHz'),
        _client(mac: '01:00:00:00:00:04', band: '', wireless: false),
        _client(mac: '01:00:00:00:00:05', band: '', wireless: false),
      ];
      final v = _compute(clients: clients);
      // Only 3 wireless → below 4 threshold
      expect(
          v.findings.where((f) => f.headline.contains('2.4 GHz')),
          isEmpty);
    });
  });

  // ── Check 9: Mesh backhaul health ─────────────────────────────────────────

  group('VerdictEngine — Check 9: Mesh backhaul health', () {
    test('weak satellite backhaul → warning', () {
      final nodes = [
        const MeshNodeInfo(
          deviceId: 'router',
          name: 'Router',
          isController: true,
        ),
        _satellite(name: 'Living Room', rssi: -75),
      ];
      final v = _compute(meshNodes: nodes);
      final finding = v.findings
          .firstWhere((f) => f.headline.contains('child'));
      expect(finding.priority, VerdictPriority.warning);
      expect(finding.headline, contains('1 child node'));
      expect(finding.explanation, contains('Living Room'));
      expect(finding.explanation, contains('-75 dBm'));
    });

    test('weak backhaul explanation uses the RSSI that triggered it', () {
      const router = MeshNodeInfo(deviceId: 'router', name: 'Router', isController: true);
      for (final legacy in [-65, null]) {
        final node = MeshNodeInfo(deviceId: 'sat', name: 'Satellite', isController: false,
            backhaulType: 'Wireless', backhaulApRssi: -75, backhaulRssi: legacy);
        final warning = _compute(meshNodes: [router, node]).findings.singleWhere(
            (f) => f.area == VerdictArea.nodes && f.priority == VerdictPriority.warning);
        expect(warning.explanation, contains('(-75 dBm)'));
      }
    });

    test('multiple weak satellites → plural', () {
      final nodes = [
        const MeshNodeInfo(
          deviceId: 'router',
          name: 'Router',
          isController: true,
        ),
        _satellite(name: 'Living Room', rssi: -75),
        _satellite(name: 'Bedroom', rssi: -80),
      ];
      final v = _compute(meshNodes: nodes);
      final finding = v.findings
          .firstWhere((f) => f.headline.contains('child'));
      expect(finding.headline, contains('2 child nodes'));
      expect(finding.headline, contains('have'));
    });

    test('strong backhaul → no finding', () {
      final nodes = [
        const MeshNodeInfo(
          deviceId: 'router',
          name: 'Router',
          isController: true,
        ),
        _satellite(name: 'Living Room', rssi: -55),
      ];
      final v = _compute(meshNodes: nodes);
      expect(
          v.findings.where((f) => f.headline.contains('child')),
          isEmpty);
    });

    test('single node (no mesh) → skipped', () {
      final nodes = [
        const MeshNodeInfo(
          deviceId: 'router',
          name: 'Router',
          isController: true,
        ),
      ];
      final v = _compute(meshNodes: nodes);
      expect(
          v.findings.where((f) => f.headline.contains('child')),
          isEmpty);
    });
  });

  // ── Check 10: Firmware update ─────────────────────────────────────────────

  group('VerdictEngine — Check 10: Firmware update', () {
    test('firmware available → info with version', () {
      final v = _compute(
        firmwareUpdateAvailable: true,
        firmwareVersion: '2.1.0',
      );
      final finding = v.findings
          .firstWhere((f) => f.headline.contains('update'));
      expect(finding.priority, VerdictPriority.info);
      expect(finding.headline, contains('2.1.0'));
      expect(finding.actionKey, VerdictEngine.actionFirmwareUpdate);
      expect(finding.actionLabel, 'Update Now');
    });

    test('firmware available without version → no version in headline', () {
      final v = _compute(firmwareUpdateAvailable: true);
      final finding = v.findings
          .firstWhere((f) => f.headline.contains('update'));
      expect(finding.headline, isNot(contains('null')));
    });

    test('no update → no finding, but checksRun incremented', () {
      final v = _compute(firmwareUpdateAvailable: false);
      expect(
          v.findings.where((f) => f.headline.contains('update')),
          isEmpty);
    });

    test('firmware null → skipped', () {
      final v = _compute(firmwareUpdateAvailable: null);
      expect(
          v.findings.where((f) => f.headline.contains('update')),
          isEmpty);
    });
  });

  // ── Check 11: Long uptime ────────────────────────────────────────────────

  group('VerdictEngine — Check 11: Long uptime', () {
    // Shared table router.uptime.restart_hint: hint only after MORE than 30
    // days (> 30, decided on linksys-ai-msdm#622), as the engine does.
    test('31 days → info with restart action', () {
      final v = _compute(uptimeSeconds: 31 * 86400);
      final finding = v.findings
          .firstWhere((f) => f.headline.contains('running'));
      expect(finding.priority, VerdictPriority.info);
      expect(finding.headline, contains('31 days'));
      expect(finding.actionKey, VerdictEngine.actionRestartRouter);
    });

    test('exactly 30 days → no finding (boundary)', () {
      final v = _compute(uptimeSeconds: 30 * 86400);
      expect(v.findings.where((f) => f.headline.contains('running')), isEmpty);
    });

    test('90 days → shows correct count', () {
      final v = _compute(uptimeSeconds: 90 * 86400);
      final finding = v.findings
          .firstWhere((f) => f.headline.contains('running'));
      expect(finding.headline, contains('90 days'));
    });

    test('29 days → no finding', () {
      final v = _compute(uptimeSeconds: 29 * 86400);
      expect(
          v.findings.where((f) => f.headline.contains('running')),
          isEmpty);
    });

    test('uptime null → skipped', () {
      final v = _compute(uptimeSeconds: null);
      expect(
          v.findings.where((f) => f.headline.contains('running')),
          isEmpty);
    });
  });

  // ── All-clear scenario ────────────────────────────────────────────────────

  group('VerdictEngine — all-clear', () {
    test('everything healthy → no findings, isAllClear', () {
      final v = _compute();
      expect(v.isAllClear, isTrue);
      expect(v.findings, isEmpty);
      expect(v.overallPriority, VerdictPriority.allClear);
    });

    test('all inputs null → no findings, checksRun defaults to 8', () {
      final v = _compute(
        gatewayReachable: null,
        wanConnected: null,
        wanIpAddress: null,
        dnsWorking: null,
        downloadMbps: null,
        latencyMs: null,
        firmwareUpdateAvailable: null,
        uptimeSeconds: null,
      );
      expect(v.findings, isEmpty);
      expect(v.checksRun, 8);
    });
  });

  // ── Sorting ───────────────────────────────────────────────────────────────

  group('VerdictEngine — finding sort order', () {
    test('critical findings sorted before warning and info', () {
      // Produce multiple findings at different priorities
      final weak = _weakDevice();
      final v = _compute(
        downloadMbps: 3, // critical speed
        latencyMs: 150, // warning latency
        firmwareUpdateAvailable: true, // info firmware
        uptimeSeconds: 90 * 86400, // info uptime
        deviceScores: [weak], // warning weak devices
      );
      expect(v.findings.length, greaterThanOrEqualTo(3));

      // Verify sort: critical first, then warning, then info
      for (int i = 0; i < v.findings.length - 1; i++) {
        expect(v.findings[i].priority.index,
            lessThanOrEqualTo(v.findings[i + 1].priority.index));
      }
    });
  });

  // ── ISP escalation text ───────────────────────────────────────────────────

  group('VerdictEngine — ISP escalation text (D-26)', () {
    test('Check 3 escalation mentions IP address', () {
      final v = _compute(wanConnected: true, wanIpAddress: '');
      expect(v.findings.first.postRestartEscalation,
          contains('IP address'));
    });

    test('Check 4 escalation mentions websites', () {
      final v = _compute(dnsWorking: false);
      final finding = v.findings.firstWhere((f) => f.checkNumber == 4);
      expect(finding.postRestartEscalation, contains('websites'));
    });

    test('Check 5 (very slow) escalation includes speed value', () {
      final v = _compute(downloadMbps: 2);
      final finding = v.findings.firstWhere((f) => f.checkNumber == 5);
      expect(finding.postRestartEscalation, contains('2 Mbps'));
    });

    test('Check 6 (slow) escalation includes speed value', () {
      final v = _compute(downloadMbps: 15);
      final finding = v.findings.firstWhere((f) => f.checkNumber == 6);
      expect(finding.postRestartEscalation, contains('15 Mbps'));
    });

    test('all escalation text mentions restarting', () {
      final v = _compute(dnsWorking: false);
      final finding = v.findings.firstWhere((f) => f.checkNumber == 4);
      expect(finding.postRestartEscalation, contains('restarting'));
    });
  });

  // ── New checks (items 12–19) ──────────────────────────────────────────────

  group('VerdictEngine — new checks (items 12-19)', () {
    // ── Check 12: WiFi access restrictions ───────────────────────────────────

    test('WiFi schedule blocking → fires warning', () {
      final v = _compute(isWifiScheduleBlocking: true);
      final finding = v.findings.firstWhere(
          (f) => f.headline.toLowerCase().contains('schedule'));
      expect(finding.priority, VerdictPriority.info);
    });

    test('WiFi schedule null → no check', () {
      final v = _compute(isWifiScheduleBlocking: null);
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('schedule')), isEmpty);
    });

    test('Instant Privacy on → fires warning', () {
      final v = _compute(isInstantPrivacyOn: true);
      final finding = v.findings.firstWhere(
          (f) => f.headline.contains('Instant Privacy'));
      expect(finding.priority, VerdictPriority.warning);
    });

    test('Instant Pause active → fires warning', () {
      final v = _compute(isInstantPauseActive: true);
      final finding = v.findings.firstWhere(
          (f) => f.headline.toLowerCase().contains('paused'));
      expect(finding.priority, VerdictPriority.warning);
    });

    // ── Check 13: CPU/Memory ─────────────────────────────────────────────────

    test('CPU > 80% → fires warning', () {
      final v = _compute(cpuLoadPct: 85);
      final finding = v.findings.firstWhere(
          (f) => f.headline.toLowerCase().contains('high load'));
      expect(finding.priority, VerdictPriority.warning);
    });

    test('CPU = 80% → no finding', () {
      final v = _compute(cpuLoadPct: 80);
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('high load')), isEmpty);
    });

    test('Memory > 85% → fires warning', () {
      final v = _compute(memoryLoadPct: 90);
      final finding = v.findings.firstWhere(
          (f) => f.headline.toLowerCase().contains('memory'));
      expect(finding.priority, VerdictPriority.warning);
    });

    test('both CPU and memory null → no finding', () {
      final v = _compute(cpuLoadPct: null, memoryLoadPct: null);
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('memory') ||
              f.headline.toLowerCase().contains('high load')), isEmpty);
    });

    // Two-sample CPU tests (#24)
    test('end sample high (sustained) → fires warning regardless of start', () {
      final v = _compute(cpuLoadPct: 91, cpuLoadPctStart: 88);
      final finding = v.findings.firstWhere(
          (f) => f.headline.toLowerCase().contains('high load'));
      expect(finding.priority, VerdictPriority.warning);
      expect(finding.headline, contains('91%'));
    });

    test('end sample null (preliminary) → no CPU finding even if start was high', () {
      // During preliminary verdict, cpuLoadPct is null (end not yet taken)
      final v = _compute(cpuLoadPct: null, cpuLoadPctStart: 91);
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('high load')), isEmpty);
    });

    test('end sample normal → no CPU finding even if start was high (transient)', () {
      final v = _compute(cpuLoadPct: 45, cpuLoadPctStart: 91);
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('high load')), isEmpty);
    });

    // ── Check 14: SNR ────────────────────────────────────────────────────────

    test('SNR < 20 → fires info', () {
      final v = _compute(wifiSnrDb: 15);
      final finding = v.findings.firstWhere(
          (f) => f.headline.toLowerCase().contains('interference'));
      expect(finding.priority, VerdictPriority.info);
    });

    test('SNR = 25 → no finding', () {
      final v = _compute(wifiSnrDb: 25);
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('interference')), isEmpty);
    });

    test('SNR null → no check', () {
      final v = _compute(wifiSnrDb: null);
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('interference')), isEmpty);
    });

    // ── Check 15: PMF Required ───────────────────────────────────────────────

    test('PMF Required → fires warning', () {
      final v = _compute(isPmfRequired: true);
      final finding = v.findings.firstWhere(
          (f) => f.headline.toLowerCase().contains('security'));
      expect(finding.priority, VerdictPriority.warning);
    });

    test('PMF not required → no finding', () {
      final v = _compute(isPmfRequired: false);
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('security')), isEmpty);
    });

    // ── Check 3b: CGNAT / Double-NAT ─────────────────────────────────────────

    // Double-NAT / CGNAT detection temporarily disabled (support team decision).
    // Tests updated to expect NO findings for these IPs while disabled.
    // Re-enable when team validates bridge mode guidance flow.

    test('CGNAT IP → no finding while detection disabled', () {
      final v = _compute(wanConnected: true, wanIpAddress: '100.64.1.1');
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('shared') ||
              f.headline.toLowerCase().contains('cgnat')), isEmpty);
    });

    test('double-NAT IP (10.x) → no finding while detection disabled', () {
      final v = _compute(wanConnected: true, wanIpAddress: '10.0.0.1');
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('two router') ||
              f.headline.toLowerCase().contains('double')), isEmpty);
    });

    test('double-NAT IP (192.168.x) → no finding while detection disabled', () {
      final v = _compute(wanConnected: true, wanIpAddress: '192.168.1.50');
      expect(v.findings.where(
          (f) => f.headline.contains('two router')), isEmpty);
    });

    test('link-local IP → no double-NAT finding', () {
      final v = _compute(wanConnected: true, wanIpAddress: '169.254.1.1');
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('two router') ||
              f.headline.toLowerCase().contains('double')), isEmpty);
    });

    test('public IP → no double-NAT finding', () {
      final v = _compute(wanConnected: true, wanIpAddress: '98.137.11.163');
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('two router') ||
              f.headline.toLowerCase().contains('double') ||
              f.headline.toLowerCase().contains('shared connection')), isEmpty);
    });

    test('AP mode → double-NAT finding suppressed', () {
      final v = _compute(
          wanConnected: true,
          wanIpAddress: '192.168.1.50',
          isDeviceInApMode: true);
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('two router')), isEmpty);
    });

    test('CGNAT but WAN disconnected → no finding', () {
      final v = _compute(wanConnected: false, wanIpAddress: '100.64.1.1');
      expect(v.findings.where(
          (f) => f.headline.contains('CGNAT')), isEmpty);
    });

    // ── Check 16: Band steering ──────────────────────────────────────────────

    test('band steering missteer → fires warning', () {
      final v = _compute(isBandSteeringMissteer: true);
      final finding = v.findings.firstWhere(
          (f) => f.headline.toLowerCase().contains('stuck') ||
              f.headline.toLowerCase().contains('band'));
      expect(finding.priority, VerdictPriority.warning);
    });

    test('missteer with a crowded 2.4 GHz band is one finding', () {
      final crowded = [
        for (var i = 0; i < 5; i++)
          _client(mac: 'AA:BB:CC:DD:EE:0$i', band: '2.4GHz', signal: -50,
              txRate: 100, rxRate: 100),
      ];
      final v = _compute(clients: crowded, isBandSteeringMissteer: true);
      final band = v.findings
          .where((f) => f.headline.contains('2.4 GHz'))
          .toList();
      expect(band, hasLength(1));
      expect(band.single.headline, '5 of 5 devices are on the slower 2.4 GHz band');
      expect(band.single.priority, VerdictPriority.warning);
      expect(band.single.explanation, contains('stuck on 2.4 GHz'));
      // Both checks still ran.
      expect(v.checks.map((c) => c.label),
          containsAll(['WiFi bands', 'Band selection']));
    });

    test('no missteer → no finding', () {
      final v = _compute(isBandSteeringMissteer: false);
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('stuck')), isEmpty);
    });

    // ── Check 17: Ethernet no-link ────────────────────────────────────────────

    test('ethernet no link → fires warning', () {
      final v = _compute(hasEthernetNoLink: true);
      final finding = v.findings.firstWhere(
          (f) => f.headline.toLowerCase().contains('no network link'));
      expect(finding.priority, VerdictPriority.warning);
    });

    test('all ports fine → no finding', () {
      final v = _compute(hasEthernetNoLink: false);
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('no network link')), isEmpty);
    });

    // ── Check 18: Zombie mesh node ────────────────────────────────────────────

    test('zombie node → fires warning', () {
      final v = _compute(hasZombieMeshNode: true);
      final finding = v.findings.firstWhere(
          (f) => f.headline.contains('not working well'));
      expect(finding.priority, VerdictPriority.warning);
    });

    test('no zombie → no finding', () {
      final v = _compute(hasZombieMeshNode: false);
      // Zombie finding has unique text 'not working well' in the headline
      expect(v.findings.where(
          (f) => f.headline.contains('not working well')), isEmpty);
    });

    // ── Check 19: DHCP exhaustion ─────────────────────────────────────────────

    test('DHCP 90%+ → fires warning', () {
      final v = _compute(dhcpPoolUtilizationPct: 95);
      final finding = v.findings.firstWhere(
          (f) => f.headline.toLowerCase().contains('address pool'));
      expect(finding.priority, VerdictPriority.warning);
    });

    test('DHCP 89% → no finding (boundary)', () {
      final v = _compute(dhcpPoolUtilizationPct: 89);
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('address pool')), isEmpty);
    });

    test('DHCP null → no check', () {
      final v = _compute(dhcpPoolUtilizationPct: null);
      expect(v.findings.where(
          (f) => f.headline.toLowerCase().contains('address pool')), isEmpty);
    });
  });

  // ── checksRun accounting ──────────────────────────────────────────────────

  group('VerdictEngine — checksRun accounting', () {
    test('all checks available → correct checksRun count', () {
      final clients = [
        _client(mac: '01:00:00:00:00:01', band: '2.4GHz'),
        _client(mac: '01:00:00:00:00:02', band: '2.4GHz'),
        _client(mac: '01:00:00:00:00:03', band: '5GHz'),
        _client(mac: '01:00:00:00:00:04', band: '5GHz'),
      ];
      final nodes = [
        const MeshNodeInfo(
          deviceId: 'router',
          name: 'Router',
          isController: true,
        ),
        _satellite(name: 'Living Room', rssi: -55),
      ];
      final v = _compute(
        deviceScores: [_goodDevice()],
        clients: clients,
        meshNodes: nodes,
        firmwareUpdateAvailable: false,
      );
      // Checks: gateway(1) + WAN(2) + IP(3) + DNS(4) + speed(5) +
      //   latency(6) + deviceQuality(7) + 2.4crowd(8) + mesh(9) +
      //   firmware(10) + uptime(11) = 11
      expect(v.checksRun, 11);
    });

    test('early return at gateway → checksRun is 1', () {
      final v = _compute(gatewayReachable: false);
      expect(v.checksRun, 1);
    });
  });
}
