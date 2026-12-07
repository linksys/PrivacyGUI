import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/shell/usp_top_bar.dart';
import 'package:privacy_gui/route/navigation_extensions.dart';
import 'package:ui_kit_library/ui_kit.dart';

const double kDefaultToolbarHeight = kToolbarHeight; // 56
const double kDefaultBottomHeight = 80;

/// Custom AppBar styles
enum UiKitAppBarStyle {
  none,
  back,
  close,
}

/// Custom back button states
enum UiKitBackState {
  none,
  enabled,
  disabled,
}

/// Custom page content types
enum UiKitPageContentType {
  flexible,
  sliver,
}

/// Custom bottom bar configuration
class UiKitBottomBarConfig {
  final String? positiveLabel;
  final String? negativeLabel;
  final VoidCallback? onPositiveTap;
  final VoidCallback? onNegativeTap;
  final bool isPositiveEnabled;
  final bool isNegativeEnabled;
  final bool isDestructive;

  /// Stable, screen-reader-silent test hooks (→ `flt-semantics-identifier`) for
  /// the page-level Save / Cancel buttons. Defaulted so every page's bottom bar
  /// carries a hook without call-site churn; override per page if disambiguation
  /// is ever needed. See PrivacyGUI#1172.
  final String? positiveIdentifier;
  final String? negativeIdentifier;

  const UiKitBottomBarConfig({
    this.positiveLabel,
    this.negativeLabel,
    this.onPositiveTap,
    this.onNegativeTap,
    this.isPositiveEnabled = true,
    this.isNegativeEnabled = true,
    this.isDestructive = false,
    this.positiveIdentifier = 'page-save',
    this.negativeIdentifier = 'page-cancel',
  });
}

/// Custom menu item
class UiKitMenuItem {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool isSelected;

  /// The item's E2E hook, handed to ui_kit's `PageMenuItem`, which draws it
  /// on the sidebar row and on the app-bar action alike (constitution XVI).
  final String? identifier;

  const UiKitMenuItem({
    required this.label,
    this.icon,
    this.onTap,
    this.isSelected = false,
    this.identifier,
  });
}

/// Custom menu configuration
class UiKitMenuConfig {
  final String title;
  final List<UiKitMenuItem> items;
  final bool largeMenu;

  const UiKitMenuConfig({
    required this.title,
    required this.items,
    this.largeMenu = false,
  });
}

/// T069: Production UiKitPageView - Complete independent StyledPageView replacement
///
/// This component provides a clean, production-ready StyledPageView replacement
/// with native PrivacyGUI integration and no adapter dependencies. Uses UI Kit's
/// existing theme system and eliminates all experimental/adapter components.
///
/// Key features:
/// - Native TopBar integration without wrappers
/// - Direct connection state handling with proper theming
/// - Built-in banner system integration with consistent styling
/// - Native scroll listener for hiding bottom navigation
/// - Native PrivacyGUI localization support
/// - Direct API matching StyledPageView usage patterns
/// - Clean architecture with comprehensive parameter validation
class UiKitPageView extends ConsumerStatefulWidget {
  // Complete custom API - Maintains compatibility with StyledAppPageView
  final String? title;
  final Widget Function(BuildContext context, BoxConstraints constraints)?
      child;
  final double? toolbarHeight;
  final Future<void> Function()? onRefresh;
  final UiKitBackState backState;
  final List<Widget>? actions;
  final EdgeInsets? padding;
  final bool? scrollable;
  final UiKitAppBarStyle appBarStyle;
  final ({bool left, bool top, bool right, bool bottom}) enableSafeArea;
  final MenuPosition menuPosition;
  final bool largeMenu;
  final Widget? topbar; // PrivacyGUI TopBar support
  final bool useMainPadding;
  final String? markLabel;
  final UiKitPageContentType pageContentType;
  final ScrollController? controller;
  final UiKitBottomBarConfig? bottomBar;
  final Widget?
      pageFooter; // Generic footer widget for custom BottomBar support
  final UiKitMenuConfig? menu;
  final IconData? menuIcon;
  final PageMenuView?
      menuView; // Custom menu view panel for sidebar/bottomsheet
  final bool hideTopbar; // PrivacyGUI TopBar control
  final bool enableSliverAppBar;
  final Widget? bottomSheet;
  final Widget? bottomNavigationBar;
  final List<Widget>? tabs;
  final List<Widget>? tabContentViews;
  final TabController? tabController;
  final void Function(int index)? onTabTap;
  final VoidCallback? onBackTap;
  final String?
      backFallback; // Fallback route name for navigateBack when onBackTap is null
  final double?
      unboundedFallbackHeight; // Fallback height for unbounded content
  final bool isTabScrollable;

