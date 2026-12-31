import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/components/card_density_scope.dart';
import 'package:privacy_gui/page/_shared/components/card_popup_form.dart';
import 'package:privacy_gui/page/_shared/components/card_scroll_region.dart';
import 'package:privacy_gui/page/_shared/components/nav_tap_guard.dart';
import 'package:privacy_gui/page/_shared/helpers/card_identifier.dart';
import 'package:privacy_gui/page/_shared/models/card_density.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// Wraps a card's detail-entry link — the `View details` / `View all` button — in
/// the semantics node it needs to be pressable, and hooks it for E2E (#1450).
///
/// Every card's footer goes through here: [DashboardCardTemplate._buildDetailFooter]
/// and the three cards that hand-roll a footer because they need a query parameter
/// the template cannot pass (`usp_device_info_card`, `usp_system_status_card`,
/// `usp_traffic_analysis_card`). [child] is the link itself — an `InkWell`, whose
/// `onTap` is the only thing that differs between them.
///
/// ## Why the boundary is load-bearing
///
/// The grid item that wraps every card is a semantics boundary (sliver_dashboard's
/// `Semantics(container: true)`), so without a boundary of its own the link's tap
/// action and `button` flag are absorbed *up* into it — and that node's rect is the
/// whole card. Release web builds keep the semantics tree alive for E2E and clicks
/// there route through the DOM overlay, so the absorbed action makes the entire card
/// navigate (#1301). The identifier goes on that same node, not a new one: a handle
/// above the boundary would be a handle on the whole card.
///
/// ## Why this button needs a hook at all
///
/// It is how the Dashboard enters every detail page, and `pushNamed` on it is the
/// whole of the #1420 / #1421 / #1029 / #1435 bug family — so it is the one place
/// an E2E spec can assert that a real user pressing back arrives back at the
/// Dashboard. It could not: the only handle was a localized label, and thirteen
/// buttons share two label strings, so reaching one needed a text locator plus an
/// ordinal — which trips `lint:ids` on a click site, and would be unstable anyway
/// since card order is user-configurable.
///
/// ## Two branches for one property, because the generator reads source text
///
/// The identifier is spelled inline as a template rather than composed by a
/// function, because that is the only shape `gen-identifiers.mts` harvests — see
/// [cardIdentifierKey]'s library header. A literal cannot express "absent", so the
/// no-card case is a second `Semantics` rather than a `null` argument, and this
/// wrapper exists so that branch is written once instead of at four footers.
///
/// Null means "not inside a card": the id comes from [CardDensityScope], which only
/// a [CardDensityHost] publishes, and the factory is the only thing that builds a
/// dashboard card — so in the app there is always one. Outside it (a shared block on
/// a settings page, a card a test hand-builds) there is no card to name, and no
/// handle is more honest than one derived from something else: an id whose shape
/// depended on where the widget was mounted would be a contract E2E could not rely
/// on.
Widget cardDetailLink(
  BuildContext context, {
  required String label,
  required Widget child,
}) {
  final cardId = CardDensityScope.cardIdOf(context);
  if (cardId == null) {
    return Semantics(
      container: true,
      button: true,
      label: label,
      child: child,
    );
  }
  return Semantics(
    container: true,
    button: true,
    label: label,
    identifier: 'card-detail-${cardIdentifierKey(cardId)}',
    child: child,
  );
}

