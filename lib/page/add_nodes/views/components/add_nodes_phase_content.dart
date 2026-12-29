import 'dart:async';

import 'package:flutter/material.dart';
import 'package:privacy_gui/components/composed/app_node_list_card.dart';
import 'package:privacy_gui/components/localizations/service_error_localizations.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_ui_models.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';
import 'package:privacy_gui/page/add_nodes/views/components/add_nodes_light_guide_dialog.dart';
import 'package:privacy_gui/page/add_nodes/views/components/add_nodes_waiting_layout.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_router_art.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_scene.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_spec.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_scan_rings.dart';
import 'package:privacy_gui/page/devices/views/components/usp_signal_strength_indicator.dart';
import 'package:ui_kit_library/ui_kit.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_scene_spec.dart';

/// What the add-nodes page shows for one [AddNodesState].
///
/// Provider-free: the page hands in the state and the actions, so every phase
/// can be pumped on its own.
///
/// Two layouts, by what the phase asks of the user. A phase the router is
/// working through (checking, starting, scanning, searching, onboarding,
/// joining) is a centred status — there is nothing to do but wait, and a
/// cancel where there is a session to stop. Every other phase is a column the
/// user reads top to bottom, with its actions inline at the end, the way the
/// PnP wizard lays out a step.
///
/// Both list every node the session found, each with its outcome (#1738), so
/// the result screen says nothing the waiting screens had not already shown.
///
/// The [entry] decides two things (#2012). On the topology the flow scans
/// first and lists the nodes to pick from, and a screen with an outcome — added,
/// some added, failed, stopped — ends with Done only: to try again the user
/// starts over. PnP keeps Try again on those screens.
///
/// A waiting screen animates what the router is doing (`AddNodesMotion`):
/// scan rings while it looks for any node, and the scene of the controller
/// adding one once there is a node to add. The state it keeps is the motion's
/// alone. When the scene's session settles, its ending plays on the waiting
/// screen for [MeshSceneSpec.holdMs] before the result screen replaces
/// it — the result is already in its node list — and each change of
/// screen fades through. With animations off there is neither: the result
/// screen replaces the waiting one at once.
class AddNodesPhaseContent extends StatefulWidget {
  final AddNodesState state;
  final AddNodesEntry entry;

  /// The controller as the waiting motion draws it, by its own model. A router
  /// of no known model when not given.
  final MeshRouterArt? controllerArt;

  /// The height of the page's viewport, which the waiting screens place
  /// themselves in (`AddNodesWaitingFrame`): centred in it, and the rows
  /// beside the motion scrolling within it. 0 when the page has none, and the
  /// waiting screens then sit at its top.
  final double viewportHeight;

  /// Begins a run: PnP's `Start()`, or the topology's `Scan()` — also its
  /// Search again and "no nodes found"'s Check again.
  final VoidCallback onStart;

  /// Checks or unchecks one node in the topology's list.
  final ValueChanged<String>? onToggle;

  /// Adds the checked nodes (the topology's).
  final VoidCallback? onAddSelected;

  final VoidCallback onRecheck;

  /// Leaves the page: Done, and Cancel while a session runs (#1738). Leaving is
  /// what stops the session, and the route's `onExit` asks first when the
  /// session has reached a node (`confirmLeaveAddNodes`, #2071), so Cancel asks
  /// nothing of its own.
  final VoidCallback onDone;

  const AddNodesPhaseContent({
    super.key,
    required this.state,
    required this.entry,
    this.controllerArt,
    this.viewportHeight = 0,
    required this.onStart,
    this.onToggle,
    this.onAddSelected,
    required this.onRecheck,
    required this.onDone,
  });

  @override
  State<AddNodesPhaseContent> createState() => _AddNodesPhaseContentState();
}

/// A waiting screen kept on show while the scene plays its ending.
typedef _HeldEnding = ({AddNodesState before, AddNodesMotion ending});

class _AddNodesPhaseContentState extends State<AddNodesPhaseContent> {
  _HeldEnding? _held;
  Timer? _release;