  /// Whether the app bar renders its border.
  final bool showAppBarBorder;

  /// Whether the tab bar surface shows borders.
  final bool showTabBorder;

  /// Optional stable, screen-reader-silent test hook
  /// (→ `flt-semantics-identifier`) for the page container itself.
  ///
  /// The sibling of [UiKitBottomBarConfig.positiveIdentifier] /
  /// [UiKitBottomBarConfig.negativeIdentifier], one level up: those hook the
  /// page's Save / Cancel buttons, this one hooks the page surface so E2E can
  /// assert "which page am I on" without depending on a rendered title string.
  /// See PrivacyGUI#1391.
  ///
  /// Left null by default and **deliberately un-adopted by any call site in this
  /// change**, so that "no identifier ⇒ byte-identical widget tree" is a
  /// property the shared component can be verified on in isolation before the
  /// pages start opting in one by one.
  final String? identifier;

  /// Slivers laid out in the page's own scroll view, in place of [child].
  ///
  /// For a page whose content is a long list: as slivers, the rows are built as
  /// they scroll into view, where a [child] is laid out as one box however long
  /// it grows. The slivers sit under the page's app bar and inside its
  /// pull-to-refresh, like a [child] does.
  ///
  /// Sliver mode only — [UiKitPageView.withSliver], or [enableSliverAppBar] —
  /// because the box layout never reads them and would render an empty page.
  ///
  /// **Handed through untouched.** `AppPageView` pads a [child] with the page
  /// margin and [padding], and on desktop lays it out beside the [menu] /
  /// [menuView] sidebar; custom slivers get none of that. So the caller wraps them
  /// in a `SliverPadding` of `context.pageMargin` itself, and a page that needs a
  /// sidebar cannot use this. [child] is ignored when these are set.
  final List<Widget>? slivers;

  const UiKitPageView({
    super.key,
    this.title,
    this.child,
    this.toolbarHeight,
    this.onRefresh,
    this.backState = UiKitBackState.enabled,
    this.actions,
    this.padding,
    this.scrollable,
    this.appBarStyle = UiKitAppBarStyle.back,
    this.enableSafeArea = (left: true, top: true, right: true, bottom: true),
    this.menuPosition = MenuPosition.top,
    this.largeMenu = false,
    this.topbar,
    this.useMainPadding = true,
    this.markLabel,
    this.pageContentType = UiKitPageContentType.flexible,
    this.controller,
    this.bottomBar,
    this.pageFooter,
    this.menu,
    this.menuIcon,
    this.menuView,
    this.hideTopbar = false,
    this.enableSliverAppBar = false,
    this.bottomSheet,
    this.bottomNavigationBar,
    this.tabs,
    this.tabContentViews,
    this.tabController,
    this.onTabTap,
    this.onBackTap,
    this.backFallback,
    this.unboundedFallbackHeight,
    this.isTabScrollable = true,
    this.showAppBarBorder = false,
    this.showTabBorder = true,
    this.identifier,
    this.slivers,
  }) : assert(
          slivers == null || enableSliverAppBar,
          'slivers are laid out in sliver mode only',
        );

  /// Inner page factory constructor (similar to StyledAppPageView.innerPage)
  factory UiKitPageView.innerPage({
    Key? key,
    required Widget Function(BuildContext context, BoxConstraints constraints)
        child,
    EdgeInsets? padding,
    bool? scrollable,
    UiKitBottomBarConfig? bottomBar,
    Widget? pageFooter,
    MenuPosition menuPosition = MenuPosition.top,
    bool largeMenu = false,
    bool useMainPadding = true,
    UiKitPageContentType pageContentType = UiKitPageContentType.flexible,
    Future<void> Function()? onRefresh,
    bool enableSliverAppBar = false,
  }) {
    return UiKitPageView(
      key: key,
      child: child,
      padding: padding,
      scrollable: scrollable,
      bottomBar: bottomBar,
      pageFooter: pageFooter,
      menuPosition: menuPosition,
      largeMenu: largeMenu,
      useMainPadding: useMainPadding,
      pageContentType: pageContentType,
      onRefresh: onRefresh,
      enableSliverAppBar: enableSliverAppBar,
      appBarStyle: UiKitAppBarStyle.none, // Inner pages have no app bar
      backState: UiKitBackState.none,
      hideTopbar: true, // Inner pages do not show TopBar
      isTabScrollable: true,
    );
  }

