import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/page/_shared/mode/surface_strategy_provider.dart';
import 'package:privacy_gui/page/_shared/models/card_density.dart';
import 'package:privacy_gui/page/dashboard/models/dashboard_style.dart';
import 'package:privacy_gui/page/dashboard/models/display_mode.dart';
import 'package:privacy_gui/page/dashboard/models/card_grid_geometry.dart';
import 'package:privacy_gui/page/dashboard/views/components/card_form_toolbar.dart';
import 'package:privacy_gui/page/dashboard/views/components/dashboard_header_bar.dart';
import 'package:privacy_gui/page/dashboard/views/components/effects/edit_mode_affordance.dart';
import 'package:privacy_gui/page/dashboard/views/components/package_widget_tile.dart';
import 'package:privacy_gui/page/dashboard/factories/usp_widget_factory.dart';
import 'package:privacy_gui/page/dashboard/models/usp_widget_specs.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_edit_mode_provider.dart';
import 'package:privacy_gui/page/dashboard/providers/package_widget_loader.dart';
import 'package:privacy_gui/page/dashboard/orchestrator/dashboard_orchestrator.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_controller.dart';
import 'package:privacy_gui/page/dashboard/providers/usp_layout_preferences_provider.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_dashboard.dart';
import 'package:privacy_gui/page/_shared/providers/usp_device_analytics_notifier.dart';
import 'package:privacy_gui/page/_shared/providers/usp_system_monitor_notifier.dart';
import 'package:privacy_gui/page/_shared/providers/usp_traffic_analysis_notifier.dart';
import 'package:privacy_gui/page/dashboard/providers/pdf_report_provider.dart';
import 'package:privacy_gui/page/dashboard/views/components/settings/usp_layout_settings_panel.dart';
import 'package:privacy_gui/constants/build_config.dart';
import 'package:go_router/go_router.dart';
import 'package:sliver_dashboard/sliver_dashboard.dart';
import 'package:ui_kit_library/ui_kit.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/internet_settings/providers/wan_data_provider.dart';
import 'package:privacy_gui/route/constants.dart';

/// USP Dashboard view using SliverDashboard grid layout.
///
/// Supports drag-drop/resize in edit mode.
class UspSliverDashboardView extends ConsumerStatefulWidget {
  /// Fixed slot height of the dashboard grid, in logical pixels.
  ///
  /// On the widget rather than in the [State] because the overflow gate derives
  /// card heights from it (`dashboard_card_probe.dart`), and the copy it used to
  /// keep could drift from this one without anything noticing (#1248 review W-4).
  /// The value itself moved to [kDashboardSlotHeight] once code that must not
  /// import this view needed it too; this stays as the name everything already
  /// reads.
  static const double slotHeight = kDashboardSlotHeight;

  /// How long a card must hover the trash zone before the drop deletes it.
  ///
  /// Named for the same reason as [slotHeight]: a test that drives the deletion
  /// has to wait this out, and a copy of the number in the test would keep
  /// passing if this one were raised — it would simply stop reaching the
  /// deletion, and a drag that deletes nothing is exactly what the test is there
  /// to catch. Shorter than the package's 800ms default because the zone only
  /// slides in once the drag is already under way.
  static const Duration trashHoverDelay = Duration(milliseconds: 600);

  /// How long a card displaced by a drag or a resize takes to slide to the slot
  /// it was pushed into (#1397).
  ///
  /// Named for the same reason as [trashHoverDelay]: a test that reads a card's
  /// painted offset mid-slide has to pump inside this window and then past it,
  /// and a copy of the number in the test would keep passing if this one were
  /// lowered.
  ///
  /// ## Why 150ms, which is also the package default
  ///
  /// Written out rather than inherited, because the number is a decision about
  /// *this* grid: a row here is [kDashboardSlotHeight] plus `AppSpacing.lg`, so
  /// the smallest displacement a card can suffer is 136px. Over 150ms of
  /// `easeOutCubic` that covers three quarters of the distance in the first
  /// 60ms, which reads as "the card moved aside" rather than "the card is
  /// sliding" — the point of the flag is that the user does not lose track of
  /// where a card went, not that the motion is admired.
  ///
  /// Longer is worse rather than merely slower, and for a reason particular to a
  /// continuous drag: each cell crossing retargets a transition that is still in
  /// flight (`_seedTransition` mutates in place), so a duration above the time
  /// between two crossings means the displaced cards never arrive while the
  /// pointer keeps moving — the grid follows the drag at a visible remove. 150ms
  /// is under one crossing at any speed a pointer sustains here.
  ///
  /// The cost side agrees. The interpolation is a paint-phase translate of an
  /// already-cached layer, but it does pump `markNeedsPaint` every frame it is
  /// alive, and we ship web only (`build_web.sh`) — where the package's own doc
  /// names that pump as the reason the flag is off by default. A shorter window
  /// is a smaller pump.
  static const Duration reflowDuration = Duration(milliseconds: 150);

