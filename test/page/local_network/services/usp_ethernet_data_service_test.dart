import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/local_network/services/usp_ethernet_data_service.dart';

class MockUspClient extends Mock implements UspClient {}

// ---------------------------------------------------------------------------
// Test helpers
// ---------------------------------------------------------------------------

ClientDevice _device({
  String mac = 'AA:BB:CC:DD:EE:FF',
  String ip = '192.168.1.10',
  String hostName = 'laptop',
  bool isActive = true,
  bool isWifi = false,
  String layer1Interface = '',
  List<ClientInterfaceInfo> additionalInterfaces = const [],
}) =>
    ClientDevice(
      mac: mac,
      ip: ip,
      hostName: hostName,
      isActive: isActive,
      connectionType: isWifi ? ConnectionType.wifi : ConnectionType.wired,
      layer1Interface: layer1Interface,
      additionalInterfaces: additionalInterfaces,
    );

/// Ethernet interfaces response (2 interfaces).
Map<String, dynamic> _ethernetResponse({
  String iface1Path = 'Device.Ethernet.Interface.1.',
  String iface1Name = 'eth1',
  String iface1Status = 'Up',
  bool iface1Upstream = true,
  int iface1BitRate = 1000,
  String iface2Path = 'Device.Ethernet.Interface.2.',
  String iface2Name = 'eth0',
  String iface2Status = 'Up',
  bool iface2Upstream = false,
  int iface2BitRate = 100,
}) =>
    {
      '${iface1Path}Name': iface1Name,
      '${iface1Path}Status': iface1Status,
      '${iface1Path}Upstream': iface1Upstream,
      '${iface1Path}CurrentBitRate': iface1BitRate.toString(),
      '${iface2Path}Name': iface2Name,
      '${iface2Path}Status': iface2Status,
      '${iface2Path}Upstream': iface2Upstream,
      '${iface2Path}CurrentBitRate': iface2BitRate.toString(),
    };

/// Bridge port map response.
Map<String, dynamic> _bridgeResponse({
  String bridgePort = 'Device.Bridging.Bridge.1.Port.1.',
  String lowerLayers = 'Device.Ethernet.Interface.1.',
}) =>
    {
      '${bridgePort}LowerLayers': lowerLayers,
    };

