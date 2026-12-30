import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/providers/usp_bars_visible_provider.dart';
import 'package:privacy_gui/page/_shared/components/device_category_ui.dart';
import 'package:privacy_gui/page/dashboard/models/live_blocked.dart';
import 'package:privacy_gui/page/topology/helpers/topology_tree_labels.dart';
import 'package:privacy_gui/page/dashboard/models/live_filter.dart';
import 'package:privacy_gui/page/dashboard/models/live_match_line.dart';
import 'package:privacy_gui/page/dashboard/models/live_ripple.dart';
import 'package:privacy_gui/page/add_nodes/views/add_nodes_entry.dart';
import 'package:privacy_gui/page/admin/providers/system_info_data_provider.dart';
import 'package:privacy_gui/page/dashboard/models/usp_layout_envelope.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_controller.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_map.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/views/instant_privacy_switch_flow.dart';
import 'package:privacy_gui/page/mac_filter/views/mac_filter_block_flow.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_preferences_provider.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_drawer.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_item_actions.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_protection_section.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_pane.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_pick_summary.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_search_bar.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_provider.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/internet_settings/providers/wan_data_provider.dart';
import 'package:privacy_gui/page/topology/helpers/topology_search.dart';
import 'package:privacy_gui/page/topology/helpers/topology_subtitle.dart';
import 'package:privacy_gui/page/topology/helpers/usp_topology_builder.dart';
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

  /// What of the map the tablet's panel covers, for the living view to frame
  /// a locked path clear of: its width on the right. Zero on a desktop, where
  /// the column sits beside the map; the phone's follows its sheet instead.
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
      // The list is not pushed, so the session's copy is read again as Live
      // opens, past the GET cache (#2180).
      if (ref
          .read(deviceCapabilitiesProvider)
          .has(DeviceCapability.wifiMacFilter)) {
        ref.read(macFilterDataProvider.notifier).refresh();
      }
      // The bars are shown, and stay: nothing in Live scrolls the page, so a
      // bar the grid had scrolled away would have no way back (Austin,
      // 2026-12-21). See [_KeepsBarsShown].
      ref.read(uspBarsVisibleProvider.notifier).state = true;
    });
  }

  @override
  void dispose() {
    _selection.dispose();
    _query.dispose();
    _sheet.dispose();
    _mapController.dispose();
    super.dispose();
  }

  /// The search on the map (#2153).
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

  /// What the map's search lists under it: the items a search matches, in
  /// the map's order, while it matches several and none is picked. One match
  /// is picked, and a pick shows in the panel.
  List<GraphNode> _results() {
    final topology = _topology;
    if (topology == null || _selection.value != null) return const [];
    final matches = _matches();
    if (matches.length < 2) return const [];
    return [
      for (final node in topology.nodes)
        if (matches.contains(node.id)) node,
    ];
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
    } else if (matches.length > 1) {
      // A search that lists several shows them under it, and a pick would
      // hide the list: the list replaces the pick, whoever made it.
      _searchPick = null;
      _selection.value = null;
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
                  : switch (byMac[liveNodeMac(node)]) {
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
    // The kit gives the camera back as the lock goes: to where the viewer had
    // it, or a fit of the whole map while it follows the graph (ui_kit
    // 3.10.4, linksys/privacyGUI-UI-kit#183).
    if (_mapController.selected != null) _mapController.clearSelection();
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
    // Below a desktop a tap on the map picks and shows a summary, and the
    // details open from it; a pick made here — a search's, a step from the
    // details — opens them (Austin, 2026-12-24). A drawer already up shows
    // the new pick either way.
    final open = _openOnPick;
    _openOnPick = false;
    if (!context.isDesktopLayout && open) _openDrawer();
  }

  /// Set by [_pick] for the report its lock brings back: that pick opens the
  /// details, where a tap on the map shows its summary.
  bool _openOnPick = false;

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
      // Leaving the phone for a tablet lets the pick go, as before: nothing
      // there shows it until the next pick opens the panel.
      if (from == _LiveLayout.sheet && to == _LiveLayout.drawer) {
        _selection.value = null;
      }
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

  /// The tablet's panel, on the map's right side. A pick is framed clear of it
  /// from the frame after the pick, as the kit frames it then.
  void _openPanel() {
    setState(() {
      _panelOpen = true;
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

  /// The panel's content, which every width hosts: the cards, or a pick's
  /// details.
  LiveDashboardPane _pane({
    Widget? header,
    VoidCallback? onClose,
    ScrollController? scrollController,
    bool showBack = true,
  }) =>
      LiveDashboardPane(
        header: header,
        selection: _selection,
        topology: () => _topology,
        onPick: _pick,
        // The phone's sheet holds them in its handle's row instead.
        itemActions: scrollController == null ? _itemActions : null,
        onClose: onClose,
        scrollController: scrollController,
        showBack: showBack,
      );

  /// The desktop's column and the tablet's panel: one persistent side sheet,
  /// 400 px wide.
  Widget _sidePanel(Widget pane) => AppSideSheet(
        position: SideSheetPosition.right,
        displayMode: SideSheetDisplayMode.persistent,
        width: kLiveCardColumnWidth,
        child: pane,
      );

  /// The devices online on Wi‑Fi that the session's list keeps off, as last
  /// seen: one the router let on is a list changed where no push comes from.
  Set<String> _contradicted = const {};

  /// Reads the session's filter again when a device it lists as kept off is
  /// online on Wi‑Fi, once for each such set of devices (#2180). Right after a
  /// write from Live the read waits out the reload, by which time a blocked
  /// station is off.
  void _readFilterAgainOnContradiction(MacFilterData? filter) {
    final devices =
        ref.read(devicesDataProvider).valueOrNull?.clientDevices ?? const [];
    final seen = filter == null
        ? const <String>{}
        : {
            for (final d in devices)
              if (d.isActive && d.isWifi && isMacFilterBlocked(filter, d.mac))
                d.mac.toUpperCase(),
          };
    if (const SetEquality<String>().equals(seen, _contradicted)) return;
    _contradicted = seen;
    if (seen.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(macFilterDataProvider.notifier).refresh();
    });
  }

  void _openCards() {
    _selection.value = null;
    _openDrawer();
  }

  /// A pick's actions in the top row ([LiveItemActions]), built in [build],
  /// where Add nodes' entry is watched.
  Widget Function(GraphNode node)? _itemActions;

  /// A restart or reset asked from a pick's actions, confirmed and run from
  /// here: this state lives as long as Live does, while the panel's own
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

  /// Remove on an offline node (#2117), confirmed and run from here: once the
  /// node is gone the panel goes back to the cards and Live stays, where the
  /// node page's own Remove would have left the dashboard.
  void _removeNode(SlaveNode node) => confirmAndRemoveNode(context, ref, node,
      onRemoved: () => _selection.value = null);

  /// Add nodes' entry, as [build] last watched it; null where the router
  /// does not onboard. The drawer's item runs it from here.
  VoidCallback? _addNodes;

  /// Opens the drawer of global functions (#2202), from the button left of
  /// the title.
  void _openMenu() => openLiveDrawer(context,
      handlers: _menuHandlers, canPin: context.isDesktopLayout);

  /// What the drawer and the rail run from here.
  LiveDrawerHandlers get _menuHandlers => (
        setInstantPrivacy: _setInstantPrivacy,
        addNodes: _addNodes,
      );

  /// The Instant Privacy switch in the drawer, confirmed and run from here
  /// once the drawer has closed (#2180, decision 5).
  void _setInstantPrivacy(bool on, MacFilterData filter) =>
      confirmAndSetInstantPrivacy(
        context,
        ref,
        on: on,
        filter: filter,
        onlineWifiMacs: liveOnlineWifiMacs(
          ref.read(devicesDataProvider).valueOrNull?.clientDevices ?? const [],
        ),
      );

  /// Block or Unblock on a device (#2180), confirmed and run from here.
  void _block(ClientDevice device, String name, MacFilterBlockAction action,
          MacFilterData filter) =>
      confirmAndApplyMacFilterBlock(context, ref,
          mac: device.mac, name: name, action: action, filter: filter);

  /// Picks [id] on the map, as a tap there would: a search result, Enter, a
  /// single match, and a step from a picked item's details to another item —
  /// its node, a device on it. The map locks it and reports it, and
  /// [_onMapSelection] shows it (#2152).
  void _pick(String id) {
    _searchPick = null;
    // A picked result's list closes under the pointer, which leaves no row to
    // say the pointer left: the search's marks come back now, for when the
    // list does.
    _hovered = null;
    _applyMarks();
    if (id == _selection.value?.id) {
      // Picked already: the map reports nothing new, so open it here.
      if (!context.isDesktopLayout) _openDrawer();
      return;
    }
    _openOnPick = true;
    _mapController.select(id);
  }

  /// Tablet and phone: the pane, for the cards, the search or a pick.
  ///
  /// The tablet's is the panel ([_openPanel]): ui_kit's [AppSideSheet] in its
  /// persistent mode, over the map's right side with no scrim. The phone's is
  /// the kit's persistent bottom sheet ([_sheet]), always there and raised
  /// for this. Neither is a route, so the map keeps taking pans and picks
  /// beside or above them (Austin, 2026-12-22).
  void _openDrawer() {
    if (!context.isMobileLayout) {
      _openPanel();
      return;
    }
    // The phone's sheet is always there: raised to half, unless it is higher.
    if ((_sheet.detent ?? 0) < 1) _sheet.moveTo(1);
  }

  /// The phone's sheet's rests: its top alone, so at rest the map has the
  /// screen (Austin, 2026-12-23), then the kit's half and full. The top is
  /// the handle's row with the dashboard's actions beside the handle, which
  /// the kit measures as it lays them out (`peek`, ui_kit 3.10.7,
  /// linksys/privacyGUI-UI-kit#191).
  static const _sheetDetents = [
    AppSheetDetent.peek,
    AppSheetDetent.half,
    AppSheetDetent.full,
  ];

  /// The phone's sheet (ui_kit 3.10.5, `AppPersistentBottomSheet`): in Live's
  /// layout, not a route, with no scrim, so the map above it keeps taking pans
  /// and picks (Austin, 2026-12-22). The map frames a pick clear of its height
  /// as it moves.
  final _sheet = AppSheetController();

  @override
  Widget build(BuildContext context) {
    final meshNetwork = ref.watch(devicesDataProvider).valueOrNull?.meshNetwork;
    final info = ref.watch(systemInfoDataProvider).valueOrNull?.model;
    // The session's filter, the one copy every surface reads (2026-12-29): a
    // page's Save brings it up to date. The devices it keeps off are drawn as
    // offline items, and offer Unblock.
    final macFilter = ref.watch(macFilterDataProvider).valueOrNull;
    _readFilterAgainOnContradiction(macFilter);
    final topology = meshNetwork == null || info == null
        ? null
        : liveWithBlocked(
            UspTopologyBuilder.buildFromMeshNetwork(
              meshNetwork: meshNetwork,
              info: info,
              attention: ref.watch(nodeAttentionProvider),
            ),
            macFilter,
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

    // A pick's actions, in the panel's top row while the pick lasts (Austin,
    // 2026-12-29): the map draws no menus of its own, which were small to hit,
    // a device's most of all. Built here, where Add nodes' entry is watched;
    // they run from this state, whose context outlives a drawer a resize takes
    // away.
    final addNodes = addNodesEntryOf(
      context,
      ref,
      open: () => context.pushNamed(RouteNamed.addNodes),
    );
    _addNodes = addNodes;
    _itemActions = (node) => LiveItemActions(
          node: node,
          handlers: (
            runNodeAction: _runNodeAction,
            removeNode: _removeNode,
            addNodes: addNodes,
            block: _block,
          ),
        );

    LiveDashboardMap framed(EdgeInsets insets) => LiveDashboardMap(
          topology: topology,
          controller: _mapController,
          onSelectionChanged: _onMapSelection,
          // Up until the WAN has been read, as the dashboard's other readers take
          // it: a red router while the first read is in flight would be a false
          // alarm on every open.
          internetUp: ref.watch(wanIsUpProvider) ?? true,
          routerSignal: liveRouterSignal(
            meshNetwork?.master.connectedClients ?? const [],
          ),
          // A blocked device says so under its name, over a mark's line
          // (#2180, decided 2026-12-29): it is the device's own state, and a
          // mark only lasts as long as the search or the filter.
          lineOf: (node) => TopologyTreeLabels.isBlocked(node)
              ? loc(context).macFilterBlockedState
              : _lines[node.id],
          framingInsets: insets,
        );
    // On a phone the map frames clear of its sheet, followed as it moves.
    final Widget map = layout == _LiveLayout.sheet
        ? ListenableBuilder(
            listenable: _sheet,
            builder: (context, _) =>
                framed(EdgeInsets.only(bottom: _sheet.height)),
          )
        : framed(_framingInsets);

    // The search on the map, at every width (Austin, 2026-12-23), at its top
    // start: the panel and the column hold no search. [end] keeps it clear of
    // what covers the map's end; [bottom], the results clear of the phone's
    // sheet. Around it the map takes the pointer.
    // On a desktop the menu may be pinned, a rail at the map's start whose
    // own button opens it (#2202); the row's button would be a second one.
    final railed = layout == _LiveLayout.columns &&
        ref.watch(uspLayoutPreferencesProvider.select((p) => p.liveMenuPinned));
    Widget mapSearch({
      required double end,
      double bottom = AppSpacing.md,
      Widget? atEnd,
    }) =>
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, constraints) => Padding(
              padding: EdgeInsetsDirectional.only(
                top: AppSpacing.md,
                start: AppSpacing.md,
                end: end,
                // No less room than none: a sheet raised all the way covers
                // the search.
                bottom: math.min(
                    bottom, math.max(0, constraints.maxHeight - AppSpacing.md)),
              ),
              child: ListenableBuilder(
                listenable: Listenable.merge([_selection, _query]),
                builder: (context, _) => LiveMapSearch(
                  // The drawer's button and the product's title, where the
                  // shell's top bar had them (#2202).
                  menu: railed ? null : LiveDrawerButton(onTap: _openMenu),
                  title: loc(context).appTitle,
                  query: _query,
                  onSubmitted: _submitSearch,
                  results: _results(),
                  onPick: _pick,
                  onHover: _onResultHover,
                  atEnd: atEnd,
                ),
              ),
            ),
          ),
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
              if (railed)
                LiveMenuRail(handlers: _menuHandlers, onExpand: _openMenu),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(child: map),
                    mapSearch(end: AppSpacing.md),
                  ],
                ),
              ),
              _sidePanel(_pane(header: widget.header)),
            ],
          ),
        ),
      );
    }

    final panel = layout == _LiveLayout.drawer && _panelOpen;
    // The tablet's cards: at the map's far end, level with the search (Austin,
    // 2026-12-23). Not while its panel is up, which is the cards, and leaves
    // the search little room. The phone's sheet is its own way up: its handle.
    final cards = layout != _LiveLayout.drawer || panel
        ? null
        : AppIconButton(
            icon: const Icon(Icons.view_agenda_outlined),
            identifier: 'dashboard-live-open-cards',
            tooltip: loc(context).dashboardCards,
            onTap: _openCards,
          );
    final stack = Stack(
      children: [
        Positioned.fill(child: map),
        if (layout == _LiveLayout.sheet)
          // The results stop above the sheet, followed as it moves.
          ListenableBuilder(
            listenable: _sheet,
            builder: (context, _) => mapSearch(
              end: AppSpacing.md,
              bottom: _sheet.height + AppSpacing.md,
              atEnd: cards,
            ),
          )
        else
          mapSearch(
            end: AppSpacing.md + (panel ? kLiveCardColumnWidth : 0),
            atEnd: cards,
          ),
        // The tablet's pick in one line at the map's bottom, while the panel
        // is shut: the details open from it (Austin, 2026-12-24).
        // Positioned whether or not there is a pick: a Stack sizes itself by
        // its unpositioned children, and an empty one would shrink it to
        // nothing.
        if (layout == _LiveLayout.drawer && !panel)
          PositionedDirectional(
            start: AppSpacing.md,
            end: AppSpacing.md,
            bottom: AppSpacing.md,
            child: ValueListenableBuilder<GraphNode?>(
              valueListenable: _selection,
              builder: (context, picked, _) => picked == null
                  ? const SizedBox.shrink()
                  : Align(
                      alignment: Alignment.bottomCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                            maxWidth: LiveMapSearch.maxWidth),
                        child: AppSurface(
                          variant: SurfaceVariant.elevated,
                          child: LivePickSummary(
                            node: picked,
                            onOpen: _openDrawer,
                            onClose: () => _selection.value = null,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        // The tablet's panel: over the map's right side with no scrim, so the
        // part of the map it leaves keeps taking pans and picks.
        if (panel)
          PositionedDirectional(
            top: 0,
            bottom: 0,
            end: 0,
            child: _sidePanel(
              _pane(header: widget.header, onClose: _closePanel),
            ),
          ),
        // The phone's sheet: always there, collapsed until asked for, with no
        // scrim, so the map above it keeps taking pans and picks. Over the
        // search: raised all the way, the sheet is the page. Its handle is the
        // way to the cards, named for them, and the dashboard's actions sit in
        // the handle's row, in reach at rest (Austin, 2026-12-23).
        if (layout == _LiveLayout.sheet)
          Positioned.fill(
            // A pick's way back leads the handle's row while the pick lasts
            // (Austin, 2026-12-24; ui_kit 3.10.8's handleLeading).
            child: ValueListenableBuilder<GraphNode?>(
              valueListenable: _selection,
              builder: (context, picked, _) => AppPersistentBottomSheet(
                controller: _sheet,
                detents: _sheetDetents,
                handleIdentifier: 'dashboard-live-sheet-handle',
                handleLabel: loc(context).dashboardCards,
                handleLeading: picked == null
                    ? null
                    : LiveBackButton(selection: _selection),
                // A pick's actions in the dashboard's place while it lasts.
                handleTrailing:
                    picked == null ? widget.header : _itemActions?.call(picked),
                // The pick in one line under the handle, the details a tap
                // away; the sheet stays where the viewer had it.
                header: picked == null
                    ? null
                    : Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm),
                        child:
                            LivePickSummary(node: picked, onOpen: _openDrawer),
                      ),
                builder: (context, scrollController) =>
                    _pane(scrollController: scrollController, showBack: false),
              ),
            ),
          ),
      ],
    );
    // The panel and the sheet are in the shell, as the desktop's column is,
    // so their scrolling is kept from the top bar.
    if (layout == _LiveLayout.sheet) return _KeepsBarsShown(child: stack);
    // Escape anywhere in Live reaches the tablet's panel.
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
/// (Austin, 2026-12-21). The tablet's panel and the phone's sheet are in Live's
/// layout too, and are fenced the same way.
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
