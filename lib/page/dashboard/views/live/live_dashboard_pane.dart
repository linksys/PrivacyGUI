import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/dashboard/factories/usp_widget_factory.dart';
import 'package:privacy_gui/page/dashboard/models/live_card_column.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_controller.dart';
import 'package:privacy_gui/page/topology/views/components/node_detail_popup.dart';
import 'package:sliver_dashboard/sliver_dashboard.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// How wide the Live dashboard's card column and side drawer are (#2145).
///
/// 400 since 2026-12-18: at 360 the cards were 328px wide, where the device
/// card's serial number and MAC address broke mid-word. Close to a phone
/// grid's full width, at which every card is already checked.
const double kLiveCardColumnWidth = 400;

/// What sits beside the Live dashboard's map, or in its drawer (#2145): the
/// dashboard's [header], and under it the user's cards, one under another, or —
/// while an item on the map is picked — that item's details.
///
/// The same widget in all three places — the desktop column, the tablet
/// drawer and the phone's sheet — so the three cannot drift apart. [selection]
/// is shared with the map's owner: setting it shows an item, clearing it
/// returns to the cards, from here or from the map.
class LiveDashboardPane extends StatelessWidget {
  const LiveDashboardPane({
    super.key,
    required this.header,
    required this.selection,
    this.scrolls = true,
  });

  /// The dashboard's title and actions, held at the top over the cards and
  /// over an item's details alike: in Live they are the panel's, so the map
  /// has the page's whole height (decided 2026-12-21).
  final Widget header;

  final ValueNotifier<GraphNode?> selection;

  /// False inside a host that scrolls its content itself — `AppBottomSheet`
  /// does — where a scrolling list would be handed an unbounded height.
  final bool scrolls;

  @override
  Widget build(BuildContext context) {
    // Its own Material, because two of its three hosts are routes with none:
    // the cards' ink needs one, and a drawer or a sheet does not provide it.
    final body = ValueListenableBuilder<GraphNode?>(
      valueListenable: selection,
      builder: (context, node, _) => node == null
          ? _LiveCardList(scrolls: scrolls)
          : _LiveItemDetails(
              node: node,
              scrolls: scrolls,
              onBack: () => selection.value = null,
            ),
    );
    return Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: scrolls ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 0),
            child: header,
          ),
          scrolls ? Expanded(child: body) : body,
        ],
      ),
    );
  }
}

/// The user's cards in grid order, each as tall as [liveCardColumn] says.
class _LiveCardList extends ConsumerWidget {
  const _LiveCardList({required this.scrolls});

  final bool scrolls;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watched, beacons included: [LiveDashboard] moves the grid to the desktop
    // breakpoint a frame after it appears, and the stored layout can still be
    // loading when a session opens straight into Live.
    final controller = ref.watch(uspSliverDashboardControllerProvider);
    final factory = ref.watch(uspWidgetFactoryProvider);
    final slots = liveCardColumn(
      controller.layout.watch(context),
      slotCount: controller.slotCount.watch(context),
    );

    return LayoutBuilder(builder: (context, constraints) {
      final cardWidth = constraints.maxWidth - 2 * AppSpacing.lg;
      return ListView.separated(
        shrinkWrap: !scrolls,
        physics: scrolls ? null : const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        itemCount: slots.length,
        separatorBuilder: (_, __) => AppGap.lg(),
        itemBuilder: (context, index) {
          final slot = slots[index];
          // A ceiling, not a height, is what lets `DashboardCardTemplate` size
          // a card by its content.
          return ConstrainedBox(
            key: ValueKey('live-card-${slot.id}'),
            constraints: slot.fitsContent
                ? BoxConstraints(maxHeight: slot.maxHeight)
                : BoxConstraints.tightFor(height: slot.height),
            // Every card the column lists is one the factory builds.
            child: factory.buildWidget(slot.id, cardWidth: cardWidth)!,
          );
        },
      );
    });
  }
}

/// A picked item: what the topology page's panel shows for it, and the way
/// back to the cards. Escape goes back too.
class _LiveItemDetails extends StatelessWidget {
  const _LiveItemDetails({
    required this.node,
    required this.scrolls,
    required this.onBack,
  });

  final GraphNode node;
  final bool scrolls;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onBack},
      child: Focus(
        autofocus: true,
        child: ListView(
          shrinkWrap: !scrolls,
          physics: scrolls ? null : const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton.text(
                identifier: 'dashboard-live-back',
                label: loc(context).dashboardCards,
                icon: AppIcon.font(Icons.arrow_back),
                onTap: onBack,
              ),
            ),
            AppGap.md(),
            AppText.titleMedium(node.name),
            AppGap.md(),
            NodeDetailPopup.builder(
              context,
              node,
              node.metadata,
              showDetailsButton: true,
            ),
          ],
        ),
      ),
    );
  }
}