  @override
  void didUpdateWidget(AddNodesPhaseContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.state;
    final next = widget.state;
    if (before.phase == next.phase) return;
    // Held only to be watched: with animations off the ending would be a
    // still frame standing between the user and the result.
    final animated = !MediaQuery.disableAnimationsOf(context);
    final ending = animated && _held == null
        ? addNodesEndingFor(shown: addNodesMotionFor(before), next: next.phase)
        : null;
    if (ending != null) {
      _held = (before: before, ending: ending);
      _release?.cancel();
      _release = Timer(
        const Duration(milliseconds: MeshSceneSpec.holdMs),
        () {
          if (mounted) setState(() => _held = null);
        },
      );
    } else if (_held != null) {
      // The flow moved on past its result — a new run — so the ending has
      // nothing left to show.
      _release?.cancel();
      _held = null;
    }
  }

  @override
  void dispose() {
    _release?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final held = _held;
    // A session's waiting screens share one key, and the other waiting screens
    // another, so a waiting phase to the next keeps the motion mounted and
    // changes only what changed. The two keys differ because their layouts
    // differ on a wide page (one column, or two): reading the router and
    // then following its session fades through, rather than jumping from one
    // to the other. Any other screen is its own.
    final waiting = held != null || addNodesMotionFor(widget.state) != null;
    final shownPhase = held?.before.phase ?? widget.state.phase;
    return _FadeThrough(
      child: KeyedSubtree(
        key: ValueKey(!waiting
            ? widget.state.phase.name
            : _isSessionPhase(shownPhase)
                ? 'session'
                : 'waiting'),
        child: _AddNodesPhaseScreen(
          state: widget.state,
          held: held,
          viewportHeight: widget.viewportHeight,
          entry: widget.entry,
          controllerArt: widget.controllerArt ?? meshRouterArt(modelNumber: ''),
          onStart: widget.onStart,
          onToggle: widget.onToggle,
          onAddSelected: widget.onAddSelected,
          onRecheck: widget.onRecheck,
          onDone: widget.onDone,
        ),
      ),
    );
  }
}

/// Fades [child] out and its replacement in, by `AddNodesTransitionSpec`:
/// the old one gone over the first part, the new one rising into place over
/// the rest. At once when animations are off.
class _FadeThrough extends StatelessWidget {
  const _FadeThrough({required this.child});

  /// Keyed: a new key is a new screen to fade to.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: still
          ? Duration.zero
          : const Duration(milliseconds: AddNodesTransitionSpec.durationMs),
      switchInCurve: const Interval(AddNodesTransitionSpec.outFraction, 1,
          curve: Cubic(0.2, 0, 0, 1)),
      // An outgoing child runs this backwards, 1 to 0, and is gone by the time
      // the incoming one starts: ease in, as `Cubic(0.4, 0, 1, 1)` flipped.
      switchOutCurve: const Interval(1 - AddNodesTransitionSpec.outFraction, 1,
          curve: Cubic(0, 0, 0.6, 1)),
      // The default's, unclipped: the mesh scene's arcs draw past its box.
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [...previous, if (current != null) current],
      ),
      // A new closure each build, so the switcher rebuilds every transition
      // and the one leaving is told it is leaving.
      transitionBuilder: (transitioned, animation) {
        final incoming = transitioned.key == child.key;
        // The one leaving takes no taps and says nothing while it fades: a
        // Done still under the finger as Try again starts a run would leave the
        // page mid-run, and two screens would answer to their identifiers at
        // once. Flags rather than a wrapper on the leaving one only, so the
        // tree keeps its shape and the screen keeps its state as it turns.
        return IgnorePointer(
          ignoring: !incoming,
          child: ExcludeSemantics(
            excluding: !incoming,
            child: AnimatedBuilder(
              animation: animation,
              child: transitioned,
              builder: (context, child) {
                final away = 1 - animation.value;
                return Opacity(
                  opacity: animation.value,
                  child: Transform.translate(
                    // In from below; out a little upwards.
                    offset: Offset(
                        0,
                        incoming
                            ? away * AddNodesTransitionSpec.riseOffset
                            : -away * AddNodesTransitionSpec.riseOffset / 2),
                    child: child,
                  ),
                );
              },
            ),
          ),
        );
      },
      child: child,
    );
  }
}

