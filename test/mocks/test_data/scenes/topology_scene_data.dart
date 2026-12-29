// Composed scenes, not builders — see `test/mocks/test_data/` one directory up.
//
// The two are different kinds of fixture and used to be different kinds of file
// with the same name: `wifi_settings_test_data.dart` existed here and there with
// different contents, and `devices_test_data.dart` did too. CLAUDE.md documents
// exactly one location for test data, so an author autocompleting the wrong import
// got a fixture that did not match the provider overrides it was paired with —
// which for a page- or card-family cell renders `AppLoader` instead of the page,
// the failure `PageSurfaceCase.requires` exists to catch and which reads as green
// in any suite that does not use it.
//
// The split, as the names now say it:
//
// * `test_data/<feature>_test_data.dart` — a class of static factory methods over
//   USP codegen models, parameterised with defaults (constitution Article I
//   §1.6.2). What a unit test calls to build the one object it is about.
// * `test_data/scenes/<feature>_scene_data.dart` — top-level finals holding whole
//   composed states, ready to hand to a provider override. What a golden, a
//   density test or a layout-gate cell pumps a real page with.

import 'package:clock/clock.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/lan_info_ui_model.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/models/system_info_ui_model.dart';
import 'package:privacy_gui/page/_shared/models/wifi_connection_info.dart';
import 'package:privacy_gui/page/admin/providers/system_info_data_provider.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/local_network/providers/lan_data_provider.dart';
import 'package:privacy_gui/page/topology/models/node_reset_cleanup_state.dart';
import 'package:privacy_gui/page/topology/providers/node_detail_provider.dart';

// ---------------------------------------------------------------------------
// System Info
// ---------------------------------------------------------------------------

const _testSystemInfo = SystemInfoUIModel(
  manufacturer: 'Linksys',
  modelName: 'MR7500',
  serialNumber: 'ABC123456',
  hardwareVersion: '1.0',
  softwareVersion: '1.0.16.215118',
  uptime: 86400,
  totalMemory: 524288,
  freeMemory: 262144,
  memoryUtilization: 50, // MemUtilization, as Total − Free read before #1144
  cpuUsage: 25,
);

final testSystemInfoData = SystemInfoData(model: _testSystemInfo);

// ---------------------------------------------------------------------------
// Devices
// ---------------------------------------------------------------------------

final _testClients = [
  ClientDevice(
    mac: 'AA:BB:CC:DD:EE:01',
    ip: '192.168.1.100',
    hostName: 'iPhone',
    isActive: true,
    connectionType: ConnectionType.wifi,
    wifi: WifiConnectionInfo(signalStrength: -45, band: '5GHz'),
  ),
  ClientDevice(
    mac: 'AA:BB:CC:DD:EE:02',
    ip: '192.168.1.101',
    hostName: 'MacBook Pro',
    isActive: true,
    connectionType: ConnectionType.wifi,
    wifi: WifiConnectionInfo(signalStrength: -55, band: '5GHz'),
  ),
  ClientDevice(
    mac: 'AA:BB:CC:DD:EE:03',
    ip: '192.168.1.102',
    hostName: 'Desktop PC',
    isActive: true,
    connectionType: ConnectionType.wired,
  ),
];

final _meshMasterClients = [
  ClientDevice(
    mac: 'AA:BB:CC:DD:EE:01',
    ip: '192.168.1.100',
    hostName: 'iPhone',
    isActive: true,
    connectionType: ConnectionType.wifi,
    wifi: WifiConnectionInfo(signalStrength: -45, band: '5GHz'),
    parentNodeId: '11:22:33:44:55:66',
  ),
  ClientDevice(
    mac: 'AA:BB:CC:DD:EE:02',
    ip: '192.168.1.101',
    hostName: 'MacBook Pro',
    isActive: true,
    connectionType: ConnectionType.wifi,
    wifi: WifiConnectionInfo(signalStrength: -55, band: '5GHz'),
    parentNodeId: '11:22:33:44:55:66',
  ),
];

final _meshSlaveClients = [
  ClientDevice(
    mac: 'AA:BB:CC:DD:EE:03',
    ip: '192.168.1.102',
    hostName: 'Desktop PC',
    isActive: true,
    connectionType: ConnectionType.wired,
    parentNodeId: 'AA:BB:CC:DD:FF:01',
  ),
];