  const UspSliverDashboardView({super.key});

  @override
  ConsumerState<UspSliverDashboardView> createState() =>
      _UspSliverDashboardViewState();
}

class _UspSliverDashboardViewState
    extends ConsumerState<UspSliverDashboardView> {
  bool _presetDialogShown = false;

  /// Whether a removal confirmation is already on screen — see [_confirmRemoval].
  bool _confirmingRemoval = false;

  /// Where the grid was scrolled to, so the edit-mode toggle can put it back
  /// (#1032).
  ///
  /// Entering or leaving edit mode remounts the scroll view, twice over. The
  /// overlay is handed a non-null `gridStyle` and answers by inserting a
  /// grid-background child at the *front* of its own `Stack`, so the content
  /// child moves from index 0 to index 1 and — nothing there being keyed — is
  /// matched by index and inflated again one slot down; independently,
  /// [CardFormToolbarLayer] starts wrapping the grid, which changes the tree
  /// shape above the same `Scrollable` (the note on the `ScrollController`
  /// below is about that one). Either is enough on its own: a fresh `Scrollable`
  /// is a fresh `ScrollPosition` at offset 0, so the grid silently jumped back
  /// to the top. The top bar stayed hidden with it, because
  /// `uspBarsVisibleProvider` is a latch fed only by scroll *direction* and a
  /// remount emits no direction notification for it to read — that half is fixed
  /// in `BarsVisibilityScrollListener`.
  ///
  /// So the position is remembered and handed to the next build's controller as
  /// its `initialScrollOffset`, which the new `ScrollPosition` starts at. A plain
  /// rebuild does not consult it — `ScrollableState.didUpdateWidget` re-attaches
  /// the existing position to the new controller — so this only takes effect on
  /// the remount it is here for.
  ///
  /// ## Why not a `GlobalKey` on the scroll view
  ///
  /// It looks like the right tool, and it works: a keyed element is *moved* to
  /// its new slot instead of rebuilt, so one `ScrollPosition` survives. But
  /// moving a subtree this size out from under the semantics tree trips a
  /// framework assert on the next `flushSemantics`:
  ///
  /// ```
  /// 'identical(childRenderObject, parentRenderObject)': is not true.
  /// _SemanticsGeometry.computeChildGeometry
  /// _RenderObjectSemantics._updateChildGeometry
  /// PipelineOwner.flushSemantics
  /// ```
  ///
  /// Found by the dashboard golden test, which pumps with semantics on:
  /// `edit_mode - phone480` threw where it had passed, and no diff image was
  /// written because it never got as far as comparing pixels. Debug-only as an
  /// assert, but the geometry it is asserting about is what a screen reader is
  /// handed, so it is not test-only. Remembering an offset asks the framework
  /// for nothing it objects to.
  double _gridScrollOffset = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showPresetDialogIfNeeded();
    });
  }

  Future<void> _showPresetDialogIfNeeded() async {
    if (_presetDialogShown) return;
    _presetDialogShown = true;

    // E2E mock build: suppress the first-run preset (onboarding) dialog
    // auto-popup so the dashboard loads deterministically. Tests that need it
    // open the dialog explicitly. (P0-2)
    if (BuildConfig.e2eMock) return;

    // Whether this surface personalises the dashboard at all — and, if it does,
    // the whole flow, prefs check included (#1497). The remote surface hands back
    // nothing because its preset is fixed, so there is no dialog to skip here.
    final flow = ref.read(surfaceStrategyProvider).firstRunPresetFlow();
    if (flow == null) return;

    if (!mounted) return;
    await flow(context, ref);
  }

  /// Ensures polling providers have completed at least one fetch cycle.
  /// Called before PDF generation as a safety net for very early clicks.
  Future<void> _ensurePollingData() async {
    final futures = <Future<void>>[];

    // System monitor — one fetch produces a snapshot.
    if (ref.read(uspSystemMonitorProvider).history.isEmpty) {
      futures.add(ref.read(uspSystemMonitorProvider.notifier).fetchNow());
    }

    // Traffic analysis — needs 2 fetches (1st = baseline, 2nd = rates).
    final traffic = ref.read(uspTrafficAnalysisProvider);
    if (traffic.history.isEmpty) {
      final notifier = ref.read(uspTrafficAnalysisProvider.notifier);
      if (traffic.lastBaselines == null) {
        await notifier.fetchNow(); // sets baseline
      }
      futures.add(notifier.fetchNow()); // computes rates
    }

    if (futures.isNotEmpty) {
      await Future.wait(futures);
    }
  }

  void _enterEditMode() async {
    await ref.read(dashboardEditModeProvider.notifier).enterEditMode();
  }

  void _commitEditMode() async {
    await ref.read(dashboardEditModeProvider.notifier).commitEditMode();
  }

  void _cancelEditMode() async {
    await ref.read(dashboardEditModeProvider.notifier).cancelEditMode();
  }

  @override
  Widget build(BuildContext context) {
    // Initialize and watch polling/analytics providers for reactive rebuilds.
    // Polling timers are gated by dashboardDomainReadyProvider — they won't
    // start fetching until domain providers have completed their first load.
    ref.watch(uspTrafficAnalysisProvider);
    ref.watch(uspDeviceAnalyticsProvider);
    ref.watch(uspSystemMonitorProvider);

    // Kept for the load it starts, not for the rebuild it causes: opening the
    // dashboard is what fetches the templates, and the settings panel's list of
    // cards available to add is derived from them. The rebuild used to be how
    // `pkg_` cards stopped reading "unknown widget" — that no longer works and
    // is no longer needed, because 2.3.1 caches tile content and each card now
    // resolves its own template inside [PackageWidgetTile] (#1395).
    ref.watch(packageWidgetLoaderProvider);

    // `?? true` — THE OPTIMISM IS THIS SCREEN'S CHOICE, not the provider's (#1620).
    // `wanIsUpProvider` returns null while L1 has not been read, and here that must not
    // show the offline banner: a red banner flashing on launch, before anything has been
    // asked of the router, is a false alarm the user cannot act on (#1143).
    final isOnline = ref.watch(wanIsUpProvider) ?? true;

    final isLive = _isLive;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Fixed Header (title + action buttons). In Live it is the panel's,
        // so the map has the page's whole height (decided 2026-12-21).
        if (!isLive)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.pageMargin,
              vertical: AppSpacing.md,
            ),
            child: _buildHeader(context),
          ),

        // Offline banner (when WAN is down). Over the map in Live too: the map
        // has no Internet node, so this is where an outage shows.
        if (!isOnline)
          Padding(
            padding: EdgeInsets.fromLTRB(
              context.pageMargin,
              isLive ? AppSpacing.md : 0,
              context.pageMargin,
              isLive ? AppSpacing.md : 0,
            ),
            child: _buildOfflineBanner(context),
          ),

        // The grid, or Live (#2145). Live has no edit mode, so the header
        // offers Edit only on the grid.
        Expanded(
          child: isLive
              ? LiveDashboard(header: _buildHeader(context))
              : _buildSliverDashboard(context),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Header
  // ---------------------------------------------------------------------------

  /// Whether the dashboard is shown as Live (#2145) rather than the grid.
  bool get _isLive =>
      ref.watch(uspLayoutPreferencesProvider.select((p) => p.style)) ==
          DashboardStyle.live &&
      !ref.watch(dashboardEditModeProvider).isEditing;

  /// Offered in viewing mode only, so the stored style is the one on screen.
  void _toggleStyle() {
    final style = ref.read(uspLayoutPreferencesProvider).style;
    ref.read(uspLayoutPreferencesProvider.notifier).setStyle(
          style == DashboardStyle.live
              ? DashboardStyle.grid
              : DashboardStyle.live,
        );
  }

  Widget _buildHeader(BuildContext context) {
    // Layout and the responsive narrow form live in [DashboardHeaderBar]; this
    // stays the wiring — what the actions do, and the two pieces of state that
    // decide which set of them applies (#1314).
    return DashboardHeaderBar(
      isEditMode: ref.watch(dashboardEditModeProvider).isEditing,
      onOptimizeLayout: () {
        // No save: `optimizeLayout` is a controller mutation, so the grid stores
        // it through the auto-persist hook (#1393). Saving here too would walk
        // every breakpoint a second time to write what is already in the pref.
        ref.read(uspSliverDashboardControllerProvider).optimizeLayout();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(loc(context).layoutOptimized),
              duration: Duration(seconds: 1),
            ),
          );
        }
      },
      onLayoutSettings: () => _openLayoutSettings(context),
      onCancelEdit: _cancelEditMode,
      onCommitEdit: _commitEditMode,
      onPrint: () async {
        final orchState = ref.read(dashboardOrchestratorProvider).valueOrNull;
        if (orchState == null) return;

        // Ensure polling providers have data before generating PDF.
        await _ensurePollingData();

        if (!context.mounted) return;

        doSomethingWithSpinner(context, ref.read(pdfReportProvider).open());
      },
      onRefresh: () =>
          ref.read(dashboardOrchestratorProvider.notifier).refreshAll(),
      // `null` where the layout is not the viewer's to arrange, which is how the
      // header bar learns to leave the `dashboard-edit` action out — it stays
      // provider-free and mode-free either way (#1497).
      onEdit: _isLive
          ? null
          : ref.watch(surfaceStrategyProvider).layoutEditor(_enterEditMode),
      // #2145: the style is offered where the layout is the viewer's — the
      // member the preferences already read for "is this layout fixed", so the
      // switch and the store that would keep its answer cannot disagree.
      isLive: _isLive,
      onToggleStyle:
          ref.watch(surfaceStrategyProvider).fixedDashboardLayout() == null
              ? _toggleStyle
              : null,
    );
  }

  // ---------------------------------------------------------------------------
  // Offline Banner
  // ---------------------------------------------------------------------------

  Widget _buildOfflineBanner(BuildContext context) {
    return AppCard(
      identifier: 'dashboard-offline-banner',
      child: InkWell(
        onTap: () {
          // pushNamed, not goNamed: Unified Diagnostics is a child of
          // /uspMenu, so `go` rebuilt the stack as [Menu, Diagnostics] and back
          // from here landed on the Menu — a page the user never visited.
          // Pushing keeps the Dashboard underneath (#1434, the shape of #1421).
          context.pushNamed(RouteNamed.uspUnifiedDiagnostics);
        },
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              AppIcon.font(
                Icons.wifi_off,
                color: Theme.of(context).colorScheme.error,
              ),
              AppGap.md(),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText.titleSmall(loc(context).pnpErrorForStaticIpAndDhcp),
                    AppGap.xs(),
                    AppText.bodySmall(
                      loc(context).pnpNoInternetConnectionRestartModemDesc,
                    ),
                  ],
                ),
              ),
              AppIcon.font(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SliverDashboard Layout (Edit Mode) — fixed grid cells, drag-drop
  // ---------------------------------------------------------------------------

  Widget _buildSliverDashboard(BuildContext context) {
    final controller = ref.watch(uspSliverDashboardControllerProvider);
    final factory = ref.watch(uspWidgetFactoryProvider);
    final isEditMode = ref.watch(dashboardEditModeProvider).isEditing;
    final uiKitColumns = context.currentMaxColumns;
    // Whether the controller has caught up with the breakpoint this frame is
    // being built at (#1395).
    //
    // `breakpoints` does not take effect in the frame that observes the change:
    // `SliverDashboard` compares the width it was given against
    // `controller.slotCount` and, when they differ, schedules `setSlotCount` in a
    // post-frame callback. Until 2.0.0 it also returned an empty sliver for that
    // one frame — "skip frame optimization" — and 2.x dropped the early return
    // while keeping the callback, so the outgoing grid's geometry is now laid out
    // at the incoming grid's width instead of being withheld: at 320px every
    // half-width desktop card is drawn 6 columns wide in a 4-column viewport, and
    // the overflow gate reports the whole page overflowing at all four widths
    // below desktop.
    //
    // So the skip is done here instead. What it covers is every frame that
    // observes a breakpoint the controller has not been moved to yet — the first
    // frame of a boot into anything narrower than desktop (a fresh controller
    // starts on the desktop grid), and the frame a window resize crosses a
    // boundary in. The controller swaps do *not* need it: since #1395 they carry
    // the live breakpoint across the swap themselves (`_seedBreakpoints(live:)`),
    // which is the right place for it — the notifier knows the grid it is
    // replacing, and this build only knows the one it is rendering.
    //
    // Post-frame rather than during this build, because `setSlotCount` writes the
    // controller's layout beacon and half the grid is watching it — which is also
    // why the slot count is *watched* here and not read: the callback below changes
    // it without changing the controller instance, so nothing Riverpod publishes
    // would bring this build back to notice, and the empty sliver would be
    // permanent. The watch also fires on every save, because the persistence
    // walk visits each breakpoint in turn and returns.
    //
    // One frame with no grid also means one frame with no scroll extent, so a
    // resize that crosses a boundary while scrolled down lands back at the top.
    // 0.9.1's own skip did exactly that, so it is not new, and the alternative is
    // a frame of visibly wrong layout.
    final slotsAreCurrent = controller.slotCount.watch(context) == uiKitColumns;
    if (!slotsAreCurrent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) controller.setSlotCount(uiKitColumns);
      });
    }

    // Per build, and it has to be. Hoisting it into the [State] — the obvious
    // fix for what looks like a leak — crashes on entering edit mode: the
    // toolbar layer below wraps the grid in a `Stack`/`NotificationListener`,
    // which changes the tree *shape* above the `Scrollable` and so remounts it.
    // The new `ScrollPosition` attaches before the old element is unmounted at
    // the end of the frame, and `DashboardOverlay` reads `scrollController.offset`
    // during layout, between the two: `ScrollController.position` throws on two
    // attached positions — the assertion in debug, `Iterable.single` in release.
    //
    // A fresh instance is close to free. `ScrollableState.didUpdateWidget`
    // re-attaches the *same* position to the new controller rather than making
    // one, so the offset and any in-flight fling survive; the previous instance
    // is left with no positions and collected. What it costs is that nothing may
    // hold one across a build — see the same note on [CardFormToolbarLayer],
    // which is why the toolbar reads the offset from scroll notifications.
    // `initialScrollOffset` is what carries the position across the remounts
    // described on [_gridScrollOffset]; the listener is what keeps it current.
    // Both are safe on a per-build instance: only the controller the newest build
    // handed the `Scrollable` holds the live position, because `didUpdateWidget`
    // detaches it from the previous one, and a detached controller never fires
    // again.
    final scrollController =
        ScrollController(initialScrollOffset: _gridScrollOffset);
    scrollController.addListener(() {
      // No `setState`: this is a memo for the next build, not something this one
      // renders. `hasClients` because a controller with no position throws on
      // `offset`, and during a remount the outgoing one is momentarily in that
      // state.
      if (scrollController.hasClients) {
        _gridScrollOffset = scrollController.offset;
      }
    });

    final editModeGridStyle = GridStyle(
      lineColor: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
      lineWidth: 1,
      fillColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
    );

    return LayoutBuilder(builder: (context, constraints) {
      // slotAspectRatio = width / height, compute from fixed height
      final pageMargin = context.pageMargin;
      final availableWidth = constraints.maxWidth - pageMargin * 2;
      final slotWidth =
          (availableWidth - (uiKitColumns - 1) * AppSpacing.lg) / uiKitColumns;
      final ratio = slotWidth / UspSliverDashboardView.slotHeight;

      // `itemBreakpointBuilder`, not `itemBuilder`: the tile's pixel box is what
      // decides a card's density, the grid has already computed it, and 2.1.0
      // hands it over (#1401). The resolver is what keeps that from costing
      // anything — the package re-invokes the builder when a card crosses a
      // density band, and holds the cached subtree for every other width.
      // `itemLayoutBuilder`, the other builder that reports pixels, rebuilds on
      // every one of them.
      Widget buildTile(BuildContext context, LayoutItem item,
              dynamic breakpoint, double width, double height, int slots) =>
          _buildItemWidget(context, item, factory, width);
      CardDensity resolveBand(
              double width, double height, LayoutItem item, int slots) =>
          factory.densityBandFor(item.id, width);

      final grid = DashboardOverlay(
        controller: controller,
        scrollController: scrollController,
        // The same pair the sliver below is given, declared once because it has
        // to be the same pair: the overlay builds the *feedback* copy of a tile —
        // the proxy that follows a drag, and the one that carries a card between
        // grids — from the same item at the same pixel size. Handed the plain
        // `itemBuilder` instead, a card being dragged would resolve its density
        // with no width and snap to its normal form for the duration of the
        // gesture.
        itemBreakpointBuilder: buildTile,
        breakpointResolver: resolveBand,
        slotAspectRatio: ratio,
        mainAxisSpacing: AppSpacing.lg,
        crossAxisSpacing: AppSpacing.lg,
        padding: EdgeInsets.symmetric(horizontal: pageMargin),
        gridStyle: isEditMode ? editModeGridStyle : null,
        onItemResizeEnd: (item) {
          _handleResizeEnd(context, item);
        },
        // Drag-to-trash for widget removal in edit mode.
        trashBuilder: !isEditMode
            ? null
            : (context, isHovered, isActive, activeItemId) {
                return _buildTrashZone(context, isHovered, isActive);
              },
        trashHoverDelay: UspSliverDashboardView.trashHoverDelay,
        onWillDelete: _confirmRemoval,
        // No onItemsDeleted: the overlay calls `controller.removeItems` before it
        // notifies, so the deletion is already on its way to the pref through the
        // auto-persist hook (#1393).
        child: CustomScrollView(
          controller: scrollController,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: pageMargin),
              // Empty for the one frame the controller is a breakpoint behind —
              // see [slotsAreCurrent]. `breakpoints` stays, but not as a second
              // safety net: a single entry at 0 resolves to `uiKitColumns` at
              // every width, which pins the package's own width-to-columns map to
              // ui_kit's. That is what makes the two catch-ups agree — the
              // package's post-frame call can never ask for a slot count this
              // build did not already ask for.
              sliver: !slotsAreCurrent
                  ? const SliverToBoxAdapter(child: SizedBox.shrink())
                  : SliverDashboard(
                      itemBreakpointBuilder: buildTile,
                      breakpointResolver: resolveBand,
                      slotAspectRatio: ratio,
                      mainAxisSpacing: AppSpacing.lg,
                      crossAxisSpacing: AppSpacing.lg,
                      breakpoints: {0: uiKitColumns},
                      gridStyle: isEditMode ? editModeGridStyle : null,
                      // Cards pushed aside by a drag or a resize slide to their
                      // new slot instead of jumping (#1397). Here and not on
                      // [DashboardOverlay]: the overlay is the gesture layer and
                      // has no such flag — the tiles it displaces are painted by
                      // this sliver, so this is the only call that can animate
                      // them. Unconditional rather than `isEditMode`, because
                      // the only mutations that displace a card are edit-mode
                      // gestures anyway, and a flag that flips with the mode
                      // would clear in-flight transitions on the way out.
                      animateReflow: true,
                      reflowDuration: UspSliverDashboardView.reflowDuration,
                    ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: AppSpacing.md),
            ),
          ],
        ),
      );

      // The form toolbar for the selected card (#1299). Edit mode only — that is
      // AC 4, and it costs no guard inside the toolbar because the layer is not
      // built at all outside edit mode. It wraps the grid rather than sitting
      // beside it in the page column: the toolbar is anchored to the card, so it
      // has to be a sibling above the same box the grid was laid out in.
      if (!isEditMode) return grid;

      return CardFormToolbarLayer(
        geometry: CardGridGeometry(
          slotWidth: slotWidth,
          slotHeight: UspSliverDashboardView.slotHeight,
          mainAxisSpacing: AppSpacing.lg,
          crossAxisSpacing: AppSpacing.lg,
          padding: EdgeInsets.symmetric(horizontal: pageMargin),
        ),
        child: grid,
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Removal — the trash zone, the Delete key, and the one confirmation both of
  // them go through
  // ---------------------------------------------------------------------------

  /// Asks before removing [items], and reports the answer to the grid (#1398).
  ///
  /// `DashboardOverlay.onWillDelete` is an async veto, and it is the one seam
  /// *both* removal paths pass through: the trash drop awaits it in the overlay's
  /// `_onPointerUp` (`dashboard_overlay.dart:1997`), and the keyboard
  /// `DashboardDeleteItemIntent` reads the same callback off
  /// `DashboardOverlayProvider` before it deletes anything
  /// (`dashboard_item_widget.dart:354-362`). That is why the Delete shortcut could
  /// be restored in [UspSliverDashboardControllerNotifier] without a second
  /// confirmation of its own — see the `delete` note on `_shortcuts`.
  ///
  /// The binding and the guard sit at different scopes, and the difference is
  /// worth naming: `_shortcuts` is applied to *every* controller that provider
  /// publishes, while this veto is one argument on the one [DashboardOverlay] in
  /// `lib/` — and the keyboard intent falls straight through to `executeDeletion`
  /// when `DashboardOverlayProvider.maybeOf` returns null. So a second surface
  /// that built tiles from this controller *without* wrapping them in an overlay
  /// carrying this callback would inherit an unconfirmed destructive keypress.
  /// There is no such surface today (one `DashboardOverlay`, and the page's only
  /// `SliverDashboard` is inside it); a second one has to bring the veto with it.
  ///
  /// Removal is worth confirming because it is the one edit here that loses
  /// information: the undo history is off, #1393's hook persists the deletion on
  /// the frame it happens, and getting the card back means finding it in the
  /// settings panel and putting it where it was.
  ///
  /// ## Why a decline does not have to unwind the drag itself
  ///
  /// It looks like it should have to. The trash drop has already committed to a
  /// *move*: while the pointer hovers the pill the grid is showing a real preview,
  /// measured mid-gesture as the pivot at `3,10` instead of `0,1` with eleven other
  /// cards pushed four rows down. And the overlay finishes the drag whichever way
  /// the veto goes — the decline branch still calls `internal.onDragEnd`, which
  /// compacts, records history and notifies our persist hook.
  ///
  /// It does not, because opening the dialog is itself the cancel. The tile holds
  /// the primary focus for the whole drag; the dialog's modal route takes it; and
  /// the item loses focus while active, which is a case the package handles by
  /// calling `cancelInteraction()` for us (`dashboard_item_widget.dart:588-594`
  /// at 2.7.0). By the time we are waiting on an answer the layout is already
  /// back at `0,1` and `isDragging` is false, so the `onDragEnd` that follows
  /// returns at its first line (`dashboard_controller_impl.dart:1718`) — no compaction, no
  /// notify, no write. This also decides what a *confirm* deletes: the overlay
  /// captured `itemsToDelete` before the await, and `removeItems` then runs
  /// against the restored layout, so the card is removed from where it was
  /// grabbed rather than from where it was dropped.
  ///
  /// An explicit `cancelInteraction()` here was tried and removed: no test could
  /// be made to fail with it gone, because the focus handler above always got
  /// there first. What the tests assert instead is the outcome — the exported
  /// layout and the persisted envelope both unchanged across a declined drop that
  /// really was displaced. Those hold whichever mechanism unwinds it, and they are
  /// what would catch a future confirmation that did *not* take focus.
  ///
  /// ## Why the copy counts nothing and names nothing
  ///
  /// [items] can hold more than one card: the shortcut deletes the whole selection
  /// when the focused card is in it, and the trash drop does the same. A sentence
  /// with a count in it needs ICU plural categories authored in all 26 locales,
  /// and a sentence with a card name in it needs one name per card it lists
  /// (resolved per locale by `WidgetSpecName.resolveName`, #1312). Neither buys
  /// the user anything the dialog does not already have: the cards being removed
  /// are the ones under the pointer or highlighted behind the barrier.
  ///
  /// ## Why this is not `showAppConfirmDialog`
  ///
  /// The UI Kit's own confirm helper builds exactly this dialog — `AppDialog`, a
  /// text Cancel and a `dangerText` confirm — and it forwards no `identifier` to
  /// either button. Removing a card is an E2E interaction path, so §16.2 makes a
  /// hook Required on both, and the only anchor the helper leaves is ARB copy: a
  /// rename of `remove` turns a passing spec into a count-0 timeout. Composing the
  /// same UI Kit pieces one level down is what `wifi_channel_dialog.dart` and
  /// `confirm_action_dialog.dart` already do for the same reason, so nothing here
  /// is hand-rolled (Article XV) and nothing is left un-anchored. Adding the
  /// passthrough upstream would let this collapse back into one call.
  Future<bool> _confirmRemoval(List<LayoutItem> items) async {
    // The overlay holds this callback across a gesture, so a page torn down
    // mid-drag can still reach it. Nothing to ask, and nothing to delete.
    //
    // The re-entrancy half is not defensive: the keyboard intent fires and
    // forgets (`unawaited`, `dashboard_item_widget.dart:356`) and the default
    // activators keep `includeRepeats: true`, so a *held* Backspace can invoke it
    // again before the first dialog has an answer. Whether the repeat reaches the
    // tile depends on how quickly the modal route takes focus — a race this page
    // would rather not have an opinion about than lose one dialog deep.
    if (!mounted || _confirmingRemoval) return false;
    _confirmingRemoval = true;

    try {
      final confirmed = await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AppDialog(
          titleText: loc(context).removeCardTitle,
          content: AppText.bodyMedium(loc(context).removeCardDescription),
          actions: [
            AppButton.text(
              identifier: 'dashboard-remove-card-cancel',
              label: loc(context).cancel,
              onTap: () => Navigator.of(dialogContext).pop(false),
            ),
            AppButton.dangerText(
              identifier: 'dashboard-remove-card-confirm',
              label: loc(context).remove,
              onTap: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        ),
      );

      // `== true`, not `?? false`: null is the barrier or Escape, i.e. a dialog
      // closed without an answer, and the default for a destructive action is not
      // to do it. `mounted` again because the dialog outlives this page — it goes
      // on the root navigator — so a session drop while it is open would
      // otherwise have us approve a deletion, and persist it, for a page the user
      // has already left.
      return mounted && confirmed == true;
    } finally {
      _confirmingRemoval = false;
    }
  }

  Widget _buildTrashZone(
    BuildContext context,
    bool isHovered,
    bool isActive,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        // Minimums rather than fixed sizes, plus padding: the label is
        // localized, and 180px does not hold "Drag Here to Remove" at
        // `bodyMedium` in English — let alone in a locale that needs more. The
        // pill still reads as one shape at rest, and the drop target is
        // whatever it grew to. Found by #1395's edit-mode test; the overflow
        // gate cannot see this surface, because it never enters edit mode.
        //
        // Both axes, because `TextOverflow.ellipsis` only covers one of them: at
        // a large system text scale a `maxLines: 1` `bodyMedium` needs more than
        // 56px, and a fixed `height` would clip the glyphs instead.
        constraints: const BoxConstraints(minWidth: 180, minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        margin: const EdgeInsets.only(bottom: AppSpacing.lg),
        decoration: BoxDecoration(
          color: isActive
              ? colorScheme.error
              : (isHovered
                  ? colorScheme.error.withValues(alpha: 0.8)
                  : colorScheme.errorContainer),
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 8,
            ),
          ],
          border: isHovered
              ? Border.all(color: colorScheme.onError, width: 2)
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isActive ? Icons.delete_forever : Icons.delete_outline,
              color: isActive || isHovered
                  ? colorScheme.onError
                  : colorScheme.onErrorContainer,
              size: isActive ? 28 : 24,
            ),
            AppGap.sm(),
            // Flexible, not bare: the pill grows to its label, but a viewport
            // narrower than the label still has to clip rather than overflow.
            Flexible(
              child: AppText.bodyMedium(
                isActive
                    ? loc(context).releaseToRemove
                    : loc(context).dragHereToRemove,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                // The same pair the icon above takes. Without it the label keeps
                // the text theme's on-surface colour over a saturated `error`
                // fill — near-black on red in the light theme, on the one string
                // that confirms a destructive action.
                color: isActive || isHovered
                    ? colorScheme.onError
                    : colorScheme.onErrorContainer,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Edit Mode — resize, settings, item builder
  // ---------------------------------------------------------------------------

  /// Corrects a finished resize that its card's spec does not allow, and says so.
  ///
  /// Reachable only when an item's own `minW`/`maxW`/`minH`/`maxH` disagree with
  /// the bounds its spec implies for the grid it is on — the gesture itself is
  /// clamped to those caps by `DashboardController`, so a card whose caps describe
  /// its spec lands *on* a bound and [UspWidgetSpecs.correctedSize] returns null
  /// (which is what the resize cases in `edit_mode_interactions_test.dart`
  /// measure). What is left for this to catch is the disagreement: a card added by
  /// a package rather than a spec, a layout stored by an older build, or a
  /// projection that scaled the caps differently from how [UspWidgetSpecs] scales
  /// the spec.
  ///
  /// Kept for that reason rather than folded into a `DashboardPolicy` (#1399): a
  /// policy hook is a boolean asked before the gesture, so it could only refuse
  /// the resize outright, and the case this handles is one where the *correct*
  /// bounds are known and the card should come to rest on them.
  void _handleResizeEnd(BuildContext context, LayoutItem item) {
    final factory = ref.read(uspWidgetFactoryProvider);
    final spec = factory.getSpec(item.id) ??
        ref
            .read(packageWidgetLoaderProvider)
            .valueOrNull?[item.id]
            ?.toWidgetSpec();
    if (spec == null) return;

    final constraints = spec.constraints[DisplayMode.normal];
    if (constraints == null) return;

    // Which grid the card is on decides what its spec's column figures mean —
    // see [UspWidgetSpecs.correctedSize].
    final notifier = ref.read(uspSliverDashboardControllerProvider.notifier);
    final corrected = UspWidgetSpecs.correctedSize(
      constraints,
      w: item.w,
      h: item.h,
      slotCount: ref.read(uspSliverDashboardControllerProvider).slotCount.value,
    );

    // A size the spec allows needs nothing done to it: the resize itself is what
    // the hook stores (#1393).
    if (corrected == null) return;

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(loc(context).widgetResized(item.id)),
          duration: const Duration(seconds: 2),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }

    // Saves as part of correcting the size — a second saveLayout here would walk
    // every breakpoint again for nothing.
    notifier.updateItemSize(item.id, corrected.w, corrected.h);
  }

  Future<void> _openLayoutSettings(BuildContext context) async {
    final result = await showAppDialog<String>(
      context: context,
      builder: (context) => AppDialog(
        title: AppText.titleMedium(loc(context).dashboardSettings),
        content: const UspLayoutSettingsPanel(),
        actions: [
          AppButton(
            label: loc(context).close,
            onTap: () => Navigator.pop(context),
          ),
        ],
      ),
    );

    if ((result == 'reset' || result == 'preset_changed') && mounted) {
      // Commit (keep) the change — the settings panel already applied the
      // reset/preset directly to the controller and prefs, so exiting must
      // preserve it, not revert to the pre-edit snapshot.
      await ref.read(dashboardEditModeProvider.notifier).commitEditMode();
    }
  }

  /// Builds one card's content, for a tile [cardWidth] pixels wide.
  ///
  /// Reads nothing that can change while the tile lives: 2.3.1 caches what this
  /// returns and invalidates the cache only on a content-signature or dimension
  /// change, so anything reactive has to be read one level down, inside the
  /// widget — see [EditModeAffordance] for the edit-mode flag and
  /// [PackageWidgetTile] for the templates (#1395).
  ///
  /// [cardWidth] is an argument rather than something read here for exactly that
  /// reason. It is refreshed each time the grid calls this — which, with a
  /// breakpoint builder, is each time the card crosses a density band (#1401) —
  /// and it is a band-accurate width rather than a live one in between, per
  /// [CardDensityHost.cardWidth].
  Widget _buildItemWidget(
    BuildContext context,
    LayoutItem item,
    UspWidgetFactory factory,
    double cardWidth,
  ) {
    // The factory's cards are the built-in ones and it answers synchronously;
    // anything it does not know is either a package card or gone with its
    // package, which is [PackageWidgetTile]'s question, not this one's.
    final resolvedWidget = factory.buildWidget(item.id, cardWidth: cardWidth) ??
        PackageWidgetTile(itemId: item.id);

    // SizedBox.expand ensures cards fill their grid cell.
    // Note: ClipRect was removed because it clips shadows/borders causing
    // visual truncation. Cards handle their own overflow via internal clipping.
    final displayedWidget = SizedBox.expand(child: resolvedWidget);

    return EditModeAffordance(child: displayedWidget);
  }
}