void main() {
  late MockUspClient mockUsp;
  late UspEthernetDataService svc;

  setUp(() {
    mockUsp = MockUspClient();
    svc = UspEthernetDataService(mockUsp);
  });

  void stubResponses({
    Map<String, dynamic>? ethernet,
    Map<String, dynamic>? bridge,
  }) {
    when(() => mockUsp.get(any(), priority: any(named: 'priority')))
        .thenAnswer((invocation) async {
      final paths = invocation.positionalArguments[0] as List<String>;
      if (paths.any((p) => p.contains('Bridging'))) {
        return bridge ?? <String, dynamic>{};
      }
      return ethernet ?? _ethernetResponse();
    });
  }

  // ---------------------------------------------------------------------------
  // WAN / LAN classification (bridge membership)
  // ---------------------------------------------------------------------------
  group('WAN / LAN classification', () {
    test('interface not in bridge map is WAN', () async {
      stubResponses(
        ethernet: _ethernetResponse(
          iface1Path: 'Device.Ethernet.Interface.2.',
          iface1Name: 'eth0',
        ),
        bridge: _bridgeResponse(
          // Only Interface.1 is a bridge member — Interface.2 is NOT
          lowerLayers: 'Device.Ethernet.Interface.1.',
        ),
      );

      final result = await svc.fetch(deviceModels: []);

      expect(result.portModels.length, 1);
      expect(result.portModels.first.isWan, isTrue);
      expect(result.portModels.first.label, 'WAN');
    });

    test('interface in bridge map is LAN', () async {
      stubResponses(
        ethernet: {
          'Device.Ethernet.Interface.1.Name': 'eth1',
          'Device.Ethernet.Interface.1.Status': 'Up',
          'Device.Ethernet.Interface.1.Upstream': false,
          'Device.Ethernet.Interface.1.CurrentBitRate': '1000',
        },
        bridge: _bridgeResponse(
          lowerLayers: 'Device.Ethernet.Interface.1.',
        ),
      );

      final result = await svc.fetch(deviceModels: []);

      expect(result.portModels.length, 1);
      expect(result.portModels.first.isWan, isFalse);
      expect(result.portModels.first.label, 'LAN');
    });

    test('M60TB: upstream flag ignored, bridge membership used', () async {
      // M60TB: Interface.1 (eth1) has Upstream=true but is LAN
      //        Interface.2 (eth0) has Upstream=false but is WAN
      stubResponses(
        ethernet: _ethernetResponse(
          iface1Upstream: true, // misleading — actually LAN
          iface2Upstream: false, // misleading — actually WAN
        ),
        bridge: _bridgeResponse(
          lowerLayers: 'Device.Ethernet.Interface.1.',
        ),
      );

      final result = await svc.fetch(deviceModels: []);

      final wan = result.portModels.where((p) => p.isWan).toList();
      final lan = result.portModels.where((p) => !p.isWan).toList();

      expect(wan.length, 1);
      expect(wan.first.name, 'eth0'); // Interface.2
      expect(lan.length, 1);
      expect(lan.first.name, 'eth1'); // Interface.1 (bridge member)
    });
  });

  // ---------------------------------------------------------------------------
  // WAN port status
  // ---------------------------------------------------------------------------
  group('WAN port status', () {
    test('a port row with every value blank is no port', () async {
      // usp-codegen 0.18 returns a row with every value blank where 0.17
      // dropped it (#1654).
      stubResponses(ethernet: {
        ..._ethernetResponse(),
        'Device.Ethernet.Interface.7.Name': '',
        'Device.Ethernet.Interface.7.Status': '',
        'Device.Ethernet.Interface.7.Upstream': false,
        'Device.Ethernet.Interface.7.CurrentBitRate': '0',
      }, bridge: _bridgeResponse(lowerLayers: 'Device.Ethernet.Interface.2.'));

      final result = await svc.fetch(deviceModels: []);

      expect(result.portModels.map((p) => p.rowId.serviceValue),
          isNot(contains('Device.Ethernet.Interface.7.')));
    });

    test('isUp reflects status field', () async {
      stubResponses(
        ethernet: {
          'Device.Ethernet.Interface.2.Name': 'eth0',
          'Device.Ethernet.Interface.2.Status': 'Up',
          'Device.Ethernet.Interface.2.Upstream': false,
          'Device.Ethernet.Interface.2.CurrentBitRate': '1000',
          'Device.Ethernet.Interface.3.Name': 'eth2',
          'Device.Ethernet.Interface.3.Status': 'Down',
          'Device.Ethernet.Interface.3.Upstream': false,
          'Device.Ethernet.Interface.3.CurrentBitRate': '0',
        },
        // No bridge members — both are WAN
        bridge: {},
      );

      final result = await svc.fetch(deviceModels: []);

      expect(result.portModels.length, 2);
      expect(result.portModels[0].isUp, isTrue);
      expect(result.portModels[1].isUp, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // LAN port entries
  // ---------------------------------------------------------------------------
  group('LAN port entries', () {
    test('no wired devices — single LAN entry with isUp=false', () async {
      stubResponses(
        ethernet: {
          'Device.Ethernet.Interface.1.Name': 'eth1',
          'Device.Ethernet.Interface.1.Status': 'Up', // interface reports Up
          'Device.Ethernet.Interface.1.Upstream': false,
          'Device.Ethernet.Interface.1.CurrentBitRate': '1000',
        },
        bridge: _bridgeResponse(),
      );

      final result = await svc.fetch(deviceModels: []);

      expect(result.portModels.length, 1);
      expect(result.portModels.first.label, 'LAN');
      expect(result.portModels.first.isWan, isFalse);
      expect(result.portModels.first.connectedDevices, isEmpty);
      // No wired devices = disconnected, regardless of interface status
      expect(result.portModels.first.isUp, isFalse);
    });

    test('one wired device — LAN 1 with device info', () async {
      stubResponses(
        ethernet: {
          'Device.Ethernet.Interface.1.Name': 'eth1',
          'Device.Ethernet.Interface.1.Status': 'Up',
          'Device.Ethernet.Interface.1.Upstream': false,
          'Device.Ethernet.Interface.1.CurrentBitRate': '1000',
        },
        bridge: _bridgeResponse(),
      );

      final result = await svc.fetch(deviceModels: [
        _device(mac: 'AA:BB:CC:DD:EE:FF', hostName: 'laptop'),
      ]);

      expect(result.portModels.length, 1);
      expect(result.portModels.first.label, 'LAN 1');
      expect(result.portModels.first.connectedDevices.length, 1);
      expect(result.portModels.first.connectedDevices.first.hostName, 'laptop');
      expect(result.portModels.first.connectedDevices.first.macAddress,
          'AA:BB:CC:DD:EE:FF');
    });

    // #2110 AC2: the parent-node rule is the per-port path's. M60's one LAN
    // interface still lists every wired host of the network.
    test('lists every wired host, whatever routerClients says', () async {
      stubResponses(
        ethernet: {
          'Device.Ethernet.Interface.1.Name': 'eth1',
          'Device.Ethernet.Interface.1.Status': 'Up',
          'Device.Ethernet.Interface.1.Upstream': false,
          'Device.Ethernet.Interface.1.CurrentBitRate': '1000',
        },
        bridge: _bridgeResponse(),
      );

      final result = await svc.fetch(
        deviceModels: [_device(mac: 'AA:00:00:00:00:01', hostName: 'tv')],
        routerClients: [],
      );

      expect(result.portModels.single.label, 'LAN 1');
      expect(result.portModels.single.connectedDevices.single.macAddress,
          'AA:00:00:00:00:01');
    });

    test('multiple wired devices — LAN 1, LAN 2, LAN 3', () async {
      stubResponses(
        ethernet: {
          'Device.Ethernet.Interface.1.Name': 'eth1',
          'Device.Ethernet.Interface.1.Status': 'Up',
          'Device.Ethernet.Interface.1.Upstream': false,
          'Device.Ethernet.Interface.1.CurrentBitRate': '1000',
        },
        bridge: _bridgeResponse(),
      );

      final result = await svc.fetch(deviceModels: [
        _device(mac: 'AA:00:00:00:00:01', hostName: 'pc1'),
        _device(mac: 'AA:00:00:00:00:02', hostName: 'pc2'),
        _device(mac: 'AA:00:00:00:00:03', hostName: 'pc3'),
      ]);

      expect(result.portModels.length, 3);
      expect(result.portModels[0].label, 'LAN 1');
      expect(result.portModels[1].label, 'LAN 2');
      expect(result.portModels[2].label, 'LAN 3');
    });

    test('only active wired devices become ports', () async {
      stubResponses(
        ethernet: {
          'Device.Ethernet.Interface.1.Name': 'eth1',
          'Device.Ethernet.Interface.1.Status': 'Up',
          'Device.Ethernet.Interface.1.Upstream': false,
          'Device.Ethernet.Interface.1.CurrentBitRate': '1000',
        },
        bridge: _bridgeResponse(),
      );

      final result = await svc.fetch(deviceModels: [
        _device(isActive: true, hostName: 'active-pc'),
        _device(
          isActive: false,
          hostName: 'inactive-pc',
          mac: 'BB:00:00:00:00:01',
        ),
      ]);

      expect(result.portModels.length, 1);
      expect(
          result.portModels.first.connectedDevices.first.hostName, 'active-pc');
    });

    test('WiFi devices excluded from LAN ports', () async {
      stubResponses(
        ethernet: {
          'Device.Ethernet.Interface.1.Name': 'eth1',
          'Device.Ethernet.Interface.1.Status': 'Up',
          'Device.Ethernet.Interface.1.Upstream': false,
          'Device.Ethernet.Interface.1.CurrentBitRate': '1000',
        },
        bridge: _bridgeResponse(),
      );

      final result = await svc.fetch(deviceModels: [
        _device(isWifi: true, hostName: 'phone'),
      ]);

      // WiFi device excluded — falls to empty wired list → single LAN entry
      expect(result.portModels.length, 1);
      expect(result.portModels.first.label, 'LAN');
      expect(result.portModels.first.connectedDevices, isEmpty);
      expect(result.portModels.first.isUp, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // Path normalization
  // ---------------------------------------------------------------------------
  group('path normalization', () {
    test('trailing dot added to bridge map values for matching', () async {
      stubResponses(
        ethernet: {
          'Device.Ethernet.Interface.1.Name': 'eth1',
          'Device.Ethernet.Interface.1.Status': 'Up',
          'Device.Ethernet.Interface.1.Upstream': false,
          'Device.Ethernet.Interface.1.CurrentBitRate': '1000',
        },
        // Bridge map value WITHOUT trailing dot — should still match
        bridge: _bridgeResponse(
          lowerLayers: 'Device.Ethernet.Interface.1', // no trailing dot
        ),
      );

      final result = await svc.fetch(deviceModels: []);

      expect(result.portModels.length, 1);
      expect(result.portModels.first.isWan, isFalse); // Matched as LAN
    });
  });

  // ---------------------------------------------------------------------------
  // Edge cases
  // ---------------------------------------------------------------------------
  group('edge cases', () {
    test('empty inputs return empty result', () async {
      stubResponses(
        ethernet: {},
        bridge: {},
      );

      final result = await svc.fetch(deviceModels: []);

      expect(result.portModels, isEmpty);
    });

    test('multiple WAN interfaces create separate entries', () async {
      stubResponses(
        ethernet: {
          'Device.Ethernet.Interface.2.Name': 'eth0',
          'Device.Ethernet.Interface.2.Status': 'Up',
          'Device.Ethernet.Interface.2.Upstream': false,
          'Device.Ethernet.Interface.2.CurrentBitRate': '1000',
          'Device.Ethernet.Interface.3.Name': 'eth2',
          'Device.Ethernet.Interface.3.Status': 'Up',
          'Device.Ethernet.Interface.3.Upstream': false,
          'Device.Ethernet.Interface.3.CurrentBitRate': '2500',
        },
        // No bridge members — both are WAN
        bridge: {},
      );

      final result = await svc.fetch(deviceModels: []);

      expect(result.portModels.length, 2);
      expect(result.portModels.every((p) => p.isWan), isTrue);
      expect(result.portModels[0].currentBitRate, 1000);
      expect(result.portModels[1].currentBitRate, 2500);
    });

    test('bridge port map fetch failure returns empty map gracefully',
        () async {
      when(() => mockUsp.get(any(), priority: any(named: 'priority')))
          .thenAnswer((invocation) async {
        final paths = invocation.positionalArguments[0] as List<String>;
        if (paths.any((p) => p.contains('Bridging'))) {
          throw Exception('bridge not supported');
        }
        return {
          'Device.Ethernet.Interface.1.Name': 'eth1',
          'Device.Ethernet.Interface.1.Status': 'Up',
          'Device.Ethernet.Interface.1.Upstream': false,
          'Device.Ethernet.Interface.1.CurrentBitRate': '1000',
        };
      });

      // Should still succeed — interface becomes WAN (no bridge members)
      final result = await svc.fetch(deviceModels: []);

      expect(result.portModels.length, 1);
      expect(result.portModels.first.isWan, isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // One interface per LAN port (#2110)
  // ---------------------------------------------------------------------------

  // M62 as it reports itself (FW 2.0.5.26121210): each LAN port is its own
  // Ethernet interface (lan1–lan3) in br-lan, and again as a VLAN port in
  // br-guest; the WAN (eth0) is in no bridge. A Mac is wired to lan3. Hosts
  // leaves Layer1Interface empty, so nothing says which port a host is on.
  group('one interface per LAN port (#2110)', () {
    Map<String, dynamic> port(int i, String name, String status, int rate) => {
          'Device.Ethernet.Interface.$i.Name': name,
          'Device.Ethernet.Interface.$i.Status': status,
          'Device.Ethernet.Interface.$i.Upstream': name == 'eth0',
          'Device.Ethernet.Interface.$i.CurrentBitRate': '$rate',
        };

    void stubM62({bool lan1Up = false}) => stubResponses(
          ethernet: {
            ...lan1Up
                ? port(1, 'lan1', 'Up', 1000)
                : port(1, 'lan1', 'LowerLayerDown', 0),
            ...port(2, 'lan2', 'LowerLayerDown', 0),
            ...port(3, 'lan3', 'Up', 1000),
            ...port(4, 'eth0', 'Up', 1000),
          },
          bridge: {
            'Device.Bridging.Bridge.1.Port.1.LowerLayers':
                'Device.Bridging.Bridge.1.Port.2,Device.Bridging.Bridge.1.Port.3,'
                    'Device.Bridging.Bridge.1.Port.4,Device.Bridging.Bridge.1.Port.5',
            'Device.Bridging.Bridge.1.Port.2.LowerLayers':
                'Device.Ethernet.Interface.1',
            'Device.Bridging.Bridge.1.Port.3.LowerLayers':
                'Device.Ethernet.Interface.2',
            'Device.Bridging.Bridge.1.Port.4.LowerLayers':
                'Device.Ethernet.Interface.3',
            'Device.Bridging.Bridge.1.Port.5.LowerLayers': 'Device.WiFi.SSID.1',
            'Device.Bridging.Bridge.2.Port.5.LowerLayers':
                'Device.Ethernet.Interface.1',
            'Device.Bridging.Bridge.2.Port.6.LowerLayers':
                'Device.Ethernet.Interface.3',
            'Device.Bridging.Bridge.2.Port.7.LowerLayers':
                'Device.Ethernet.Interface.2',
          },
        );

    List<(String, String, bool, int)> rows(Iterable<dynamic> ports) => [
          for (final p in ports) (p.label, p.name, p.isUp, p.currentBitRate),
        ];

    test('each LAN port is a row with its own link state and speed', () async {
      stubM62();

      final result = await svc.fetch(deviceModels: [
        _device(mac: 'AA:00:00:00:00:01', hostName: 'mac'),
      ]);

      expect(rows(result.portModels), [
        ('WAN', 'eth0', true, 1000),
        ('LAN 1', 'lan1', false, 0),
        ('LAN 2', 'lan2', false, 0),
        ('LAN 3', 'lan3', true, 1000),
      ]);
    });

    test('with nothing plugged in, every LAN port is still a row, down',
        () async {
      stubResponses(
        ethernet: {
          ...port(1, 'lan1', 'LowerLayerDown', 0),
          ...port(2, 'lan2', 'LowerLayerDown', 0),
          ...port(3, 'lan3', 'LowerLayerDown', 0),
          ...port(4, 'eth0', 'Up', 1000),
        },
        bridge: {
          for (var i = 1; i <= 3; i++)
            'Device.Bridging.Bridge.1.Port.${i + 1}.LowerLayers':
                'Device.Ethernet.Interface.$i',
        },
      );

      final result = await svc.fetch(deviceModels: []);

      expect(rows(result.portModels), [
        ('WAN', 'eth0', true, 1000),
        ('LAN 1', 'lan1', false, 0),
        ('LAN 2', 'lan2', false, 0),
        ('LAN 3', 'lan3', false, 0),
      ]);
    });

    // Firmware, on #2110 (2026-12-17): a client behind a cabled agent reads
    // the router port that agent is plugged into, so a client goes on a router
    // port only when its parent node is the router.
    test('a host whose parent node is an agent is on no router port', () async {
      stubM62();
      final onRouter = _device(
          mac: 'AA:00:00:00:00:01',
          hostName: 'pc',
          layer1Interface: 'Device.Ethernet.Interface.3');
      // Behind an agent wired to the router's lan2.
      final behindAgent = _device(
          mac: 'AA:00:00:00:00:02',
          hostName: 'tv',
          layer1Interface: 'Device.Ethernet.Interface.2');

      final result = await svc.fetch(
        deviceModels: [onRouter, behindAgent],
        routerClients: [onRouter],
      );

      final lan = {
        for (final p in result.portModels.where((p) => !p.isWan))
          p.label: [for (final d in p.connectedDevices) d.macAddress],
      };
      expect(lan, {
        'LAN 1': <String>[],
        'LAN 2': <String>[],
        'LAN 3': ['AA:00:00:00:00:01'],
      });
    });

    test('a host whose Layer1Interface names no LAN port is on none', () async {
      stubM62();

      final result = await svc.fetch(deviceModels: [
        // The WAN interface (eth0), and one the router does not have.
        _device(
            mac: 'AA:00:00:00:00:01',
            layer1Interface: 'Device.Ethernet.Interface.4'),
        _device(
            mac: 'AA:00:00:00:00:02',
            layer1Interface: 'Device.Ethernet.Interface.9.'),
      ]);

      expect(
        result.portModels.expand((p) => p.connectedDevices),
        isEmpty,
      );
    });

    test('a wired host shows on the port its Layer1Interface names', () async {
      // LAN 1 is up here, so the additional interface on it can be listed.
      stubM62(lan1Up: true);

      final result = await svc.fetch(deviceModels: [
        _device(
            mac: 'AA:00:00:00:00:01',
            hostName: 'mac',
            layer1Interface: 'Device.Ethernet.Interface.3'),
        _device(
          mac: 'AA:00:00:00:00:02',
          hostName: 'laptop',
          isWifi: true,
          additionalInterfaces: const [
            ClientInterfaceInfo(
              mac: 'AA:00:00:00:00:03',
              ip: '192.168.1.30',
              connectionType: ConnectionType.wired,
              isActive: true,
              layer1Interface: 'Device.Ethernet.Interface.1.',
            ),
          ],
        ),
        _device(mac: 'AA:00:00:00:00:04', hostName: 'unplaced'),
      ]);

      final lan = {
        for (final p in result.portModels.where((p) => !p.isWan))
          p.label: [for (final d in p.connectedDevices) d.macAddress],
      };
      expect(lan, {
        'LAN 1': ['AA:00:00:00:00:03'],
        'LAN 2': <String>[],
        'LAN 3': ['AA:00:00:00:00:01'],
      });
    });

    // A host can still read active for a while after its cable is pulled; a
    // port whose link is down has nothing on it, which is also what the port
    // dialog says of a down port (Hank's review, W2).
    test('a host is listed only on a port whose link is up', () async {
      stubM62();

      final result = await svc.fetch(deviceModels: [
        _device(
            mac: 'AA:00:00:00:00:01',
            hostName: 'mac',
            layer1Interface: 'Device.Ethernet.Interface.3'),
        _device(
            mac: 'AA:00:00:00:00:02',
            hostName: 'unplugged',
            layer1Interface: 'Device.Ethernet.Interface.1'),
      ]);

      final lanPorts = result.portModels.where((p) => !p.isWan);
      expect({for (final p in lanPorts) p.label: p.isUp},
          {'LAN 1': false, 'LAN 2': false, 'LAN 3': true});
      expect({
        for (final p in lanPorts)
          p.label: [for (final d in p.connectedDevices) d.macAddress],
      }, {
        'LAN 1': <String>[],
        'LAN 2': <String>[],
        'LAN 3': ['AA:00:00:00:00:01'],
      });
    });
  });

  // ---------------------------------------------------------------------------
  // Error handling
  // ---------------------------------------------------------------------------
  group('error handling', () {
    test('fetch maps USP error to ServiceError', () async {
      when(() => mockUsp.get(any(), priority: any(named: 'priority')))
          .thenThrow('Get failed: Transport error: Request timeout');

      expect(() => svc.fetch(deviceModels: []), throwsA(isA<ServiceError>()));
    });
  });
}