// ---------------------------------------------------------------------------
// Topology View States
// ---------------------------------------------------------------------------

final singleNodeDevicesData = DevicesData(
  meshNetwork: MeshNetwork(
    master: MasterNode(
      deviceId: 'gateway',
      model: 'MR7500',
      manufacturer: 'Linksys',
      serialNumber: 'ABC123456',
      softwareVersion: '1.0.16.215118',
      connectedClients: _testClients,
    ),
    nodesKnown: true,
  ),
);

/// A **healthy** two-level mesh: gateway, one extender, clients on both. The
/// widest tree the golden suite draws, which is why the layout gate picks this
/// state over [singleNodeDevicesData] (`kTopologyPageCase`,
/// `test/layout_gate/families/page_surface_cases.dart`, through
/// [meshNetworkWithNodeActionsDevicesData], this tree with the agent's node
/// actions). Neither consumer is about liveness — both want the tree at its
/// full width and depth.
///
/// `dataElementsId` is what says "healthy" out loud, and it has to be said here
/// because a slave's liveness is now data: `isOnline => !livenessKnown ||
/// dataElementsId != null` (#1430). Before that the renderer hardcoded
/// `status: MeshNodeStatus.online` for every node, so the green dot on this
/// extender was a constant and this fixture could not have expressed liveness
/// even deliberately. It now has to.
///
/// Deliberately not the `deviceId`: a node answers on three MACs and
/// DataElements keys the backhaul one, so the two ids differing is the normal
/// live shape (`NodeEntity.dataElementsId`, #1440).
///
/// Dropping the field again reads as a **powered-off** extender: no status dot,
/// a desaturated image, a dashed grey backhaul, and — because
/// `_nodeComparator` sorts offline last (`usp_topology_view.dart`, since #882) —
/// the extender falls below the gateway's clients, which is a different tree
/// from the one this scene exists to draw. Only one width notices: measured
/// against the pre-#1430 render, that omission moves 4.2% of the pixels at
/// `phone480` but 1.4% at `screen1080` and 0.9% at `desktop1280`, both under the
/// suite's `diffThreshold: 0.025` (#1472) — the footprint is laid out at a fixed
/// size while the allowance grows with canvas area, which is #1475. So the guard
/// for this is not a golden: `topology_scene_reachability_test.dart` asserts
/// every node here reads online and fails on exactly this omission. #1466 fixes
/// the same "liveness dropped by construction" shape one layer down, at the two
/// builder sites.
///
/// And that tree is not merely a different one — it is one the builder cannot
/// produce, so omitting the field puts this scene outside the states the page can
/// ever be in. Measured on the M60TB-EU bench (FW `1.2.3.26072920`, two wireless
/// slaves): `_findMatchingMeshNode` matches the last 12 hex of the Hosts
/// `DeviceID` UUID against the DataElements node id, and that single result feeds
/// both `dataElementsId` *and* the only key that can attach clients —
/// `clientToNodeMap` is keyed by the DataElements id (`mesh_topology_builder.dart`),
/// while `Hosts.PhysAddress` is the node's Radio.1 BSSID, one above the AL-MAC
/// (`80:69:1A:BB:46:95` vs `…:94`), so the `PhysAddress` lookup in
/// `MeshNetworkBuilder` never hits on real hardware. No match therefore means
/// offline **and** childless. An offline extender with a live wired client
/// hanging off it, on a solid green link, is reachable from a fixture and nowhere
/// else.
final meshNetworkDevicesData = DevicesData(
  meshNetwork: MeshNetwork(
    master: MasterNode(
      deviceId: '11:22:33:44:55:66',
      model: 'MR7500',
      manufacturer: 'Linksys',
      serialNumber: 'ABC123456',
      softwareVersion: '1.0.16.215118',
      connectedClients: _meshMasterClients,
    ),
    slaves: [
      SlaveNode(
        deviceId: 'AA:BB:CC:DD:FF:01',
        dataElementsId: 'AA:BB:CC:DD:FF:11',
        model: 'MX2000',
        manufacturer: 'Linksys',
        serialNumber: 'DEF789012',
        softwareVersion: '1.0.10.200000',
        connectedClients: _meshSlaveClients,
        backhaul: BackhaulInfo(linkType: 'Wi-Fi', signalStrength: -50),
      ),
    ],
  ),
);