  /// Factory constructor with Sliver mode enabled by default
  factory UiKitPageView.withSliver({
    Key? key,
    String? title,
    Widget Function(BuildContext context, BoxConstraints constraints)? child,
    double? toolbarHeight,
    Future<void> Function()? onRefresh,
    UiKitBackState backState = UiKitBackState.enabled,
    List<Widget>? actions,
    EdgeInsets? padding,
    bool? scrollable,
    UiKitAppBarStyle appBarStyle = UiKitAppBarStyle.back,
    ({
      bool left,
      bool top,
      bool right,
      bool bottom
    }) enableSafeArea = (left: true, top: true, right: true, bottom: true),
    MenuPosition menuPosition = MenuPosition.top,
    bool largeMenu = false,
    Widget? topbar,
    bool useMainPadding = true,
    String? markLabel,
    UiKitPageContentType pageContentType = UiKitPageContentType.flexible,
    ScrollController? controller,
    UiKitBottomBarConfig? bottomBar,
    UiKitMenuConfig? menu,
    IconData? menuIcon,
    PageMenuView? menuView,
    bool hideTopbar = false,
    Widget? bottomSheet,
    Widget? bottomNavigationBar,
    List<Widget>? tabs,
    List<Widget>? tabContentViews,
    TabController? tabController,
    void Function(int index)? onTabTap,
    VoidCallback? onBackTap,
    String? backFallback,
    double? unboundedFallbackHeight,
    TextStyle? selectedTabTextStyle,
    TextStyle? tabTextStyle,
    Color? tabIndicatorColor,
    bool isTabScrollable = true,
    bool showAppBarBorder = false,
    bool showTabBorder = true,
    String? identifier,
    List<Widget>? slivers,
  }) {
    return UiKitPageView(
      key: key,
      title: title,
      child: child,
      toolbarHeight: toolbarHeight,
      onRefresh: onRefresh,
      backState: backState,
      actions: actions,
      padding: padding,
      scrollable: scrollable,
      appBarStyle: appBarStyle,
      enableSafeArea: enableSafeArea,
      menuPosition: menuPosition,
      largeMenu: largeMenu,
      topbar: topbar,
      useMainPadding: useMainPadding,
      markLabel: markLabel,
      pageContentType: pageContentType,
      controller: controller,
      bottomBar: bottomBar,
      menu: menu,
      menuIcon: menuIcon,
      menuView: menuView,
      hideTopbar: hideTopbar,
      enableSliverAppBar: true, // Default to Sliver mode
      bottomSheet: bottomSheet,
      bottomNavigationBar: bottomNavigationBar,
      tabs: tabs,
      tabContentViews: tabContentViews,
      tabController: tabController,
      onTabTap: onTabTap,
      onBackTap: onBackTap,
      backFallback: backFallback,
      unboundedFallbackHeight: unboundedFallbackHeight,
      isTabScrollable: isTabScrollable,
      showAppBarBorder: showAppBarBorder,
      showTabBorder: showTabBorder,
      identifier: identifier,
      slivers: slivers,
    );
  }

  @override
  ConsumerState<UiKitPageView> createState() => _UiKitPageViewState();
}

class _UiKitPageViewState extends ConsumerState<UiKitPageView> {
  ScrollController? _internalScrollController;

  @override
  void initState() {
    super.initState();
    _setupScrollListener();
  }

  @override
  void dispose() {
    _internalScrollController?.dispose();
    super.dispose();
  }

  /// T077: Native scroll listener for hiding bottom navigation
  void _setupScrollListener() {
    final controller = widget.controller ?? _internalScrollController;
    if (controller != null) {
      controller.addListener(_handleScroll);
    }
  }

  void _handleScroll() {
    final controller = widget.controller ?? _internalScrollController;
    if (controller == null || !controller.hasClients) return;

    // T077: Scroll handling logic can be implemented here when needed
    // Currently, we maintain the scroll controller for basic functionality
  }

  @override
  Widget build(BuildContext context) {
    // T083: Comprehensive parameter validation
    _validateParameters();

    return _buildPageContent();
  }

