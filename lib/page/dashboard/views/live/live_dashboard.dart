import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/providers/usp_bars_visible_provider.dart';
import 'package:privacy_gui/page/_shared/components/device_category_ui.dart';
import 'package:privacy_gui/page/dashboard/models/live_filter.dart';
import 'package:privacy_gui/page/dashboard/models/live_match_line.dart';
import 'package:privacy_gui/page/dashboard/models/live_ripple.dart';
import 'package:privacy_gui/page/add_nodes/views/add_nodes_entry.dart';
import 'package:privacy_gui/page/admin/providers/system_info_data_provider.dart';
import 'package:privacy_gui/page/dashboard/models/usp_layout_envelope.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_controller.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_map.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_pane.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_provider.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/internet_settings/providers/wan_data_provider.dart';
import 'package:privacy_gui/page/topology/helpers/topology_search.dart';
import 'package:privacy_gui/page/topology/helpers/topology_subtitle.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
import 'package:privacy_gui/page/topology/views/topology_node_menus.dart';
import 'package:privacy_gui/page/topology/views/node_action_flow.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:ui_kit_library/ui_kit.dart';
import 'package:privacy_gui/page/topology/providers/node_attention_provider.dart';

/// The dashboard shown as Live (#2145): the network map, with the user's
/// cards beside it or in a drawer.
///
/// | Width            | The cards                         | A picked item              |
/// |------------------|-----------------------------------|----------------------------|
/// | desktop (> 905)  | a 400px column beside the map     | its details in the column  |
/// | tablet (601–905) | a 400px drawer from the right     | the drawer, on its details |
/// | phone (≤ 600)    | a sheet from the bottom           | the sheet, on its details  |
///
/// The widths are the app's own layout classes. While an item is picked, its
/// path is lit on the map; going back to the cards, or closing the drawer,
/// puts the map back as it was.
///
/// A pick follows the router: it is read against the graph the map draws now,
/// so its details and its path change as the devices do, and an item that
/// leaves the network takes its details with it. A pick also follows the
/// window: crossing a width class closes an open drawer — the layout it
/// belonged to is gone — and a pick the new layout would not show is dropped.
class LiveDashboard extends ConsumerStatefulWidget {
  const LiveDashboard({super.key, required this.header});

  /// The dashboard's title and actions, which Live puts at the top of its
  /// panel rather than across the page (decided 2026-12-21).
  final Widget header;

  @override
  ConsumerState<LiveDashboard> createState() => _LiveDashboardState();
}

class _LiveDashboardState extends ConsumerState<LiveDashboard> {
  final _mapController = TopologyController();

  /// The picked item, or null while the cards are shown. Shared with every
  /// [LiveDashboardPane], including one inside a drawer's route, so a pane's
  /// own "back" and a pick on the map move the same state.
  ///
  /// Holds the node as the graph drew it last, and [_follow] replaces it with
  /// the same id's node from each graph after.
  final _selection = ValueNotifier<GraphNode?>(null);

  /// The graph the map draws now, which a pick is read against.
  GraphData? _topology;

  /// The width class the last build laid out, to notice a window crossing one.
  _LiveLayout? _layout;

  /// The open drawer's or sheet's own context, while one is open: what closes
  /// it when the window leaves the width class it belongs to.
  BuildContext? _drawerContext;

  bool _drawerOpen = false;

  /// What of the map an open drawer covers, for the living view to frame a
  /// locked path clear of: the tablet drawer's width on the right, the phone
  /// sheet's half of the screen below. Zero on a desktop, where the column
  /// sits beside the map.
  EdgeInsets _framingInsets = EdgeInsets.zero;