/// Runs a card's detail-entry [navigate] — closing the presentation first when
/// the card is the one `showCardNormalForm` presented (#1453).
///
/// Every card's detail link goes through here, for the reason [cardDetailLink]
/// is shared: the template's footer and the three hand-rolled ones all sit in
/// the presented form, and a picked card has no other copy of the button.
///
/// ## Why the presentation has to close first
///
/// A push leaves the presentation where it was, and the two presentations sit on
/// different navigators, so it failed differently on each. The dialog is on the
/// root navigator, above the shell the detail page is pushed into: the page
/// opened under its barrier, and the user's next tap — aimed at the page's own
/// back arrow — only dismissed the dialog. The sheet is on the shell navigator
/// itself, and a page-based navigator re-files a pageless route behind the page
/// below it: the detail page looked fine, and back to the Dashboard found the
/// sheet still open.
///
/// ## Why the presentation's own navigator, and not the root one
///
/// `Navigator.of(context)` from inside the presented card resolves to whichever
/// navigator the presentation was pushed onto, which is the one route there is
/// to close in both cases. `rootNavigator: true` would close the dialog and pop
/// the shell's own page out from under the sheet.
///
/// ## Why the router is read before the pop, and handed to [navigate]
///
/// Popping unmounts the presented card, and with it [context] — so the push
/// cannot go through `context.pushNamed` afterwards. The router outlives both.
///
/// [navigate] is a callback rather than a route name so the `pushNamed` call
/// stays spelled at each card, with its literal `RouteNamed` target: that is the
/// shape `usp_navigation_invariants_test.dart` scans for, and the verb is the
/// half of this that test pins.
///
/// Not presented, nothing is popped: a card in the grid sits on the Dashboard's
/// own route, and popping there would leave the Dashboard.
void navigateFromCard(
  BuildContext context,
  void Function(GoRouter router) navigate,
) {
  final router = GoRouter.of(context);
  closeCardPresentation(context);
  navigate(router);
}

/// Closes the presentation [context] is in, when it is the one
/// `showCardNormalForm` presented, through the presentation's own navigator
/// ([navigateFromCard] says why that one). Nothing is popped for a card in the
/// grid.
///
/// For an action that ends without navigating but shows something on the page
/// beneath, which the presentation would cover: an Add nodes entry refused
/// while the router updates shows its reason as a snack bar, and the snack bar
/// is the page's (#2017). Show first: closing unmounts [context].
void closeCardPresentation(BuildContext context) {
  if (CardDensityScope.isPresented(context)) {
    Navigator.of(context).pop();
  }
}

/// A section within a multi-section dashboard card.
///
/// Used with [DashboardCardTemplate.multiSection] for cards that have
/// multiple independent content areas (e.g., DHCP Reservations + Active Leases).
class CardSection {
  const CardSection({
    required this.title,
    this.titleBadge,
    this.trailing,
    required this.content,
    this.emptyMessage,
    this.isEmpty = false,
  });

  /// Section title.
  final String title;

  /// Optional badge next to the title (e.g., count).
  final Widget? titleBadge;

  /// Optional trailing widget (e.g., action buttons).
  final Widget? trailing;

  /// Section content.
  final Widget content;

  /// Message to show when section is empty.
  final String? emptyMessage;

  /// Whether this section has no content.
  final bool isEmpty;
}

/// A tab definition for tabbed dashboard cards.
///
/// Used with [DashboardCardTemplate.tabbed] for cards with tab navigation.
class CardTab {
  const CardTab({
    required this.label,
    required this.content,
    this.scrollable = false,
  });

  /// Tab label displayed in the tab bar.
  final String label;

  /// Tab content widget.
  final Widget content;

  /// Whether [content] scrolls when it is taller than the card (#1267).
  ///
  /// Per tab, not per card, because the property that decides it is per tab:
  /// content can only scroll if it shrink-wraps, and a tab that fills the card
  /// with a vertical `Expanded` cannot (see [CardScrollRegion]). Within one
  /// card, `wifi_performance`'s Channels tab shrink-wraps while its Signal and
  /// Speed tabs still hand a `ListView` and a bar chart the whole box — a
  /// card-level flag would have forced all three to convert together, or none.
  final bool scrollable;
}

