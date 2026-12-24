import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/ui_kit_page_view.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_router_art.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_scene.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_scene_spec.dart';
import 'package:privacy_gui/page/shell/usp_top_bar.dart';
import 'package:privacy_gui/page/topology/helpers/node_identifier.dart';
import 'package:privacy_gui/page/topology/models/node_reset_cleanup_state.dart';
import 'package:privacy_gui/page/topology/providers/node_reset_cleanup_notifier.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/navigation_extensions.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The cleanup after a node Factory Reset (#2117): the scene playing the
/// resets and the wait, and one row per node of the plan.
///
/// The cleanup runs in [nodeResetCleanupProvider], not here, so leaving this
/// page (its back arrow, the browser's Back) stops nothing and asks nothing:
/// there is nothing on the router to stop. The topology brings the page back
/// when it is entered while a cleanup runs or has a result to show. Leaving
/// once the cleanup has ended dismisses its result, as Done does.
class NodeResetCleanupView extends ConsumerStatefulWidget {
  const NodeResetCleanupView({super.key});

  @override
  ConsumerState<NodeResetCleanupView> createState() =>
      _NodeResetCleanupViewState();
}

class _NodeResetCleanupViewState extends ConsumerState<NodeResetCleanupView> {
  /// Read once, in [initState]: [dispose] dismisses through it, when `ref`
  /// can no longer be used.
  late final NodeResetCleanupNotifier _cleanup;

  /// Ticks the cable countdowns once a second while one shows.
  Timer? _ticker;

  /// Set once this page has asked to leave, so a rebuild does not ask again.
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _cleanup = ref.read(nodeResetCleanupProvider.notifier);
  }

  void _leave() {
    if (_leaving) return;
    _leaving = true;
    context.navigateBack(fallback: RouteNamed.uspTopology);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    // After the tree is done with this page: a provider is not to change
    // while widgets are being disposed. A result left behind is a result
    // seen; a running cleanup is not touched.
    final cleanup = _cleanup;
    Future.microtask(cleanup.dismiss);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(nodeResetCleanupProvider);
    final timings = ref.watch(nodeResetCleanupTimingsProvider);
    final asking = state.nodes.any((n) => n.asksForCable);
    if (asking && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!asking && _ticker != null) {
      _ticker!.cancel();
      _ticker = null;
    }

    return UiKitPageView(
      identifier: 'node-reset-cleanup',
      scrollable: false,
      // The Factory Reset the user picked: the page is its result.
      title: loc(context).factoryReset,
      topbar: const PreferredSize(
        preferredSize: Size.fromHeight(64),
        child: UspTopBar(),
      ),
      backFallback: RouteNamed.uspTopology,
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: (childContext, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          // At least the viewport, as add nodes' page does, so content
          // shorter than it centres in it; a taller one scrolls.
          constraints: BoxConstraints(
            minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: state.phase == ResetCleanupPhase.idle
                  ? _nothing(context)
                  : _cleanupColumn(context, state, timings),
            ),
          ),
        ),
      ),
    );
  }

  /// Opened with no cleanup, from a link: nothing to show, and no result to
  /// claim, so only the way back.
  Widget _nothing(BuildContext context) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Center(
          child: AppButton.primary(
            identifier: 'node-reset-cleanup-done',
            label: loc(context).done,
            onTap: _leave,
          ),
        ),
      );

  Widget _cleanupColumn(BuildContext context, ResetCleanupState state,
      NodeResetCleanupTimings timings) {
    final l = loc(context);
    final (title, description) = _words(context, state);
    final sceneModel = state.reset.firstOrNull?.model ?? '';
    return Column(
      children: [
        SizedBox(
          height: MeshSceneSpec.height,
          child: Center(
            child: MeshScene(
              beat: _beat(state),
              controller: watchMeshControllerArt(ref),
              node: meshRouterArt(modelNumber: sceneModel),
            ),
          ),
        ),
        AppGap.md(),
        Semantics(
          identifier: 'node-reset-cleanup-title',
          child: AppText.titleMedium(title, textAlign: TextAlign.center),
        ),
        if (description != null) ...[
          AppGap.sm(),
          AppText.bodyMedium(description, textAlign: TextAlign.center),
        ],
        AppGap.lg(),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final node in state.nodes)
                NodeResetCleanupRow(
                    node: node, unplugWindow: timings.unplugWindow),
            ],
          ),
        ),
        if (state.phase == ResetCleanupPhase.done) ...[
          AppGap.lg(),
          AppButton.primary(
            identifier: 'node-reset-cleanup-done',
            label: l.done,
            // Leaving dismisses the result (see dispose).
            onTap: _leave,
          ),
        ],
      ],
    );
  }

  static MeshSceneBeat _beat(ResetCleanupState state) => switch (state.phase) {
        ResetCleanupPhase.idle ||
        ResetCleanupPhase.resetting =>
          MeshSceneBeat.resetting,
        ResetCleanupPhase.waiting => MeshSceneBeat.leaving,
        ResetCleanupPhase.done => state.allRemoved
            ? MeshSceneBeat.removed
            : MeshSceneBeat.notAllRemoved,
      };

  /// The heading and the line under it, in the number of nodes the reset
  /// was for: one node reads as one, not as "nodes".
  static (String, String?) _words(
      BuildContext context, ResetCleanupState state) {
    final l = loc(context);
    final targets = state.targets;
    final count = targets.length;
    switch (state.phase) {
      case ResetCleanupPhase.idle || ResetCleanupPhase.resetting:
        final current = targets
            .indexWhere((n) => n.status == ResetCleanupNodeStatus.resetting);
        return (
          l.nodeResetCleanupResetting(count),
          // "Node 1 of 1" says nothing a single node's heading does not.
          current < 0 || count < 2
              ? null
              : l.nodeResetCleanupNodeProgress(current + 1, count),
        );
      case ResetCleanupPhase.waiting:
        return (
          l.nodeResetCleanupWaiting(count),
          l.nodeResetCleanupWaitingDesc(count),
        );
      case ResetCleanupPhase.done:
        return (
          state.allRemoved
              ? l.nodeResetCleanupAllRemoved(count)
              : l.nodeResetCleanupNotAllRemoved(count),
          state.mayMissNodes ? l.nodeResetCleanupMayMissNodes : null,
        );
    }
  }
}