/// [meshNetworkDevicesData] with the agent listing both node actions (#876),
/// so every mesh row in the topology carries a menu button: the controller's
/// (#1725's Add nodes, and the router's own Reboot / Factory Reset) and the
/// agent's. What the layout gate's topology case pumps, so the button is
/// measured on an agent's row in every locale. The other topology tests keep
/// [meshNetworkDevicesData], whose agent offers nothing.
final meshNetworkWithNodeActionsDevicesData = DevicesData(
  meshNetwork: meshNetworkDevicesData.meshNetwork.copyWith(
    slaves: [
      for (final slave in meshNetworkDevicesData.meshNetwork.slaves)
        slave.copyWith(actions: NodeAction.values.toSet()),
    ],
  ),
);

// ---------------------------------------------------------------------------
// Node Detail States
// ---------------------------------------------------------------------------

final masterNodeWithDevices = UspNodeDetailState(
  node: MasterNode(
    deviceId: '11:22:33:44:55:66',
    model: 'MR7500',
    manufacturer: 'Linksys',
    serialNumber: 'ABC123456',
    softwareVersion: '1.0.16.215118',
    connectedClients: _meshMasterClients,
  ),
  connectedClients: _meshMasterClients,
);

/// The router after the user named it (#1691): the name is
/// `DeviceInfo.X_LINKSYS_UserDeviceLocation`, carried as both the displayed
/// name and the value the edit dialog prefills.
final masterNodeNamed = UspNodeDetailState(
  node: MasterNode(
    deviceId: '11:22:33:44:55:66',
    friendlyName: 'Living room router',
    userDeviceLocation: 'Living room router',
    model: 'MR7500',
    manufacturer: 'Linksys',
    serialNumber: 'ABC123456',
    softwareVersion: '1.0.16.215118',
    connectedClients: _meshMasterClients,
  ),
  connectedClients: _meshMasterClients,
);

/// A slave carrying **no** DataElements match, which since #1430 makes it
/// `isOnline` false — see [slaveNodeOnlineWithDevices] for the same node with the
/// match, and `SlaveNode.isOnline` for why one field decides it.
///
/// It stays offline on purpose, but it is no longer the shape a real mesh
/// produces: since #1443 `MeshNetworkBuilder` builds an offline extender from
/// its `Hosts` row, with no backhaul, model, serial or firmware (see
/// [slaveNodeOfflineFromHosts]). This one keeps its Wi-Fi backhaul and
/// hardware fields because the width sweeps need them: every sweep that pumps
/// it — the golden suite's `slave_offline`,
/// `usp_node_detail_backhaul_overflow_test` — renders the *wider* of the two
/// liveness labels (`offline` is longer than `online` in every one of the 26
/// locales where the two differ, and equal in the rest, measured across
/// `lib/l10n/app_*.arb`, #1465) beside the backhaul tiles. An online fixture
/// would quietly narrow all of them.
///
/// **Childless, which is what #1476 changed.** This was `slaveNodeWithDevices`,
/// an offline slave with one wired client — and liveness and client attribution
/// come out of the *same* match (see `topology_scene_reachability_test.dart`'s
/// header for the bench measurement), so no match means offline **and** childless.
/// The name went with the clients: a scene called `WithDevices` that renders
/// `DetailEmptyBlock` is the same kind of lie the field was.
///
/// Nothing that pumps this state needed the clients. The three-state liveness
/// ledger reads the header badge and the role chip; the backhaul overflow sweep
/// reads two tiles in the backhaul card. Both are above the connected-devices
/// card and neither is laid out by it.
final slaveNodeOffline = UspNodeDetailState(
  node: SlaveNode(
    deviceId: 'AA:BB:CC:DD:FF:01',
    model: 'MX2000',
    manufacturer: 'Linksys',
    serialNumber: 'DEF789012',
    softwareVersion: '1.0.10.200000',
    connectedClients: const [],
    backhaul: BackhaulInfo(linkType: 'Wi-Fi', signalStrength: -50),
  ),
  connectedClients: const [],
);

