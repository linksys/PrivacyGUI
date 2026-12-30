import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/utils/oui_lookup.dart';
import 'package:privacy_gui/generated/connected_devices.g.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/client_connection_detail.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/mesh_topology_info.dart';
import 'package:privacy_gui/page/_shared/models/mlo_client_info.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/models/system_info_ui_model.dart';
import 'package:privacy_gui/page/_shared/models/wifi_client_ui_model.dart';
import 'package:privacy_gui/page/_shared/utils/device_classifier.dart';
import 'package:privacy_gui/page/_shared/services/mesh_network_builder.dart';

void main() {
  // ---------------------------------------------------------------------------
  // Test Data Builders
  // ---------------------------------------------------------------------------

  ConnectedDevice buildConnectedDevice({
    required String macAddress,
    String instancePath = 'Device.Hosts.Host.1.',
    String hostName = '',
    String? friendlyName,
    String ipAddress = '',
    String interface_ = '',
    String? interfaceType,
    bool isActive = true,
    int? signalStrength,
    int? lastDataDownlinkRate,
    int? lastDataUplinkRate,
    String? deviceId,
    String manufacturer = '',
    String modelName = '',
    String operatingSystem = '',
    String? linksysManufacturer,
    String? linksysModelName,
    String? linksysOperatingSystem,
    String? linksysDeviceType,
    String? linksysFriendlyName,
    String? linksysDetectedName,
    String? linksysUserDeviceType,
    String? linksysUserDeviceLocation,
    int? wanStatsBytesSent,
    int? wanStatsBytesReceived,
    bool? linksysIsMeshNode,
    DateTime? activeLastChange,
  }) {
    return ConnectedDevice(
      instancePath: instancePath,
      macAddress: macAddress,
      hostName: hostName,
      friendlyName: friendlyName,
      ipAddress: ipAddress,
      interface_: interface_,
      interfaceType: interfaceType,
      isActive: isActive,
      signalStrength: signalStrength,
      lastDataDownlinkRate: lastDataDownlinkRate,
      lastDataUplinkRate: lastDataUplinkRate,
      deviceId: deviceId,
      ipv4Addresses: const [],
      ipv6Addresses: const [],
      manufacturer: manufacturer,
      modelName: modelName,
      operatingSystem: operatingSystem,
      linksysManufacturer: linksysManufacturer,
      linksysModelName: linksysModelName,
      linksysOperatingSystem: linksysOperatingSystem,
      linksysDeviceType: linksysDeviceType,
      linksysFriendlyName: linksysFriendlyName,
      linksysDetectedName: linksysDetectedName,
      linksysUserDeviceType: linksysUserDeviceType,
      linksysUserDeviceLocation: linksysUserDeviceLocation,
      wanStatsBytesSent: wanStatsBytesSent,
      wanStatsBytesReceived: wanStatsBytesReceived,
      linksysIsMeshNode: linksysIsMeshNode,
      activeLastChange: activeLastChange,
    );
  }

  MasterNode buildMasterNode({
    required String deviceId,
    String model = 'TestRouter',
    String manufacturer = 'Test',
    String serialNumber = 'SN123',
    String softwareVersion = '1.0.0',
  }) {
    return MasterNode(
      deviceId: deviceId,
      model: model,
      manufacturer: manufacturer,
      serialNumber: serialNumber,
      softwareVersion: softwareVersion,
    );
  }

  SystemInfoUIModel buildSystemInfo({
    String modelName = 'MR7500',
    String manufacturer = 'Linksys',
    String serialNumber = 'SN-REAL-12345',
    String softwareVersion = '2.0.1.216125',
    String? userDeviceLocation,
    String? friendlyName,
    String? hostName,
  }) {
    return SystemInfoUIModel(
      manufacturer: manufacturer,
      modelName: modelName,
      serialNumber: serialNumber,
      hardwareVersion: '1.0',
      softwareVersion: softwareVersion,
      uptime: 0,
      totalMemory: 0,
      freeMemory: 0,
      cpuUsage: 0,
      userDeviceLocation: userDeviceLocation,
      friendlyName: friendlyName,
      hostName: hostName,
    );
  }

  SlaveNode buildSlaveNode({
    required String deviceId,
    String model = 'TestExtender',
    BackhaulInfo? backhaul,
    Set<NodeAction> actions = const {},
  }) {
    return SlaveNode(
      deviceId: deviceId,
      model: model,
      manufacturer: 'Test',
      serialNumber: 'SN456',
      softwareVersion: '1.0.0',
      backhaul: backhaul ?? const BackhaulInfo(linkType: 'Wi-Fi'),
      actions: actions,
    );
  }

  // ---------------------------------------------------------------------------
  // Tests
  // ---------------------------------------------------------------------------

  group('MeshNetworkBuilder.build', () {
    // #1688 item 1. FL-WRT 2.0 has no `DeviceRole` on Hosts, so the nodes come
    // from DataElements and a Hosts row is a node's when its PhysAddress is the
    // node's `Device.{i}.ID` (linksys/FWDEV#208). The shape is the one measured
    // on 2.0.3.26101482: the controller has no Hosts row of its own, and an
    // agent's row carries nothing that marks it as a node.
    test(
        'builds nodes from DataElements and keeps their Hosts rows out of '
        'the clients (#1688)', () {
      final connectedDevices = ConnectedDevices(items: [
        // The agent's own row: no role leaf, only a MAC equal to its ID.
        buildConnectedDevice(
          macAddress: 'AA:BB:CC:DD:EE:02',
          hostName: 'Extender',
          ipAddress: '192.168.1.120',
        ),
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'Phone',
          interface_: 'Device.WiFi.Radio.1',
          isActive: true,
        ),
      ]);

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo(
          nodes: [
            buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
            buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
          ],
          clientToNodeMap: const {},
        ),
        gatewayName: 'Router',
      );

      // The controller, with no Hosts row, is still the master.
      expect(result.master.deviceId, 'AA:BB:CC:DD:EE:01');
      expect(result.slaves, hasLength(1));
      final slave = result.slaves.single;
      expect(slave.deviceId, 'AA:BB:CC:DD:EE:02');
      // The agent's Hosts row supplies what DataElements does not carry.
      expect(slave.hostName, 'Extender');
      expect(slave.ipAddress, '192.168.1.120');
      // ...and is not also listed as a client.
      expect(result.allClients.map((c) => c.mac), ['11:22:33:44:55:01']);
    });

    // The controller has no Hosts row on 2.0.3.26101482, but a build that
    // gives it one must still treat that row as the controller's: its IP and
    // host name, and not a client. The row's MAC case differs from the node
    // ID's on purpose — Hosts and DataElements are separate producers.
    test(
        'a controller with its own Hosts row takes its IP from it and does '
        'not list it as a client (#1688)', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: 'aa:bb:cc:dd:ee:01',
            hostName: 'Router',
            ipAddress: '192.168.1.1',
          ),
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:01',
            hostName: 'Phone',
            interface_: 'Device.WiFi.Radio.1',
          ),
        ]),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo(
          nodes: [buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01')],
          clientToNodeMap: const {},
        ),
        gatewayName: 'Router',
      );

      expect(result.master.ipAddress, '192.168.1.1');
      expect(result.master.hostName, 'Router');
      expect(result.allClients.map((c) => c.mac), ['11:22:33:44:55:01']);
    });

    // #1751 added DeviceInfo.HostName below the controller's own Hosts row.
    // Three different values, so the result says which one won: the row's
    // host name, then DeviceInfo's, then the model.
    test(
        'a controller\'s own Hosts row host name comes before '
        'DeviceInfo.HostName (#1751)', () {
      MasterNode masterWith({required String rowHostName}) =>
          MeshNetworkBuilder.build(
            connectedDevices: ConnectedDevices(items: [
              buildConnectedDevice(
                macAddress: 'aa:bb:cc:dd:ee:01',
                hostName: rowHostName,
              ),
            ]),
            wifiClientMap: {},
            connectionDetailMap: {},
            meshTopology: MeshTopologyInfo(
              nodes: [buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01')],
              clientToNodeMap: const {},
            ),
            gatewayName: 'M60',
            systemInfo:
                buildSystemInfo(modelName: 'M60', hostName: 'DeviceInfoName'),
          ).master;

      expect(masterWith(rowHostName: 'RowName').hostName, 'RowName');
      expect(masterWith(rowHostName: '').hostName, 'DeviceInfoName',
          reason:
              'an empty row host name passes to DeviceInfo\'s, not past it');
    });

    // The FWDEV#208 rule matches on the MAC, and Hosts and DataElements are
    // separate producers. A spelling difference between the two must not turn
    // the agent back into a client.
    test('matches a node to its Hosts row regardless of MAC spelling (#1688)',
        () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: 'aa:bb:cc:dd:ee:02',
            hostName: 'Extender',
          ),
        ]),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo(
          nodes: [
            buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
            buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
          ],
          clientToNodeMap: const {},
        ),
        gatewayName: 'Router',
      );

      expect(result.slaves.single.hostName, 'Extender');
      expect(result.allClients, isEmpty);
    });

    // FWDEV#208 measured every agent with a matching Hosts row, but our own
    // bench has not confirmed it. An agent with no row must still be built.
    test(
        'builds an agent that has no Hosts row, with no IP or host name '
        '(#1688)', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: const ConnectedDevices(items: []),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo(
          nodes: [
            buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
            buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02', model: 'MX5300'),
          ],
          clientToNodeMap: const {},
        ),
        gatewayName: 'Router',
      );

      final slave = result.slaves.single;
      expect(slave.deviceId, 'AA:BB:CC:DD:EE:02');
      expect(slave.dataElementsId, 'AA:BB:CC:DD:EE:02');
      expect(slave.model, 'MX5300');
      expect(slave.ipAddress, isNull);
      expect(slave.hostName, isNull);
      expect(slave.isOnline, isTrue);
    });

    // The Hosts names on a node row are the 2.0 `X_LINKSYS_` leaves, as for
    // clients (#1693). The unprefixed 1.0 FriendlyName is absent on 2.0 and
    // must not be what names an agent.
    test('names an agent from its X_LINKSYS_FriendlyName (#1688)', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: 'AA:BB:CC:DD:EE:02',
            hostName: 'mx5300-host',
            friendlyName: 'stale 1.0 leaf',
            linksysFriendlyName: 'Upstairs',
          ),
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:01',
            hostName: 'Phone',
            interface_: 'Device.WiFi.Radio.1',
          ),
        ]),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo(
          nodes: [
            buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
            buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
          ],
          clientToNodeMap: const {'11:22:33:44:55:01': 'AA:BB:CC:DD:EE:02'},
        ),
        gatewayName: 'Router',
      );

      final slave = result.slaves.single;
      expect(slave.friendlyName, 'Upstairs');
      expect(slave.displayName, 'Upstairs');
      // A client on that agent is labelled with the same name.
      expect(slave.connectedClients.single.parentNodeName, 'Upstairs');
    });

    // #1688 item 4. A rename writes the agent's own Hosts row, so the slave
    // has to say it has one, and carry the name already on it. The rename
    // finds that row by the agent's ID when it saves (#1840).
    test(
        'carries the agent Hosts row path and the user name onto the slave '
        '(#1688 item 4)', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: 'AA:BB:CC:DD:EE:02',
            instancePath: 'Device.Hosts.Host.3.',
            hostName: 'mx5300-host',
            linksysUserDeviceLocation: 'Upstairs',
          ),
        ]),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo(
          nodes: [
            buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
            buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
          ],
          clientToNodeMap: const {},
        ),
        gatewayName: 'Router',
      );

      final slave = result.slaves.single;
      expect(slave.hostInstancePath, 'Device.Hosts.Host.3.');
      expect(slave.userDeviceName, 'Upstairs');
    });

    // #876. The slave is rebuilt here from the topology's, so a field not
    // copied across is lost before the node detail page can read it.
    test('carries the agent node actions onto the slave (#876)', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: const ConnectedDevices(items: []),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo(
          nodes: [
            buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
            buildSlaveNode(
              deviceId: 'AA:BB:CC:DD:EE:02',
              actions: {NodeAction.reboot},
            ),
          ],
          clientToNodeMap: const {},
        ),
        gatewayName: 'Router',
      );

      expect(result.slaves.single.actions, {NodeAction.reboot});
    });

    test('an agent with no Hosts row has no rename path (#1688 item 4)', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: const ConnectedDevices(items: []),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo(
          nodes: [
            buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
            buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
          ],
          clientToNodeMap: const {},
        ),
        gatewayName: 'Router',
      );

      expect(result.slaves.single.hostInstancePath, isNull);
      expect(result.slaves.single.userDeviceName, isNull);
    });

    test('nothing is a node when DataElements reported no node', () {
      // On 2.0 an empty topology carries no node information at all, and no
      // Hosts row can say otherwise: every row is a client.
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: 'AA:BB:CC:DD:EE:02',
            hostName: 'Extender',
          ),
        ]),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      expect(result.slaves, isEmpty);
      expect(result.master.deviceId, 'GATEWAY');
      expect(result.allClients.map((c) => c.mac), ['AA:BB:CC:DD:EE:02']);
    });

    test('assigns clients to master when no mesh topology', () {
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'Phone',
          interface_: 'Device.WiFi.Radio.1',
          isActive: true,
        ),
      ]);

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      expect(result.master.connectedClients.length, 1);
      expect(result.master.connectedClients.first.mac, '11:22:33:44:55:01');
    });

    test('assigns clients to correct node via clientToNodeMap', () {
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: 'AA:BB:CC:DD:EE:01',
          hostName: 'Router',
        ),
        buildConnectedDevice(
          macAddress: 'AA:BB:CC:DD:EE:02',
          hostName: 'Extender',
        ),
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'MasterClient',
          interface_: 'Device.WiFi.Radio.1',
          isActive: true,
        ),
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:02',
          hostName: 'SlaveClient',
          interface_: 'Device.WiFi.Radio.1',
          isActive: true,
        ),
      ]);

      final meshTopology = MeshTopologyInfo(
        nodes: [
          buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
          buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
        ],
        clientToNodeMap: {
          '11:22:33:44:55:01': 'AA:BB:CC:DD:EE:01', // on master
          '11:22:33:44:55:02': 'AA:BB:CC:DD:EE:02', // on slave
        },
      );

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: meshTopology,
        gatewayName: 'Router',
      );

      expect(result.master.connectedClients.length, 1);
      expect(result.master.connectedClients.first.hostName, 'MasterClient');
      expect(result.slaves.first.connectedClients.length, 1);
      expect(
          result.slaves.first.connectedClients.first.hostName, 'SlaveClient');
    });

    test('uses clientSignalMap as signal fallback for slave clients', () {
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: 'AA:BB:CC:DD:EE:01',
        ),
        buildConnectedDevice(
          macAddress: 'AA:BB:CC:DD:EE:02',
        ),
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'SlaveClient',
          interface_: 'Device.WiFi.Radio.1',
          interfaceType: 'Wi-Fi',
          isActive: true,
          signalStrength: null, // No signal from Hosts
        ),
      ]);

      final meshTopology = MeshTopologyInfo(
        nodes: [
          buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
          buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
        ],
        clientToNodeMap: {
          '11:22:33:44:55:01': 'AA:BB:CC:DD:EE:02',
        },
        clientSignalMap: {
          '11:22:33:44:55:01': -45, // Signal from DataElements
        },
      );

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: meshTopology,
        gatewayName: 'Router',
      );

      final client = result.slaves.first.connectedClients.first;
      expect(client.signalStrength, -45);
    });

    test('uses clientBandSsidMap as band/SSID fallback for slave clients', () {
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: 'AA:BB:CC:DD:EE:01',
        ),
        buildConnectedDevice(
          macAddress: 'AA:BB:CC:DD:EE:02',
        ),
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'SlaveClient',
          interface_: 'Device.WiFi.Radio.1',
          interfaceType: 'Wi-Fi',
          isActive: true,
        ),
      ]);

      final meshTopology = MeshTopologyInfo(
        nodes: [
          buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
          buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
        ],
        clientToNodeMap: {
          '11:22:33:44:55:01': 'AA:BB:CC:DD:EE:02',
        },
        clientBandSsidMap: {
          '11:22:33:44:55:01': (band: '5GHz', ssid: 'HomeNetwork'),
        },
      );

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {}, // No connectionDetailMap for slave client
        meshTopology: meshTopology,
        gatewayName: 'Router',
      );

      final client = result.slaves.first.connectedClients.first;
      expect(client.band, '5GHz');
      expect(client.wifi?.ssidName, 'HomeNetwork');
    });

    test('connectionDetailMap takes precedence over clientBandSsidMap', () {
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: 'AA:BB:CC:DD:EE:01',
        ),
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'MasterClient',
          interface_: 'Device.WiFi.Radio.1',
          interfaceType: 'Wi-Fi',
          isActive: true,
        ),
      ]);

      final meshTopology = MeshTopologyInfo(
        nodes: [buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01')],
        clientToNodeMap: {
          '11:22:33:44:55:01': 'AA:BB:CC:DD:EE:01',
        },
        clientBandSsidMap: {
          '11:22:33:44:55:01': (band: '2.4GHz', ssid: 'OldSSID'),
        },
      );

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {
          '11:22:33:44:55:01':
              ClientConnectionDetail(band: '5GHz', ssidName: 'NewSSID'),
        },
        meshTopology: meshTopology,
        gatewayName: 'Router',
      );

      final client = result.master.connectedClients.first;
      expect(client.band, '5GHz'); // From connectionDetailMap
      expect(client.wifi?.ssidName, 'NewSSID'); // From connectionDetailMap
    });

    // #1686 item 1. A client on an agent has no Hosts rate on FL-WRT 2.0 and
    // no AssociatedDevice row on the controller, so only DataElements BSS.STA
    // gives it a rate.
    group('client rates (#1686)', () {
      const clientMac = '11:22:33:44:55:01';
      MeshNetwork buildWith({
        int? hostsDownlink,
        Map<String, WifiClientUIModel> wifiClientMap = const {},
        ({int? downlink, int? uplink})? dataElements,
      }) =>
          MeshNetworkBuilder.build(
            connectedDevices: ConnectedDevices(items: [
              buildConnectedDevice(macAddress: 'AA:BB:CC:DD:EE:01'),
              buildConnectedDevice(macAddress: 'AA:BB:CC:DD:EE:02'),
              buildConnectedDevice(
                macAddress: clientMac,
                hostName: 'AgentClient',
                interface_: 'Device.WiFi.Radio.1',
                interfaceType: 'Wi-Fi',
                isActive: true,
                lastDataDownlinkRate: hostsDownlink,
              ),
            ]),
            wifiClientMap: wifiClientMap,
            connectionDetailMap: const {},
            meshTopology: MeshTopologyInfo(
              nodes: [
                buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
                buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
              ],
              clientToNodeMap: const {clientMac: 'AA:BB:CC:DD:EE:02'},
              clientRateMap: {
                if (dataElements != null) clientMac: dataElements
              },
            ),
            gatewayName: 'Router',
          );

      test('an agent client takes its rates from DataElements', () {
        final client = buildWith(dataElements: (downlink: 6000, uplink: 24000))
            .slaves
            .first
            .connectedClients
            .first;

        expect(client.downlinkRate, 6000);
        expect(client.uplinkRate, 24000);
      });

      test('the controller AssociatedDevice rate still wins', () {
        final client = buildWith(
          wifiClientMap: {
            clientMac: WifiClientUIModel(
              macAddress: clientMac,
              signalStrength: -50,
              noise: -90,
              lastDataDownlinkRate: 100000,
              lastDataUplinkRate: 50000,
              active: true,
            ),
          },
          dataElements: (downlink: 6000, uplink: 24000),
        ).slaves.first.connectedClients.first;

        expect(client.downlinkRate, 100000);
        expect(client.uplinkRate, 50000);
      });

      // WifiClientUIModel defaults an absent rate to 0; that 0 must not hide
      // the DataElements rate (the shape of #1438, for rates).
      test('a 0 rate from Hosts or AssociatedDevice is no reading', () {
        final client = buildWith(
          hostsDownlink: 0,
          wifiClientMap: {
            clientMac: WifiClientUIModel(
              macAddress: clientMac,
              signalStrength: -50,
              noise: -90,
              lastDataDownlinkRate: 0,
              lastDataUplinkRate: 0,
              active: true,
            ),
          },
          dataElements: (downlink: 6000, uplink: 24000),
        ).slaves.first.connectedClients.first;

        expect(client.downlinkRate, 6000);
        expect(client.uplinkRate, 24000);
      });

      // A row the controller keeps after the client roamed to an agent
      // carries the old link's rate.
      test('an inactive AssociatedDevice row does not supply rates', () {
        final client = buildWith(
          wifiClientMap: {
            clientMac: WifiClientUIModel(
              macAddress: clientMac,
              signalStrength: -50,
              noise: -90,
              lastDataDownlinkRate: 100000,
              lastDataUplinkRate: 50000,
              active: false,
            ),
          },
          dataElements: (downlink: 6000, uplink: 24000),
        ).slaves.first.connectedClients.first;

        expect(client.downlinkRate, 6000);
        expect(client.uplinkRate, 24000);
      });

      test('a Hosts rate still wins', () {
        final client = buildWith(
                hostsDownlink: 300000,
                dataElements: (downlink: 6000, uplink: 24000))
            .slaves
            .first
            .connectedClients
            .first;

        expect(client.downlinkRate, 300000);
        expect(client.uplinkRate, 24000);
      });
    });

    // #1686 item 2. The MLO label lives in mloBands, never in band: band is
    // the key the device filter, analytics and PDF group by.
    group('MLO clients (#1686)', () {
      const clientMac = '11:22:33:44:55:01';
      MeshNetwork buildWith(Map<String, MloClientInfo>? mloClients,
              {List<NodeEntity>? nodes}) =>
          MeshNetworkBuilder.build(
            connectedDevices: ConnectedDevices(items: [
              buildConnectedDevice(macAddress: 'AA:BB:CC:DD:EE:01'),
              buildConnectedDevice(
                macAddress: clientMac,
                hostName: 'iPhone',
                interface_: 'Device.WiFi.Radio.1',
                interfaceType: 'Wi-Fi',
                isActive: true,
              ),
            ]),
            wifiClientMap: const {},
            connectionDetailMap: const {},
            meshTopology: MeshTopologyInfo(
              nodes: nodes ?? [buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01')],
              clientToNodeMap: const {clientMac: 'AA:BB:CC:DD:EE:01'},
              // The BSS.STA row: the band it associated on, the active
              // link's rates (measured: 2.4 GHz row, 5 GHz rates).
              clientBandSsidMap: const {
                clientMac: (band: '2.4GHz', ssid: 'HomeNetwork'),
              },
              clientRateMap: const {
                clientMac: (downlink: 900000, uplink: 800000),
              },
              clientSignalMap: const {clientMac: -70},
              mloClients: mloClients,
            ),
            gatewayName: 'Router',
          );

      ClientDevice only(MeshNetwork n) {
        final clients = n.allClients.where((c) => c.mac == clientMac).toList();
        expect(clients, hasLength(1), reason: 'an MLO client is listed once');
        return clients.single;
      }

      test('an MLO client carries its bands, and keeps its band', () {
        final client = only(buildWith(const {
          clientMac: MloClientInfo(bands: ['2.4GHz', '5GHz']),
        }));

        expect(client.wifi?.mloBands, ['2.4GHz', '5GHz']);
        expect(client.band, '2.4GHz',
            reason: 'band stays the band it associated on');
        expect(client.wifi?.mloUnknown, isFalse);
      });

      test('the active link rates and signal win over the STA row', () {
        final client = only(buildWith(const {
          clientMac: MloClientInfo(
              bands: ['2.4GHz', '5GHz'],
              signalStrength: -56,
              downlinkRate: 960000,
              uplinkRate: 864000),
        }));

        expect(client.downlinkRate, 960000);
        expect(client.uplinkRate, 864000);
        expect(client.signalStrength, -56);
      });

      // No active link yet (the first ~50 s after association): what the
      // STA row reads then is unmeasured, so the values stay empty instead
      // of falling back to it (decided 2026-10-21).
      test('with no active link the signal and rates stay empty', () {
        final client = only(buildWith(const {
          clientMac: MloClientInfo(bands: ['2.4GHz', '5GHz']),
        }));

        expect(client.wifi?.mloBands, ['2.4GHz', '5GHz']);
        expect(client.downlinkRate, isNull);
        expect(client.uplinkRate, isNull);
        expect(client.signalStrength, isNull);
      });

      // The STA row is still the source for a client not on MLO.
      test('a client not on MLO keeps the STA row values', () {
        final client = only(buildWith(const {}));

        expect(client.downlinkRate, 900000);
        expect(client.uplinkRate, 800000);
        expect(client.signalStrength, -70);
      });

      test('a client not on MLO has no MLO bands, and MLO is known', () {
        final client = only(buildWith(const {}));

        expect(client.wifi?.mloBands, isNull);
        expect(client.wifi?.mloUnknown, isFalse);
      });

      // An offline client is on no link, so its MLO state is no question.
      test('an offline client is not marked MLO unknown', () {
        final result = MeshNetworkBuilder.build(
          connectedDevices: ConnectedDevices(items: [
            buildConnectedDevice(macAddress: 'AA:BB:CC:DD:EE:01'),
            buildConnectedDevice(
              macAddress: clientMac,
              interface_: 'Device.WiFi.Radio.1',
              interfaceType: 'Wi-Fi',
              isActive: false,
            ),
          ]),
          wifiClientMap: const {},
          connectionDetailMap: const {},
          meshTopology: MeshTopologyInfo(
            nodes: [buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01')],
            clientToNodeMap: const {},
          ),
          gatewayName: 'Router',
        );

        final client = result.allClients.firstWhere((c) => c.mac == clientMac);
        expect(client.wifi?.mloUnknown, isFalse);
      });

      // The read failed: whether the client is on MLO is not known.
      test('an unread MLD marks MLO unknown', () {
        final client = only(buildWith(null));

        expect(client.wifi?.mloBands, isNull);
        expect(client.wifi?.mloUnknown, isTrue);
      });
    });

    // An unknown band is null, not ''. `''` used to come through from
    // clientBandSsidMap (an SSID known, its band not) and became a nameless
    // bucket in the band filter.
    test('a client whose band is unknown has a null band, not empty', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          buildConnectedDevice(macAddress: 'AA:BB:CC:DD:EE:01'),
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:01',
            interface_: 'Device.WiFi.Radio.1',
            interfaceType: 'Wi-Fi',
            isActive: true,
          ),
        ]),
        wifiClientMap: const {},
        connectionDetailMap: const {},
        meshTopology: MeshTopologyInfo(
          nodes: [buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01')],
          clientToNodeMap: const {'11:22:33:44:55:01': 'AA:BB:CC:DD:EE:01'},
          clientBandSsidMap: const {
            '11:22:33:44:55:01': (band: '', ssid: 'HomeNetwork'),
          },
        ),
        gatewayName: 'Router',
      );

      final client = result.master.connectedClients.first;
      expect(client.band, isNull);
      expect(client.wifi?.ssidName, 'HomeNetwork');
    });

    test(
        'empty-string band/SSID in connectionDetailMap falls back to '
        'clientBandSsidMap', () {
      // Regression: ClientConnectionDetail.band is a non-nullable String that
      // is '' when AP→SSID→radio resolution fails. An empty string must be
      // treated as absent so the DataElements value is used instead.
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: 'AA:BB:CC:DD:EE:01',
        ),
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'MasterClient',
          interface_: 'Device.WiFi.Radio.1',
          interfaceType: 'Wi-Fi',
          isActive: true,
        ),
      ]);

      final meshTopology = MeshTopologyInfo(
        nodes: [buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01')],
        clientToNodeMap: {
          '11:22:33:44:55:01': 'AA:BB:CC:DD:EE:01',
        },
        clientBandSsidMap: {
          '11:22:33:44:55:01': (band: '5GHz', ssid: 'ResolvedSSID'),
        },
      );

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {
          // Present but unresolved → empty strings.
          '11:22:33:44:55:01': ClientConnectionDetail(band: '', ssidName: ''),
        },
        meshTopology: meshTopology,
        gatewayName: 'Router',
      );

      final client = result.master.connectedClients.first;
      expect(client.band, '5GHz'); // Fell back to clientBandSsidMap
      expect(client.wifi?.ssidName, 'ResolvedSSID'); // Fell back
    });

    test('a padded SSID keeps its spaces and does not fall back (#1555)', () {
      // Why this one chain keeps a non-trimming guard while the four identity
      // chains moved to the shared, trimming `nonEmpty`. An SSID may legitimately
      // begin or end with a space — trimming would both change what is displayed
      // and let a real single-space SSID lose the `??` to another source.
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: 'AA:BB:CC:DD:EE:01',
        ),
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'MasterClient',
          interface_: 'Device.WiFi.Radio.1',
          interfaceType: 'Wi-Fi',
          isActive: true,
        ),
      ]);

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {
          '11:22:33:44:55:01':
              ClientConnectionDetail(band: '5GHz', ssidName: ' Home Wi-Fi '),
        },
        meshTopology: MeshTopologyInfo(
          nodes: [buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01')],
          clientToNodeMap: {'11:22:33:44:55:01': 'AA:BB:CC:DD:EE:01'},
          clientBandSsidMap: {
            '11:22:33:44:55:01': (band: '2.4GHz', ssid: 'OtherSSID'),
          },
        ),
        gatewayName: 'Router',
      );

      final client = result.master.connectedClients.first;
      expect(client.wifi?.ssidName, ' Home Wi-Fi ',
          reason: 'the spaces are part of the SSID, not padding to strip');
    });

    test('an all-whitespace SSID is a value, not absence (#1555)', () {
      // The single-space SSID the chain must not trim away. A trimming guard
      // would read it as absent and substitute the DataElements value, showing
      // the client on an SSID it is not associated with.
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: 'AA:BB:CC:DD:EE:01',
        ),
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'MasterClient',
          interface_: 'Device.WiFi.Radio.1',
          interfaceType: 'Wi-Fi',
          isActive: true,
        ),
      ]);

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {
          '11:22:33:44:55:01':
              ClientConnectionDetail(band: '5GHz', ssidName: ' '),
        },
        meshTopology: MeshTopologyInfo(
          nodes: [buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01')],
          clientToNodeMap: {'11:22:33:44:55:01': 'AA:BB:CC:DD:EE:01'},
          clientBandSsidMap: {
            '11:22:33:44:55:01': (band: '2.4GHz', ssid: 'OtherSSID'),
          },
        ),
        gatewayName: 'Router',
      );

      expect(result.master.connectedClients.first.wifi?.ssidName, ' ');
    });

    test('merges multi-interface devices by hostname', () {
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'Laptop',
          interface_: 'Device.WiFi.Radio.1',
          interfaceType: 'Wi-Fi',
          isActive: true,
        ),
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:02',
          hostName: 'Laptop', // Same hostname
          interface_: 'Device.Ethernet.Interface.1',
          interfaceType: 'Ethernet',
          isActive: true,
        ),
      ]);

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      // Should merge into 1 client with additional interfaces
      expect(result.allClients.length, 1);
      expect(result.allClients.first.hostName, 'Laptop');
      expect(result.allClients.first.hasMultipleInterfaces, isTrue);
      expect(result.allClients.first.additionalInterfaces.length, 1);
    });

    // FL-WRT 2.0 serves one Hosts row per MAC and nothing links them, so a
    // device's rows are merged by X_LINKSYS_DetectedName, the name devidentd
    // detected, which no user edit changes (#1719, FWDEV#224). Measured on M60
    // 2.0.3.26101641: one Mac, the Wi-Fi interface on a randomized MAC that
    // sends only "Mac" in DHCP, and the cable's row renamed by the user, so
    // HostName and FriendlyName both differ between the rows.
    test('merges rows that share X_LINKSYS_DetectedName', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: '80:69:1a:13:43:fc',
            instancePath: 'Device.Hosts.Host.1.',
            hostName: 'TW-AUSTINC-MAC',
            interfaceType: 'Ethernet',
            linksysFriendlyName: '筆電有線',
            linksysUserDeviceLocation: '筆電有線',
            linksysDetectedName: 'TW-AUSTINC-MAC',
          ),
          buildConnectedDevice(
            macAddress: 'aa:c8:bf:74:39:f6',
            instancePath: 'Device.Hosts.Host.2.',
            hostName: 'Mac',
            interface_: 'Device.WiFi.Radio.1',
            interfaceType: 'Wi-Fi',
            linksysFriendlyName: 'TW-AUSTINC-MAC',
            linksysDetectedName: 'TW-AUSTINC-MAC',
          ),
        ]),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      final mac = result.allClients.single;
      expect(mac.displayName, '筆電有線',
          reason: 'the name the user gave, from whichever row holds it');
      expect(mac.allMacAddresses,
          unorderedEquals(['80:69:1A:13:43:FC', 'AA:C8:BF:74:39:F6']));
      // devidentd keeps the user's name per MAC, so a rename written to one
      // row would leave the other row showing the old name.
      expect(
        mac.hostInstancePaths,
        unorderedEquals(['Device.Hosts.Host.1.', 'Device.Hosts.Host.2.']),
        reason: 'the device keeps every row it was built from',
      );
      expect(
        mac.hostRowMacs,
        unorderedEquals(['80:69:1A:13:43:FC', 'AA:C8:BF:74:39:F6']),
        reason: 'a rename writes every row of the device, found by MAC',
      );
    });

    // Same rows, same interface, same detected name: only the DHCP HostName
    // differs, so nothing but the grouping key can keep them apart.
    test('rows that differ only in HostName merge', () {
      ConnectedDevice row(String mac, String hostName) => buildConnectedDevice(
            macAddress: mac,
            hostName: hostName,
            interfaceType: 'Ethernet',
            linksysDetectedName: 'Desk PC',
          );
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          row('11:22:33:44:55:01', 'desk-pc'),
          row('11:22:33:44:55:02', 'DESKTOP-7Q2L'),
        ]),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      expect(result.allClients.single.interfaceCount, 2);
    });

    // devidentd can learn a better name later (FWDEV#224: a host's newer
    // mDNS name replaces its old one). The builder keeps no key between
    // builds, so a row whose detected name changed regroups with what it now
    // reads.
    test('a row regroups when its detected name changes between builds', () {
      MeshNetwork buildWith(String wifiName) => MeshNetworkBuilder.build(
            connectedDevices: ConnectedDevices(items: [
              buildConnectedDevice(
                macAddress: '11:22:33:44:55:01',
                hostName: 'Laptop',
                interfaceType: 'Ethernet',
                linksysDetectedName: 'Work laptop',
              ),
              buildConnectedDevice(
                macAddress: '11:22:33:44:55:02',
                hostName: 'Mac',
                interface_: 'Device.WiFi.Radio.1',
                interfaceType: 'Wi-Fi',
                linksysDetectedName: wifiName,
              ),
            ]),
            wifiClientMap: {},
            connectionDetailMap: {},
            meshTopology: MeshTopologyInfo.empty,
            gatewayName: 'Router',
          );

      expect(buildWith('Mac').allClients, hasLength(2));
      expect(buildWith('Work laptop').allClients, hasLength(1));
    });

    // The leaf reads "" until devidentd identifies a host (under 5 s on the
    // bench), and is absent on firmware before feed_premium#61; either way
    // the row merges on HostName, as before.
    test('rows with no detected name merge by HostName', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:01',
            hostName: 'Laptop',
            interfaceType: 'Ethernet',
            linksysDetectedName: '',
          ),
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:02',
            hostName: 'Laptop',
            interface_: 'Device.WiFi.Radio.1',
            interfaceType: 'Wi-Fi',
          ),
        ]),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      expect(result.allClients.single.interfaceCount, 2);
    });

    // Two devices that share a DHCP host name, and that the user gave one
    // name, are still told apart by the names devidentd detected for them:
    // the key is the detected name alone.
    test('rows with different X_LINKSYS_DetectedName stay apart', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:01',
            hostName: 'android',
            interfaceType: 'Ethernet',
            linksysFriendlyName: 'TV',
            linksysUserDeviceLocation: 'TV',
            linksysDetectedName: 'Living room TV',
          ),
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:02',
            hostName: 'android',
            interface_: 'Device.WiFi.Radio.1',
            interfaceType: 'Wi-Fi',
            linksysFriendlyName: 'TV',
            linksysUserDeviceLocation: 'TV',
            linksysDetectedName: 'Bedroom TV',
          ),
        ]),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      expect(result.allClients, hasLength(2));
    });

    // A laptop with Wi-Fi and a cable is two Hosts rows merged into one device.
    // The primary is the active Wi-Fi row, but the user values may sit on the
    // cable's row only, while both rows read the same FriendlyName and so merge
    // (#1719): another client named the Wi-Fi row that way, say. The merged
    // device shows the name and icon the user set on whichever row has them,
    // so a name does not vanish when the primary changes (#1691).
    test('a merged device keeps the user name and icon from any of its rows',
        () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:01',
            instancePath: 'Device.Hosts.Host.5.',
            hostName: 'Laptop',
            interface_: 'Device.WiFi.Radio.1',
            interfaceType: 'Wi-Fi',
            linksysFriendlyName: 'Work laptop',
          ),
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:02',
            instancePath: 'Device.Hosts.Host.6.',
            hostName: 'Laptop',
            interface_: 'Device.Ethernet.Interface.1',
            interfaceType: 'Ethernet',
            linksysFriendlyName: 'Work laptop',
            linksysUserDeviceLocation: 'Work laptop',
            linksysUserDeviceType: '3',
          ),
        ]),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      final laptop = result.allClients.single;
      expect(laptop.mac, '11:22:33:44:55:01', reason: 'Wi-Fi stays primary');
      expect(laptop.userDeviceName, 'Work laptop');
      expect(laptop.userDeviceType, '3');
      expect(laptop.friendlyName, 'Work laptop');
      expect(laptop.hostInstancePaths,
          ['Device.Hosts.Host.5.', 'Device.Hosts.Host.6.'],
          reason: 'every row is kept, primary first');
      expect(laptop.hostRowMacs, ['11:22:33:44:55:01', '11:22:33:44:55:02'],
          reason: 'an edit writes every row, found by MAC, primary first');
    });

    test('a merged device with no user values keeps the primary\'s values', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:01',
            instancePath: 'Device.Hosts.Host.5.',
            hostName: 'Laptop',
            interface_: 'Device.WiFi.Radio.1',
            interfaceType: 'Wi-Fi',
          ),
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:02',
            instancePath: 'Device.Hosts.Host.6.',
            hostName: 'Laptop',
            interface_: 'Device.Ethernet.Interface.1',
            interfaceType: 'Ethernet',
          ),
        ]),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      final laptop = result.allClients.single;
      expect(laptop.userDeviceName, isNull);
      expect(laptop.hostInstancePath, 'Device.Hosts.Host.5.');
    });

    // A client is labelled with the name of the node it is on. On 2.0 the
    // router has no Hosts row and names itself on DeviceInfo (#1691), so that
    // is where the name comes from here.
    test('patches parentNodeName on clients', () {
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'Phone',
          interface_: 'Device.WiFi.Radio.1',
          isActive: true,
        ),
      ]);

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
        systemInfo: buildSystemInfo(userDeviceLocation: 'Living Room Router'),
      );

      expect(
        result.master.connectedClients.first.parentNodeName,
        'Living Room Router',
      );
    });

    test('uses wifiClientMap for signal enrichment on master clients', () {
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'Phone',
          interface_: 'Device.WiFi.Radio.1',
          interfaceType: 'Wi-Fi',
          isActive: true,
          signalStrength: null, // No signal from Hosts
        ),
      ]);

      final wifiClientMap = {
        '11:22:33:44:55:01': WifiClientUIModel(
          macAddress: '11:22:33:44:55:01',
          signalStrength: -50,
          noise: -90,
          lastDataDownlinkRate: 100000,
          lastDataUplinkRate: 50000,
          active: true,
        ),
      };

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: wifiClientMap,
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      final client = result.master.connectedClients.first;
      expect(client.signalStrength, -50);
      expect(client.downlinkRate, 100000);
      expect(client.uplinkRate, 50000);
    });

    // linksys/PrivacyGUI#1438 — a present-but-zero Hosts SignalStrength means
    // "no reading", not 0 dBm. It must be treated as absent so the `??` chain
    // can reach the WifiClient / DataElements sources.
    test('Hosts signalStrength 0 falls through to wifiClient value (#1438)',
        () {
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'Phone',
          interface_: 'Device.WiFi.Radio.1',
          interfaceType: 'Wi-Fi',
          isActive: true,
          signalStrength: 0, // "no reading" from Hosts, not a real 0 dBm
        ),
      ]);

      final wifiClientMap = {
        '11:22:33:44:55:01': WifiClientUIModel(
          macAddress: '11:22:33:44:55:01',
          signalStrength: -50,
          noise: -90,
          lastDataDownlinkRate: 100000,
          lastDataUplinkRate: 50000,
          active: true,
        ),
      };

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: wifiClientMap,
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      final client = result.master.connectedClients.first;
      expect(client.signalStrength, -50,
          reason: 'Hosts 0 must not short-circuit the WifiClient reading');
    });

    // linksys/PrivacyGUI#1438 — a WiFi device with no signal from any source
    // (Hosts 0, no WifiClient, no DataElements) must render as unknown, not as
    // a bar level: signalStrength null → hasSignalDisplay false.
    test('Hosts signalStrength 0 with no other source yields unknown (#1438)',
        () {
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'Phone',
          interface_: 'Device.WiFi.Radio.1',
          interfaceType: 'Wi-Fi',
          isActive: true,
          signalStrength: 0, // "no reading" and nothing anywhere else
        ),
      ]);

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      final client = result.master.connectedClients.first;
      expect(client.signalStrength, isNull,
          reason: 'Hosts 0 with no fallback must normalize to null');
      expect(client.hasSignalDisplay, isFalse,
          reason: 'unknown signal must not render a bar level');
    });

    test('detects WiFi client via interfaceType containing wi-fi', () {
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'Phone',
          interface_: '', // Empty interface
          interfaceType: 'Wi-Fi', // But interfaceType indicates WiFi
          isActive: true,
        ),
      ]);

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      expect(result.master.connectedClients.first.isWifi, isTrue);
    });

    test('detects wired client correctly', () {
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'Desktop',
          interface_: 'Device.Ethernet.Interface.1',
          interfaceType: 'Ethernet',
          isActive: true,
        ),
      ]);

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      expect(result.master.connectedClients.first.isWifi, isFalse);
      expect(
        result.master.connectedClients.first.connectionType,
        ConnectionType.wired,
      );
    });

    test('handles empty connectedDevices gracefully', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: []),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      expect(result.master.deviceId, 'GATEWAY');
      expect(result.slaves, isEmpty);
      expect(result.allClients, isEmpty);
    });

    test('uses gatewayName as fallback when no master device found', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: []),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'MyRouter',
      );

      expect(result.master.hostName, 'MyRouter');
    });

    // Node IDs are normalized by MeshTopologyBuilder and matched by
    // `matches a node to its Hosts row regardless of MAC spelling` above.
    test('normalizes client MAC addresses to uppercase', () {
      final connectedDevices = ConnectedDevices(items: [
        buildConnectedDevice(
          macAddress: 'dc:52:85:5d:d0:7c', // lowercase, as Hosts writes it
          hostName: 'Phone',
          interface_: 'Device.WiFi.Radio.1',
          isActive: true,
        ),
      ]);

      final result = MeshNetworkBuilder.build(
        connectedDevices: connectedDevices,
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      expect(result.allClients.single.mac, 'DC:52:85:5D:D0:7C');
    });

    // Issue #1439: a device whose parent node cannot be resolved must not be
    // attributed to the master. Both orphan shapes — a null parentNodeId (in a
    // mesh network) and a non-null parentNodeId matching no known node — land
    // in the unassigned bucket, flagged isUnattributed.
    group('unattributed (orphan) clients — issue #1439', () {
      ConnectedDevices meshWithOrphans() => ConnectedDevices(items: [
            buildConnectedDevice(
              macAddress: 'AA:BB:CC:DD:EE:01',
              hostName: 'Router',
            ),
            buildConnectedDevice(
              macAddress: 'AA:BB:CC:DD:EE:02',
              hostName: 'Extender',
            ),
            buildConnectedDevice(
              macAddress: '11:22:33:44:55:01',
              hostName: 'AttributedPhone',
              interface_: 'Device.WiFi.Radio.1',
              isActive: true,
            ),
            buildConnectedDevice(
              macAddress: '11:22:33:44:55:02',
              hostName: 'NullParentPhone',
              interface_: 'Device.WiFi.Radio.1',
              isActive: true,
            ),
            buildConnectedDevice(
              macAddress: '11:22:33:44:55:03',
              hostName: 'UnknownParentPhone',
              interface_: 'Device.WiFi.Radio.1',
              isActive: true,
            ),
          ]);

      MeshTopologyInfo meshTopologyWithOrphans() => MeshTopologyInfo(
            nodes: [
              buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
              buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
            ],
            clientToNodeMap: {
              // Attributed to the master (known node).
              '11:22:33:44:55:01': 'AA:BB:CC:DD:EE:01',
              // 55:02 is absent from the map → null parentNodeId (orphan shape A).
              // 55:03 points at a node that is not in `nodes` (orphan shape B).
              '11:22:33:44:55:03': 'GHOST-NODE-ID',
            },
          );

      test(
          'both orphan shapes land in unassignedClients, flagged, and are '
          'NOT on the master', () {
        final result = MeshNetworkBuilder.build(
          connectedDevices: meshWithOrphans(),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: meshTopologyWithOrphans(),
          gatewayName: 'Router',
        );

        // The attributed device is on the master; neither orphan is.
        final masterMacs = result.master.connectedClients.map((c) => c.mac);
        expect(masterMacs, contains('11:22:33:44:55:01'));
        expect(masterMacs, isNot(contains('11:22:33:44:55:02')));
        expect(masterMacs, isNot(contains('11:22:33:44:55:03')));

        // Both orphan shapes are in the unassigned bucket and flagged.
        final unassignedMacs =
            result.unassignedClients.map((c) => c.mac).toSet();
        expect(unassignedMacs,
            containsAll(['11:22:33:44:55:02', '11:22:33:44:55:03']));
        expect(
          result.unassignedClients.every((c) => c.isUnattributed),
          isTrue,
        );

        // …and neither still names a parent. The ghost-parent shape is the one
        // that can: the resolver had already filled parentNodeName in from the
        // unmatched node's model, or from the gateway name when that model is
        // empty. A name surviving here is what makes the device card badge and
        // analytics grouping keep attributing the orphan to a node.
        expect(
          result.unassignedClients.map((c) => c.parentNodeName),
          everyElement(isNull),
          reason: 'an orphan must not name a parent on any surface',
        );

        // The attributed device is not flagged.
        final attributed =
            result.allClients.firstWhere((c) => c.mac == '11:22:33:44:55:01');
        expect(attributed.isUnattributed, isFalse);
      });

      // The orphan predicate must be no broader than the orphan population.
      // clientToNodeMap is written in exactly one place — the DataElements
      // Wi-Fi station loop — so a wired client is absent from it whatever node
      // it is really on, and a null parentNodeId is no evidence about it.
      // Reading it as evidence relabels every wired device in a mesh house as
      // "Unattributed", drops it from the master's client count, and makes it
      // bypass the node filter entirely. An *online Wi-Fi* client missing from
      // the map is genuinely unplaceable, and so is an *offline* client
      // (#2020): it was on one of the nodes and nothing records which.
      test(
          'mesh with an extender: an online wired client stays on the master; '
          'the online Wi-Fi client with no station row and the offline client '
          'are unattributed', () {
        final connectedDevices = ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: 'AA:BB:CC:DD:EE:01',
            hostName: 'Router',
          ),
          buildConnectedDevice(
            macAddress: 'AA:BB:CC:DD:EE:02',
            hostName: 'Extender',
          ),
          // Wi-Fi client with a station row → resolves to the master.
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:01',
            hostName: 'WifiPhone',
            interface_: 'Device.WiFi.Radio.1',
            interfaceType: 'Wi-Fi',
            isActive: true,
          ),
          // Wired desktop on the master: never a Wi-Fi station key.
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:02',
            hostName: 'DesktopPC',
            interface_: 'Device.Ethernet.Interface.1',
            interfaceType: 'Ethernet',
            isActive: true,
          ),
          // Offline tablet: never a Wi-Fi station key.
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:03',
            hostName: 'OldTablet',
            interface_: 'Device.WiFi.Radio.1',
            interfaceType: 'Wi-Fi',
            isActive: false,
          ),
          // Online Wi-Fi client absent from the station map → the real orphan.
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:04',
            hostName: 'OrphanWifiPhone',
            interface_: 'Device.WiFi.Radio.1',
            interfaceType: 'Wi-Fi',
            isActive: true,
          ),
        ]);

        final result = MeshNetworkBuilder.build(
          connectedDevices: connectedDevices,
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: MeshTopologyInfo(
            nodes: [
              buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
              buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
            ],
            clientToNodeMap: const {
              '11:22:33:44:55:01': 'AA:BB:CC:DD:EE:01',
            },
          ),
          gatewayName: 'Router',
        );

        // A real mesh — the standalone-router exemption does not apply here.
        expect(result.slaves, hasLength(1));

        final masterMacs = result.master.connectedClients.map((c) => c.mac);
        expect(
          masterMacs,
          containsAll([
            '11:22:33:44:55:01', // Wi-Fi, resolved
            '11:22:33:44:55:02', // wired
          ]),
          reason: 'an online wired client is no orphan in a mesh either',
        );
        expect(masterMacs, isNot(contains('11:22:33:44:55:03')),
            reason: 'an offline client is not claimed for the master (#2020)');
        expect(
          result.master.connectedClients.every((c) => !c.isUnattributed),
          isTrue,
        );

        // Two unattributed clients: the online Wi-Fi client with no station
        // row, and the offline tablet (#2020). The wired desktop is not one.
        expect(result.unassignedClients.map((c) => c.mac),
            unorderedEquals(['11:22:33:44:55:03', '11:22:33:44:55:04']));
        expect(result.unassignedClients.every((c) => c.isUnattributed), isTrue);
      });

      test('non-mesh null-parent clients stay on the master (not orphans)', () {
        final connectedDevices = ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:01',
            hostName: 'Phone',
            interface_: 'Device.WiFi.Radio.1',
            isActive: true,
          ),
        ]);

        final result = MeshNetworkBuilder.build(
          connectedDevices: connectedDevices,
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: MeshTopologyInfo.empty, // non-mesh
          gatewayName: 'Router',
        );

        expect(result.unassignedClients, isEmpty);
        expect(result.master.connectedClients.map((c) => c.mac),
            contains('11:22:33:44:55:01'));
        expect(
          result.master.connectedClients.every((c) => !c.isUnattributed),
          isTrue,
        );
      });

      // A standalone router that supports DataElements reports a single
      // (master) node, so `meshTopology.nodes` is non-empty even though there
      // is no extender. Such a network is NOT a mesh (no slaves), so its
      // null-parent clients — every wired and every offline client, which are
      // never Wi-Fi STA keys in clientToNodeMap — must stay on the master, not
      // be swept into the unassigned bucket. Guards against classifying a
      // single-router-with-DataElements network as a mesh via nodes.isNotEmpty.
      test(
          'standalone DataElements router (no slaves): wired/offline '
          'null-parent clients stay on the master, not unattributed', () {
        final connectedDevices = ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: 'AA:BB:CC:DD:EE:01',
            hostName: 'Router',
          ),
          // Wi-Fi client with an STA row → resolves to the master.
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:01',
            hostName: 'WifiPhone',
            interface_: 'Device.WiFi.Radio.1',
            interfaceType: 'Wi-Fi',
            isActive: true,
          ),
          // Wired desktop: never a Wi-Fi STA key → null parentNodeId.
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:02',
            hostName: 'DesktopPC',
            interface_: 'Device.Ethernet.Interface.1',
            interfaceType: 'Ethernet',
            isActive: true,
          ),
          // Offline tablet: never a Wi-Fi STA key → null parentNodeId.
          buildConnectedDevice(
            macAddress: '11:22:33:44:55:03',
            hostName: 'OldTablet',
            interface_: 'Device.WiFi.Radio.1',
            interfaceType: 'Wi-Fi',
            isActive: false,
          ),
        ]);

        // DataElements present, but only the master node (no slaves).
        final meshTopology = MeshTopologyInfo(
          nodes: [buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01')],
          clientToNodeMap: {
            '11:22:33:44:55:01': 'AA:BB:CC:DD:EE:01', // Wi-Fi STA on master
          },
        );

        final result = MeshNetworkBuilder.build(
          connectedDevices: connectedDevices,
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: meshTopology,
          gatewayName: 'Router',
        );

        // No slaves → not a mesh → nothing is unattributed.
        expect(result.slaves, isEmpty);
        expect(result.unassignedClients, isEmpty);

        // All three clients are on the master, none flagged.
        final masterMacs = result.master.connectedClients.map((c) => c.mac);
        expect(
          masterMacs,
          containsAll([
            '11:22:33:44:55:01',
            '11:22:33:44:55:02',
            '11:22:33:44:55:03',
          ]),
        );
        expect(
          result.master.connectedClients.every((c) => !c.isUnattributed),
          isTrue,
        );
      });
    });

    // #1688 item 2 — a wired client goes under the node whose neighbor table
    // lists it. The three cases, and what changed for each:
    //
    //   listed by exactly one node   → under that node (was: on the master)
    //   listed by two or more nodes  → unattributed   (was: on the master)
    //   listed by no node            → on the master  (unchanged)
    //
    // MeshTopologyBuilder.wiredClientAttribution decides which case a MAC is;
    // these tests pin what the builder does with each.
    group('wired clients under their node (#1688 item 2)', () {
      MeshTopologyInfo topology({
        Map<String, String> wired = const {},
        Set<String> ambiguous = const {},
        Map<String, String> wifi = const {},
      }) =>
          MeshTopologyInfo(
            nodes: [
              buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
              buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
            ],
            clientToNodeMap: wifi,
            wiredClientToNodeMap: wired,
            ambiguousWiredClients: ambiguous,
          );

      ConnectedDevice desktop({bool isActive = true}) => buildConnectedDevice(
            macAddress: '00:E0:4C:68:08:2D',
            hostName: 'Desktop',
            interface_: 'Device.Ethernet.Interface.1',
            interfaceType: 'Ethernet',
            isActive: isActive,
          );

      MeshNetwork buildWith(MeshTopologyInfo meshTopology, ConnectedDevice d) =>
          MeshNetworkBuilder.build(
            connectedDevices: ConnectedDevices(items: [d]),
            wifiClientMap: {},
            connectionDetailMap: {},
            meshTopology: meshTopology,
            gatewayName: 'Router',
          );

      test('a wired client one node lists is under that node', () {
        final result = buildWith(
          topology(wired: {'00:E0:4C:68:08:2D': 'AA:BB:CC:DD:EE:02'}),
          desktop(),
        );

        final slaveClients = result.slaves.single.connectedClients;
        expect(slaveClients.map((c) => c.mac), ['00:E0:4C:68:08:2D']);
        expect(slaveClients.single.isUnattributed, isFalse);
        expect(result.master.connectedClients, isEmpty);
      });

      test('a wired client two nodes list is unattributed', () {
        final result = buildWith(
          topology(ambiguous: {'00:E0:4C:68:08:2D'}),
          desktop(),
        );

        expect(
            result.unassignedClients.map((c) => c.mac), ['00:E0:4C:68:08:2D']);
        expect(result.unassignedClients.single.isUnattributed, isTrue);
        expect(result.master.connectedClients, isEmpty);
      });

      // The forwarding table keeps an unplugged client ~300 s, so the listing
      // is not liveness. An offline client two nodes still list is not
      // claimed to be anywhere: it is offline on a mesh, so its node is
      // unknown (#2020), not the master.
      test('an offline wired client two nodes list is not on the master', () {
        final result = buildWith(
          topology(ambiguous: {'00:E0:4C:68:08:2D'}),
          desktop(isActive: false),
        );

        expect(result.master.connectedClients, isEmpty);
        expect(result.unassignedClients.single.mac, '00:E0:4C:68:08:2D');
        expect(result.unassignedClients.single.isUnattributed, isTrue);
      });

      test('a wired client no node lists stays on the master', () {
        final result = buildWith(topology(), desktop());

        expect(result.master.connectedClients.map((c) => c.mac),
            ['00:E0:4C:68:08:2D']);
        expect(result.unassignedClients, isEmpty);
      });

      test('a Wi-Fi station entry wins over a wired listing', () {
        final result = buildWith(
          topology(
            wifi: {'00:E0:4C:68:08:2D': 'AA:BB:CC:DD:EE:01'},
            wired: {'00:E0:4C:68:08:2D': 'AA:BB:CC:DD:EE:02'},
          ),
          desktop(),
        );

        expect(result.master.connectedClients.map((c) => c.mac),
            ['00:E0:4C:68:08:2D']);
        expect(result.slaves.single.connectedClients, isEmpty);
      });
    });

    // #1430 — node liveness, under #1688's rule that the online nodes come from
    // DataElements.
    //
    // FL-WRT 2.0 has no `DeviceRole` on Hosts, so a row says nothing about
    // being a node except through the firmware's node marker,
    // `X_LINKSYS_IsMeshNode`. An offline node is built from that marker (#1443,
    // the "an offline extender" group). These tests pin the online side, and a
    // row without the marker staying out of the nodes.
    group('node liveness (#1430, under #1688)', () {
      test('every agent DataElements reports is built online', () {
        final result = MeshNetworkBuilder.build(
          connectedDevices: ConnectedDevices(items: [
            buildConnectedDevice(
              macAddress: 'AA:BB:CC:DD:EE:02',
              hostName: 'Extender',
            ),
          ]),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: MeshTopologyInfo(
            nodes: [
              buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
              buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
            ],
            clientToNodeMap: const {},
          ),
          gatewayName: 'Router',
        );

        final slave = result.slaves.single;
        expect(slave.livenessKnown, isTrue);
        expect(slave.dataElementsId, 'AA:BB:CC:DD:EE:02');
        expect(slave.isOnline, isTrue);
        expect(result.master.isOnline, isTrue);
      });

      // AC5b: liveness is DataElements membership, never the Hosts row's
      // `Active`. #1430's bench measured node rows reading `Active=0` while the
      // node was up, so isActive:false is the case to pin.
      test('a node whose Hosts row reads Active=0 is still online (AC5b)', () {
        final result = MeshNetworkBuilder.build(
          connectedDevices: ConnectedDevices(items: [
            buildConnectedDevice(
              macAddress: 'AA:BB:CC:DD:EE:02',
              hostName: 'Extender',
              isActive: false,
            ),
          ]),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: MeshTopologyInfo(
            nodes: [
              buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
              buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
            ],
            clientToNodeMap: const {},
          ),
          gatewayName: 'Router',
        );

        expect(result.slaves.single.isOnline, isTrue);
        // An Active=0 node row is still the node's, not a client.
        expect(result.allClients, isEmpty);
      });

      // The single-extender house with its extender powered off, on firmware
      // without the node marker: DataElements lists only the controller, and
      // the extender's lingering Hosts row reads `X_LINKSYS_IsMeshNode` null,
      // so nothing marks it as a node and it is not built as one. It reads as
      // an offline client, as every unmarked inactive row does (#2020).
      // FL-WRT 2.0 serves the marker (linksys/feed_usp hostmngr 9001), so a
      // former node is recognised there.
      test(
          'an agent DataElements no longer reports, with no node marker, is '
          'not built as a node', () {
        final result = MeshNetworkBuilder.build(
          connectedDevices: ConnectedDevices(items: [
            buildConnectedDevice(
              macAddress: 'AA:BB:CC:DD:EE:02',
              hostName: 'Extender',
              isActive: false,
            ),
          ]),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: MeshTopologyInfo(
            nodes: [buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01')],
            clientToNodeMap: const {},
          ),
          gatewayName: 'Router',
        );

        expect(result.slaves, isEmpty);
        expect(result.allClients.single.isActive, isFalse,
            reason: 'an unmarked row is an offline client, not a node');
      });
    });

    // #1555 AC4 — the controller row's identity fields describe prplMesh, not
    // the product.
    //
    // Measured on the bench, `Device.WiFi.DataElements.Network.Device.1.` (the
    // controller's own row) reports the four strings asserted below. They are
    // not wrong data to be fixed upstream; they are prplMesh answering
    // truthfully about itself. `system_info` is the router describing the
    // *product* over the same session, so it wins for the master — and only for
    // the master, since a remote agent has no `system_info` to check against
    // (`_buildSlaveNode` deliberately keeps DataElements first).
    //
    // This was latent before #1555: `DataElementsNetwork.fetch()` threw on this
    // firmware, so `masterMeshInfo` was always null and nobody ever saw the
    // placeholders. Regenerating the definition is what makes the ordering
    // load-bearing, which is why it is pinned in the same change.
    group('master identity fields prefer system_info (#1555 AC4)', () {
      // Verbatim from the bench. `SoftwareVersion` is the prplMesh release
      // (2026.6.4), not the firmware build — the most misleading of the four,
      // since it looks like a plausible version number in the UI.
      const prplManufacturer = 'qcom';
      const prplModel = 'Qualcomm Technologies, Inc. IP';
      const prplSerial = 'prplmesh12345';
      const prplSoftware = '2026.6.4';

      ConnectedDevices masterOnly() => ConnectedDevices(items: [
            buildConnectedDevice(
              macAddress: 'AA:BB:CC:DD:EE:01',
              hostName: 'Router',
            ),
          ]);

      MeshTopologyInfo topologyWithPlaceholders() => MeshTopologyInfo(
            nodes: [
              buildMasterNode(
                deviceId: 'AA:BB:CC:DD:EE:01',
                model: prplModel,
                manufacturer: prplManufacturer,
                serialNumber: prplSerial,
                softwareVersion: prplSoftware,
              ),
            ],
            clientToNodeMap: const {},
          );

      test('system_info wins over the DataElements placeholders', () {
        final result = MeshNetworkBuilder.build(
          connectedDevices: masterOnly(),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: topologyWithPlaceholders(),
          gatewayName: 'Router',
          systemInfo: buildSystemInfo(),
        );

        expect(result.master.model, 'MR7500');
        expect(result.master.manufacturer, 'Linksys');
        expect(result.master.serialNumber, 'SN-REAL-12345');
        expect(result.master.softwareVersion, '2.0.1.216125');
      });

      test('none of the four placeholders reaches the master', () {
        final result = MeshNetworkBuilder.build(
          connectedDevices: masterOnly(),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: topologyWithPlaceholders(),
          gatewayName: 'Router',
          systemInfo: buildSystemInfo(),
        );

        // Asserted as a set rather than field-by-field so that adding a fifth
        // identity field without ordering it correctly reds this test too.
        final shown = {
          result.master.model,
          result.master.manufacturer,
          result.master.serialNumber,
          result.master.softwareVersion,
        };
        for (final placeholder in [
          prplManufacturer,
          prplModel,
          prplSerial,
          prplSoftware,
        ]) {
          expect(shown, isNot(contains(placeholder)),
              reason: '"$placeholder" is prplMesh describing itself and must '
                  'never reach node detail');
        }
      });

      // The reason the chain is `nonEmpty(...) ?? nonEmpty(...)` and not a bare
      // `??`. `system_info` fields are non-nullable Strings that are '' on a
      // router that did not answer them, and '' is a perfectly good value to
      // `??`, so a bare chain would show an empty model instead of falling
      // through — and an empty string is indistinguishable from "no data" on
      // screen, which is how this would ship unnoticed.
      test('an empty system_info field falls through to DataElements', () {
        final result = MeshNetworkBuilder.build(
          connectedDevices: masterOnly(),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: topologyWithPlaceholders(),
          gatewayName: 'Router',
          systemInfo: buildSystemInfo(
            modelName: '',
            manufacturer: '',
            serialNumber: '',
            softwareVersion: '',
          ),
        );

        // Placeholders are the wrong answer, but they are the only answer left;
        // the point here is that the `??` hole is closed, not that the values
        // are good.
        expect(result.master.model, prplModel);
        expect(result.master.manufacturer, prplManufacturer);
        expect(result.master.serialNumber, prplSerial);
        expect(result.master.softwareVersion, prplSoftware);
      });

      // And the reason the shared `nonEmpty` trims. A whitespace-only value is
      // non-empty, so it *wins* the `??` and lands a blank-looking model on the
      // master while the real value from DataElements is never consulted — the
      // same silent failure as the row above, one space further along. The
      // builder's own non-trimming copy of this guard let it through until #1555
      // replaced it with the shared one.
      test('a whitespace-only system_info field falls through too', () {
        final result = MeshNetworkBuilder.build(
          connectedDevices: masterOnly(),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: topologyWithPlaceholders(),
          gatewayName: 'Router',
          systemInfo: buildSystemInfo(
            modelName: ' ',
            manufacturer: '\t',
            serialNumber: '   ',
            softwareVersion: '\n',
          ),
        );

        expect(result.master.model, prplModel);
        expect(result.master.manufacturer, prplManufacturer);
        expect(result.master.serialNumber, prplSerial);
        expect(result.master.softwareVersion, prplSoftware);
      });

      // A real value keeps winning, padding and all — trimming is what the chain
      // decides on, not what it stores.
      test('a padded system_info field still wins, trimmed', () {
        final result = MeshNetworkBuilder.build(
          connectedDevices: masterOnly(),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: topologyWithPlaceholders(),
          gatewayName: 'Router',
          systemInfo: buildSystemInfo(modelName: '  MR7500 '),
        );

        expect(result.master.model, 'MR7500');
      });

      test('with neither source the fields are empty, never null', () {
        final result = MeshNetworkBuilder.build(
          connectedDevices: masterOnly(),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: MeshTopologyInfo.empty,
          gatewayName: 'Router',
        );

        expect(result.master.model, isEmpty);
        expect(result.master.manufacturer, isEmpty);
        expect(result.master.serialNumber, isEmpty);
        expect(result.master.softwareVersion, isEmpty);
      });

      // The mirror image, and the reason the two builders differ. A slave has
      // no `system_info` of its own, so DataElements is the only source it has
      // — swapping `_buildSlaveNode`'s order to match the master's would leave
      // every extender's model blank.
      test('a slave still takes its model from DataElements', () {
        final connectedDevices = ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: 'AA:BB:CC:DD:EE:01',
            hostName: 'Router',
          ),
          buildConnectedDevice(
            macAddress: 'AA:BB:CC:DD:EE:02',
            hostName: 'Extender',
          ),
        ]);

        final result = MeshNetworkBuilder.build(
          connectedDevices: connectedDevices,
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: MeshTopologyInfo(
            nodes: [
              buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
              buildSlaveNode(
                deviceId: 'AA:BB:CC:DD:EE:02',
                model: 'MX5500',
              ),
            ],
            clientToNodeMap: const {},
          ),
          gatewayName: 'Router',
          // Present, and describing the *router* — it must not leak onto the
          // extender.
          systemInfo: buildSystemInfo(),
        );

        expect(result.slaves.single.model, 'MX5500');
        expect(result.master.model, 'MR7500');
      });
    });

    // FL-WRT 2.0 serves a client's identity from devidentd under the
    // X_LINKSYS_ prefix (FWDEV#207). A leaf it has not identified reads "",
    // never absent, so "" is what has to fall back.
    group('client identity from X_LINKSYS_ leaves (#1693)', () {
      ClientDevice buildOne(ConnectedDevice host) => MeshNetworkBuilder.build(
            connectedDevices: ConnectedDevices(items: [host]),
            wifiClientMap: {},
            connectionDetailMap: {},
            meshTopology: MeshTopologyInfo.empty,
            gatewayName: 'Router',
          ).allClients.single;

      test('carries the firmware values onto the client', () {
        final client = buildOne(buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'iPhone',
          interface_: 'Device.WiFi.Radio.1',
          linksysManufacturer: 'Apple',
          linksysModelName: 'iPhone',
          linksysOperatingSystem: 'iOS',
          linksysDeviceType: 'Phone',
          linksysFriendlyName: "Austin's iPhone",
          linksysUserDeviceType: 'Tablet',
        ));

        expect(client.manufacturer, 'Apple');
        expect(client.modelName, 'iPhone');
        expect(client.operatingSystem, 'iOS');
        expect(client.deviceType, 'Phone');
        expect(client.userDeviceType, 'Tablet');
        expect(client.friendlyName, "Austin's iPhone");
        expect(client.displayName, "Austin's iPhone");
      });

      test('a leaf reading "" leaves the field null, so the name is HostName',
          () {
        final client = buildOne(buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'android-1a2b3c',
          interface_: 'Device.WiFi.Radio.1',
          linksysManufacturer: '',
          linksysModelName: '',
          linksysOperatingSystem: '',
          linksysDeviceType: '',
          linksysFriendlyName: '',
          linksysUserDeviceType: '',
        ));

        expect(client.manufacturer, isNull);
        expect(client.modelName, isNull);
        expect(client.operatingSystem, isNull);
        expect(client.deviceType, isNull);
        expect(client.userDeviceType, isNull);
        expect(client.friendlyName, isNull);
        expect(client.displayName, 'android-1a2b3c');
      });

      test('a host the firmware has not identified classifies as today', () {
        OuiLookup.initializeForTesting(const {'001422': 'Dell Inc.'});
        addTearDown(OuiLookup.reset);

        final client = buildOne(buildConnectedDevice(
          macAddress: '00:14:22:12:34:56',
          hostName: 'PlayStation5',
          interface_: 'Device.WiFi.Radio.1',
          linksysManufacturer: '',
          linksysDeviceType: '',
          linksysFriendlyName: '',
          linksysUserDeviceType: '',
        ));

        expect(DeviceClassifier.classifyClient(client),
            DeviceCategory.gameConsole);
        expect(DeviceClassifier.manufacturerOf(client), 'Dell Inc.');
      });

      // The detail page edits the name the user gave (#1691), which is not
      // FriendlyName: that is the firmware's pick of several names.
      test('carries the name the user gave, apart from FriendlyName', () {
        final client = buildOne(buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          interface_: 'Device.WiFi.Radio.1',
          linksysFriendlyName: 'Living room TV',
          linksysUserDeviceLocation: 'Living room TV',
        ));
        expect(client.userDeviceName, 'Living room TV');

        final unnamed = buildOne(buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          interface_: 'Device.WiFi.Radio.1',
          linksysFriendlyName: 'android-1a2b',
          linksysUserDeviceLocation: '',
        ));
        expect(unnamed.userDeviceName, isNull);
      });

      test('the unprefixed 1.0 leaves are not read', () {
        final client = buildOne(buildConnectedDevice(
          macAddress: '11:22:33:44:55:01',
          hostName: 'host',
          interface_: 'Device.WiFi.Radio.1',
          friendlyName: 'Old Name',
          manufacturer: 'Old Maker',
          modelName: 'Old Model',
          operatingSystem: 'Old OS',
        ));

        expect(client.friendlyName, isNull);
        expect(client.manufacturer, isNull);
        expect(client.modelName, isNull);
        expect(client.operatingSystem, isNull);
        expect(client.displayName, 'host');
      });
    });

    // Data used (#1927): FL-WRT 2.0 counts per Hosts row in WANStats, the
    // bytes the row's MAC exchanged through the router. Counters from the
    // 2026-11-24 14:34 bench read (2.0.4.26112201): the wired Mac.
    group('data used from WANStats (#1927)', () {
      test('carries a row\'s counters onto the client', () {
        final client = MeshNetworkBuilder.build(
          connectedDevices: ConnectedDevices(items: [
            buildConnectedDevice(
              macAddress: '80:69:1a:13:43:fc',
              hostName: 'TW-AUSTINC-MAC',
              interfaceType: 'Ethernet',
              wanStatsBytesReceived: 114924318,
              wanStatsBytesSent: 9985679,
            ),
          ]),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: MeshTopologyInfo.empty,
          gatewayName: 'Router',
        ).allClients.single;

        expect(client.totalBytesReceived, 114924318);
        expect(client.totalBytesSent, 9985679);
      });

      // One device on a cable and on Wi-Fi is two rows, each with its own
      // counters, merged by the name devidentd detected (#1719).
      test('a merged device adds up the counters of every row', () {
        final client = MeshNetworkBuilder.build(
          connectedDevices: ConnectedDevices(items: [
            buildConnectedDevice(
              macAddress: '80:69:1a:13:43:fc',
              instancePath: 'Device.Hosts.Host.1.',
              hostName: 'TW-AUSTINC-MAC',
              interfaceType: 'Ethernet',
              linksysDetectedName: 'TW-AUSTINC-MAC',
              wanStatsBytesReceived: 114924318,
              wanStatsBytesSent: 9985679,
            ),
            buildConnectedDevice(
              macAddress: 'aa:c8:bf:74:39:f6',
              instancePath: 'Device.Hosts.Host.2.',
              hostName: 'Mac',
              interface_: 'Device.WiFi.Radio.1',
              interfaceType: 'Wi-Fi',
              linksysDetectedName: 'TW-AUSTINC-MAC',
              wanStatsBytesReceived: 2000000,
              wanStatsBytesSent: 300000,
            ),
          ]),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: MeshTopologyInfo.empty,
          gatewayName: 'Router',
        ).allClients.single;

        expect(client.interfaceCount, 2);
        expect(client.totalBytesReceived, 116924318);
        expect(client.totalBytesSent, 10285679);
      });
    });

    // The router's own name (#1691). The controller has no Hosts row, so its
    // name is on DeviceInfo, and only X_LINKSYS_UserDeviceLocation is written.
    // Measured on 2.0.3.26101472: writing the location leaves FriendlyName
    // "", so the app, not the firmware, puts the location first.
    group('master name from DeviceInfo (#1691)', () {
      MasterNode buildMaster(SystemInfoUIModel systemInfo) =>
          MeshNetworkBuilder.build(
            connectedDevices: const ConnectedDevices(items: []),
            wifiClientMap: {},
            connectionDetailMap: {},
            meshTopology: MeshTopologyInfo.empty,
            gatewayName: 'M60',
            systemInfo: systemInfo,
          ).master;

      test('the location the user gave is the name', () {
        final master = buildMaster(buildSystemInfo(
          userDeviceLocation: 'Office',
          friendlyName: 'Main router',
        ));
        expect(master.userDeviceLocation, 'Office');
        expect(master.displayName, 'Office');
      });

      test('with no location, DeviceInfo.FriendlyName is the name', () {
        final master =
            buildMaster(buildSystemInfo(friendlyName: 'Main router'));
        expect(master.userDeviceLocation, isNull);
        expect(master.displayName, 'Main router');
      });

      test('with neither, DeviceInfo.HostName is the name (#1751)', () {
        // As an agent with no user name shows its host name. The model is the
        // same on every unit of it, so it does not tell two routers apart.
        final master = buildMaster(
            buildSystemInfo(modelName: 'M60', hostName: 'Linksys12345'));
        expect(master.hostName, 'Linksys12345');
        expect(master.displayName, 'Linksys12345');
      });

      test('the user name and FriendlyName still come before the host name',
          () {
        expect(
          buildMaster(buildSystemInfo(
            userDeviceLocation: 'Office',
            hostName: 'Linksys12345',
          )).displayName,
          'Office',
        );
        expect(
          buildMaster(buildSystemInfo(
            friendlyName: 'Main router',
            hostName: 'Linksys12345',
          )).displayName,
          'Main router',
        );
      });

      test('with no host name either, the model is the name', () {
        final master = buildMaster(buildSystemInfo(modelName: 'M60'));
        expect(master.displayName, 'M60');
      });

      test('an empty host name falls through to the model', () {
        // The service maps "" to null; this guards the builder on its own.
        // `hostName` is asserted, not only `displayName`: `displayName` skips an
        // empty host name by itself, so it reads the model either way. The
        // field is what the rename dialog shows as the name an empty field
        // falls back to (`detectedName: node.hostName ?? node.model`), and `??`
        // does not pass over "", so an empty one would leave that hint blank.
        final master =
            buildMaster(buildSystemInfo(modelName: 'M60', hostName: ''));
        expect(master.hostName, 'M60');
        expect(master.displayName, 'M60');
      });
    });
  });

  // #1838: FL-WRT 2.0 has reported IPAddress 0.0.0.0 with no IPv4 rows, for a
  // wired client that held an address and for an agent's backhaul station.
  // That is no address, for clients and nodes alike.
  group('MeshNetworkBuilder.build — a Hosts IPAddress that is no address', () {
    MeshNetwork buildWith(List<ConnectedDevice> rows) =>
        MeshNetworkBuilder.build(
          connectedDevices: ConnectedDevices(items: rows),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: MeshTopologyInfo(
            nodes: [
              buildMasterNode(deviceId: 'AA:BB:CC:DD:EE:01'),
              buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:02'),
            ],
            clientToNodeMap: const {},
          ),
          gatewayName: 'Router',
        );

    test('a client reporting 0.0.0.0 has no IPv4', () {
      final result = buildWith([
        buildConnectedDevice(
            macAddress: '11:22:33:44:55:01', ipAddress: '0.0.0.0'),
      ]);

      final client = result.master.connectedClients.single;
      expect(client.ip, '');
      expect(client.ipAddress, isNull);
    });

    test('so does one in another reserved range, or a malformed one', () {
      for (final ip in ['0.1.2.3', '127.0.0.1', '255.255.255.255', 'n/a']) {
        final result = buildWith([
          buildConnectedDevice(macAddress: '11:22:33:44:55:01', ipAddress: ip),
        ]);
        expect(result.master.connectedClients.single.ip, '', reason: ip);
      }
    });

    test('a host address is kept, trimmed', () {
      final result = buildWith([
        buildConnectedDevice(
            macAddress: '11:22:33:44:55:01', ipAddress: ' 192.168.1.60 '),
      ]);

      expect(result.master.connectedClients.single.ip, '192.168.1.60');
    });

    test('an agent whose own row reports 0.0.0.0 has no LAN address', () {
      final result = buildWith([
        buildConnectedDevice(
            macAddress: 'AA:BB:CC:DD:EE:02', ipAddress: '0.0.0.0'),
      ]);

      expect(result.slaves.single.ipAddress, isNull);
    });

    test('the router, if it has a Hosts row reporting 0.0.0.0, has none', () {
      final result = buildWith([
        buildConnectedDevice(
            macAddress: 'AA:BB:CC:DD:EE:01', ipAddress: '0.0.0.0'),
      ]);

      expect(result.master.ipAddress, isNull);
    });

    test('an agent with a host address keeps it', () {
      final result = buildWith([
        buildConnectedDevice(
            macAddress: 'AA:BB:CC:DD:EE:02', ipAddress: '192.168.1.189'),
      ]);

      expect(result.slaves.single.ipAddress, '192.168.1.189');
    });
  });

  // #1443. On FL-WRT 2.0 a powered-off agent leaves DataElements about 130 s
  // after its last contact, while its Hosts row stays. Firmware marks that row
  // `X_LINKSYS_IsMeshNode` (linksys/feed_usp#89), so a marked row no
  // DataElements node matches is built as an offline extender, active or not.
  // The values are the 2026-11-23 bench (controller 2.0.4.26112201, one Wi-Fi
  // agent).
  group('MeshNetworkBuilder.build — an offline extender (#1443)', () {
    const controllerMac = 'AA:BB:CC:DD:EE:01';
    const agentMac = 'aa:bb:cc:dd:ee:08';
    final wentOffline = DateTime.utc(2026, 11, 23, 9, 10, 8);

    MeshNetwork buildWith(
      List<ConnectedDevice> rows, {
      List<NodeEntity>? nodes,
      Map<String, String> clientToNodeMap = const {},
    }) =>
        MeshNetworkBuilder.build(
          connectedDevices: ConnectedDevices(items: rows),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: MeshTopologyInfo(
            nodes: nodes ?? [buildMasterNode(deviceId: controllerMac)],
            clientToNodeMap: clientToNodeMap,
          ),
          gatewayName: 'Router',
        );

    ConnectedDevice agentRow({
      bool? isMeshNode = true,
      bool isActive = false,
      DateTime? activeLastChange,
      String interface_ = '',
      String instancePath = 'Device.Hosts.Host.4.',
      String? friendlyName = 'Linksys67890',
      String? userDeviceLocation,
    }) =>
        buildConnectedDevice(
          macAddress: agentMac,
          instancePath: instancePath,
          interface_: interface_,
          isActive: isActive,
          linksysIsMeshNode: isMeshNode,
          activeLastChange: activeLastChange ?? wentOffline,
          linksysFriendlyName: friendlyName,
          linksysUserDeviceLocation: userDeviceLocation,
        );

    test('a marked row no node matches is an offline extender', () {
      final result = buildWith([agentRow()]);

      expect(result.slaves, hasLength(1));
      final slave = result.slaves.single;
      expect(slave.isOnline, isFalse);
      expect(slave.dataElementsId, isNull);
      // Upper-cased, as MeshTopologyBuilder gives every DataElements ID: one
      // node keeps one ID as it goes offline and comes back.
      expect(slave.deviceId, agentMac.toUpperCase());
      expect(slave.offlineSince, wentOffline);
      expect(slave.backhaul, BackhaulInfo.none);
      expect(slave.connectedClients, isEmpty);
      expect(slave.actions, isEmpty,
          reason: 'node commands go through DataElements, which no longer '
              'lists the node');
      expect(result.allClients, isEmpty,
          reason: 'the row is the node\'s, not also a client');
    });

    test('takes the name an online agent shows, but offers no rename', () {
      final slave = buildWith([
        agentRow(friendlyName: 'Office', userDeviceLocation: 'Office'),
      ]).slaves.single;

      expect(slave.displayName, 'Office');
      expect(slave.userDeviceName, 'Office');
      // An offline node is offered no rename, so it carries no row to write.
      expect(slave.hostInstancePath, isNull);
    });

    test('carries no address, though the row may still hold the last one', () {
      final slave = buildWith([
        buildConnectedDevice(
          macAddress: agentMac,
          ipAddress: '192.168.1.189',
          isActive: false,
          linksysIsMeshNode: true,
          activeLastChange: wentOffline,
        ),
      ]).slaves.single;

      expect(slave.ipAddress, isNull);
      expect(slave.ipv6Addresses, isEmpty);
    });

    // A marked row that answers on the LAN is a node on its way back: a reset
    // node wired to the controller joins by itself, and a restarting node is
    // on the LAN before DataElements lists it. It reads offline, not as a
    // client. Its `ActiveLastChange` is when it came back, not when it left,
    // so it carries no stamp and the duration reads unknown.
    test('a marked row that is active is an offline extender with no stamp',
        () {
      final cameBack = DateTime.utc(2026, 11, 23, 9, 25, 37);
      final result = buildWith([
        agentRow(
          isActive: true,
          activeLastChange: cameBack,
          interface_: 'Device.Ethernet.Interface.2',
        ),
      ]);

      expect(result.slaves, hasLength(1));
      expect(result.slaves.single.isOnline, isFalse);
      expect(result.slaves.single.offlineSince, isNull,
          reason: 'the stamp is when it came back onto the LAN');
      expect(result.allClients, isEmpty, reason: 'not also listed as a client');
    });

    // #2117: the definition's offline node has an inactive row, and only that
    // node is offered the removal of its record.
    test('an offline extender with an inactive row can be removed', () {
      final slave = buildWith([agentRow()]).slaves.single;

      expect(slave.hostRowActive, isFalse);
      expect(slave.canBeRemoved, isTrue);
    });

    // A node on its way back, or in the short DataElements gap after a
    // wireless join (FWDEV#323), still answers on the LAN.
    test('an offline extender with an active row cannot be removed', () {
      final slave = buildWith([agentRow(isActive: true)]).slaves.single;

      expect(slave.isOnline, isFalse);
      expect(slave.hostRowActive, isTrue);
      expect(slave.canBeRemoved, isFalse);
    });

    test('an online node carries no row state and cannot be removed', () {
      final slave = buildWith(
        [agentRow()],
        nodes: [
          buildMasterNode(deviceId: controllerMac),
          buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:08'),
        ],
      ).slaves.single;

      expect(slave.isOnline, isTrue);
      expect(slave.hostRowActive, isNull);
      expect(slave.canBeRemoved, isFalse);
    });

    // The clean controller reboot measured on 2026-11-23: before the agent was
    // back in DataElements its row read Active 1, then 0, then 1. Each read is
    // the same offline extender, so the node no longer flips between a client
    // and an offline node while it comes back.
    test('stays one offline extender while Active flips during a rejoin', () {
      for (final active in [true, false, true]) {
        final result = buildWith([agentRow(isActive: active)]);

        expect(result.slaves, hasLength(1), reason: 'Active=$active');
        expect(result.slaves.single.isOnline, isFalse,
            reason: 'Active=$active');
        expect(result.allClients, isEmpty, reason: 'Active=$active');
      }
    });

    test('an unmarked or null-marked inactive row builds no node', () {
      for (final mark in <bool?>[false, null]) {
        final result = buildWith([
          agentRow(isMeshNode: mark, interface_: 'Device.WiFi.Radio.1'),
        ]);

        expect(result.slaves, isEmpty, reason: 'mark=$mark');
        expect(result.allClients.map((c) => c.mac), [agentMac.toUpperCase()],
            reason: 'mark=$mark: an offline client, as before #1443');
      }
    });

    test('a marked row DataElements lists is the online node, built once', () {
      final result = buildWith(
        [agentRow()],
        nodes: [
          buildMasterNode(deviceId: controllerMac),
          buildSlaveNode(deviceId: 'AA:BB:CC:DD:EE:08'),
        ],
      );

      expect(result.slaves, hasLength(1));
      expect(result.slaves.single.isOnline, isTrue);
      expect(result.slaves.single.offlineSince, isNull);
    });

    test('builds no offline node when DataElements did not answer', () {
      // No nodes at all: the first build before the mesh read returns, or a
      // first read that failed. "No node matches" is then no verdict
      // (livenessKnown), so no offline node is built. Nor is the inactive
      // marked row a client (#2020): it is a node's, so listing it would
      // show an offline node as an offline device.
      final result = buildWith(
        [agentRow(interface_: 'Device.WiFi.Radio.1')],
        nodes: const [],
      );

      expect(result.slaves, isEmpty);
      expect(result.allClients, isEmpty);
    });

    test('an active marked row before DataElements answers is a client', () {
      // Rule 2 needs DataElements, so before it answers an active marked row
      // is read as it was before #1443: a host on the LAN.
      final result = buildWith(
        [agentRow(isActive: true)],
        nodes: const [],
      );

      expect(result.slaves, isEmpty);
      expect(result.allClients.single.mac, agentMac.toUpperCase());
    });

    test('an online agent keeps its clients beside an offline extender', () {
      const onlineAgentMac = 'AA:BB:CC:DD:EE:02';
      const clientMac = '11:22:33:44:55:01';
      final result = buildWith(
        [
          agentRow(),
          buildConnectedDevice(macAddress: onlineAgentMac, hostName: 'Den'),
          buildConnectedDevice(
            macAddress: clientMac,
            hostName: 'Phone',
            interface_: 'Device.WiFi.Radio.1',
            isActive: true,
          ),
        ],
        nodes: [
          buildMasterNode(deviceId: controllerMac),
          buildSlaveNode(deviceId: onlineAgentMac),
        ],
        clientToNodeMap: const {clientMac: onlineAgentMac},
      );

      final online = result.slaves.singleWhere((s) => s.isOnline);
      final offline = result.slaves.singleWhere((s) => !s.isOnline);
      expect(online.deviceId, onlineAgentMac);
      expect(online.connectedClients.single.hostName, 'Phone');
      expect(offline.deviceId, agentMac.toUpperCase());
      expect(offline.connectedClients, isEmpty);
      expect(result.allClients, hasLength(1));
      expect(result.unassignedClients, isEmpty);
    });

    // DataElements writes `clientToNodeMap` from the nodes it lists, so this
    // needs it to disagree with itself. If it does, the client must not vanish:
    // the offline node holds no clients, so it is an orphan.
    test('a client naming an offline extender as parent is unattributed', () {
      const clientMac = '11:22:33:44:55:01';
      final result = buildWith(
        [
          agentRow(),
          buildConnectedDevice(
            macAddress: clientMac,
            hostName: 'Phone',
            interface_: 'Device.WiFi.Radio.1',
            isActive: true,
          ),
        ],
        clientToNodeMap: {clientMac: agentMac.toUpperCase()},
      );

      expect(result.slaves.single.connectedClients, isEmpty);
      expect(result.allClients.single.hostName, 'Phone');
      expect(result.unassignedClients.single.isUnattributed, isTrue);
    });

    test('a MAC listed twice builds one offline node, the first row winning',
        () {
      final result = buildWith([
        agentRow(friendlyName: 'First'),
        agentRow(friendlyName: 'Second', instancePath: 'Device.Hosts.Host.5.'),
      ]);

      expect(result.slaves, hasLength(1));
      expect(result.slaves.single.displayName, 'First');
    });

    test('a MAC spelled two ways is still one offline node', () {
      final result = buildWith([
        agentRow(),
        buildConnectedDevice(
          macAddress: 'AA-BB-CC-DD-EE-08',
          instancePath: 'Device.Hosts.Host.5.',
          isActive: false,
          linksysIsMeshNode: true,
          activeLastChange: wentOffline,
        ),
      ]);

      expect(result.slaves, hasLength(1));
    });

    test('an active and an inactive row of one MAC build one node', () {
      // The first row decides, as for any MAC listed twice: here the active
      // one, so the node is offline with no stamp to count from.
      final result = buildWith([
        agentRow(isActive: true),
        agentRow(instancePath: 'Device.Hosts.Host.5.'),
      ]);

      expect(result.slaves, hasLength(1));
      expect(result.slaves.single.isOnline, isFalse);
      expect(result.slaves.single.offlineSince, isNull);
      expect(result.allClients, isEmpty);
    });

    test('a zero date, the epoch and an absent stamp are no stamp (AC3)', () {
      for (final stamp in [
        DateTime.utc(1, 1, 1),
        DateTime.utc(1970, 1, 1),
      ]) {
        final slave =
            buildWith([agentRow(activeLastChange: stamp)]).slaves.single;
        expect(slave.offlineSince, isNull, reason: 'stamp=$stamp');
      }
      final noStamp = buildWith([
        buildConnectedDevice(
          macAddress: agentMac,
          isActive: false,
          linksysIsMeshNode: true,
        ),
      ]).slaves.single;
      expect(noStamp.offlineSince, isNull);
    });

    // Whether the network is the router alone decides the invitation to add a
    // node (#2017, REQ-16). It is a verdict about DataElements' node list, so
    // it waits for that list: before it, every network looks single.
    group('the router alone (#2017, REQ-16)', () {
      test('DataElements lists only the controller: the router alone', () {
        expect(buildWith([]).isRouterOnly, isTrue);
      });

      test('an offline child still makes it more than the router', () {
        final result = buildWith([agentRow()]);

        expect(result.slaves.single.isOnline, isFalse);
        expect(result.isRouterOnly, isFalse);
      });

      test('no verdict while DataElements has not answered', () {
        // The first build before the mesh read returns, or a first read that
        // failed: no node is listed, the controller included, so a network
        // with children reads as one without.
        final result = buildWith([agentRow()], nodes: const []);

        expect(result.slaves, isEmpty);
        expect(result.isRouterOnly, isFalse);
      });
    });
  });

  // #1839. While an agent rejoins, its backhaul station has a Hosts row for
  // about 50 s, shaped as on the bench: active, IPAddress 0.0.0.0, no host
  // name, on Wi-Fi.
  group('MeshNetworkBuilder.build — a backhaul station (#1839)', () {
    const controllerMac = 'AA:BB:CC:DD:EE:01';
    const agentMac = 'aa:bb:cc:dd:ee:08';
    const backhaulStaMac = 'aa:bb:cc:dd:ee:0d';
    final backhaulStations = {backhaulStaMac.toUpperCase()};

    ConnectedDevice backhaulStaRow({String mac = backhaulStaMac}) =>
        buildConnectedDevice(
          macAddress: mac,
          instancePath: 'Device.Hosts.Host.4.',
          ipAddress: '0.0.0.0',
          interface_: 'Device.WiFi.Radio.1',
          interfaceType: 'Wi-Fi',
          isActive: true,
        );

    MeshNetwork buildWith(
      List<ConnectedDevice> rows, {
      Set<String> backhaulStations = const {},
    }) =>
        MeshNetworkBuilder.build(
          connectedDevices: ConnectedDevices(items: rows),
          wifiClientMap: {},
          connectionDetailMap: {},
          meshTopology: MeshTopologyInfo(
            nodes: [buildMasterNode(deviceId: controllerMac)],
            clientToNodeMap: const {},
            backhaulStations: backhaulStations,
          ),
          gatewayName: 'Router',
        );

    test('its row is neither a node nor a client', () {
      final result =
          buildWith([backhaulStaRow()], backhaulStations: backhaulStations);

      expect(result.slaves, isEmpty);
      expect(result.allClients, isEmpty);
    });

    test('during a rejoin only the offline extender is listed', () {
      final result = buildWith([
        buildConnectedDevice(
          macAddress: agentMac,
          instancePath: 'Device.Hosts.Host.5.',
          isActive: false,
          linksysIsMeshNode: true,
          activeLastChange: DateTime.utc(2026, 11, 17, 6, 23),
        ),
        backhaulStaRow(),
      ], backhaulStations: backhaulStations);

      expect(result.slaves.single.isOnline, isFalse);
      expect(result.allClients, isEmpty);
    });

    // The backhaul test comes after the node tests, so a MAC that is a
    // node's and also in the set stays that node's row.
    test("a node's own row is kept even when its MAC is in the set", () {
      const onlineAgentMac = 'AA:BB:CC:DD:EE:02';
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          buildConnectedDevice(
              macAddress: onlineAgentMac, ipAddress: '192.168.1.189'),
          buildConnectedDevice(
            macAddress: agentMac,
            instancePath: 'Device.Hosts.Host.5.',
            isActive: false,
            linksysIsMeshNode: true,
          ),
        ]),
        wifiClientMap: {},
        connectionDetailMap: {},
        meshTopology: MeshTopologyInfo(
          nodes: [
            buildMasterNode(deviceId: controllerMac),
            buildSlaveNode(deviceId: onlineAgentMac),
          ],
          clientToNodeMap: const {},
          backhaulStations: {onlineAgentMac, agentMac.toUpperCase()},
        ),
        gatewayName: 'Router',
      );

      expect(result.slaves.singleWhere((s) => s.isOnline).ipAddress,
          '192.168.1.189',
          reason: 'the online node keeps its Hosts row');
      expect(result.slaves.where((s) => !s.isOnline), hasLength(1),
          reason: 'the offline node is still built');
    });

    test('a MAC spelled with dashes is still dropped', () {
      final result = buildWith([backhaulStaRow(mac: 'aa-bb-cc-dd-ee-0d')],
          backhaulStations: backhaulStations);

      expect(result.allClients, isEmpty);
    });

    // The first seconds of the window, before DataElements lists the station
    // under the backhaul BSS: nothing says it is a node's yet, so it is a
    // client, as before. A limit recorded on #1839.
    test('a row no backhaul station matches is still a client', () {
      final result = buildWith([backhaulStaRow()]);

      expect(result.allClients.single.mac, backhaulStaMac.toUpperCase());
    });
  });

  // #2020 — an offline client's node.
  //
  // Measured on `2.0.5.26121650` (controller + agent): no leaf of a client's
  // Hosts row names the node it is or was on, for a Wi-Fi or a wired client.
  // A wired client's `Layer1Interface` is empty even while online, and
  // firmware clears a Wi-Fi client's when it goes inactive. hostmngr keeps
  // the row 24 h. So an offline client stays listed, and on a network with a
  // child node its node is unknown: it was on one of them, and nothing says
  // which.
  group('MeshNetworkBuilder.build — an offline client\'s node (#2020)', () {
    const controllerMac = 'AA:BB:CC:DD:EE:01';
    const agentMac = 'AA:BB:CC:DD:EE:02';
    const phoneMac = '76:0E:AD:3A:2B:DE';

    /// An offline client's row as firmware leaves it.
    ConnectedDevice offlineRow({
      String interfaceType = 'Wi-Fi',
      String interface_ = '',
    }) =>
        buildConnectedDevice(
          macAddress: phoneMac.toLowerCase(),
          hostName: 'iPhone',
          interface_: interface_,
          interfaceType: interfaceType,
          isActive: false,
        );

    MeshNetwork buildWith(
      List<ConnectedDevice> rows, {
      List<NodeEntity>? nodes,
      Map<String, String> wiredClientToNodeMap = const {},
    }) =>
        MeshNetworkBuilder.build(
          connectedDevices: ConnectedDevices(items: rows),
          wifiClientMap: const {},
          connectionDetailMap: const {},
          meshTopology: MeshTopologyInfo(
            nodes: nodes ??
                [
                  buildMasterNode(deviceId: controllerMac),
                  buildSlaveNode(deviceId: agentMac),
                ],
            clientToNodeMap: const {},
            wiredClientToNodeMap: wiredClientToNodeMap,
          ),
          gatewayName: 'Router',
        );

    test('an offline Wi-Fi client stays listed with no node named', () {
      final result = buildWith([offlineRow()]);

      final phone = result.allClients.single;
      expect(phone.mac, phoneMac, reason: 'an empty Layer1Interface keeps it');
      expect(phone.isWifi, isTrue, reason: 'InterfaceType survives offline');
      expect(phone.isUnattributed, isTrue);
      expect(phone.parentNodeName, isNull,
          reason: 'not "via the router": it may have been on the agent');
      expect(result.master.connectedClients, isEmpty);
      expect(result.unassignedClients.single.mac, phoneMac);
    });

    test('an offline wired client stays listed with no node named', () {
      final result = buildWith([offlineRow(interfaceType: 'Ethernet')]);

      final desktop = result.allClients.single;
      expect(desktop.isWifi, isFalse);
      expect(desktop.isUnattributed, isTrue);
      expect(result.master.connectedClients, isEmpty);
    });

    test('a row firmware relabels after the host left is no node either', () {
      // On the bench a wired client's row read Wi-Fi with a Layer1Interface
      // of the controller's after it went offline. Its interface passes no
      // test of where it was, so the node is unknown all the same.
      final result = buildWith([
        offlineRow(interface_: 'Device.WiFi.Radio.3'),
      ]);

      expect(result.allClients.single.isUnattributed, isTrue);
      expect(result.master.connectedClients, isEmpty);
    });

    test('on the router alone, an offline client was on the router', () {
      final result = buildWith(
        [offlineRow()],
        nodes: [buildMasterNode(deviceId: controllerMac)],
      );

      final phone = result.master.connectedClients.single;
      expect(phone.isUnattributed, isFalse);
      expect(phone.parentNodeName, result.master.displayName);
      expect(result.unassignedClients, isEmpty);
    });

    test('an offline child node is a node the client may have been on', () {
      // DataElements lists the controller only; the agent is the marked
      // Hosts row of a node that left the mesh (#1443).
      final result = buildWith(
        [
          offlineRow(),
          buildConnectedDevice(
            macAddress: agentMac,
            instancePath: 'Device.Hosts.Host.2.',
            isActive: false,
            linksysIsMeshNode: true,
          ),
        ],
        nodes: [buildMasterNode(deviceId: controllerMac)],
      );

      expect(result.slaves.single.isOnline, isFalse);
      expect(result.allClients.single.isUnattributed, isTrue);
      expect(result.master.connectedClients, isEmpty);
    });

    test('a node that still lists an offline wired client is where it was', () {
      // A node's forwarding table keeps an unplugged client for a while
      // (about 300 s): that node is where it was last seen, so it is named.
      final result = buildWith(
        [offlineRow(interfaceType: 'Ethernet')],
        wiredClientToNodeMap: {phoneMac: agentMac},
      );

      final desktop = result.slaves.single.connectedClients.single;
      expect(desktop.isUnattributed, isFalse);
      expect(desktop.parentNodeName, isNotNull);
      expect(result.unassignedClients, isEmpty);
    });

    test('before DataElements answers, an offline client\'s node is unknown',
        () {
      // The first build, or a first mesh read that failed: nothing says
      // whether the network is the router alone, so the router is not named.
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [offlineRow()]),
        wifiClientMap: const {},
        connectionDetailMap: const {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      final phone = result.allClients.single;
      expect(phone.isUnattributed, isTrue);
      expect(phone.parentNodeName, isNull);
      expect(result.master.connectedClients, isEmpty);
    });

    test('before DataElements answers, an online client is on the router', () {
      final result = MeshNetworkBuilder.build(
        connectedDevices: ConnectedDevices(items: [
          buildConnectedDevice(
            macAddress: phoneMac,
            interface_: 'Device.WiFi.Radio.1',
            interfaceType: 'Wi-Fi',
            isActive: true,
          ),
        ]),
        wifiClientMap: const {},
        connectionDetailMap: const {},
        meshTopology: MeshTopologyInfo.empty,
        gatewayName: 'Router',
      );

      expect(result.master.connectedClients.single.parentNodeName, 'Router');
      expect(result.unassignedClients, isEmpty);
    });

    test('an online client is unaffected', () {
      final result = buildWith([
        buildConnectedDevice(
          macAddress: phoneMac,
          hostName: 'Desktop',
          interfaceType: 'Ethernet',
          isActive: true,
        ),
      ]);

      expect(result.master.connectedClients.single.isUnattributed, isFalse,
          reason: 'an online wired client no node lists stays on the master');
    });
  });
}