/// One node of the cleanup: its name, where it is, and the request to unplug
/// its cable while that request stands.
class NodeResetCleanupRow extends StatelessWidget {
  const NodeResetCleanupRow(
      {super.key, required this.node, required this.unplugWindow});

  final ResetCleanupNode node;
  final Duration unplugWindow;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      identifier: nodeResetCleanupRowIdentifier(node.deviceId),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppListTile(
            title: AppText.labelLarge(node.name),
            // The tile's own default is one line, which cuts the longer
            // results short. Five lines hold the longest, 116 characters
            // in de and sv, at the narrowest width.
            subtitle: AppText.bodySmall(_status(context), maxLines: 5),
            trailing: switch (node.status) {
              ResetCleanupNodeStatus.removed =>
                Icon(Icons.check_circle, color: scheme.primary),
              ResetCleanupNodeStatus.stillInMesh ||
              ResetCleanupNodeStatus.notConfirmed ||
              ResetCleanupNodeStatus.notRemoved ||
              ResetCleanupNodeStatus.notReset =>
                Icon(Icons.error_outline, color: scheme.onSurfaceVariant),
              _ => null,
            },
          ),
          if (node.asksForCable)
            NodeResetCleanupCablePrompt(node: node, unplugWindow: unplugWindow),
        ],
      ),
    );
  }

  String _status(BuildContext context) {
    final l = loc(context);
    return switch (node.status) {
      ResetCleanupNodeStatus.pending => l.nodeResetCleanupRowPending,
      ResetCleanupNodeStatus.resetting => l.nodeResetCleanupRowResetting,
      ResetCleanupNodeStatus.leaving => l.nodeResetCleanupRowLeaving,
      ResetCleanupNodeStatus.removing => l.nodeResetCleanupRowRemoving,
      ResetCleanupNodeStatus.removed => l.nodeResetCleanupRowRemoved,
      ResetCleanupNodeStatus.stillInMesh => l.nodeResetCleanupRowStillInMesh,
      ResetCleanupNodeStatus.notConfirmed => l.nodeResetCleanupRowNotConfirmed,
      ResetCleanupNodeStatus.notRemoved => l.nodeResetCleanupRowNotRemoved,
      ResetCleanupNodeStatus.notReset => switch (node.skip) {
          ResetCleanupSkip.cannotRun => l.nodeResetCleanupRowCannotRun,
          ResetCleanupSkip.refused => l.nodeResetCleanupRowRefused,
          ResetCleanupSkip.alreadyGone => l.nodeResetCleanupRowAlreadyGone,
          ResetCleanupSkip.notReached ||
          null =>
            l.nodeResetCleanupRowNotReached,
        },
    };
  }
}

/// The request to unplug a wired node's uplink cable (#2117): counts down
/// [unplugWindow] from the node's own reset call, and once it is over with the
/// node still on the network, says it may join again. The page rebuilds it
/// once a second while one shows.
class NodeResetCleanupCablePrompt extends StatelessWidget {
  const NodeResetCleanupCablePrompt(
      {super.key, required this.node, required this.unplugWindow});

  final ResetCleanupNode node;
  final Duration unplugWindow;

  @override
  Widget build(BuildContext context) {
    final l = loc(context);
    final left = unplugWindow - clock.now().difference(node.resetAt!);
    final ask = node.wiring == ResetCleanupWiring.wired
        ? l.nodeResetCleanupUnplug(node.name)
        : l.nodeResetCleanupUnplugMaybe(node.name);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.md, 0, AppSpacing.md, AppSpacing.sm),
      child: AppSurface(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: left > Duration.zero
            ? Row(
                children: [
                  const Icon(Icons.cable, size: 18),
                  AppGap.sm(),
                  Expanded(child: AppText.bodySmall(ask)),
                  AppGap.sm(),
                  AppText.labelMedium(l.nodeResetCleanupCountdown(
                      (left.inMilliseconds / 1000).ceil())),
                ],
              )
            : Row(
                children: [
                  const Icon(Icons.cable, size: 18),
                  AppGap.sm(),
                  Expanded(
                    child: AppText.bodySmall(
                        l.nodeResetCleanupMayRejoin(node.name)),
                  ),
                ],
              ),
      ),
    );
  }
}
