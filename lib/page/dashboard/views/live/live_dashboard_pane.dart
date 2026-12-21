import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/dashboard/factories/usp_widget_factory.dart';
import 'package:privacy_gui/page/dashboard/models/live_card_column.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_controller.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/devices/views/usp_device_detail_view.dart';
import 'package:privacy_gui/page/topology/helpers/topology_nav_target.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';
import 'package:privacy_gui/page/topology/views/usp_node_detail_view.dart';
import 'package:privacy_gui/route/constants.dart';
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
    required this.topology,
    required this.onPick,
    this.scrolls = true,
  });

  /// The dashboard's title and actions, held at the top over the cards and
  /// over an item's details alike: in Live they are the panel's, so the map
  /// has the page's whole height (decided 2026-12-21).
  final Widget header;

  final ValueNotifier<GraphNode?> selection;

  /// The graph the map draws now. A function, because a drawer's pane is built
  /// once, when it opens, and the graph moves on after.
  final GraphData? Function() topology;

  /// Picks another item on the map, by its id: how a picked item's details
  /// step to its node, or to a device on it (#2152).
  final ValueChanged<String> onPick;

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
              topology: topology,
              onPick: onPick,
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

/// A picked item: everything its own detail page shows, from that page's own
/// body laid out narrow, and the way back to the cards (#2152). Escape goes
/// back too.
///
/// There is no link to the page: the panel is the page, so the map stays in
/// view. A step to another item — a device's node, a device on a node — is a
/// pick on the map, through [onPick].
class _LiveItemDetails extends StatelessWidget {
  const _LiveItemDetails({
    required this.node,
    required this.scrolls,
    required this.topology,
    required this.onPick,
    required this.onBack,
  });

  final GraphNode node;
  final bool scrolls;
  final GraphData? Function() topology;
  final ValueChanged<String> onPick;
  final VoidCallback onBack;

  /// Picks the item the map draws whose [field] of its metadata is [value].
  void _pickWhere(
    String? Function(Map<String, dynamic>? metadata) field,
    String value,
  ) {
    final match = topology()?.nodes.firstWhereOrNull(
        (n) => field(n.metadata)?.toUpperCase() == value.toUpperCase());
    if (match != null) onPick(match.id);
  }

  @override
  Widget build(BuildContext context) {
    // Which page this item has is the topology's one answer to it, the one the
    // topology page's own panel asks.
    final target = topologyNavTargetFor(node);
    final Widget body = switch (target?.route) {
      RouteNamed.uspNodeDetail => _LiveNodeDetails(
          deviceId: target!.queryParameters['deviceId']!,
          onDeviceTap: (device) =>
              _pickWhere((m) => m?['mac'] as String?, device.mac),
          onNodeTap: (deviceId) =>
              _pickWhere((m) => m?['deviceId'] as String?, deviceId),
          // The agent leaves the graph while it restarts, and its pick with it.
          onActionSent: onBack,
        ),
      RouteNamed.uspDeviceDetail => UspDeviceDetailBody(
          mac: target!.queryParameters['mac']!,
          narrow: true,
        ),
      _ => const SizedBox.shrink(),
    };
    final parent = target?.route == RouteNamed.uspDeviceDetail
        ? topology()?.parentOf(node.id)
        : null;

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
            body,
            if (parent != null) ...[
              AppGap.lg(),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppButton.text(
                  identifier: 'dashboard-live-parent',
                  label: '${loc(context).connectedTo}: ${parent.name}',
                  icon: AppIcon.font(Icons.account_tree_outlined),
                  onTap: () => onPick(parent.id),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A node's details in the panel. It reads the node lights again as it
/// appears, as the node's page does when it opens (#1898): nothing pushes
/// them.
class _LiveNodeDetails extends ConsumerStatefulWidget {
  const _LiveNodeDetails({
    required this.deviceId,
    required this.onDeviceTap,
    required this.onNodeTap,
    required this.onActionSent,
  });

  final String deviceId;
  final ValueChanged<ClientDevice> onDeviceTap;
  final ValueChanged<String> onNodeTap;
  final VoidCallback onActionSent;

  @override
  ConsumerState<_LiveNodeDetails> createState() => _LiveNodeDetailsState();
}

class _LiveNodeDetailsState extends ConsumerState<_LiveNodeDetails> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(nodeLightDataProvider.notifier).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    return UspNodeDetailBody(
      deviceId: widget.deviceId,
      narrow: true,
      onDeviceTap: widget.onDeviceTap,
      onNodeTap: widget.onNodeTap,
      onActionSent: widget.onActionSent,
    );
  }
}
