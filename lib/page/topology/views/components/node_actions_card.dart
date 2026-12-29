import 'package:flutter/material.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/components/detail_widgets.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The actions on the node a detail page shows: Blink (#1899), then Reboot
/// and Factory Reset (#876), then Remove node (#2117).
///
/// Offers exactly [actions], in [NodeAction] order, under [blink] when there
/// is one, then Remove node when [onRemove] is set, and builds nothing when
/// there is none of them: an agent offers what its
/// `X_LINKSYS_SupportedOperations` lists, the router offers both, and an
/// offline node whose record can be removed offers Remove node alone. What a
/// tap does is the page's, because the router's two run the Administration
/// page's flow and an agent's run a node command.
class NodeActionsCard extends StatelessWidget {
  final Set<NodeAction> actions;
  final void Function(NodeAction action) onAction;

  /// The blink control, for a node whose light can blink; null otherwise.
  final Widget? blink;

  /// Removes the node's record, for an offline node that can be removed
  /// (`SlaveNode.canBeRemoved`); null otherwise.
  final VoidCallback? onRemove;

  /// False while a reset cleanup runs (#2117): Reboot, Factory Reset and
  /// Remove node show, disabled, until it ends. Blink is not a node action
  /// and stays.
  final bool enabled;

  const NodeActionsCard({
    super.key,
    required this.actions,
    required this.onAction,
    this.blink,
    this.onRemove,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final onRemove = this.onRemove;
    final hasButtons = actions.isNotEmpty || onRemove != null;
    if (!hasButtons && blink == null) return const SizedBox.shrink();
    return SizedBox(
      width: double.infinity,
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DetailCardHeader(
              icon: Icons.settings_power,
              title: loc(context).nodeActions,
            ),
            if (blink case final blink?) ...[
              AppGap.md(),
              blink,
            ],
            if (hasButtons) ...[
              AppGap.md(),
              // `Wrap`, not a `Row` of two: both labels are translated, and on
              // the desktop layout this card is a third of the page wide.
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final action in NodeAction.values)
                    if (actions.contains(action))
                      switch (action) {
                        // Identifiers spelled inline: the E2E harvester reads
                        // this file as text, so a composed value never reaches
                        // the specs' selector map.
                        NodeAction.reboot => AppButton.primaryOutline(
                            identifier: 'node-detail-reboot',
                            label: loc(context).reboot,
                            onTap: enabled
                                ? () => onAction(NodeAction.reboot)
                                : null,
                          ),
                        NodeAction.factoryReset => AppButton.primaryOutline(
                            identifier: 'node-detail-factory-reset',
                            label: loc(context).factoryReset,
                            onTap: enabled
                                ? () => onAction(NodeAction.factoryReset)
                                : null,
                          ),
                      },
                  if (onRemove != null)
                    AppButton.primaryOutline(
                      identifier: 'node-detail-remove',
                      label: loc(context).removeNode,
                      onTap: enabled ? onRemove : null,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
