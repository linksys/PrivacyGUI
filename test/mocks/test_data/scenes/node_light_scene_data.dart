import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/node_blink_state.dart';
import 'package:privacy_gui/page/topology/providers/node_detail_provider.dart';

import 'topology_scene_data.dart';

/// The node light scenes of the node detail page (#1899): what
/// `nodeLightDataProvider` and `nodeBlinkProvider` hold for the router of
/// [masterNodeEmptyDevices] and the agent of [agentNodeWithoutActions].
///
/// The router is the scene with no connected device, so the actions card,
/// last on the phone layout, stays inside the goldens' 1200px canvas.

/// An online agent with no client and no node action of its own
/// (`X_LINKSYS_SupportedOperations` lists none): its actions card holds the
/// blink control alone.
final agentNodeWithoutActions = UspNodeDetailState(
  node: SlaveNode(
    deviceId: 'AA:BB:CC:DD:FF:07',
    dataElementsId: 'AA:BB:CC:DD:FF:17',
    model: 'MX2000',
    manufacturer: 'Linksys',
    serialNumber: 'DEF789019',
    softwareVersion: '1.0.10.200000',
    backhaul: BackhaulInfo(linkType: 'Wi-Fi', signalStrength: -50),
  ),
);

/// The router and the agent each have an `Identified_LED` row.
final nodeLightsWithRows = NodeLightsUIModel(identifyLights: [
  LedRowKey(
      kind: LedRowKind.identify,
      alMac: NodeLightTarget.of(masterNodeEmptyDevices.node!).alMac),
  LedRowKey(
      kind: LedRowKind.identify,
      alMac: NodeLightTarget.of(agentNodeWithoutActions.node!).alMac),
]);

final _router = NodeLightTarget.of(masterNodeEmptyDevices.node!);

/// The router's start on its way: Blink busy, no countdown yet.
final routerBlinkStarting = NodeBlinkState(pending: _router);

/// The router blinking, 18 s left.
final routerBlinking = NodeBlinkState(blinking: _router, secondsLeft: 18);

/// The router's stop on its way: Stop busy, the countdown still showing.
final routerBlinkStopping = NodeBlinkState(
  blinking: _router,
  secondsLeft: 18,
  pending: _router,
  stopping: true,
);

/// The node of [slaveNodeWithBackhaulTiming], the layout gate's
/// `page.node_detail` fixture, with an `Identified_LED` row.
final backhaulTimingNodeLights = NodeLightsUIModel(identifyLights: [
  LedRowKey(
      kind: LedRowKind.identify,
      alMac: NodeLightTarget.of(slaveNodeWithBackhaulTiming.node!).alMac),
]);

/// That node blinking with 18 s left: the widest the blink control gets, the
/// button with the countdown and Stop beside it, and a two-digit count.
final backhaulTimingNodeBlinking = NodeBlinkState(
  blinking: NodeLightTarget.of(slaveNodeWithBackhaulTiming.node!),
  secondsLeft: 18,
);