/// A frame for dashboard cards other than the grid's own (#2145): what draws
/// a [DashboardCardTemplate] below a [DashboardCardFrameScope], from the
/// card's own parts — its title, its summary ([DashboardCardTemplate.popupValue]),
/// its body ([DashboardCardTemplate.frameBody]) — so the cards themselves do
/// not change for it.
abstract interface class DashboardCardFrame {
  /// The card, drawn in this frame.
  Widget build(BuildContext context, DashboardCardTemplate card);

  /// A card whose data has not come yet, drawn in this frame: what a
  /// `CardSkeleton` below the scope draws in place of its own placeholders,
  /// which are sized for the grid's box and would stand in this frame's place
  /// as a grid card.
  Widget buildLoading(BuildContext context);
}

/// Has the [DashboardCardTemplate]s below it drawn by [frame]. Without one, a
/// card draws its grid frame, as it always has.
class DashboardCardFrameScope extends InheritedWidget {
  const DashboardCardFrameScope({
    super.key,
    required this.frame,
    required super.child,
  });

  final DashboardCardFrame frame;

  static DashboardCardFrame? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<DashboardCardFrameScope>()
      ?.frame;

  @override
  bool updateShouldNotify(DashboardCardFrameScope oldWidget) =>
      frame != oldWidget.frame;
}

/// Standardized dashboard card template with fixed header, flexible body,
/// and fixed footer that fills bottom space to prevent "top-heavy" appearance.
///
/// Supports three modes:
/// - **Single content**: Standard card with one content area
/// - **Multi-section**: Card with multiple titled sections separated by dividers
/// - **Tabbed**: Card with tab navigation between views
///
/// Layout: Fixed header + scrollable content + fixed footer.
/// Footer is always present (aggressive strategy) — shows "View details" link
/// when [detailRoute] is provided, or a subtle divider as placeholder.
class DashboardCardTemplate extends StatelessWidget {
  /// Creates a standard single-content dashboard card.
  const DashboardCardTemplate({
    super.key,
    // Header
    this.leading,
    required this.title,
    this.titleBadge,
    this.trailing,
    // Content
    required Widget content,
    this.scrollable = true,
    this.scrollPhysics,
    this.contentPadding,
    // Degraded form
    this.popupValue,
    // Footer
    this.footer,
    this.footerLeading,
    this.detailRoute,
    this.itemCount,
    this.detailLabel,
  })  : _content = content,
        _sections = null,
        _tabs = null,
        _selectedTabIndex = null,
        _onTabChanged = null,
        _tabDisplayMode = null;

  /// Creates a multi-section dashboard card.
  ///
  /// Use this for composite cards like DHCP (Reservations + Clients) or
  /// Port Forwarding (Forwarding Rules + Triggering Rules).
  const DashboardCardTemplate.multiSection({
    super.key,
    // Header
    this.leading,
    required this.title,
    this.titleBadge,
    this.trailing,
    // Sections
    required List<CardSection> sections,
    this.scrollable = true,
    this.scrollPhysics,
    this.contentPadding,
    // Degraded form
    this.popupValue,
    // Footer
    this.footer,
    this.footerLeading,
    this.detailRoute,
    this.itemCount,
    this.detailLabel,
  })  : _content = null,
        _sections = sections,
        _tabs = null,
        _selectedTabIndex = null,
        _onTabChanged = null,
        _tabDisplayMode = null;

  /// Creates a tabbed dashboard card with tab navigation.
  ///
  /// Use this for cards like System Status, Device Analytics, Traffic Analysis
  /// that have multiple views accessible via tabs.
  const DashboardCardTemplate.tabbed({
    super.key,
    // Header
    this.leading,
    required this.title,
    this.titleBadge,
    this.trailing,
    // Tabs
    required List<CardTab> tabs,
    required int selectedTabIndex,
    required ValueChanged<int> onTabChanged,
    TabDisplayMode tabDisplayMode = TabDisplayMode.segmented,
    // In tabbed mode this is an "all tabs" shortcut; the per-tab
    // [CardTab.scrollable] is the finer grain and the one #1267 uses, because
    // whether content *can* scroll is a property of the tab, not the card.
    this.scrollable = false,
    this.scrollPhysics,
    this.contentPadding,
    // Degraded form
    this.popupValue,
    // Footer
    this.footer,
    this.footerLeading,
    this.detailRoute,
    this.itemCount,
    this.detailLabel,
  })  : _content = null,
        _sections = null,
        _tabs = tabs,
        _selectedTabIndex = selectedTabIndex,
        _onTabChanged = onTabChanged,
        _tabDisplayMode = tabDisplayMode;

