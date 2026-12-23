import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/dashboard/factories/usp_widget_factory.dart';
import 'package:privacy_gui/page/dashboard/models/live_card_column.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_controller.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_search_bar.dart';
import 'package:privacy_gui/page/topology/helpers/topology_search.dart';
import 'package:privacy_gui/page/topology/helpers/topology_subtitle.dart';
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
    required this.query,
    required this.onSearchSubmitted,
    required this.onResultHover,
    required this.runNodeAction,
    this.autofocusSearch = false,
    this.onClose,
    this.searchFocus,
    this.scrollController,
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

  /// The search, and Enter in it, shared with the map's owner (#2153).
  final ValueNotifier<String> query;
  final VoidCallback onSearchSubmitted;

  /// A search result pointed at or focused (its item's id), or none (null):
  /// the map marks that one alone while it lasts (#2145).
  final ValueChanged<String?> onResultHover;

  /// A restart or reset asked from a node's details, confirmed and run by the
  /// map's owner, whose context outlives a drawer a resize takes away.
  final void Function(NodeEntity node, NodeAction action) runNodeAction;

  /// Focuses the search as the pane appears: the map's search opened it.
  final bool autofocusSearch;

  /// Shuts the pane, from a button beside the header: the tablet's panel,
  /// which nothing outside it closes, since the map beside it takes taps of
  /// its own. Null shows no button.
  final VoidCallback? onClose;

  /// The search field's focus, for the phone's sheet: see
  /// [LiveSearchBar.focusNode].
  final FocusNode? searchFocus;

  /// The phone's sheet's scroll controller, for a pane that is the sheet's
  /// content. The pane is then one scroll view, its header and search bar
  /// included: a drag anywhere on it moves the sheet at the top of its scroll,
  /// and at rest the header is nearly all of the sheet there is to take hold
  /// of. Its cards are still built as they come into view, as the column's
  /// are. Null in the column and the drawer, where the header stays put over a
  /// list that scrolls on its own.
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final inSheet = scrollController != null;
    // What is under the search bar. In the sheet an item's details and the
    // search results are laid out whole, in the sheet's scroll: neither builds
    // a card.
    final body = ListenableBuilder(
      listenable: Listenable.merge([selection, query]),
      builder: (context, _) {
        Widget whole(Widget box) =>
            inSheet ? SliverToBoxAdapter(child: box) : box;
        final node = selection.value;
        if (node != null) {
          return whole(_LiveItemDetails(
            // One state per item: another item picked opens on its own first
            // tab, unscrolled, and reads its node's lights afresh.
            key: ValueKey(node.id),
            node: node,
            scrolls: !inSheet,
            topology: topology,
            onPick: onPick,
            onBack: () => selection.value = null,
            runNodeAction: runNodeAction,
          ));
        }
        // Several matches are listed, in the map's order; one is picked by
        // the map's owner, so it is shown as a pick instead.
        final graph = topology();
        final matched = graph == null
            ? const <String>{}
            : TopologySearch.match(graph, query.value,
                subtitleOf: (n) => TopologySubtitle.build(context, n));
        if (graph != null && matched.length > 1) {
          return whole(LiveSearchResults(
            results: [
              for (final n in graph.nodes)
                if (matched.contains(n.id)) n,
            ],
            onPick: onPick,
            scrolls: !inSheet,
            onHover: onResultHover,
          ));
        }
        return _LiveCardList(asSliver: inSheet);
      },
    );
    final top = [
      Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 0),
        child: onClose == null
            ? header
            : Row(
                children: [
                  Expanded(child: header),
                  AppIconButton(
                    icon: const Icon(Icons.close),
                    identifier: 'dashboard-live-close-panel',
                    tooltip: loc(context).close,
                    styleVariant: ButtonStyleVariant.text,
                    onTap: onClose,
                  ),
                ],
              ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 0),
        child: LiveSearchBar(
          query: query,
          onSubmitted: onSearchSubmitted,
          autofocus: autofocusSearch,
          focusNode: searchFocus,
        ),
      ),
    ];
    // Its own Material, because none of its hosts is a page with one: the
    // cards' ink needs one.
    return Material(
      type: MaterialType.transparency,
      child: inSheet
          ? CustomScrollView(
              controller: scrollController,
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: top,
                  ),
                ),
                body,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [...top, Expanded(child: body)],
            ),
    );
  }
}

/// The user's cards in grid order, each as tall as [liveCardColumn] says.
class _LiveCardList extends ConsumerWidget {
  const _LiveCardList({required this.asSliver});

  /// As a sliver of the sheet's scroll, or as a list that scrolls on its own.
  /// Either builds a card as it comes into view.
  final bool asSliver;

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

    Widget card(int index, double width) {
      final slot = slots[index];
      // A ceiling, not a height, is what lets `DashboardCardTemplate` size
      // a card by its content.
      return ConstrainedBox(
        key: ValueKey('live-card-${slot.id}'),
        constraints: slot.fitsContent
            ? BoxConstraints(maxHeight: slot.maxHeight)
            : BoxConstraints.tightFor(height: slot.height),
        // Every card the column lists is one the factory builds.
        child:
            factory.buildWidget(slot.id, cardWidth: width - 2 * AppSpacing.lg)!,
      );
    }

    const padding = EdgeInsets.all(AppSpacing.lg);
    if (asSliver) {
      return SliverLayoutBuilder(
        builder: (context, constraints) => SliverPadding(
          padding: padding,
          sliver: SliverList.separated(
            itemCount: slots.length,
            separatorBuilder: (_, __) => AppGap.lg(),
            itemBuilder: (context, index) =>
                card(index, constraints.crossAxisExtent),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => ListView.separated(
        padding: padding,
        itemCount: slots.length,
        separatorBuilder: (_, __) => AppGap.lg(),
        itemBuilder: (context, index) => card(index, constraints.maxWidth),
      ),
    );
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
    super.key,
    required this.node,
    required this.scrolls,
    required this.topology,
    required this.onPick,
    required this.onBack,
    required this.runNodeAction,
  });

  final GraphNode node;
  final bool scrolls;
  final GraphData? Function() topology;
  final ValueChanged<String> onPick;
  final VoidCallback onBack;
  final void Function(NodeEntity node, NodeAction action) runNodeAction;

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
          runAction: runNodeAction,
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
              child: AppIconButton(
                icon: const Icon(Icons.arrow_back),
                identifier: 'dashboard-live-back',
                tooltip: loc(context).back,
                styleVariant: ButtonStyleVariant.text,
                onTap: onBack,
              ),
            ),
            // Live's own step first, ahead of the long page below: the node a
            // device is on (#2152).
            if (parent != null) ...[
              AppGap.sm(),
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
            AppGap.md(),
            body,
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
    required this.runAction,
  });

  final String deviceId;
  final ValueChanged<ClientDevice> onDeviceTap;
  final ValueChanged<String> onNodeTap;
  final void Function(NodeEntity node, NodeAction action) runAction;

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
      runAction: widget.runAction,
    );
  }
}
