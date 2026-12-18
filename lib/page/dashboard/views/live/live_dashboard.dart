import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/dashboard/models/usp_layout_envelope.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_controller.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_map.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard_pane.dart';
import 'package:privacy_gui/page/topology/helpers/topology_path.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The dashboard shown as Live (#2145): the network map, with the user's
/// cards beside it or in a drawer.
///
/// | Width            | The cards                         | A picked item              |
/// |------------------|-----------------------------------|----------------------------|
/// | desktop (> 905)  | a 360px column beside the map     | its details in the column  |
/// | tablet (601–905) | a 360px drawer from the right     | the drawer, on its details |
/// | phone (≤ 600)    | a sheet from the bottom           | the sheet, on its details  |
///
/// The widths are the app's own layout classes. While an item is picked, its
/// path is lit on the map; going back to the cards, or closing the drawer,
/// puts the map back as it was.
class LiveDashboard extends ConsumerStatefulWidget {
  const LiveDashboard({super.key});

  @override
  ConsumerState<LiveDashboard> createState() => _LiveDashboardState();
}

class _LiveDashboardState extends ConsumerState<LiveDashboard> {
  final _mapController = TopologyController();

  /// The picked item, or null while the cards are shown. Shared with every
  /// [LiveDashboardPane], including one inside a drawer's route, so a pane's
  /// own "back" and a pick on the map move the same state.
  final _selection = ValueNotifier<GraphNode?>(null);

  /// The graph the last pick was made on, which its path is read from.
  GraphData? _pickedOn;

  bool _drawerOpen = false;

  @override
  void initState() {
    super.initState();
    _selection.addListener(_lightPickedPath);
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
    });
  }

  @override
  void dispose() {
    _selection.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _lightPickedPath() {
    final picked = _selection.value;
    final topology = _pickedOn;
    _mapController.highlight(
      picked == null || topology == null
          ? const {}
          : topologyPathIds(topology, picked.id),
    );
  }

  void _pick(GraphData topology, String nodeId) {
    final node = topology.nodes.firstWhereOrNull((n) => n.id == nodeId);
    if (node == null) return;
    _pickedOn = topology;
    _selection.value = node;
    if (!context.isDesktopLayout) _openDrawer();
  }

  void _openCards() {
    _selection.value = null;
    _openDrawer();
  }

  /// Tablet and phone: the pane over the map, as a route of its own, so it
  /// takes the scrim, the dismissal and Escape the kit gives a sheet.
  ///
  /// The tablet drawer is ui_kit's own [AppSideSheet], opened the way the kit's
  /// widgetbook opens it, with `showGeneralDialog`: the kit has no function that
  /// opens a side sheet as a route (checked in v3.6.10, v3.7.0 and v4.0.0), and
  /// [AppDrawer] is the same sheet fixed to the left. From the right, beside where
  /// the desktop column sits (Austin, 2026-12-18).
  Future<void> _openDrawer() async {
    if (_drawerOpen) return;
    _drawerOpen = true;
    if (context.isMobileLayout) {
      await showAppBottomSheet<void>(
        context: context,
        padding: EdgeInsets.zero,
        displayMode: BottomSheetDisplayMode.expanded,
        // The sheet scrolls what it holds.
        child: LiveDashboardPane(selection: _selection, scrolls: false),
      );
    } else {
      await showGeneralDialog<void>(
        context: context,
        barrierLabel: loc(context).dashboardCards,
        // The sheet draws and dismisses its own scrim.
        barrierColor: Colors.transparent,
        pageBuilder: (_, __, ___) => AppSideSheet(
          position: SideSheetPosition.right,
          displayMode: SideSheetDisplayMode.overlay,
          width: kLiveCardColumnWidth,
          child: LiveDashboardPane(selection: _selection),
        ),
      );
    }

    _drawerOpen = false;
    if (mounted) _selection.value = null;
  }

  @override
  Widget build(BuildContext context) {
    final map = LiveDashboardMap(controller: _mapController, onNodeTap: _pick);

    if (context.isDesktopLayout) {
      // Escape anywhere in Live, not only inside the column: a node opened from
      // the keyboard keeps the focus on the map.
      return CallbackShortcuts(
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
              child: LiveDashboardPane(selection: _selection),
            ),
          ],
        ),
      );
    }

    return Stack(
      children: [
        Positioned.fill(child: map),
        PositionedDirectional(
          top: AppSpacing.md,
          end: AppSpacing.md,
          child: AppButton(
            identifier: 'dashboard-live-open-cards',
            label: loc(context).dashboardCards,
            icon: AppIcon.font(Icons.view_agenda_outlined),
            onTap: _openCards,
          ),
        ),
      ],
    );
  }
}