  /// Optional leading widget (icon or status indicator) before the title.
  final Widget? leading;

  /// Card title (required).
  final String title;

  /// Optional badge widget displayed next to the title (e.g., count badge).
  final Widget? titleBadge;

  /// Optional trailing widget(s) in the header (e.g., action buttons, menu).
  final Widget? trailing;

  /// Main card content (for single-content mode).
  final Widget? _content;

  /// Sections (for multi-section mode).
  final List<CardSection>? _sections;

  /// Tabs (for tabbed mode).
  final List<CardTab>? _tabs;

  /// Selected tab index (for tabbed mode).
  final int? _selectedTabIndex;

  /// Tab change callback (for tabbed mode).
  final ValueChanged<int>? _onTabChanged;

  /// Tab display mode (for tabbed mode).
  final TabDisplayMode? _tabDisplayMode;

  /// Whether content should be scrollable. Defaults to true.
  /// Set to false for visualization cards (e.g., Topology) that need full space.
  final bool scrollable;

  /// Custom scroll physics. Defaults to [ClampingScrollPhysics].
  final ScrollPhysics? scrollPhysics;

  /// Optional padding override for the content area.
  final EdgeInsets? contentPadding;

  /// The one value this card shows when it is too narrow for its full form.
  ///
  /// Below [kPopupBelow] the card renders this string over [title] and nothing
  /// else (#1239). Which value that is, is the card's own judgement — the
  /// template knows the card's title but not which of its numbers is the one
  /// worth seeing at a glance — so it is declared here rather than guessed from
  /// the content.
  ///
  /// Only reached by a card that declares a `normalAbove` on its `WidgetSpec`, or
  /// picked into popup by the user (#1299); with neither, the card is never below
  /// its own threshold, so leaving this out is correct for every card that fits.
  /// Left out by a card that *does* degrade, the title takes the value's place
  /// rather than being shown twice.
  final String? popupValue;

  /// Custom footer widget. Takes precedence over [detailRoute].
  final Widget? footer;

  /// An action at the start of the [detailRoute] footer's row, with the detail
  /// link kept at its end — for a card that offers one thing to do beside
  /// "View details" (the Topology card's router-only invitation, #2017). Not
  /// shown with a custom [footer], which owns the whole row.
  ///
  /// The template gives it a semantics boundary of its own, for the reason
  /// [cardDetailLink] gives the detail link one: inside the card's node its tap
  /// would be absorbed and the whole card would do it (#1301). An identifier on
  /// the action lands on that boundary node.
  final Widget? footerLeading;

  /// Route name for "View details" navigation link.
  /// When provided without [footer], displays a default "View details →" link.
  final String? detailRoute;

  /// Item count to display in footer (e.g., "5 items · View all →").
  /// Only used when [detailRoute] is also provided.
  final int? itemCount;

  /// Custom label for the detail link. Defaults to "View details" or
  /// "View all" when [itemCount] is provided.
  final String? detailLabel;

  bool get _isMultiSection => _sections != null;
  bool get _isTabbed => _tabs != null;

  // ---- For a frame other than the grid's ([DashboardCardFrame]) ----