/// When [slaveNodeOfflineFromHosts] went offline: the 2026-11-23 bench agent's
/// `ActiveLastChange` (#1443).
final offlineExtenderSince = DateTime.utc(2026, 11, 23, 9, 10, 8);

/// The clock a test or golden fixes so [slaveNodeOfflineFromHosts] reads
/// "Offline for 3 hrs" every day: 3 h 7 min after [offlineExtenderSince].
final offlineExtenderNow =
    offlineExtenderSince.add(const Duration(hours: 3, minutes: 7));

/// The offline extender FL-WRT 2.0 actually produces (#1443), unlike
/// [slaveNodeOffline]: `MeshNetworkBuilder` builds it from a `Hosts` row that
/// firmware marks `X_LINKSYS_IsMeshNode` and that matches no DataElements
/// agent; the row here is inactive, so it carries the time the node left,
/// and the page offers Remove node (#2117).
///
/// So it carries only what that row has: the name (`X_LINKSYS_FriendlyName`)
/// and when it went offline. No row to rename through either: the builder
/// leaves it out, so the page offers no rename. No backhaul, no address, no
/// firmware or serial, and the model is empty, as the row's
/// `X_LINKSYS_ModelName` was on the bench. [slaveNodeOffline] keeps its Wi-Fi
/// backhaul and model because the width sweeps need its wider tiles; this
/// scene is the shape the page meets on a real mesh.
final slaveNodeOfflineFromHosts = UspNodeDetailState(
  node: SlaveNode(
    deviceId: 'AA:BB:CC:DD:FF:01',
    friendlyName: 'Linksys67890',
    model: '',
    backhaul: BackhaulInfo.none,
    offlineSince: offlineExtenderSince,
    hostRowActive: false,
  ),
  connectedClients: const [],
);

/// [slaveNodeOfflineFromHosts] for a golden, which cannot fix the clock: the
/// golden harness installs none, so a fixed stamp would read one more hour
/// every hour and diff against its own baseline. A getter recomputed per access
/// instead, as [slaveNodeWithBackhaulTiming] does, so it always went offline
/// 3 h 7 min before `clock.now()` and reads "Offline for 3 hrs". Hour
/// granularity leaves 53 minutes for a suite to run before the text moves.
UspNodeDetailState get slaveNodeOfflineForGolden => UspNodeDetailState(
      node: SlaveNode(
        deviceId: 'AA:BB:CC:DD:FF:01',
        friendlyName: 'Linksys67890',
        model: '',
        backhaul: BackhaulInfo.none,
        offlineSince:
            clock.now().subtract(const Duration(hours: 3, minutes: 7)),
        hostRowActive: false,
      ),
      connectedClients: const [],
    );

/// [meshNetworkDevicesData] with a second extender that is offline, in the
/// shape FL-WRT 2.0 produces (#1443): built from its `Hosts` row, so no
/// backhaul and no parent, which is why the topology draws it under the
/// gateway. The online extender stays, so the tree shows the two side by side.
final meshNetworkWithOfflineExtenderDevicesData = DevicesData(
  meshNetwork: meshNetworkDevicesData.meshNetwork.copyWith(
    slaves: [
      ...meshNetworkDevicesData.meshNetwork.slaves,
      SlaveNode(
        deviceId: 'AA:BB:CC:DD:FF:02',
        friendlyName: 'Linksys67890',
        model: '',
        backhaul: BackhaulInfo.none,
        offlineSince: offlineExtenderSince,
        hostRowActive: false,
      ),
    ],
  ),
);

/// [slaveNodeOfflineFromHosts] with a row that carries no usable stamp: the
/// page reads "Offline duration unknown", never a zero. Constructed rather
/// than copied, because `copyWith` cannot clear a field.
final slaveNodeOfflineNoStamp = UspNodeDetailState(
  node: SlaveNode(
    deviceId: 'AA:BB:CC:DD:FF:01',
    friendlyName: 'Linksys67890',
    model: '',
    backhaul: BackhaulInfo.none,
    hostRowActive: false,
  ),
  connectedClients: const [],
);

