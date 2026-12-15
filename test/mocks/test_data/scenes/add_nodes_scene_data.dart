/// Composed scenes for `add_nodes_view` (#879): whole [AddNodesState]s, ready to
/// hand to `addNodesOverrides`.
///
/// The names say which phase each one is, so a test reads as the state it pumps.
/// MAC addresses are made up.
library;

import 'package:privacy_gui/page/add_nodes/models/add_nodes_ui_models.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';

/// Onboarded, and in DataElements once [_onboardedKey] is joined.
const _onboardedNode = AddNodesNodeUIModel(
  bleMacAddress: 'AA:BB:CC:00:00:01',
  status: OnboardingNodeStatus.onboarded,
  modelNumber: 'M60',
  rssi: -40,
  alMacAddress: 'aa:bb:cc:00:00:02',
);

/// [_onboardedNode]'s AL MAC as `meshNodeMacKey` writes it.
const _onboardedKey = 'AABBCC000002';

/// A node the session gave up on that is not in DataElements yet.
const _lateNode = AddNodesNodeUIModel(
  bleMacAddress: 'AA:BB:CC:00:00:03',
  status: OnboardingNodeStatus.failedWps,
  modelNumber: 'M60',
  rssi: -68,
  alMacAddress: 'aa:bb:cc:00:00:04',
);

/// The controller could not reach this one over BLE.
const _unreachedNode = AddNodesNodeUIModel(
  bleMacAddress: 'AA:BB:CC:00:00:05',
  status: OnboardingNodeStatus.failedConnect,
  rssi: -82,
);

/// The session ended before reaching this one.
const _queuedNode = AddNodesNodeUIModel(
  bleMacAddress: 'AA:BB:CC:00:00:07',
  status: OnboardingNodeStatus.pending,
  rssi: -75,
);

/// Being onboarded right now.
const _onboardingNode = AddNodesNodeUIModel(
  bleMacAddress: 'AA:BB:CC:00:00:09',
  status: OnboardingNodeStatus.onboarding,
  modelNumber: 'M60',
  rssi: -51,
  alMacAddress: 'aa:bb:cc:00:00:0a',
);

/// Before a session: the guidance and Start.
const addNodesReadyState = AddNodesState(phase: AddNodesPhase.ready);

/// The router is looking for nodes and has found none yet.
const addNodesSearchingState = AddNodesState(phase: AddNodesPhase.searching);

/// The router is onboarding one node with another queued behind it: the node
/// list a session in progress shows, under the waiting motion and above Cancel.
const addNodesOnboardingState = AddNodesState(
  phase: AddNodesPhase.onboarding,
  nodes: [_onboardingNode, _queuedNode],
);

/// The session is over, one node is in and one is still awaited.
const addNodesJoiningState = AddNodesState(
  phase: AddNodesPhase.joining,
  nodes: [_onboardedNode, _lateNode],
  joinedNodeKeys: {_onboardedKey},
  sessionResult: OnboardingSessionResult.partial,
);

/// Onboarded and not in DataElements yet: handed over, still waited for.
const _handedOverNode = AddNodesNodeUIModel(
  bleMacAddress: 'AA:BB:CC:00:00:0B',
  status: OnboardingNodeStatus.onboarded,
  modelNumber: 'M60',
  rssi: -57,
  alMacAddress: 'aa:bb:cc:00:00:0c',
);

/// The session is over, one node is in and two are still awaited (#2077): the
/// waiting title reads plural — its longest form in every locale — over a row
/// that says Added and two that do not.
const addNodesWaitingOnlineState = AddNodesState(
  phase: AddNodesPhase.joining,
  nodes: [_onboardedNode, _lateNode, _handedOverNode],
  joinedNodeKeys: {_onboardedKey},
  sessionResult: OnboardingSessionResult.partial,
);

/// The topology's session on the second of three checked nodes (#2075): the
/// first handed over and waiting to come online, the second being added, the
/// third queued. The screen reads "Node 2 of 3" under its title, over a
/// waiting, an adding and a queued row.
const addNodesSecondNodeState = AddNodesState(
  phase: AddNodesPhase.onboarding,
  nodes: [_handedOverNode, _onboardingNode, _queuedNode],
  selected: {'AA:BB:CC:00:00:0B', 'AA:BB:CC:00:00:09', 'AA:BB:CC:00:00:07'},
);

/// [addNodesSecondNodeState] as PnP's session reads it (#2075): PnP checks no
/// node, so its total is the rows the router has listed.
const addNodesPnpSecondNodeState = AddNodesState(
  phase: AddNodesPhase.onboarding,
  nodes: [_handedOverNode, _onboardingNode, _queuedNode],
);