/// One screen of the page, for [state] — or, while [held], the waiting screen
/// [held] came from with its ending in place of the motion.
class _AddNodesPhaseScreen extends StatelessWidget {
  final AddNodesState state;
  final _HeldEnding? held;

  /// The height the page centres its content in (AddNodesWaitingFrame).
  final double viewportHeight;
  final AddNodesEntry entry;
  final MeshRouterArt controllerArt;
  final VoidCallback onStart;
  final ValueChanged<String>? onToggle;
  final VoidCallback? onAddSelected;
  final VoidCallback onRecheck;
  final VoidCallback onDone;

  const _AddNodesPhaseScreen({
    required this.state,
    required this.held,
    required this.viewportHeight,
    required this.entry,
    required this.controllerArt,
    required this.onStart,
    required this.onToggle,
    required this.onAddSelected,
    required this.onRecheck,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    final held = this.held;
    // The phase on show: the held screen's until the result replaces it.
    final shown = held?.before.phase ?? state.phase;
    return Semantics(
      // One anchor per page, keyed on the phase rather than on translated copy,
      // the shape the firmware pages use for their phase walk.
      identifier: 'add-nodes-phase-${shown.name}',
      child: switch (state.phase) {
        _ when held != null =>
          _waiting(context, held.before, ending: held.ending),
        AddNodesPhase.checking ||
        AddNodesPhase.starting ||
        AddNodesPhase.scanning ||
        AddNodesPhase.searching ||
        AddNodesPhase.onboarding ||
        AddNodesPhase.joining =>
          _waiting(context, state),
        // A waiting screen, as the session's own were, ending on its own. Done
        // is the way out where there is no back arrow (PnP): how long a stop
        // takes while a node is being added has not been measured (#2072).
        AddNodesPhase.stopping => _status(
            context,
            title: loc(context).addNodesStoppingTitle,
            description: loc(context).addNodesStoppingDesc,
            motion: AddNodesMotion.spinner,
            action: _doneButton(context),
          ),
        AddNodesPhase.picking => _picking(context),
        AddNodesPhase.ready => _guidance(context),
        AddNodesPhase.loadFailed => _message(
            context,
            title: loc(context).addNodes,
            description: state.error == null
                ? loc(context).errorUnexpected
                : localizeServiceError(context, state.error!),
            actions: [
              _recheckButton(context, primary: true),
              _doneButton(context)
            ],
          ),
        AddNodesPhase.busy => _message(
            context,
            title: loc(context).addNodesBusy,
            description: loc(context).addNodesBusyDesc,
            actions: [
              _recheckButton(context, primary: true),
              _doneButton(context)
            ],
          ),
        AddNodesPhase.unavailable => _message(
            context,
            title: loc(context).addNodesUnavailable,
            description: loc(context).addNodesUnavailableDesc,
            actions: [
              _recheckButton(context, primary: true),
              _doneButton(context)
            ],
          ),
        AddNodesPhase.noNodesFound => _noNodesFound(context),
        AddNodesPhase.failed => _failed(context),
        AddNodesPhase.partial => _partial(context),
        AddNodesPhase.joined => _joined(context),
        AddNodesPhase.cancelled => _message(
            context,
            title: loc(context).addNodes,
            actions: _outcomeActions(context),
          ),
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Phases
  // ---------------------------------------------------------------------------

  /// The waiting screen of [shown]'s phase, playing its motion — or [ending],
  /// once the session is over and its result is in.
  Widget _waiting(
    BuildContext context,
    AddNodesState shown, {
    AddNodesMotion? ending,
  }) {
    final (title, description, cancellable) = switch (shown.phase) {
      // A Start(MACAddresses) scans again, for about 18–30 s, before it adds
      // anything: the title says it is looking for the chosen nodes only, not
      // starting a second search (#2012, #2077).
      AddNodesPhase.starting || AddNodesPhase.searching => (
          shown.selected.isEmpty
              ? loc(context).addNodesSearchingNodes
              : loc(context).addNodesSearchingChosenNodes,
          loc(context).addNodesSearchingNodesDesc,
          true,
        ),
      AddNodesPhase.scanning => (
          loc(context).addNodesSearchingNodes,
          loc(context).addNodesSearchingNodesDesc,
          true,
        ),
      // Which node, as the second line: the motion follows the session, not
      // a node, so it cannot say (#2075). Held with the title over an ending,
      // as the words of the screen it ends: dropping it there would fade the
      // whole title block through as the ending starts.
      AddNodesPhase.onboarding => (
          loc(context).addNodesAddingNodes,
          switch (shown.nodeProgress) {
            (:final current, :final total) =>
              loc(context).addNodesNodeProgress(current, total),
            null => null,
          },
          true,
        ),
      // Nothing to press until every node has an outcome: the session is
      // over, so there is no Stop() behind a cancel, and leaving is the back
      // arrow's job. Singular or plural by the rows still waited for.
      AddNodesPhase.joining => (
          loc(context).addNodesWaitingOnlineTitle(_awaitedCount(shown)),
          null,
          false,
        ),
      _ => (loc(context).addNodes, null, false),
    };
    return _status(
      context,
      title: title,
      description: description,
      // [_status] offers Cancel only while the flow is running, which an
      // ending's state — a result — is not.
      cancellable: cancellable,
      // The screen's own: an ending's is the one it ends.
      sceneModel: shown.sceneModel,
      motion: ending ?? addNodesMotionFor(shown) ?? AddNodesMotion.spinner,
      session: _isSessionPhase(shown.phase),
    );
  }

  /// Before a session: how to get the new node ready.
  Widget _guidance(BuildContext context) => _column(
        context,
        children: [
          AppText.headlineSmall(loc(context).addNodes),
          AppGap.lg(),
          AppStyledText(text: loc(context).addNodesDesc),
          AppGap.lg(),
          AppStyledText(text: loc(context).addNodesPulseBlueDesc),
          AppGap.sm(),
          _lightGuideLink(context),
        ],
        actions: [
          _startButton(
            context,
            label: entry == AddNodesEntry.topology
                ? loc(context).addNodesSearch
                : loc(context).start,
          ),
        ],
      );

  /// The nodes a scan found, to check the ones to add (#2012). Each by its MAC,
  /// the one on its label — the scan reports no model — and its signal as
  /// bars, strongest first, so the node beside the router is usually the top
  /// one; the description says so (#2118).
  Widget _picking(BuildContext context) => _column(
        context,
        children: [
          AppText.headlineSmall(loc(context).addNodesPickTitle),
          AppGap.lg(),
          AppText.bodyMedium(loc(context).addNodesPickDesc),
          AppGap.xl(),
          for (final (i, node) in state.nodes.indexed) ...[
            if (i > 0) AppGap.sm(),
            _pickRow(context, node),
          ],
        ],
        actions: [
          AppButton.primary(
            label: loc(context).addNodesAddSelected(state.selected.length),
            identifier: 'add-nodes-add-selected',
            onTap: state.canAdd ? onAddSelected : null,
          ),
          AppButton.text(
            label: loc(context).addNodesSearchAgain,
            identifier: 'add-nodes-search-again',
            onTap: onStart,
          ),
        ],
      );

  Widget _pickRow(BuildContext context, AddNodesNodeUIModel node) {
    final mac = node.bleMacAddress;
    final checked = state.selected.contains(mac);
    final toggle = state.canToggle(mac) ? () => onToggle?.call(mac) : null;
    // Keyed on the node's MAC, not its place in the list (Article XVI §16.3).
    final key = mac.toLowerCase().replaceAll(':', '');
    // A bordered card per node, as the result screens list them
    // (AppNodeListCard), so each row reads as one unit to pick.
    //
    // The MAC, and the signal as bars only (#2118): the RSSI is the
    // controller's reading of the node's BLE advertising, which says roughly
    // how near the node is — green near, red far — and nothing about the link
    // it will join over. So no level is written or read out, as a word like
    // "Poor" would grade a link nothing is known about. The bars are the ones
    // Device Detail and the backhaul use (`UspSignalStrengthIndicator`), on
    // the same scale. A node with no reading shows none.
    //
    // One semantics node per row: the card's label and `selected` are all a
    // screen reader has, so its content is excluded — AppCard keeps its
    // children's semantics, and they would repeat the MAC after the label.
    // E2E finds the row by its identifier, and the checkbox carries none of
    // its own.
    return AppCard(
      identifier: 'add-nodes-pick-$key',
      semanticLabel: mac,
      isSelected: checked,
      onTap: toggle,
      child: ExcludeSemantics(
        child: Row(
          children: [
            // Display only: the card is the control. An enabled checkbox would
            // be a second focus stop and a second tap target on the same row.
            AppCheckbox(value: checked, onChanged: null),
            AppGap.lg(),
            Expanded(child: AppText.bodyMedium(mac)),
            if (node.rssi case final rssi?) ...[
              AppGap.lg(),
              UspSignalStrengthIndicator(rssi: rssi, showLabel: false),
            ],
          ],
        ),
      ),
    );
  }

  Widget _noNodesFound(BuildContext context) => _column(
        context,
        children: [
          AppText.headlineSmall(loc(context).addNodesNoNodesFoundTitle),
          AppGap.lg(),
          _noNodesTroubleshooting(context),
        ],
        // Not an outcome: nothing was tried, so the topology checks again — a
        // new scan — as PnP tries again.
        actions: [
          _startButton(
            context,
            label: entry == AddNodesEntry.topology
                ? loc(context).addNodesCheckAgain
                : loc(context).tryAgain,
          ),
          _doneButton(context),
        ],
      );

  /// No node joined. A failed request says why; otherwise each node says what
  /// became of it, and the checklist is for the ones the router found but could
  /// not add. With none found — the limit ran out while scanning, or a result
  /// outside the documented set — there is nothing to move closer, so it is "No
  /// nodes found"'s checklist instead.
  Widget _failed(BuildContext context) {
    final error = state.error;
    return _column(
      context,
      children: [
        // Singular or plural by the rows listed; with none — the request
        // failed, or the limit ran out while searching — it reads as one.
        AppText.headlineSmall(loc(context)
            .addNodesFailedTitle(state.nodes.isEmpty ? 1 : state.nodes.length)),
        if (error == null &&
            state.sessionResult == OnboardingSessionResult.targetNotFound) ...[
          AppGap.lg(),
          AppText.bodyMedium(loc(context).addNodesTargetNotFound),
        ],
        if (error != null) ...[
          AppGap.lg(),
          AppText.bodyMedium(localizeServiceError(context, error)),
        ],
        if (state.nodes.isNotEmpty) ...[
          AppGap.xl(),
          _nodeList(context),
        ],
        if (error == null) ...[
          AppGap.xl(),
          state.nodes.isEmpty
              ? _noNodesTroubleshooting(context)
              : _failedTroubleshooting(context),
        ],
      ],
      actions: _outcomeActions(context),
    );
  }

  /// Some nodes joined and some did not (#1738). Trying again is for the rest —
  /// with Try again on PnP, by starting over on the topology (#2012) — so the
  /// checklist is the failure's; where to put the new nodes waits until every
  /// node is in.
  Widget _partial(BuildContext context) => _column(
        context,
        children: [
          AppText.headlineSmall(loc(context).addNodesPartialTitle),
          AppGap.xl(),
          _nodeList(context),
          AppGap.xl(),
          _failedTroubleshooting(context),
        ],
        actions: _outcomeActions(context),
      );

  /// Every node joined: the user is told where the new nodes should go.
  Widget _joined(BuildContext context) {
    final added = state.nodes
        .where((n) => state.outcomeFor(n) == AddNodesNodeOutcome.added)
        .length;
    return _column(
      context,
      children: [
        AppText.headlineSmall(
            loc(context).addNodesAdded(added < 1 ? 1 : added)),
        AppGap.xl(),
        _nodeList(context),
        AppGap.xl(),
        AppText.titleMedium(loc(context).modalMoveChildNodesTitle),
        AppGap.sm(),
        AppText.bodyMedium(loc(context).modalMoveChildNodesDesc),
      ],
      actions: [_doneButton(context, primary: true)],
    );
  }

  /// What to check when the router found no node: its light, and its range.
  Widget _noNodesTroubleshooting(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppText.titleMedium(loc(context).modalTroubleshootNoNodesFound),
          AppGap.md(),
          AppBulletList(
            style: AppBulletStyle.number,
            children: [
              AppText.bodyMedium(
                  loc(context).modalTroubleshootNoNodesFoundDesc1),
              AppText.bodyMedium(
                  loc(context).modalTroubleshootNoNodesFoundDesc2),
            ],
          ),
          AppGap.sm(),
          _lightGuideLink(context),
        ],
      );

  /// What to do about the nodes that were found and not added.
  Widget _failedTroubleshooting(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppText.titleMedium(loc(context).addNodesFailedTroubleshootTitle),
          AppGap.md(),
          AppBulletList(
            style: AppBulletStyle.number,
            children: [
              AppText.bodyMedium(loc(context).addNodesFailedTroubleshootDesc1),
              AppText.bodyMedium(loc(context).addNodesFailedTroubleshootDesc2),
              AppText.bodyMedium(loc(context).addNodesFailedTroubleshootDesc3),
            ],
          ),
        ],
      );

  // ---------------------------------------------------------------------------
  // Node list
  // ---------------------------------------------------------------------------

  /// Every node the session found, in the router's order, each with its
  /// outcome. All of them, whatever the outcome: a node left off the list is a
  /// node the user cannot tell happened.
  Widget _nodeList(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, node) in state.nodes.indexed) ...[
            if (i > 0) AppGap.sm(),
            _nodeCard(context, node),
          ],
        ],
      );

  /// The rows still waited for — what the waiting title counts. At least 1, so
  /// the title never reads plural for none: with nothing to wait for, the
  /// notifier moves straight on to the result.
  int _awaitedCount(AddNodesState shown) {
    final awaited = shown.nodes
        .where((n) => shown.outcomeFor(n) == AddNodesNodeOutcome.waitingOnline)
        .length;
    return awaited < 1 ? 1 : awaited;
  }

  Widget _nodeCard(BuildContext context, AddNodesNodeUIModel node) {
    final outcome = state.outcomeFor(node);
    final model = node.modelNumber;
    final imageModel = node.imageModel;
    return AppNodeListCard(
      // The same standard image whether or not the model is known, so the
      // row does not change size when it arrives (#2120).
      leading: meshRouterArt(modelNumber: imageModel ?? '').row,
      // Grey while the model is not known; in colour once it is, and once the
      // node is added, whatever its model.
      leadingColorFilter:
          imageModel == null && outcome != AddNodesNodeOutcome.added
              ? MeshRouterArt.unknownModelFilter
              : null,
      title: model ?? node.bleMacAddress,
      // In words for every outcome: the check mark alone is not one a screen
      // reader can say, and the other three have no mark at all.
      description: switch (outcome) {
        AddNodesNodeOutcome.added => loc(context).addNodesStatusAdded,
        AddNodesNodeOutcome.adding => loc(context).addNodesStatusAdding,
        AddNodesNodeOutcome.waitingOnline =>
          loc(context).addNodesStatusWaitingOnline,
        AddNodesNodeOutcome.failed => loc(context).addNodesStatusFailed,
        AddNodesNodeOutcome.notTried => loc(context).addNodesStatusNotTried,
      },
      trailing: outcome == AddNodesNodeOutcome.added
          ? AppIcon.font(
              Icons.check_circle,
              color: Theme.of(context).colorScheme.primary,
              size: 20,
            )
          : null,
    );
  }

  // ---------------------------------------------------------------------------
  // Layouts
  // ---------------------------------------------------------------------------

  /// A phase the router is working through: its [motion], what it is doing,
  /// the nodes found so far, and a cancel while a session is in progress. The
  /// cancel only leaves the page: the route's `onExit` asks whether to stop,
  /// and leaving is what sends the `Stop()`. [action] is a screen's own way
  /// on, in the place of the cancel.
  ///
  /// It holds still (#2119). The motion's box, the title, the description and
  /// the action each keep one height on every waiting screen, whatever this one
  /// shows, and [AddNodesWaitingFrame] keeps the column where it first put it.
  /// So moving between the waiting phases, the session ending, and a row
  /// arriving move none of it.
  ///
  /// A [session]'s screen given at least
  /// [AddNodesWaitingLayoutSpec.twoColumnMinWidth] of the page's width lists
  /// the rows beside the rest, in a column that scrolls on its own, kept from
  /// the session's start even with no row yet, so the first one does not move
  /// the motion. Given less, and on the screens of no session, the rows are
  /// under the words.
  ///
  /// The motion and the words each fade through on their own when they
  /// change, so a beat of the scene to the next keeps the scene playing.
  Widget _status(
    BuildContext context, {
    required String title,
    String? description,
    bool cancellable = false,
    required AddNodesMotion motion,
    Widget? action,
    bool session = false,
    String? sceneModel,
  }) {
    final shownAction = action ??
        (cancellable && state.isRunning
            ? AppButton.text(
                label: loc(context).cancel,
                identifier: 'add-nodes-cancel',
                onTap: onDone,
              )
            : null);
    final motionSlot = SizedBox(
      height: AddNodesWaitingLayoutSpec.motionSlotHeight,
      child: Center(
        child: _FadeThrough(
          child: KeyedSubtree(
            // Every beat of the scene is one scene.
            key: ValueKey(motion.isScene ? 'scene' : motion.name),
            child: switch ((motion, motion.sceneBeat)) {
              (_, final beat?) => MeshScene(
                  beat: beat,
                  controller: controllerArt,
                  node: meshRouterArt(modelNumber: sceneModel ?? ''),
                ),
              (AddNodesMotion.scanRings, _) =>
                AddNodesScanRings(device: controllerArt.motion),
              _ => const AppLoader(),
            },
          ),
        ),
      ),
    );
    // Room for every title and description a waiting screen can show, so the
    // words take one height on all of them in this language.
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AddNodesReservedHeight(
          reserve: [
            for (final reserved in _waitingTitles(context))
              AppText.titleMedium(reserved, textAlign: TextAlign.center),
          ],
          child: _FadeThrough(
            child: KeyedSubtree(
              key: ValueKey(title),
              child: AppText.titleMedium(title, textAlign: TextAlign.center),
            ),
          ),
        ),
        AppGap.sm(),
        AddNodesReservedHeight(
          reserve: [
            for (final reserved in _waitingDescriptions(context))
              AppText.bodyMedium(reserved, textAlign: TextAlign.center),
          ],
          child: _FadeThrough(
            child: description == null
                ? const SizedBox.shrink(key: ValueKey('no description'))
                : KeyedSubtree(
                    key: ValueKey(description),
                    child: AppText.bodyMedium(description,
                        textAlign: TextAlign.center),
                  ),
          ),
        ),
      ],
    );
    // Room for a button whether or not this screen has one: Cancel while a
    // session runs, Done while one stops, none while nodes come online. An
    // enabled one, as a disabled button is drawn shorter; the reserve takes no
    // tap and no focus, so its callback never runs.
    final actionSlot = AddNodesReservedHeight(
      reserve: [
        AppButton.text(label: loc(context).cancel, onTap: () {}),
      ],
      child: Center(child: shownAction ?? const SizedBox.shrink()),
    );

    return LayoutBuilder(builder: (context, constraints) {
      final twoColumns = session &&
          constraints.maxWidth >= AddNodesWaitingLayoutSpec.twoColumnMinWidth;
      if (twoColumns) {
        return AddNodesWaitingFrame(
          viewportHeight: viewportHeight,
          main: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              motionSlot,
              AppGap.xl(),
              words,
              AppGap.xl(),
              actionSlot,
            ],
          ),
          side: SingleChildScrollView(child: _nodeList(context)),
        );
      }
      return AddNodesWaitingFrame(
        viewportHeight: viewportHeight,
        main: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            motionSlot,
            AppGap.xl(),
            words,
            if (state.nodes.isNotEmpty) ...[
              AppGap.xl(),
              // The full column width, as on the result screens, rather than
              // each card's own.
              SizedBox(width: double.infinity, child: _nodeList(context)),
            ],
            AppGap.xl(),
            actionSlot,
          ],
        ),
      );
    });
  }

  /// Every title a waiting screen can show, for [_status] to keep room for.
  List<String> _waitingTitles(BuildContext context) => [
        loc(context).addNodesSearchingNodes,
        loc(context).addNodesSearchingChosenNodes,
        loc(context).addNodesAddingNodes,
        loc(context).addNodesWaitingOnlineTitle(1),
        loc(context).addNodesWaitingOnlineTitle(2),
        loc(context).addNodesStoppingTitle,
        loc(context).addNodes,
      ];

  /// Every description a waiting screen can show, for [_status] to keep room
  /// for. The progress line with two-digit counts, the widest it gets.
  List<String> _waitingDescriptions(BuildContext context) => [
        loc(context).addNodesSearchingNodesDesc,
        loc(context).addNodesNodeProgress(88, 88),
        loc(context).addNodesStoppingDesc,
      ];

  /// A phase with a title, an optional line and its actions.
  Widget _message(
    BuildContext context, {
    required String title,
    String? description,
    required List<Widget> actions,
  }) =>
      _column(
        context,
        children: [
          AppText.headlineSmall(title),
          if (description != null) ...[
            AppGap.lg(),
            AppText.bodyMedium(description),
          ],
        ],
        actions: actions,
      );

  /// Content top to bottom, then the actions inline and leading-aligned.
  Widget _column(
    BuildContext context, {
    required List<Widget> children,
    required List<Widget> actions,
  }) =>
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...children,
              AppGap.xxl(),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actions,
                ),
              ),
            ],
          ),
        ),
      );

  // ---------------------------------------------------------------------------
  // Buttons
  // ---------------------------------------------------------------------------

  /// A screen with an outcome. On the topology it ends with Done only: trying
  /// again is starting over (#2012). PnP offers Try again as well.
  List<Widget> _outcomeActions(BuildContext context) =>
      entry == AddNodesEntry.topology
          ? [_doneButton(context, primary: true)]
          : [
              _startButton(context, label: loc(context).tryAgain),
              _doneButton(context),
            ];

  /// Opens the light guide (#2022), for a node whose light is not the one the
  /// screen describes.
  ///
  /// A link in text rather than a text button: an `AppButton` keeps its label
  /// on one line and ellipsises the rest, and on a 320px screen that cut the
  /// label short in six locales — German, Greek, both French, Polish and
  /// Swedish. A link wraps.
  ///
  /// `AppStyledText` forwards no identifier, so the E2E hook is a `Semantics`
  /// around it (constitution XVI §16.3). It is aligned to the start so that
  /// the hook is the label's own width: only the text opens the guide, an E2E
  /// click lands at the hook's centre, and in a column that stretches its
  /// children that centre is blank space past the label on a wide screen.
  Widget _lightGuideLink(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Semantics(
          identifier: 'add-nodes-light-guide',
          // The tag is written here, around text from the ARB files: an ARB
          // value cannot hold it, since a `{` there starts an ICU argument.
          child: AppStyledText(
            text: '{{lightGuide:${loc(context).addNodesLightDifferentColor}}}',
            onTapHandlers: {
              'lightGuide': () => showAddNodesLightGuide(context),
            },
          ),
        ),
      );

  Widget _startButton(BuildContext context, {required String label}) =>
      AppButton.primary(
        label: label,
        identifier: 'add-nodes-start',
        onTap: onStart,
      );

  Widget _recheckButton(BuildContext context, {bool primary = false}) => primary
      ? AppButton.primary(
          label: loc(context).addNodesCheckAgain,
          identifier: 'add-nodes-recheck',
          onTap: onRecheck,
        )
      : AppButton.text(
          label: loc(context).addNodesCheckAgain,
          identifier: 'add-nodes-recheck',
          onTap: onRecheck,
        );

  Widget _doneButton(BuildContext context, {bool primary = false}) => primary
      ? AppButton.primary(
          label: loc(context).done,
          identifier: 'add-nodes-done',
          onTap: onDone,
        )
      : AppButton.text(
          label: loc(context).done,
          identifier: 'add-nodes-done',
          onTap: onDone,
        );
}

/// Whether [phase] is one of a session's screens, from its start to its
/// ending: the ones that list the session's nodes. Reading the router, the
/// topology's scan and a stop list none.
bool _isSessionPhase(AddNodesPhase phase) => switch (phase) {
      AddNodesPhase.starting ||
      AddNodesPhase.searching ||
      AddNodesPhase.onboarding ||
      AddNodesPhase.joining =>
        true,
      _ => false,
    };