/// [slaveNodeOffline]'s node with the single field that decides a slave's
/// liveness — a DataElements match (`SlaveNode.isOnline`) — and the client list
/// that match brings with it. Same role, opposite liveness.
///
/// The two used to differ in exactly that one field, which is a cleaner pair but
/// not a reachable one: an offline slave cannot carry clients (#1476). The clients
/// are therefore part of what liveness varies, and the role is what is held fixed.
/// That is the axis the mutation below is about.
///
/// The pair is what makes the node-detail header's two facts *independently*
/// testable (#1465). A header that derived liveness from the role instead —
/// `isMaster ? online : offline`, which is the shape the old hardcoded
/// `isActive: true` badge invited — passes any suite that only ever pumps an
/// online master and an offline slave. This is the slave that is online.
///
/// `dataElementsId` is deliberately not the `deviceId`: a node answers on three
/// MACs and DataElements keys on the backhaul one, so the two ids differing is the
/// normal live shape rather than an edge case (`NodeEntity.dataElementsId`).
final slaveNodeOnlineWithDevices = UspNodeDetailState(
  node: SlaveNode(
    deviceId: 'AA:BB:CC:DD:FF:01',
    dataElementsId: 'AA:BB:CC:DD:FF:11',
    model: 'MX2000',
    manufacturer: 'Linksys',
    serialNumber: 'DEF789012',
    softwareVersion: '1.0.10.200000',
    connectedClients: _meshSlaveClients,
    // A band, as the bench's agent on a wireless backhaul reports one (#2019),
    // so the page is shot with the band tile showing a value.
    backhaul:
        BackhaulInfo(linkType: 'Wi-Fi', signalStrength: -50, band: '5GHz'),
  ),
  connectedClients: _meshSlaveClients,
);

/// Slave node whose backhaul reports a last-contact time, so the card's bottom
/// block renders (`usp_node_detail_view.dart:527`).
///
/// It used to carry a `phyRate` too, because that tile shared the row and the
/// #1302 fix was measured against the resulting half width. `BackhaulPHYRate` is
/// not in the prplMesh schema (#1555), so the tile is gone and this block is now
/// full-width — which is the geometry the caption's ellipsis guard has to hold
/// at, and the only one reachable on 2.0 firmware.
///
/// A getter rather than a `final`, and deliberately not a fixed date. The tile
/// renders the timestamp through `DateFormatUtils.formatRelativeTime`, which
/// reads `DateTime.now()` and cannot be faked from the golden harness (nothing
/// there installs a clock). Any fixed past date therefore renders a day counter
/// that increments daily, so a golden taken from this state would diff against
/// its own baseline the next day. `Just now` (`diff.inSeconds < 60`) is the one
/// branch of that formatter that does not move, and recomputing per access keeps
/// every read inside that window however long a suite runs.
///
/// `dataElementsId` is what lets it keep its client list (#1476): the match that
/// attaches clients is the same one that makes a slave read online, so a
/// populated `connectedClients` on a matchless slave is a state the builder
/// cannot produce. It is also the layout gate's `page.node_detail` fixture, whose
/// `requires` names [UspDeviceListTile] — so emptying the clients instead would
/// have taken the connected-devices card out of all 234 cells.
UspNodeDetailState get slaveNodeWithBackhaulTiming => UspNodeDetailState(
      node: SlaveNode(
        deviceId: 'AA:BB:CC:DD:FF:03',
        dataElementsId: 'AA:BB:CC:DD:FF:13',
        model: 'MX2000',
        manufacturer: 'Linksys',
        serialNumber: 'DEF789014',
        softwareVersion: '1.0.10.200000',
        connectedClients: _meshSlaveClients,
        backhaul: BackhaulInfo(
          linkType: 'Wi-Fi',
          signalStrength: -50,
          lastContactTime: DateTime.now().toUtc().toIso8601String(),
        ),
        // Both, so the node actions card renders and the layout gate sweeps
        // its two buttons in every locale (#876).
        actions: const {NodeAction.reboot, NodeAction.factoryReset},
      ),
      connectedClients: _meshSlaveClients,
    );