  /// T083: Parameter validation with helpful error messages
  void _validateParameters() {
    if (widget.tabs != null && widget.tabContentViews != null) {
      if (widget.tabs!.length != widget.tabContentViews!.length) {
        throw ArgumentError(
          'UiKitPageView assert error: tabs and tabContentViews MUST have consistant length.'
          'Get ${widget.tabs!.length} tabs and ${widget.tabContentViews!.length} content views.',
        );
      }
    }

    if (widget.tabs != null && widget.tabController != null) {
      if (widget.tabs!.length != widget.tabController!.length) {
        throw ArgumentError(
          'UiKitPageView assert error: tabs and tabContentViews MUST have consistant length.'
          'Get ${widget.tabs!.length} tabs and ${widget.tabController!.length} tab controllers.',
        );
      }
    }
  }

  /// Create main page content with native UI Kit integration
  Widget _buildPageContent() {
    // Native conversion of PrivacyGUI parameters to UI Kit format (no adapters)
    final appBarConfig = _buildAppBarConfig();
    final bottomBarConfig = _buildBottomBarConfig();
    final menuConfig = _buildMenuConfig();

    // T074: Natively create TopBar widget when needed
    Widget? topBarWidget = _buildTopBarWidget();

    // Handle TopBar for sliver mode compatibility
    Widget? headerWidget;
    if (topBarWidget != null && widget.enableSliverAppBar) {
      // In sliver mode, wrap TopBar in SliverToBoxAdapter for proper integration
      Widget topBarContent = topBarWidget;

      // If it's a PreferredSize wrapper around TopBar, extract the TopBar
      if (topBarContent is PreferredSize && topBarContent.child is UspTopBar) {
        topBarContent = topBarContent.child;
      }

      // Wrap in SliverToBoxAdapter for sliver compatibility
      headerWidget = SliverToBoxAdapter(
        child: SizedBox(
          height: kDefaultToolbarHeight, // Use constant for consistency
          child: topBarContent,
        ),
      );
    }

    // Determine scroll controller
    final scrollController = widget.controller ??
        (widget.scrollable == true
            ? (_internalScrollController ??= ScrollController())
            : null);

    // Smart padding logic - respect user intention for zero padding
    final bool shouldUseContentPadding =
        widget.useMainPadding && (widget.padding != EdgeInsets.zero);

    // Determine menu position
    final menuPosition = widget.menuPosition;

    // Create main AppPageView with all configurations
    final appPageView = AppPageView(
      showGridOverlay: false,
      // UI Kit configuration
      appBarConfig: appBarConfig,
      bottomBarConfig: bottomBarConfig,
      customBottomBar: widget.pageFooter, // Pass pageFooter to customBottomBar
      menuConfig: menuConfig,
      menuPosition: menuPosition,
      menuView: widget.menuView,

      // Layout configuration
      padding: widget.padding,
      useContentPadding: shouldUseContentPadding,
      scrollable: widget.scrollable ?? true,
      scrollController: scrollController,
      onRefresh: widget.onRefresh,
      useSlivers: widget.enableSliverAppBar,

      // Safe area handling - disable top when TopBar exists
      enableSafeArea: topBarWidget != null
          ? (
              left: widget.enableSafeArea.left,
              top: false,
              right: widget.enableSafeArea.right,
              bottom: widget.enableSafeArea.bottom
            )
          : widget.enableSafeArea,

      // Tab configuration
      tabs: _convertTabs(),
      tabViews: widget.tabContentViews,
      tabController: widget.tabController,
      isTabScrollable: widget.isTabScrollable,

      // Additional widgets - only pass header in sliver mode
      header: headerWidget,
      bottomSheet: widget.bottomSheet,
      bottomNavigationBar: widget.bottomNavigationBar,

      // Unbounded content height fallback
      unboundedFallbackHeight: widget.unboundedFallbackHeight ?? 600,

      // Border control
      showTabBorder: widget.showTabBorder,

      // Content - use childBuilder for function type
      childBuilder: widget.child,
      slivers: widget.slivers,
    );

    // Page-level test hook (PrivacyGUI#1391).
    //
    // CONDITIONAL, not unconditional: with no identifier the tree must be
    // exactly what it was before this parameter existed — no extra `Semantics`
    // node, no extra `SemanticsNode` in the merged tree, nothing for the layout
    // gate or the goldens to notice. `Semantics(identifier: null)` would be a
    // near-no-op but still a real element in the tree; skipping the wrap
    // entirely is the stronger guarantee, and it matches the precedent already
    // set in this repo at
    // `lib/components/styled/menus/widgets/app_menu_card.dart:91`.
    //
    // Assembled ONCE here, before the two return paths below diverge, so the
    // with-topbar and without-topbar pages can never drift into hooking the page
    // differently (or one of them silently losing the hook).
    // `withIdentifier` (exported by ui_kit.dart) owns the null-OR-empty half of
    // the §11.1 identifier contract: a plain `!= null` check would let an empty
    // string through and emit a stray identified node. Using it here closes that
    // hole while staying behaviour-identical for the null case.
    final content = withIdentifier(widget.identifier, appPageView);

    // In non-sliver mode, render TopBar outside AppPageView to prevent layout issues
    if (topBarWidget != null && !widget.enableSliverAppBar) {
      return Column(
        children: [
          topBarWidget,
          Expanded(child: content),
        ],
      );
    }

    return content;
  }