  /// The card's body as a frame shows it: the tab bar, when the card has
  /// tabs, and the selected tab's content, or else the content.
  ///
  /// [tabs] keeps only those tabs, in that order; when the selected tab is not
  /// one of them, the first of them shows. A frame decides how tall the body
  /// is, as a grid slot decides how tall the card is: told a height, the
  /// content fills it; told only a ceiling, it is as tall as itself.
  Widget frameBody(BuildContext context, {List<int>? tabs}) {
    final shown = _isTabbed
        ? (tabs ?? [for (var i = 0; i < _tabs!.length; i++) i])
        : const <int>[];
    final selected = !_isTabbed
        ? null
        : shown.contains(_selectedTabIndex)
            ? _selectedTabIndex!
            : shown.first;
    return LayoutBuilder(builder: (context, constraints) {
      final fillsHeight = constraints.hasTightHeight;
      return Column(
        mainAxisSize: fillsHeight ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isTabbed) ...[
            _buildTabBar(context, shown: shown, selected: selected!),
            AppGap.lg(),
          ],
          Flexible(
            fit: fillsHeight ? FlexFit.tight : FlexFit.loose,
            child: _buildScrollableContent(context,
                fillsHeight: fillsHeight, tab: selected),
          ),
        ],
      );
    });
  }

  /// The card's own footer, for a frame: what the card shows under its body,
  /// without the way to its page, which a frame gives its own place
  /// ([frameDetailAction]). Null when the card has none.
  Widget? get frameFooter => footer;

  /// The way to the card's page, as an icon button for a frame's header, or
  /// null for a card with no page. [identifier] is the frame's E2E hook.
  Widget? frameDetailAction(BuildContext context, {String? identifier}) {
    final route = detailRoute;
    if (route == null) return null;
    final label = detailLabel ??
        (itemCount != null ? loc(context).viewAll : loc(context).viewDetails);
    return NavTapGuard(
      onTap: () => navigateFromCard(
        context,
        (router) => router.pushNamed(route),
      ),
      builder: (context, guardedTap) => AppIconButton(
        icon: const Icon(Icons.arrow_forward),
        identifier: identifier,
        tooltip: label,
        styleVariant: ButtonStyleVariant.text,
        onTap: guardedTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Inside a frame of its own — Live's column (#2145) — the card is drawn by
    // that frame, from the same parts.
    if (DashboardCardFrameScope.maybeOf(context) case final frame?) {
      return frame.build(context, this);
    }

    // Below the popup threshold the card stops arranging its content and shows
    // one value under its own name instead (#1239). Decided here rather than in
    // each card because the title the degraded form names itself with is the
    // template's, and every card goes through it, so no card can miss the
    // behaviour or implement it differently.
    if (CardDensityScope.of(context) == CardDensity.popup) {
      return CardPopupForm(
        title: title,
        value: popupValue,
        // `this` is the card's full form: the same widget, rendered under a
        // normal-density scope, is what the tap opens. Nothing is rebuilt or
        // re-specified, so the two forms cannot drift apart.
        normalForm: this,
      );
    }

    return AppCard(
      child: LayoutBuilder(builder: (context, constraints) {
        // Told how tall to be — a grid slot, the popup's full form — the body
        // fills what the header and footer leave. Told only how tall it may be
        // — the Live dashboard's column (#2145) — the card is as tall as its
        // content, and its body scrolls only past that.
        final fillsHeight = constraints.hasTightHeight;
        return Column(
          mainAxisSize: fillsHeight ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Fixed header
            _buildHeader(context),
            if (_isTabbed) ...[
              AppGap.md(),
              _buildTabBar(context),
            ],
            AppGap.lg(),
            // Scrollable content area
            Flexible(
              fit: fillsHeight ? FlexFit.tight : FlexFit.loose,
              child: _buildScrollableContent(context, fillsHeight: fillsHeight),
            ),
            // Fixed footer (always present - aggressive strategy)
            _buildFooter(context),
          ],
        );
      }),
    );
  }

  Widget _buildHeader(BuildContext context) {
    // LayoutBuilder so the trailing cap below is a fraction of the row rather
    // than a magic pixel width.
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          if (leading != null) ...[
            leading!,
            AppGap.sm(),
          ],
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: AppText.titleMedium(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (titleBadge != null) ...[
                  AppGap.sm(),
                  titleBadge!,
                ],
              ],
            ),
          ),
          if (trailing != null) _boundTrailing(trailing!, constraints.maxWidth),
        ],
      ),
    );
  }

  /// Bounds a header's trailing widget to half of the header row.
  ///
  /// The trailing stays *inflexible*, so it keeps its intrinsic width, stays
  /// flush right, and leaves every unneeded pixel to the `Expanded` title —
  /// making it `Flexible` instead would split the row 50/50 with the title and
  /// strand the trailing's unused share between the two. The cap only binds
  /// when a trailing is genuinely oversized: nearly every one is a ~40px icon
  /// button, and the one text button (network_status' renew-lease) was the sole
  /// cause of this row's overflow at the narrowest grid width (#1227).
  /// `AppButton` already ellipsizes its own label once bounded.
  Widget _boundTrailing(Widget trailing, double rowWidth) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: rowWidth / 2),
      child: trailing,
    );
  }

  /// The tab bar: of every tab, or of [shown] alone with [selected] among
  /// them.
  Widget _buildTabBar(
    BuildContext context, {
    List<int>? shown,
    int? selected,
  }) {
    final tabs = _tabs!;
    final indices = shown ?? [for (var i = 0; i < tabs.length; i++) i];
    return AppTabs(
      tabs: [for (final i in indices) TabItem(label: tabs[i].label)],
      initialIndex: indices.indexOf(selected ?? _selectedTabIndex!),
      displayMode: _tabDisplayMode ?? TabDisplayMode.segmented,
      isScrollable: true,
      showBorder: false,
      onTabChanged: _onTabChanged == null
          ? null
          : (index) => _onTabChanged(indices[index]),
    );
  }

  /// The body's scroll region, of [tab] when given, else of the selected tab.
  Widget _buildScrollableContent(
    BuildContext context, {
    required bool fillsHeight,
    int? tab,
  }) {
    final Widget bodyContent;
    // Tabbed content fills the card by design — its charts, donuts and lists sit
    // in `Expanded`, which asserts under the unbounded height a
    // `SingleChildScrollView` hands its child. That is why tabbed mode shipped
    // with `scrollable: false` and why its content had nowhere to go: the card's
    // height is fixed by the grid, so anything taller was painted outside the
    // box — over the text above it, since a `Center`ed child spills in *both*
    // directions (#1267, measured on the tri-band profile at the 261px card).
    //
    // So a tab scrolls when *it* says it shrink-wraps, independently of its
    // neighbours in the same card.
    bool shouldScroll = scrollable;

    if (_isTabbed) {
      final shownTab = _tabs![tab ?? _selectedTabIndex!];
      bodyContent = shownTab.content;
      shouldScroll = shouldScroll || shownTab.scrollable;
    } else if (_isMultiSection) {
      bodyContent = _buildMultiSectionContent(context);
    } else {
      bodyContent = contentPadding != null
          ? Padding(padding: contentPadding!, child: _content!)
          : _content!;
    }

    // Return content directly if scrollable is false (e.g., Topology)
    if (!shouldScroll) {
      return bodyContent;
    }

    // [CardScrollRegion] takes the fill-viewport route for tabbed content, so a
    // tab that used to overflow scrolls instead and nothing paints on top of
    // anything. Not in a card sized by its content: there the tab's own height
    // is the card's, and a floor would hold it at the ceiling.
    return CardScrollRegion(
      physics: scrollPhysics,
      fillViewport: _isTabbed && fillsHeight,
      child: bodyContent,
    );
  }

  Widget _buildMultiSectionContent(BuildContext context) {
    final sections = _sections!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < sections.length; i++) ...[
          if (i > 0) ...[
            AppGap.lg(),
            const Divider(),
            AppGap.md(),
          ],
          _buildSectionHeader(context, sections[i]),
          AppGap.md(),
          if (sections[i].isEmpty && sections[i].emptyMessage != null)
            AppText.bodyMedium(sections[i].emptyMessage!)
          else
            sections[i].content,
        ],
      ],
    );
  }

  Widget _buildSectionHeader(BuildContext context, CardSection section) {
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          Expanded(
            child: Row(
              children: [
                // Same treatment the card title gets above: the section title
                // is the part that yields, so the badge beside it stays whole.
                Flexible(
                  child: AppText.titleSmall(
                    section.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (section.titleBadge != null) ...[
                  AppGap.sm(),
                  section.titleBadge!,
                ],
              ],
            ),
          ),
          // `trailing` is caller-supplied and can be a text button here too, so
          // it gets the same cap as the card header's.
          if (section.trailing != null)
            _boundTrailing(section.trailing!, constraints.maxWidth),
        ],
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    if (footer != null) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: footer,
      );
    }

    if (detailRoute != null) {
      return _buildDetailFooter(context);
    }

    // Aggressive strategy: always show placeholder footer
    return _buildPlaceholderFooter(context);
  }

  Widget _buildDetailFooter(BuildContext context) {
    final label = detailLabel ??
        (itemCount != null ? loc(context).viewAll : loc(context).viewDetails);

    final count = [
      if (itemCount != null) ...[
        AppText.labelSmall(
          loc(context).nItems(itemCount!),
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        AppGap.sm(),
        AppText.labelSmall(
          '·',
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        AppGap.sm(),
      ],
    ];
    // The boundary node and the E2E hook, both of which every card's footer
    // needs and none of which differs between them — see [cardDetailLink] for
    // why (#1301, #1450).
    final link = cardDetailLink(
      context,
      label: label,
      // Swallow the second tap of a double-tap so the detail page is pushed
      // once per gesture, not twice (#1445).
      child: NavTapGuard(
        // Closes the presentation first when this footer is the presented copy
        // (#1453).
        onTap: () => navigateFromCard(
          context,
          (router) => router.pushNamed(detailRoute!),
        ),
        builder: (context, guardedTap) => InkWell(
          onTap: guardedTap,
          borderRadius: BorderRadius.circular(4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The arrow keeps its 14px; the label is what shortens.
              Flexible(
                child: AppText.labelMedium(
                  label,
                  color: Theme.of(context).colorScheme.primary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              AppGap.xs(),
              Icon(
                Icons.arrow_forward,
                size: 14,
                color: Theme.of(context).colorScheme.primary,
              ),
            ],
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppDivider(),
          AppGap.md(),
          if (footerLeading == null)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ...count,
                // Only the link is Flexible, and deliberately so: it is the
                // last child of an end-aligned row, so it absorbs whatever the
                // item count and the separators leave behind and nothing
                // overflows — while a row that already fits is laid out exactly
                // as before. Making both children Flexible would instead hand
                // each a fixed half of the free space and clip them at widths
                // where the whole row still fits (#1227).
                Flexible(child: link),
              ],
            )
          else
            // With an action: both ends of one row where both fit at their own
            // width, else one above the other, both at the end, so the detail
            // link stays where every card has it. Not a Row: two Flexibles
            // would each be capped at half of it, which cut "Add nodes" to
            // "Add …" at every usual card width (#2017, the #1227 trap), and a
            // single one leaves the other side nothing on a narrow card.
            OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              spacing: AppSpacing.md,
              overflowAlignment: OverflowBarAlignment.end,
              overflowSpacing: AppSpacing.xs,
              children: [
                Semantics(container: true, child: footerLeading!),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [...count, Flexible(child: link)],
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildPlaceholderFooter(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppDivider(),
          AppGap.md(),
          // Empty row to match detail footer height
          SizedBox(
            height: 20, // Matches labelMedium line height
          ),
        ],
      ),
    );
  }
}