/// Slave node whose backhaul reports **both data rates**, so the card's
/// throughput row renders its two [DetailSpeedCard]s.
///
/// The only scene that reaches that row. `slaveNodeWithBackhaulTiming` carries a
/// `lastContactTime` and no rates, which is why the speed cards' caption was
/// measured on the *device*-detail page instead — and why #1442's qualifier
/// needs a fixture of its own: the two pages pass different `label`s to the same
/// widget, so the device page's guard says nothing about this one's copy.
///
/// Rates in kbps, the unit [DetailSpeedCard] documents. Deliberately unequal:
/// equal values make the two cards indistinguishable by their text, so a test
/// asserting "the uplink card says X" would be satisfied by the downlink one.
final slaveNodeWithBackhaulRates = UspNodeDetailState(
  node: SlaveNode(
    deviceId: 'AA:BB:CC:DD:FF:05',
    dataElementsId: 'AA:BB:CC:DD:FF:15',
    model: 'MX2000',
    manufacturer: 'Linksys',
    serialNumber: 'DEF789015',
    softwareVersion: '1.0.10.200000',
    connectedClients: _meshSlaveClients,
    backhaul: BackhaulInfo(
      linkType: 'Wi-Fi',
      signalStrength: -50,
      uplinkRate: 1442000,
      downlinkRate: 2882000,
    ),
  ),
  connectedClients: _meshSlaveClients,
);

/// Slave node whose parent is a **renamed controller**: the one scene with a
/// `parentNode`, so the only one that renders the backhaul card's connected-to
/// row (#1751).
///
/// The parent's name and model deliberately differ, so a row that printed the
/// model instead of the name — what it did before #1751 — cannot pass a test
/// that looks for the name. The name is the user's (`userDeviceLocation` puts
/// it in `friendlyName`, as `MeshNetworkBuilder` does), not a host name, since
/// a rename is the case the row got wrong.
final slaveNodeUnderRenamedController = UspNodeDetailState(
  node: SlaveNode(
    deviceId: 'AA:BB:CC:DD:FF:06',
    dataElementsId: 'AA:BB:CC:DD:FF:16',
    model: 'MX2000',
    manufacturer: 'Linksys',
    serialNumber: 'DEF789016',
    softwareVersion: '1.0.10.200000',
    connectedClients: const [],
    backhaul: BackhaulInfo(
      linkType: 'Wi-Fi',
      signalStrength: -50,
      parentNodeId: 'AA:BB:CC:DD:EE:01',
    ),
  ),
  parentNode: MasterNode(
    deviceId: 'AA:BB:CC:DD:EE:01',
    model: 'M60-US',
    friendlyName: 'Living room',
    userDeviceLocation: 'Living room',
    hostName: 'Linksys12345',
  ),
  connectedClients: const [],
);

/// Slave node with **no backhaul at all** — `BackhaulInfo.hasInfo` is false, so
/// it is neither Wi-Fi nor Ethernet.
///
/// The fixture for `_buildBackhaulCard`'s third arm
/// (`usp_node_detail_view.dart:455`). Every other block in that card is gated on
/// data this state does not have — no parent node, no rates, no
/// `lastContactTime` — so before the arm existed the card rendered as a bare
/// header. `parentNode` is left unset on purpose: the connected-to row comes from
/// the topology, which is the thing that is missing here.
///
/// `livenessKnown: false` is what makes the state reachable rather than
/// hypothetical: it is the DataElements-unavailable node that #1430's review kept
/// online (see `SlaveNode.livenessKnown`), so the page is navigable in exactly
/// the state that carries no backhaul.
final slaveNodeNoBackhaul = UspNodeDetailState(
  node: SlaveNode(
    deviceId: 'AA:BB:CC:DD:FF:04',
    model: 'MX2000',
    manufacturer: 'Linksys',
    serialNumber: 'DEF789015',
    softwareVersion: '1.0.10.200000',
    connectedClients: _meshSlaveClients,
    backhaul: BackhaulInfo.none,
    livenessKnown: false,
  ),
  connectedClients: _meshSlaveClients,
);