  /// T074: Native TopBar support directly in UiKitPageView (no wrappers)
  Widget? _buildTopBarWidget() {
    if (widget.hideTopbar) return null;

    if (widget.topbar != null) {
      return widget.topbar!;
    }

    // Create default TopBar for PrivacyGUI integration
    return PreferredSize(
      preferredSize: Size.fromHeight(kDefaultToolbarHeight),
      child: UspTopBar(),
    );
  }

  /// Native conversion of PrivacyGUI AppBar parameters
  PageAppBarConfig? _buildAppBarConfig() {
    if (widget.appBarStyle == UiKitAppBarStyle.none) {
      return null;
    }

    final bool showBackButton = _shouldShowBackButton();

    return PageAppBarConfig(
      title: widget.title,
      showBackButton: showBackButton,
      toolbarHeight: widget.toolbarHeight,
      onBackTap: widget.onBackTap ??
          (showBackButton
              ? () => context.navigateBack(fallback: widget.backFallback)
              : null),
      showBorder: widget.showAppBarBorder,
    );
  }

  /// Native conversion of PrivacyGUI bottom bar parameters
  PageBottomBarConfig? _buildBottomBarConfig() {
    if (widget.bottomBar == null) return null;

    final bottomBar = widget.bottomBar!;

    return PageBottomBarConfig(
      positiveLabel: bottomBar.positiveLabel ?? loc(context).save,
      negativeLabel: bottomBar.negativeLabel,
      onPositiveTap: bottomBar.onPositiveTap,
      onNegativeTap: () {
        // Native navigation handling with context.pop integration
        bottomBar.onNegativeTap?.call();
        if (bottomBar.onNegativeTap == null) {
          context.pop(); // Default back navigation
        }
      },
      isPositiveEnabled: bottomBar.isPositiveEnabled,
      isNegativeEnabled: bottomBar.isNegativeEnabled,
      isDestructive: bottomBar.isDestructive,
      positiveIdentifier: bottomBar.positiveIdentifier,
      negativeIdentifier: bottomBar.negativeIdentifier,
    );
  }

  /// Native conversion of PrivacyGUI menu parameters
  PageMenuConfig? _buildMenuConfig() {
    if (widget.menu == null) return null;

    final menu = widget.menu!;

    // T078: Native menu title localization
    // Note: PrivacyGUI localization will be added when needed

    // Convert menu items with native navigation wrapper
    final convertedItems = menu.items.map((item) {
      return PageMenuItem.navigation(
        label: item.label,
        icon: item.icon ?? Icons.circle,
        onTap: () {
          // Native menu item action wrapper with navigation handling
          item.onTap?.call();
        },
        isSelected: item.isSelected,
        identifier: item.identifier,
      );
    }).toList();

    return PageMenuConfig(
      title: menu.title,
      items: convertedItems,
      largeMenu: widget.largeMenu,
      icon: widget.menuIcon,
    );
  }

  /// Convert tabs to UI Kit format
  List<Tab>? _convertTabs() {
    if (widget.tabs == null) return null;

    return widget.tabs!.cast<Tab>();
  }

  /// Determine whether to show back button based on PrivacyGUI logic
  bool _shouldShowBackButton() {
    switch (widget.appBarStyle) {
      case UiKitAppBarStyle.none:
        return false;
      case UiKitAppBarStyle.back:
        return widget.backState == UiKitBackState.enabled;
      case UiKitAppBarStyle.close:
        return widget.backState == UiKitBackState.enabled;
    }
  }
}
