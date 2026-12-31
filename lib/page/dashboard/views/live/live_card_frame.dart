import 'package:flutter/material.dart';
import 'package:privacy_gui/page/_shared/components/dashboard_card_template.dart';
import 'package:privacy_gui/page/dashboard/models/live_card_column.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// Live's frame for a dashboard card (#2145): the card's title and summary in
/// one row, and its body under it while it is open. The cards are the grid's
/// own — [DashboardCardTemplate] draws them through this — so nothing a card
/// says is written a second time for Live (Austin, 2026-12-31).
///
/// - **Shut:** the title, the card's badge, its summary (the value its popup
///   form shows), and the way to its page.
/// - **Open:** the title, the badge and the way to its page; under them the
///   card's own header action, at the end of a line of its own, then the body,
///   as tall as [slot] lets it be, then the card's footer. The action is not
///   in the row as it is in the grid's header: Live's column is narrower than
///   a grid card, and in the row it cut the title short and itself as well
///   ("Network Sta…", "Renew L…", 2026-12-31 bench).
/// - **Loading:** a row like the shut ones, two placeholder lines in place of
///   the title and the summary, that does not open: the card's title is its
///   own to say, and the frame does not guess it.
/// - Tapping the row opens or shuts it, at once: the row and the body are the
///   whole of it, and no motion is drawn for the change.
/// - The row is the tile's own padding and nothing more; the body is set in by
///   the same width, so it lines up under the title.
@immutable
class LiveCardFrame implements DashboardCardFrame {
  const LiveCardFrame({
    required this.slot,
    required this.open,
    required this.onToggle,
    this.tabs,
  });

  /// Which card, and how tall its body may be ([liveCardColumn]).
  final LiveCardSlot slot;

  final bool open;
  final VoidCallback onToggle;

  /// The tabs to show of a tabbed card ([liveCardTabs]); all of them when
  /// null.
  final List<int>? tabs;

  @override
  Widget build(BuildContext context, DashboardCardTemplate card) =>
      _LiveCardFrameView(frame: this, card: card);

  @override
  Widget buildLoading(BuildContext context) => AppCard(
        key: ValueKey('live-card-loading-${slot.id}'),
        padding: EdgeInsets.zero,
        // The kit's tile, so the row is padded as the shut rows are; no onTap,
        // so it is not a button.
        child: AppListTile(
          title: Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppSkeleton.text(width: 120, height: 18),
          ),
          subtitle: Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppSkeleton.text(width: 64, height: 12),
          ),
        ),
      );
}

class _LiveCardFrameView extends StatelessWidget {
  const _LiveCardFrameView({required this.frame, required this.card});

  final LiveCardFrame frame;
  final DashboardCardTemplate card;

  @override
  Widget build(BuildContext context) {
    final slot = frame.slot;
    final open = frame.open;
    final summary = card.popupValue;
    final detail = card.frameDetailAction(context,
        identifier: 'dashboard-live-card-detail-${slot.id}');
    final action = card.trailing;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The row that opens and shuts, and beside it, not inside it, the
          // way to the card's page: a tile merges what it holds into one node,
          // which would leave it no button of its own for a screen reader, and
          // no hook.
          Row(
            children: [
              Expanded(
                child: Semantics(
                  expanded: open,
                  child: AppListTile(
                    identifier: 'dashboard-live-card-${slot.id}',
                    leading: card.leading,
                    title: Row(
                      children: [
                        Flexible(
                          child: AppText.titleMedium(
                            card.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (card.titleBadge case final badge?) ...[
                          AppGap.sm(),
                          badge,
                        ],
                      ],
                    ),
                    // The summary says what the body would; open, the body
                    // says it.
                    subtitle: open || summary == null || summary.isEmpty
                        ? null
                        : AppText.bodySmall(
                            summary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                    trailing:
                        Icon(open ? Icons.expand_less : Icons.expand_more),
                    onTap: frame.onToggle,
                  ),
                ),
              ),
              if (detail != null) ...[detail, AppGap.sm()],
            ],
          ),
          if (open)
            // The tile's own bottom padding is the gap above the body.
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (action != null) ...[
                    Align(
                      key: ValueKey('live-card-action-${slot.id}'),
                      alignment: AlignmentDirectional.centerEnd,
                      child: action,
                    ),
                    AppGap.sm(),
                  ],
                  // Told a height, the body fills it; told a ceiling, it is
                  // as tall as itself up to that (see [liveCardColumn]).
                  ConstrainedBox(
                    key: ValueKey('live-card-body-${slot.id}'),
                    constraints: slot.fitsContent
                        ? BoxConstraints(maxHeight: slot.maxHeight)
                        : BoxConstraints.tightFor(height: slot.height),
                    child: card.frameBody(context, tabs: frame.tabs),
                  ),
                  if (card.frameFooter case final footer?) ...[
                    AppGap.md(),
                    footer,
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
