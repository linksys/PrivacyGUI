import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/localizations/service_error_localizations.dart';
import 'package:privacy_gui/components/shortcuts/snack_bar.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/node_blink_provider.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// Blink [node]'s light, with the 20 s countdown and Stop while it blinks
/// (#1899, REQ-9).
///
/// The caller shows this only for a node with an `Identified_LED` row
/// (REQ-9a, `NodeLightsUIModel.canBlink`). Blink stays available while the
/// node blinks: tapping it again restarts the 20 s.
class NodeBlinkControl extends ConsumerWidget {
  const NodeBlinkControl({super.key, required this.node});

  final NodeEntity node;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = loc(context);
    final target = NodeLightTarget.of(node);
    final blink = ref.watch(nodeBlinkProvider);
    final blinking = blink.isBlinking(target);
    final writingThis = blink.pending == target;

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        AppButton.primaryOutline(
          identifier: 'node-detail-blink',
          label: l.nodeBlinkLight,
          isLoading: writingThis && !blink.stopping,
          onTap: blink.isBusy ? null : () => startNodeBlink(context, ref, node),
        ),
        if (blinking) ...[
          AppText.bodyMedium(l.nodeBlinkCountdown(blink.secondsLeft)),
          AppButton.text(
            identifier: 'node-detail-blink-stop',
            label: l.nodeBlinkStop,
            isLoading: writingThis && blink.stopping,
            onTap:
                blink.isBusy ? null : () => stopNodeBlink(context, ref, node),
          ),
        ],
      ],
    );
  }
}

/// Starts [node]'s blink, or restarts its 20 s, and says so when it did not
/// start. Shared by [NodeBlinkControl] and Live's top row (#2180).
Future<void> startNodeBlink(
    BuildContext context, WidgetRef ref, NodeEntity node) async {
  try {
    await ref.read(nodeBlinkProvider.notifier).start(NodeLightTarget.of(node));
  } on ServiceError catch (e) {
    if (!context.mounted) return;
    showFailedSnackBar(
        context, nodeBlinkFailureText(context, node.displayName, e));
  }
}

/// Stops [node]'s blink, and says so when it did not stop.
Future<void> stopNodeBlink(
    BuildContext context, WidgetRef ref, NodeEntity node) async {
  try {
    await ref.read(nodeBlinkProvider.notifier).stop(NodeLightTarget.of(node));
  } on ServiceError catch (e) {
    if (!context.mounted) return;
    showFailedSnackBar(
        context,
        loc(context).nodeActionFailed(
            node.displayName, localizeServiceError(context, e)));
  }
}

/// What to say when the blink on [nodeName] did not start.
///
/// The router no longer listing a row for the node, or refusing the Set with
/// 9007 — ledsmngr's answer for an agent that left the topology or a mesh
/// delivery that failed — both mean the node could not be reached, which is
/// the node's own sentence. Anything else keeps the app-wide message.
@visibleForTesting
String nodeBlinkFailureText(
    BuildContext context, String nodeName, ServiceError error) {
  final l = loc(context);
  final unreachable = switch (error) {
    ResourceNotFoundError() => true,
    UspCompleteFailureError(:final failures) =>
      failures.any((f) => f.errorCode == 9007),
    _ => false,
  };
  return unreachable
      ? l.nodeBlinkUnreachable(nodeName)
      : l.nodeActionFailed(nodeName, localizeServiceError(context, error));
}
