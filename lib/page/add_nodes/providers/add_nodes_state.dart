import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/_shared/utils/mesh_node_identity.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_ui_models.dart';

/// Which page opened the add-nodes flow, which decides how it starts.
///
/// An entry difference, not an `AppMode` one: both run in every mode that offers
/// the flow at all.
enum AddNodesEntry {
  /// The topology's controller node menu: scan first, then onboard only the
  /// nodes the user checks (#2012).
  topology,

  /// PnP's Your Network step: onboard every unconfigured node in range, the
  /// pairing button's behaviour (#1734).
  pnp,
}

/// Where the add-nodes flow is.
enum AddNodesPhase {
  /// Reading the router's onboarding session before anything is offered.
  checking,

  /// The read on entry failed; [AddNodesState.error] says why.
  loadFailed,

  /// Nothing is running and a session can start.
  ready,

  /// A session started elsewhere is running — the pairing button, or another
  /// client. This flow cannot start one until it ends.
  busy,

  /// A session this tab stopped is still winding down (#2072): the router
  /// reads it running for seconds after `Stop()` answers. Read again until it
  /// ends, then the phase an entry read of it offers.
  stopping,

  /// The router cannot run a session right now.
  unavailable,

  /// `Start()` or `Scan()` has been sent and not yet answered.
  starting,

  /// The router is listing the unconfigured nodes in range for the user to pick
  /// from, onboarding none (#2012).
  scanning,

  /// The scan listed nodes; the user checks the ones to add (#2012). No session
  /// runs, so leaving stops nothing.
  picking,

  /// The router is looking for nodes over BLE.
  searching,

  /// The router is handing a node the backhaul credential.
  onboarding,

  /// The session is over and named nodes that should join; waiting for the
  /// controller to list them in DataElements.
  joining,

  /// Every node of this session is a mesh node now.
  joined,

  /// Some nodes of this session joined and some did not (#1738).
  partial,

  /// The session found no unconfigured node in range.
  noNodesFound,

  /// The session ended without a node joining, or this flow could not follow
  /// it. [AddNodesState.error] is set when the cause was a failed request.
  failed,

  /// The session was stopped by another client's Stop(), which leaves the user
  /// here. This flow's own stop is a leave (#2071): the page is gone by then.
  cancelled,
}

/// The add-nodes flow's state.
class AddNodesState extends Equatable {
  final AddNodesPhase phase;

  /// The nodes of this flow's session, as the router last reported them.
  final List<AddNodesNodeUIModel> nodes;

  /// The AL MACs of the nodes in [nodes] that DataElements lists with a backhaul
  /// link, normalized by `meshNodeMacKey`.
  final Set<String> joinedNodeKeys;

  /// The session's own outcome once it ended. Kept on [AddNodesPhase.failed]
  /// so the page can tell "the nodes did not finish in time" from "something on
  /// the router failed".
  final OnboardingSessionResult? sessionResult;

  /// Why the flow failed, when the cause was a request rather than the session.
  final ServiceError? error;

  /// BLE MACs of the nodes this flow stopped mid-onboarding at its session limit
  /// (#1738). Kept apart from [nodes] because the router keeps writing those
  /// rows after `Stop()`, and the app's verdict on these is already given.
  final Set<String> interruptedNodes;

  /// BLE MACs the user checked while [AddNodesPhase.picking] (#2012), in the
  /// spelling the scan reported them. Nothing is checked to begin with.
  final Set<String> selected;

  /// The model the waiting motion draws its node as (#2120): the first model
  /// this session learnt, of whichever node, kept to the session's end. Null
  /// until a node's model is known.
  final String? sceneModel;

  const AddNodesState({
    this.phase = AddNodesPhase.checking,
    this.nodes = const [],
    this.joinedNodeKeys = const {},
    this.sessionResult,
    this.error,
    this.interruptedNodes = const {},
    this.selected = const {},
    this.sceneModel,
  });

  /// Where the flow is, for telling a node's outcome from its router status.
  AddNodesStage get stage => switch (phase) {
        AddNodesPhase.starting ||
        AddNodesPhase.scanning ||
        AddNodesPhase.searching ||
        AddNodesPhase.onboarding =>
          AddNodesStage.running,
        AddNodesPhase.joining => AddNodesStage.awaiting,
        _ => AddNodesStage.settled,
      };

  /// What the page says about [node] now. See [outcomeOf].
  AddNodesNodeOutcome outcomeFor(AddNodesNodeUIModel node) => outcomeOf(
        node,
        stage: stage,
        isJoined: (alMac) => joinedNodeKeys.contains(meshNodeMacKey(alMac)),
        interrupted: interruptedNodes,
      );