final masterNodeEmptyDevices = UspNodeDetailState(
  node: MasterNode(
    deviceId: '11:22:33:44:55:66',
    model: 'MR7500',
    manufacturer: 'Linksys',
    serialNumber: 'ABC123456',
    softwareVersion: '1.0.16.215118',
    connectedClients: [],
  ),
  connectedClients: [],
);

// ---------------------------------------------------------------------------
// Router LAN addresses (#1722)
// ---------------------------------------------------------------------------

/// The router's LAN interface as `lanDataProvider` serves it. This is the
/// only source of the router's LAN rows on its node detail page.
///
/// It has one IPv6, a routable one, so that the `master_lan_addresses` golden
/// fits the 1200px canvas. With a second, link-local row the page is 1213px
/// tall at phone480 in `el` (1208px in `de`, `fi`, `fr_CA`, `it`, `nl`, `pl`).
/// The link-local row with its scope badge is photographed on the extender, in
/// `link_local_ipv6`.
final routerLanData = LanData(
  model: const LanInfoUIModel(
    ipAddress: '192.168.1.1',
    subnetMask: '255.255.255.0',
    dhcpEnabled: true,
    minAddress: '192.168.1.100',
    maxAddress: '192.168.1.249',
    ipv6Addresses: ['2001:db8::1'],
  ),
);

/// The router with a Hosts row that carries addresses, which the router's
/// node never carries on FL-WRT 2.0. The node detail page does not draw them:
/// the router's LAN rows come from the LAN interface alone. Each address
/// differs from [routerLanData]'s, so a test can tell which source the page
/// drew.
final masterNodeWithHostsAddresses = UspNodeDetailState(
  node: MasterNode(
    deviceId: '11:22:33:44:55:66',
    model: 'MR7500',
    manufacturer: 'Linksys',
    serialNumber: 'ABC123456',
    softwareVersion: '1.0.16.215118',
    ipAddress: '192.168.1.254',
    ipv6Addresses: const ['2001:db8::254'],
  ),
);

// Slave node with a global (routable) LAN IPv6 — shown without a scope badge.
//
// `dataElementsId` for the reason [slaveNodeWithBackhaulTiming] gives: a slave
// with clients is a slave with a match (#1476). Nothing about the IPv6 row it
// exists for reads either field.
final slaveNodeGlobalIpv6 = UspNodeDetailState(
  node: SlaveNode(
    deviceId: 'AA:BB:CC:DD:FF:02',
    dataElementsId: 'AA:BB:CC:DD:FF:12',
    model: 'MX2000',
    manufacturer: 'Linksys',
    serialNumber: 'DEF789013',
    softwareVersion: '1.0.10.200000',
    ipv6Addresses: const ['2401:e180:8801:d79d::5'],
    connectedClients: _meshSlaveClients,
    backhaul: BackhaulInfo(linkType: 'Wi-Fi', signalStrength: -50),
  ),
  connectedClients: _meshSlaveClients,
);

// Slave node whose only LAN IPv6 is link-local (fe80::/10) — shown with a
// scope badge in place of the leading icon.
//
// `dataElementsId` for the same reason as its sibling above (#1476).
final slaveNodeLinkLocalIpv6 = UspNodeDetailState(
  node: SlaveNode(
    deviceId: 'AA:BB:CC:DD:FF:03',
    dataElementsId: 'AA:BB:CC:DD:FF:13',
    model: 'MX2000',
    manufacturer: 'Linksys',
    serialNumber: 'DEF789014',
    softwareVersion: '1.0.10.200000',
    ipv6Addresses: const ['fe80::7612:13ff:fe21:5503'],
    connectedClients: _meshSlaveClients,
    backhaul: BackhaulInfo(linkType: 'Wi-Fi', signalStrength: -50),
  ),
  connectedClients: _meshSlaveClients,
);

const nodeNotFoundState = UspNodeDetailState();