/// Five queued nodes after the one being added, six rows in all: more rows
/// than a window of about 640 px holds beside the motion, so the rows column
/// scrolls (#2119).
const _queuedAfterFirst = [
  AddNodesNodeUIModel(
    bleMacAddress: 'AA:BB:CC:00:00:21',
    status: OnboardingNodeStatus.pending,
    rssi: -70,
  ),
  AddNodesNodeUIModel(
    bleMacAddress: 'AA:BB:CC:00:00:23',
    status: OnboardingNodeStatus.pending,
    rssi: -70,
  ),
  AddNodesNodeUIModel(
    bleMacAddress: 'AA:BB:CC:00:00:25',
    status: OnboardingNodeStatus.pending,
    rssi: -70,
  ),
  AddNodesNodeUIModel(
    bleMacAddress: 'AA:BB:CC:00:00:27',
    status: OnboardingNodeStatus.pending,
    rssi: -70,
  ),
  AddNodesNodeUIModel(
    bleMacAddress: 'AA:BB:CC:00:00:29',
    status: OnboardingNodeStatus.pending,
    rssi: -70,
  ),
];

/// The topology's session on the first of six checked nodes (#2119): one row
/// being added and five queued, under "Node 1 of 6".
const addNodesSixRowsState = AddNodesState(
  phase: AddNodesPhase.onboarding,
  nodes: [_onboardingNode, ..._queuedAfterFirst],
  selected: {
    'AA:BB:CC:00:00:09',
    'AA:BB:CC:00:00:21',
    'AA:BB:CC:00:00:23',
    'AA:BB:CC:00:00:25',
    'AA:BB:CC:00:00:27',
    'AA:BB:CC:00:00:29',
  },
);

/// [addNodesSixRowsState] as PnP's session reads it: no node checked.
const addNodesPnpSixRowsState = AddNodesState(
  phase: AddNodesPhase.onboarding,
  nodes: [_onboardingNode, ..._queuedAfterFirst],
);

/// Someone else's session is running.
const addNodesBusyState = AddNodesState(phase: AddNodesPhase.busy);

/// A session this tab stopped, still winding down on the router (#2072).
const addNodesStoppingState = AddNodesState(phase: AddNodesPhase.stopping);

/// The session found nothing in range.
const addNodesNoNodesFoundState = AddNodesState(
  phase: AddNodesPhase.noNodesFound,
  sessionResult: OnboardingSessionResult.noDevicesFound,
);

/// Every node joined.
const addNodesJoinedState = AddNodesState(
  phase: AddNodesPhase.joined,
  nodes: [_onboardedNode],
  joinedNodeKeys: {_onboardedKey},
  sessionResult: OnboardingSessionResult.success,
);

/// One node joined and three did not, one of each other outcome: the widest
/// state the page has — a node list with a row of every outcome but joining,
/// the failure's three-step checklist, and two buttons.
const addNodesPartialState = AddNodesState(
  phase: AddNodesPhase.partial,
  nodes: [_onboardedNode, _lateNode, _unreachedNode, _queuedNode],
  joinedNodeKeys: {_onboardedKey},
  sessionResult: OnboardingSessionResult.partial,
);

/// No node joined, though the session onboarded one.
const addNodesFailedWaitingState = AddNodesState(
  phase: AddNodesPhase.failed,
  nodes: [_lateNode],
  sessionResult: OnboardingSessionResult.timedOut,
);

/// A scan's rows (#2012): no model and no AL MAC yet, as `Scan()` leaves them.
/// The node beside the controller, a neighbour's a few rooms away, and one the
/// reflector reported no RSSI for.
const _scannedNear = AddNodesNodeUIModel(
  bleMacAddress: 'AA:BB:CC:00:00:11',
  status: OnboardingNodeStatus.pending,
  rssi: -28,
);
const _scannedFar = AddNodesNodeUIModel(
  bleMacAddress: 'AA:BB:CC:00:00:13',
  status: OnboardingNodeStatus.pending,
  rssi: -74,
);
const _scannedUnread = AddNodesNodeUIModel(
  bleMacAddress: 'AA:BB:CC:00:00:15',
  status: OnboardingNodeStatus.pending,
);

/// The topology's scan is running (#2012).
const addNodesScanningState = AddNodesState(phase: AddNodesPhase.scanning);

/// The topology's list after a scan, nothing checked (#2012): Add is disabled.
const addNodesPickingState = AddNodesState(
  phase: AddNodesPhase.picking,
  nodes: [_scannedNear, _scannedFar, _scannedUnread],
);

/// The same list with the nearest node checked: Add says how many.
const addNodesPickingCheckedState = AddNodesState(
  phase: AddNodesPhase.picking,
  nodes: [_scannedNear, _scannedFar, _scannedUnread],
  selected: {'AA:BB:CC:00:00:11'},
);

/// `Start(MACAddresses)` scanning for the checked node before adding it: the
/// screen says it is searching for the nodes the user chose (#2012, #2077).
const addNodesSearchingChosenState = AddNodesState(
  phase: AddNodesPhase.searching,
  selected: {'AA:BB:CC:00:00:11'},
);