  /// Which node the router is adding, as "Node [current] of [total]" (#2075), or
  /// null when the page shows no progress line: outside the onboarding phase,
  /// or with no node to count.
  ///
  /// The session reads Onboarding from its first node's start to its last
  /// node's end, so the session says nothing about which node it is on; the
  /// rows do. [current] counts the rows no longer Pending rather than looking
  /// for the one in progress: a retry sets its row back to Connecting, not
  /// Pending, so it does not move back; a read that missed a step only moves it
  /// forward; and nodes onboarded in parallel count once each. At least 1: the
  /// session reads Onboarding a moment before its first row leaves Pending.
  ///
  /// [total] is the nodes the session is adding. The topology's are the ones
  /// the user checked, a node the router listed no row for included. PnP checks
  /// none, so its are the rows listed so far, which grow when the router scans
  /// again after its last node.
  ({int current, int total})? get nodeProgress {
    if (phase != AddNodesPhase.onboarding) return null;
    final total = selected.isNotEmpty ? selected.length : nodes.length;
    if (total < 1) return null;
    final started =
        nodes.where((n) => n.status != OnboardingNodeStatus.pending).length;
    final current = started < 1
        ? 1
        : started > total
            ? total
            : started;
    return (current: current, total: total);
  }

  /// What a stop would leave behind, counted by the rows the page shows
  /// (#2071): what the question before leaving a running session tells apart.
  ///
  /// * [added]: rows reading Added. They stay in the network.
  /// * [mayComeOnline]: rows reading Waiting to come online…, and a row reading
  ///   Adding… whose node reads Onboarding. Waiting stands for Onboarded and
  ///   also for FailedWPS and LostConnection, which the router may still
  ///   correct to a join (#2075), so it may come online, not will. A node
  ///   reading Onboarding may already have its onboard command: the controller
  ///   checks for a cancel between polls of its WPS wait, and leaves an exchange
  ///   already under way to finish or fail on its own.
  ///
  /// A row reading Adding… whose node reads Connecting is not counted: the
  /// controller checks for a cancel before it sends the onboard command, and a
  /// node cancelled then does not join.
  ({int added, int mayComeOnline}) get stopCounts {
    var added = 0;
    var mayComeOnline = 0;
    for (final node in nodes) {
      switch (outcomeFor(node)) {
        case AddNodesNodeOutcome.added:
          added++;
        case AddNodesNodeOutcome.waitingOnline:
          mayComeOnline++;
        case AddNodesNodeOutcome.adding
            when node.status == OnboardingNodeStatus.onboarding:
          mayComeOnline++;
        case AddNodesNodeOutcome.adding:
        case AddNodesNodeOutcome.failed:
        case AddNodesNodeOutcome.notTried:
          break;
      }
    }
    return (added: added, mayComeOnline: mayComeOnline);
  }

  /// Whether the page is showing a session in progress: `Start()` sent and not
  /// answered, or the session searching or onboarding. What the page offers
  /// Cancel on.
  ///
  /// Not whether the running session is this flow's to stop. During
  /// [AddNodesPhase.starting] that is not known yet — `Start()` can answer
  /// `Busy` — so the notifier decides every `Stop()` by what `Start()` answered,
  /// not by this.
  bool get isRunning =>
      phase == AddNodesPhase.starting ||
      phase == AddNodesPhase.scanning ||
      phase == AddNodesPhase.searching ||
      phase == AddNodesPhase.onboarding;

  /// Whether the user can start a session from here: on entry, or again after a
  /// session that left a node out — found none, failed, some joined and some
  /// did not (#1738), or was stopped.
  bool get canStart =>
      phase == AddNodesPhase.ready ||
      phase == AddNodesPhase.noNodesFound ||
      phase == AddNodesPhase.failed ||
      phase == AddNodesPhase.partial ||
      phase == AddNodesPhase.cancelled;

  /// Whether the topology's flow can scan from here (#2012): on entry, from
  /// "no nodes found"'s Check again, or from the list's Search again.
  bool get canScan =>
      phase == AddNodesPhase.ready ||
      phase == AddNodesPhase.noNodesFound ||
      phase == AddNodesPhase.picking;

  /// Whether the checked nodes can be added: at least one, and few enough for
  /// the `Start(MACAddresses)` argument.
  bool get canAdd =>
      phase == AddNodesPhase.picking &&
      startMacAddressesArgument(selected) != null;

  /// Whether [bleMacAddress] can be checked or unchecked. Unchecking always
  /// can; checking one more cannot once the argument would not fit.
  bool canToggle(String bleMacAddress) =>
      phase == AddNodesPhase.picking &&
      (selected.contains(bleMacAddress) ||
          startMacAddressesArgument({...selected, bleMacAddress}) != null);

  AddNodesState copyWith({
    AddNodesPhase? phase,
    List<AddNodesNodeUIModel>? nodes,
    Set<String>? joinedNodeKeys,
    OnboardingSessionResult? sessionResult,
    bool clearSessionResult = false,
    ServiceError? error,
    bool clearError = false,
    Set<String>? interruptedNodes,
    Set<String>? selected,
    String? sceneModel,
  }) =>
      AddNodesState(
        phase: phase ?? this.phase,
        nodes: nodes ?? this.nodes,
        joinedNodeKeys: joinedNodeKeys ?? this.joinedNodeKeys,
        sessionResult:
            clearSessionResult ? null : (sessionResult ?? this.sessionResult),
        error: clearError ? null : (error ?? this.error),
        interruptedNodes: interruptedNodes ?? this.interruptedNodes,
        selected: selected ?? this.selected,
        sceneModel: sceneModel ?? this.sceneModel,
      );

  @override
  List<Object?> get props => [
        phase,
        nodes,
        joinedNodeKeys,
        sessionResult,
        error,
        interruptedNodes,
        selected,
        sceneModel,
      ];
}