/// The reset cleanup (#2117) waiting for two reset nodes to leave: one wired
/// node 18 s into its minute to unplug, so its cable prompt counts down, and
/// one that reported no medium, asked in the conditional wording.
///
/// A getter recomputed per access, as [slaveNodeOfflineForGolden] is: the
/// countdown reads the clock, and a fixed stamp would turn the prompt into
/// its "may join again" form a minute into a sweep.
ResetCleanupState get resetCleanupWaitingScene {
  final now = clock.now();
  return ResetCleanupState(
    phase: ResetCleanupPhase.waiting,
    deadline: now.add(const Duration(seconds: 150)),
    nodes: [
      ResetCleanupNode(
        deviceId: 'AA:BB:CC:DD:FF:02',
        name: 'Linksys67890',
        wiring: ResetCleanupWiring.wired,
        status: ResetCleanupNodeStatus.leaving,
        resetAt: now.subtract(const Duration(seconds: 18)),
      ),
      ResetCleanupNode(
        deviceId: 'AA:BB:CC:DD:FF:01',
        name: 'Living Room Node',
        wiring: ResetCleanupWiring.unknown,
        status: ResetCleanupNodeStatus.leaving,
        resetAt: now.subtract(const Duration(seconds: 5)),
      ),
    ],
  );
}

/// The reset cleanup (#2117) ended with every result but a removal: one row
/// of each, the longest sentences on the page, and the line that a node with
/// no reported parent may also have gone offline.
const resetCleanupDoneScene = ResetCleanupState(
  phase: ResetCleanupPhase.done,
  mayMissNodes: true,
  nodes: [
    ResetCleanupNode(
        deviceId: 'AA:BB:CC:DD:FF:01',
        name: 'Living Room Node',
        wiring: ResetCleanupWiring.wireless,
        status: ResetCleanupNodeStatus.removed),
    ResetCleanupNode(
        deviceId: 'AA:BB:CC:DD:FF:02',
        name: 'Linksys67890',
        wiring: ResetCleanupWiring.wired,
        status: ResetCleanupNodeStatus.stillInMesh),
    ResetCleanupNode(
        deviceId: 'AA:BB:CC:DD:FF:03',
        name: 'Office',
        wiring: ResetCleanupWiring.wireless,
        status: ResetCleanupNodeStatus.notConfirmed,
        unconfirmed: true),
    ResetCleanupNode(
        deviceId: 'AA:BB:CC:DD:FF:04',
        name: 'Garage',
        wiring: ResetCleanupWiring.wireless,
        status: ResetCleanupNodeStatus.notRemoved),
    ResetCleanupNode(
        deviceId: 'AA:BB:CC:DD:FF:05',
        name: 'Garden Shed',
        wiring: ResetCleanupWiring.wireless,
        status: ResetCleanupNodeStatus.notReset,
        skip: ResetCleanupSkip.cannotRun),
  ],
);

/// The reset cleanup (#2117) sending the second of two resets: the first node
/// waiting to leave, the second being reset, and a node behind that cannot
/// take the command.
const resetCleanupResettingScene = ResetCleanupState(
  phase: ResetCleanupPhase.resetting,
  nodes: [
    ResetCleanupNode(
        deviceId: 'AA:BB:CC:DD:FF:02',
        name: 'Linksys67890',
        wiring: ResetCleanupWiring.wireless,
        status: ResetCleanupNodeStatus.leaving),
    ResetCleanupNode(
        deviceId: 'AA:BB:CC:DD:FF:01',
        name: 'Living Room Node',
        wiring: ResetCleanupWiring.wireless,
        status: ResetCleanupNodeStatus.resetting),
    ResetCleanupNode(
        deviceId: 'AA:BB:CC:DD:FF:05',
        name: 'Garden Shed',
        wiring: ResetCleanupWiring.wireless,
        status: ResetCleanupNodeStatus.notReset,
        skip: ResetCleanupSkip.cannotRun),
  ],
);

/// The reset cleanup (#2117) ended with both reset nodes removed.
const resetCleanupAllRemovedScene = ResetCleanupState(
  phase: ResetCleanupPhase.done,
  nodes: [
    ResetCleanupNode(
        deviceId: 'AA:BB:CC:DD:FF:02',
        name: 'Linksys67890',
        wiring: ResetCleanupWiring.wireless,
        status: ResetCleanupNodeStatus.removed),
    ResetCleanupNode(
        deviceId: 'AA:BB:CC:DD:FF:01',
        name: 'Living Room Node',
        wiring: ResetCleanupWiring.wireless,
        status: ResetCleanupNodeStatus.removed),
  ],
);