  @override
  void initState() {
    super.initState();
    _selection.addListener(_releaseWhenCleared);
    _query.addListener(_onQueryChanged);
    // The column is read from the desktop grid at every width, so it lists the
    // same cards at the same heights whether the session opened straight into
    // Live — where the grid has never left the desktop breakpoint it boots on —
    // or came from a narrower grid (decided 2026-12-18). A frame later, as the
    // grid's own breakpoint catch-up does it, because moving the breakpoint
    // republishes the card forms. No layout is written: a breakpoint move is not
    // a layout change, and the grid moves back to its width when it returns.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(uspSliverDashboardControllerProvider)
          .setSlotCount(UspLayoutEnvelope.desktopSlotCount);
      // The bars are shown, and stay: nothing in Live scrolls the page, so a
      // bar the grid had scrolled away would have no way back (Austin,
      // 2026-12-21). See [_KeepsBarsShown].
      ref.read(uspBarsVisibleProvider.notifier).state = true;
    });
  }

  @override
  void dispose() {
    // Live can go while its drawer or sheet is open — the grid switch is in
    // it. The route outlives this state by a frame, and is closed after it,
    // when the navigator may change again.
    final drawer = _drawerContext;
    if (drawer != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final route = drawer.mounted ? ModalRoute.of(drawer) : null;
        if (route != null && route.isActive) {
          Navigator.of(drawer).removeRoute(route);
        }
      });
    }
    _selection.dispose();
    _query.dispose();
    _mapController.dispose();
    super.dispose();
  }

  /// The panel's search, shared with every pane (#2153).
  final _query = ValueNotifier<String>('');

  /// What the search matches on the map drawn now.
  Set<String> _matches() {
    final topology = _topology;
    if (topology == null || !mounted) return const {};
    return TopologySearch.match(
      topology,
      _query.value,
      subtitleOf: (node) => TopologySubtitle.build(context, node),
    );
  }

  /// A single match is picked, as the reference's "show on map" pointed at
  /// one thing (#2153). The filter is left as it is: it is the device list's
  /// too, and it marks the map again once the search is cleared.
  void _onQueryChanged() {
    // The results the pointer was on are gone with the query they listed.
    _hovered = null;
    _applyMarks();
    final matches = _matches();
    if (matches.length == 1) {
      _pick(matches.single);
      _searchPick = matches.single;
    } else if (_searchPick != null) {
      // The search no longer singles out what it picked, so the pick goes
      // and the results come back: a wider query, or a cleared one.
      if (_selection.value?.id == _searchPick) _selection.value = null;
      _searchPick = null;
    }
  }

  /// The item the search picked because it matched it alone, while that pick
  /// lasts.
  String? _searchPick;

  /// Enter picks the first of what matches: the shallowest, as the topology
  /// page's search moves to.
  void _submitSearch() {
    final topology = _topology;
    if (topology == null) return;
    final target = TopologySearch.targetAmong(topology, _matches());
    if (target != null) _pick(target);
  }

  /// The search result the pointer or the keyboard is on, if any (#2145).
  String? _hovered;

  void _onResultHover(String? id) {
    if (_hovered == id) return;
    _hovered = id;
    _applyMarks();
  }

  /// What each marked item's second line says: why it is lit (#2145).
  Map<String, String> _lines = const {};

  /// The mark on the map: the search's matches while it has text — the one
  /// result pointed at while it is — else the devices the device list's filter
  /// keeps, else none. The living view draws a pick over it while the pick
  /// lasts, and the mark again after.
  ///
  /// Each marked item is written what made it match, under its name.
  void _applyMarks() {
    final topology = _topology;
    if (topology == null || !mounted) return;
    final query = _query.value;
    final searching = query.trim().isNotEmpty;
    final devices =
        ref.read(devicesDataProvider).valueOrNull?.clientDevices ?? const [];
    final filter = ref.read(deviceFilterConfigProvider);
    final Set<String> marked;
    if (searching) {
      final matches = _matches();
      final hovered = _hovered;
      marked =
          hovered != null && matches.contains(hovered) ? {hovered} : matches;
    } else {
      marked = liveFilterItems(
        topology: topology,
        devices: devices,
        filter: filter,
      );
    }

    final byMac = {
      for (final device in devices) device.mac.toUpperCase(): device,
    };
    final lines = <String, String>{
      for (final node in topology.nodes)
        if (marked.contains(node.id))
          if (searching
                  ? liveSearchLine(node, query,
                      renderedSubtitle: TopologySubtitle.build(context, node))
                  : switch (byMac[
                      (node.metadata?['mac'] as String?)?.toUpperCase()]) {
                      final device? => liveFilterLine(device, filter,
                          l: loc(context),
                          categoryLabel: (category) =>
                              category.resolveLabel(context)),
                      null => null,
                    }
              case final line?)
            node.id: line,
    };
    if (!const MapEquality<String, String>().equals(lines, _lines)) {
      setState(() => _lines = lines);
    }
    if (!const SetEquality<String>()
        .equals(marked, _mapController.highlighted)) {
      _mapController.highlight(marked);
    }
  }

  /// The pick and the map's lock are one state seen from two sides: the
  /// living view locks on a tap and reports it ([_onMapSelection]); everything
  /// on this side that drops the pick — back, Escape in the column, a closed
  /// drawer, a node that left, a shrunk window — goes through [_selection],
  /// and this releases the lock to match. The view reports that release too,
  /// and [_onMapSelection] finds nothing left to do.
  void _releaseWhenCleared() {
    if (_selection.value != null) return;
    if (_mapController.selected != null) {
      _mapController.clearSelection();
      // And the whole map back. A camera the viewer had moved no longer
      // follows the graph, so the kit leaves it where it framed the pick —
      // above the sheet, beside the drawer — once the lock goes. Fitting
      // starts it following again. A release the viewer makes on the map
      // itself, a tap on empty canvas, keeps their camera.
      _mapController.fitAll();
    }
    // Back to the list: no row is pointed at or focused yet. A row the pointer
    // or the keyboard was on when it was picked went with the list, and told
    // nobody it had been left.
    if (_hovered != null) {
      _hovered = null;
      _applyMarks();
    }
  }

  /// The living view locked [id], or released its lock (null). It also reports
  /// locks and releases made through the controller, so a report of what is
  /// already picked is the echo of one made here, and changes nothing.
  void _onMapSelection(String? id) {
    if (id == _selection.value?.id) return;
    if (id == null) {
      _selection.value = null;
      return;
    }
    final node = _topology?.nodes.firstWhereOrNull((n) => n.id == id);
    if (node == null) return;
    // Another item picked on the map is the viewer's pick, not the search's.
    if (id != _searchPick) _searchPick = null;
    _selection.value = node;
    if (!context.isDesktopLayout) _openDrawer();
  }

  /// After a build that drew a new graph or crossed a width class: the pick
  /// re-read against the graph drawn now, and the drawer closed if the layout
  /// it belonged to is gone. The path a lock lights is the living view's: it
  /// reads the graph it is given.
  void _follow({required _LiveLayout? from, required _LiveLayout to}) {
    final picked = _selection.value;
    if (picked != null) {
      _selection.value =
          _topology?.nodes.firstWhereOrNull((n) => n.id == picked.id);
    }
    // A new graph can change what a mark holds.
    _applyMarks();
    if (from != null && from != to) {
      _closeDrawer();
      if (from == _LiveLayout.drawer && _panelOpen) {
        setState(() {
          _panelOpen = false;
          _framingInsets = EdgeInsets.zero;
        });
        // The desktop's column takes the pick over; a phone has nothing that
        // shows it until the next pick opens its sheet.
        if (to == _LiveLayout.sheet) _selection.value = null;
      }
      // The column was what showed it; below a desktop nothing would, until
      // the next pick opens a drawer.
      if (from == _LiveLayout.columns) _selection.value = null;
    }
  }

  /// Whether the tablet's panel is up: beside the map, not over it in a
  /// route, so the map keeps taking pans and picks (Austin, 2026-12-22).
  bool _panelOpen = false;

  /// Whether the panel came up for the map's search, on its field.
  bool _panelSearching = false;

  /// The tablet's panel, on the map's right side. A pick is framed clear of it
  /// from the frame after the pick, as the kit frames it then.
  void _openPanel({required bool searching}) {
    setState(() {
      _panelOpen = true;
      _panelSearching = searching;
      _framingInsets = const EdgeInsets.only(right: kLiveCardColumnWidth);
    });
  }

  /// Shuts the tablet's panel; the pick goes with it, as it went with the
  /// drawer, and the map gets its whole width back.
  void _closePanel() {
    if (!_panelOpen) return;
    setState(() {
      _panelOpen = false;
      _framingInsets = EdgeInsets.zero;
    });
    _selection.value = null;
  }

  /// Escape on the tablet: back from a pick first, as the panel's back does,
  /// then the panel shut.
  void _onPanelEscape() {
    if (_selection.value != null) {
      _selection.value = null;
    } else {
      _closePanel();
    }
  }

  void _closeDrawer() {
    final drawer = _drawerContext;
    if (drawer == null || !drawer.mounted) return;
    final route = ModalRoute.of(drawer);
    if (route == null) return;
    // Removed rather than popped, so it goes even when it is not on top: its
    // own "Details" opens a page over it, and a drawer left under that page
    // would still be there, over the wrong layout, when the user comes back.
    // What is over it stays. `removeRoute` completes the route's future, so
    // [_openDrawer] still runs its tail — the use Flutter documents it for,
    // a menu still up when the screen's orientation changes.
    Navigator.of(drawer).removeRoute(route);
  }

  void _openCards() {
    _selection.value = null;
    _openDrawer();
  }

  /// The map's search, below a desktop: the drawer, on its field (#2153).
  void _openSearch() {
    _selection.value = null;
    _openDrawer(searching: true);
  }

  /// A step from a picked item's details to another item — its node, a device
  /// on it — is a pick on the map, as a tap there would be: the map locks it
  /// and reports it, and [_onMapSelection] shows it (#2152).
  /// A restart or reset asked from the panel's node details, confirmed and run
  /// from here: this state lives as long as Live does, while the panel's own
  /// context goes with a drawer a resize takes away, and an action confirmed
  /// after that would be dropped (review finding 6).
  void _runNodeAction(NodeEntity node, NodeAction action) =>
      confirmAndRunNodeAction(
        context,
        ref,
        node,
        action,
        // The agent leaves the graph while it restarts, and its pick with it.
        onSent: () => _selection.value = null,
      );

  void _pick(String id) {
    _searchPick = null;
    // A picked result's list is replaced by its details, under the pointer,
    // which leaves no row to say the pointer left: the search's marks come
    // back now, for when the list does.
    _hovered = null;
    _applyMarks();
    _mapController.select(id);
  }

  /// Tablet and phone: the pane, for the cards, the search or a pick.
  ///
  /// The tablet's is the panel ([_openPanel]): ui_kit's [AppSideSheet] in its
  /// persistent mode, over the map's right side with no scrim, so the map
  /// beside it keeps taking pans and picks (Austin, 2026-12-22). The phone's
  /// is still the kit's modal sheet, as a route with its scrim: the kit has
  /// no sheet a phone can keep up beside the map yet, and one is asked of it.
  Future<void> _openDrawer({bool searching = false}) async {
    if (!context.isMobileLayout) {
      _openPanel(searching: searching);
      return;
    }
    if (_drawerOpen) return;
    _drawerOpen = true;
    // The sheet holds the lower half, so a pick is framed in the upper.
    final sheetHeight = MediaQuery.sizeOf(context).height / 2;
    setState(() => _framingInsets = EdgeInsets.only(bottom: sheetHeight));
    await showAppBottomSheet<void>(
      // On the root navigator: the sheet scrolls what it holds, and on the
      // shell's navigator that scroll would reach the shell's listener and
      // hide the top bar.
      context: Navigator.of(context, rootNavigator: true).context,
      padding: EdgeInsets.zero,
      displayMode: BottomSheetDisplayMode.expanded,
      // Half the screen, so the map stays in sight above it: what a search
      // or a filter lights is drawn there (Austin, 2026-12-22). What the
      // sheet holds scrolls inside it.
      maxHeight: sheetHeight,
      child: Builder(builder: (sheetContext) {
        _drawerContext = sheetContext;
        return LiveDashboardPane(
          header: widget.header,
          selection: _selection,
          topology: () => _topology,
          onPick: _pick,
          query: _query,
          onSearchSubmitted: _submitSearch,
          onResultHover: _onResultHover,
          runNodeAction: _runNodeAction,
          autofocusSearch: searching,
          scrolls: false,
        );
      }),
    );
    _drawerOpen = false;
    _drawerContext = null;
    if (mounted) setState(() => _framingInsets = EdgeInsets.zero);
    // Closed by the user, the pick goes with the drawer. Closed because the
    // window widened to a desktop, the column takes the pick over instead.
    if (mounted && !context.isDesktopLayout) _selection.value = null;
  }

  @override
  Widget build(BuildContext context) {
    final meshNetwork = ref.watch(devicesDataProvider).valueOrNull?.meshNetwork;
    final info = ref.watch(systemInfoDataProvider).valueOrNull?.model;
    final topology = meshNetwork == null || info == null
        ? null
        : UspTopologyBuilder.buildFromMeshNetwork(
            meshNetwork: meshNetwork,
            info: info,
            attention: ref.watch(nodeAttentionProvider),
          );
    final layout = _LiveLayout.of(context);
    // The device list's filter marks the map, set here or on the device list.
    ref.listen(deviceFilterConfigProvider, (_, __) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _applyMarks());
    });

    // Recorded here, acted on after the frame: moving the pick notifies the
    // panes and the map, which must not rebuild inside this build.
    final from = _layout;
    _topology = topology;
    _layout = layout;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _follow(from: from, to: layout);
    });

    // The topology page's node menus (#876, #2017), built here rather than in
    // the map: this context lasts across width classes, and the map is built
    // again under another parent at each crossing, so a confirmation opened
    // before a resize still has a mounted context when it is answered after.
    final nodeMenus = topology == null || meshNetwork == null
        ? null
        : topologyNodeMenus(
            context,
            ref,
            topology: topology,
            meshNetwork: meshNetwork,
            openAddNodes: addNodesEntryOf(
              context,
              ref,
              open: () => context.pushNamed(RouteNamed.addNodes),
            ),
          );

    final map = LiveDashboardMap(
      topology: topology,
      nodeMenus: nodeMenus,
      controller: _mapController,
      onSelectionChanged: _onMapSelection,
      // Up until the WAN has been read, as the dashboard's other readers take
      // it: a red router while the first read is in flight would be a false
      // alarm on every open.
      internetUp: ref.watch(wanIsUpProvider) ?? true,
      routerSignal: liveRouterSignal(
        meshNetwork?.master.connectedClients ?? const [],
      ),
      lineOf: (node) => _lines[node.id],
      framingInsets: _framingInsets,
    );

    if (layout == _LiveLayout.columns) {
      // Escape anywhere in Live, not only inside the column: a node opened from
      // the keyboard keeps the focus on the map.
      return _KeepsBarsShown(
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                _selection.value = null,
          },
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: map),
              AppSideSheet(
                position: SideSheetPosition.right,
                displayMode: SideSheetDisplayMode.persistent,
                width: kLiveCardColumnWidth,
                child: LiveDashboardPane(
                  header: widget.header,
                  selection: _selection,
                  topology: () => _topology,
                  onPick: _pick,
                  query: _query,
                  onSearchSubmitted: _submitSearch,
                  onResultHover: _onResultHover,
                  runNodeAction: _runNodeAction,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final markingDimensions = ref.watch(
      deviceFilterConfigProvider.select((filter) => filter.activeCount),
    );
    final panel = layout == _LiveLayout.drawer && _panelOpen;
    final stack = Stack(
      children: [
        Positioned.fill(child: map),
        PositionedDirectional(
          top: AppSpacing.md,
          end: AppSpacing.md,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The panel's search, which is in the drawer below a desktop.
              // While the drawer is shut, it counts what marks the map — the
              // filter's dimensions, and a search — so a lit map is never lit
              // for a reason out of sight (Austin, 2026-12-22).
              ValueListenableBuilder<String>(
                valueListenable: _query,
                builder: (context, query, _) {
                  final count =
                      markingDimensions + (query.trim().isNotEmpty ? 1 : 0);
                  return Stack(
                    key: const ValueKey('dashboard-live-search-marks'),
                    clipBehavior: Clip.none,
                    children: [
                      AppIconButton(
                        icon: const Icon(Icons.search),
                        identifier: 'dashboard-live-open-search',
                        tooltip: loc(context).liveSearch,
                        onTap: _openSearch,
                      ),
                      if (count > 0)
                        PositionedDirectional(
                          top: -4,
                          end: -4,
                          child: IgnorePointer(
                            child: AppBadge(label: '$count'),
                          ),
                        ),
                    ],
                  );
                },
              ),
              AppGap.sm(),
              AppIconButton(
                icon: const Icon(Icons.view_agenda_outlined),
                identifier: 'dashboard-live-open-cards',
                tooltip: loc(context).dashboardCards,
                onTap: _openCards,
              ),
            ],
          ),
        ),
        // The tablet's panel: over the map's right side with no scrim, so the
        // part of the map it leaves keeps taking pans and picks.
        if (panel)
          PositionedDirectional(
            top: 0,
            bottom: 0,
            end: 0,
            child: AppSideSheet(
              position: SideSheetPosition.right,
              displayMode: SideSheetDisplayMode.persistent,
              width: kLiveCardColumnWidth,
              child: LiveDashboardPane(
                header: widget.header,
                selection: _selection,
                topology: () => _topology,
                onPick: _pick,
                query: _query,
                onSearchSubmitted: _submitSearch,
                onResultHover: _onResultHover,
                runNodeAction: _runNodeAction,
                autofocusSearch: _panelSearching,
                onClose: _closePanel,
              ),
            ),
          ),
      ],
    );
    if (layout != _LiveLayout.drawer) return stack;
    // The panel is in the shell, as the desktop's column is, so its scrolling
    // is kept from the top bar; Escape anywhere in Live reaches it.
    return _KeepsBarsShown(
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _onPanelEscape,
        },
        child: stack,
      ),
    );
  }
}

/// Keeps Live's own scrolling — the column, the cards inside it, an item's
/// details — from the shell, which hides its top bar as a page scrolls down.
/// Live is not a page that scrolls: its panel does, and the bar stays
/// (Austin, 2026-12-21). The drawer and the sheet are on the root navigator,
/// outside the shell, so they need no such fence.
class _KeepsBarsShown extends StatelessWidget {
  const _KeepsBarsShown({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (_) => true,
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (_) => true,
        child: child,
      ),
    );
  }
}

/// The three ways Live lays itself out, by the app's own width classes.
enum _LiveLayout {
  /// The map and a card column side by side: desktop, wider than 905.
  columns,

  /// The map, with the cards in a drawer from the right: tablet, 601 to 905.
  drawer,

  /// The map, with the cards in a sheet from the bottom: phone, up to 600.
  sheet;

  static _LiveLayout of(BuildContext context) => context.isDesktopLayout
      ? columns
      : context.isMobileLayout
          ? sheet
          : drawer;
}
