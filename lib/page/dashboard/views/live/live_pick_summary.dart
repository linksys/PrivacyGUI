import 'package:flutter/material.dart';
import 'package:privacy_gui/page/_shared/components/visible_tooltip.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/topology/helpers/topology_subtitle.dart';
import 'package:privacy_gui/page/topology/helpers/topology_tree_labels.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// What the map has picked, in one line, below a desktop (#2145): its name,
/// and its state with the line the map draws under the name. A tap on the
/// map picks and shows this rather than the details, so the map can be tapped
/// around without the details taking half of it each time (Austin,
/// 2026-12-24). The details open from here ([onOpen]).
///
/// The phone's sheet holds it under its handle; a tablet floats it at the
/// map's bottom, with [onClose] to let the pick go, which the phone's handle
/// row does with its back.
class LivePickSummary extends StatelessWidget {
  const LivePickSummary({
    super.key,
    required this.node,
    required this.onOpen,
    this.onClose,
  });

  final GraphNode node;

  /// Opens the pick's details: the tablet's panel, or the phone's sheet up.
  final VoidCallback onOpen;

  /// Lets the pick go. Null shows no button.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final line = [
      TopologyTreeLabels.status(context, node),
      TopologySubtitle.build(context, node),
    ].where((part) => part.isNotEmpty).join(' · ');
    return Row(
      children: [
        Expanded(
          child: AppListTile(
            identifier: 'dashboard-live-pick-summary',
            // One line each, cut where they do not fit, with the whole line a
            // tooltip away: a line, not the details.
            title: AppOverflowText(node.name),
            subtitle: AppOverflowText(line, variant: AppTextVariant.bodySmall),
            trailing: const Icon(Icons.chevron_right),
            onTap: onOpen,
          ),
        ),
        if (onClose case final onClose?)
          withVisibleTooltip(
              loc(context).close,
              AppIconButton(
                icon: const Icon(Icons.close),
                identifier: 'dashboard-live-pick-clear',
                tooltip: loc(context).close,
                styleVariant: ButtonStyleVariant.text,
                onTap: onClose,
              )),
      ],
    );
  }
}
