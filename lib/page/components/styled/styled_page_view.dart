import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/page/components/styled/status_label.dart';
import 'package:privacy_gui/page/components/styled/top_bar.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacygui_widgets/icons/linksys_icons.dart';
import 'package:privacygui_widgets/theme/_theme.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacygui_widgets/widgets/card/card.dart';
import 'package:privacygui_widgets/widgets/container/responsive_layout.dart';
import 'package:privacygui_widgets/widgets/gap/const/spacing.dart';
import 'package:privacygui_widgets/widgets/page/base_page_view.dart';
import 'package:privacygui_widgets/widgets/page/layout/fill_column.dart';
import 'package:privacygui_widgets/widgets/page/layout/fit_or_grow.dart';
import 'package:collection/collection.dart';

import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/components/widgets/write_guard.dart';

import 'consts.dart';

enum PageContentType {
  flexible,
  fit,
  ;
}

///
/// To display negitive item, isNegitiveEnabled should not be null
///
class PageBottomBar extends Equatable {
  final bool isPositiveEnabled;
  final bool? isNegitiveEnabled;
  final String? positiveLabel;
  final String? negitiveLable;
  final void Function() onPositiveTap;
  final void Function()? onNegitiveTap;

  /// Whether the positive action changes the router. When it does, the button
  /// is disabled for a login that may not write (see [WriteGuard]).
  ///
  /// Defaults to true so a new page is held to read-only unless it says
  /// otherwise. Set it false only where the action hands a value back to the
  /// page that opened it - a rule editor, a picker - and nothing is sent.
  final bool isWrite;

  /// The identifiers of the two buttons (constitution 11.2). The defaults
  /// stand for the default labels, `loc(context).save` and
  /// `loc(context).cancel`: a bar that passes another label passes its own
  /// identifier with it, such as `speed-test-again`.
  final String positiveIdentifier;
  final String negativeIdentifier;

  const PageBottomBar({
    required this.isPositiveEnabled,
    this.isNegitiveEnabled,
    this.positiveLabel,
    this.negitiveLable,
    required this.onPositiveTap,
    this.onNegitiveTap,
    this.isWrite = true,
    this.positiveIdentifier = 'page-save',
    this.negativeIdentifier = 'page-cancel',
  });

  PageBottomBar copyWith({
    bool? isPositiveEnabled,
    bool? isNegitiveEnabled,
    String? positiveLabel,
    String? negitiveLable,
    void Function()? onPositiveTap,
    void Function()? onNegitiveTap,
    bool? isWrite,
    String? positiveIdentifier,
    String? negativeIdentifier,
  }) {
    return PageBottomBar(
      isPositiveEnabled: isPositiveEnabled ?? this.isPositiveEnabled,
      isNegitiveEnabled: isNegitiveEnabled ?? this.isNegitiveEnabled,
      positiveLabel: positiveLabel ?? this.positiveLabel,
      negitiveLable: negitiveLable ?? this.negitiveLable,
      onPositiveTap: onPositiveTap ?? this.onPositiveTap,
      onNegitiveTap: onNegitiveTap ?? this.onNegitiveTap,
      isWrite: isWrite ?? this.isWrite,
      positiveIdentifier: positiveIdentifier ?? this.positiveIdentifier,
      negativeIdentifier: negativeIdentifier ?? this.negativeIdentifier,
    );
  }

  @override
  List<Object?> get props {
    return [
      isPositiveEnabled,
      isNegitiveEnabled,
      positiveLabel,
      negitiveLable,
      onPositiveTap,
      onNegitiveTap,
      isWrite,
      positiveIdentifier,
      negativeIdentifier,
    ];
  }
}

class InversePageBottomBar extends PageBottomBar {
  const InversePageBottomBar({
    required super.isPositiveEnabled,
    super.isNegitiveEnabled,
    super.positiveLabel,
    super.negitiveLable,
    required super.onPositiveTap,
    super.onNegitiveTap,
    super.isWrite,
    super.positiveIdentifier,
    super.negativeIdentifier,
  });
}

class PageMenu {
  final String? title;
  List<PageMenuItem> items;
  PageMenu({
    this.title,
    required this.items,
  });
}

class PageMenuItem {
  final String label;
  final IconData? icon;
  final void Function()? onTap;

  /// Whether tapping this changes the router, so it is blocked for a login
  /// that may not write. Unlike [PageBottomBar.isWrite] this defaults to false:
  /// most menu items only navigate.
  final bool isWrite;

  /// The item's identifier (constitution 11.2). It never comes from [label],
  /// which is translated.
  final String identifier;
  PageMenuItem({
    required this.label,
    required this.icon,
    this.onTap,
    this.isWrite = false,
    required this.identifier,
  });
}

const double kDefaultToolbarHeight = 80;
const double kDefaultBottomHeight = 80;

class StyledAppPageView extends ConsumerStatefulWidget {
  final String? title;
  final Widget Function(BuildContext context, BoxConstraints constraints)?
      child;
  final double toolbarHeight;
  final Future<void> Function()? onRefresh;
  final VoidCallback? onBackTap;
  final StyledBackState backState;
  final List<Widget>? actions;
  final EdgeInsets? padding;
  final Widget? bottomSheet;
  final Widget? bottomNavigationBar;
  final bool? scrollable;
  final AppBarStyle appBarStyle;
  final bool handleNoConnection;
  final bool handleBanner;
  final IconData? menuIcon;
  final PageMenu? menu;
  final Widget? menuWidget;
  final ScrollController? controller;
  final ({bool left, bool top, bool right, bool bottom}) enableSafeArea;
  final PageBottomBar? bottomBar;
  final bool menuOnRight;
  final bool largeMenu;
  final Widget? topbar;
  final bool useMainPadding;
  final String? markLabel;
  // Tabs
  final List<Widget>? tabs;
  final List<Widget>? tabContentViews;
  final TabController? tabController;
  final void Function(int index)? onTabTap;
  // Top bar
  final bool hideTopbar;
  //
  final PageContentType pageContentType;

  const StyledAppPageView({
    super.key,
    this.title,
    this.padding,
    this.scrollable,
    this.toolbarHeight = kDefaultToolbarHeight,
    this.onBackTap,
    this.onRefresh,
    this.backState = StyledBackState.enabled,
    this.actions,
    this.child,
    this.bottomSheet,
    this.bottomNavigationBar,
    this.appBarStyle = AppBarStyle.back,
    this.handleNoConnection = false,
    this.handleBanner = false,
    this.menuIcon,
    this.menu,
    this.menuWidget,
    this.controller,
    this.enableSafeArea = (left: true, top: true, right: true, bottom: true),
    this.bottomBar,
    this.menuOnRight = false,
    this.largeMenu = false,
    this.topbar,
    this.useMainPadding = true,
    this.markLabel,
    this.tabContentViews,
    this.tabs,
    this.tabController,
    this.onTabTap,
    this.hideTopbar = false,
    this.pageContentType = PageContentType.flexible,
  }) : assert(child != null ||
            (tabs != null &&
                tabContentViews != null &&
                tabs.length == tabContentViews.length));

  factory StyledAppPageView.innerPage({
    Widget Function(BuildContext context, BoxConstraints constraints)? child,
    EdgeInsets? padding,
    bool? scrollable = true,
    ScrollController? controller,
    PageBottomBar? bottomBar,
    bool menuOnRight = false,
    bool largeMenu = false,
    bool useMainPadding = true,
    PageContentType pageContentType = PageContentType.flexible,
    Future<void> Function()? onRefresh,
  }) {
    return StyledAppPageView(
      child: child,
      padding: padding,
      scrollable: scrollable,
      controller: controller,
      bottomBar: bottomBar,
      menuOnRight: menuOnRight,
      largeMenu: largeMenu,
      useMainPadding: useMainPadding,
      pageContentType: pageContentType,
      hideTopbar: true,
      appBarStyle: AppBarStyle.none,
      onRefresh: onRefresh,
    );
  }

  @override
  ConsumerState<StyledAppPageView> createState() => _StyledAppPageViewState();
}

class _StyledAppPageViewState extends ConsumerState<StyledAppPageView> {
  late ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = widget.controller ?? ScrollController();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // final pageRoute = GoRouter.of(context)
    //     .routerDelegate
    //     .currentConfiguration
    //     .routes
    //     .last as LinksysRoute?;
    // final config = pageRoute?.config;
    return ValueListenableBuilder<bool>(
        valueListenable: showColumnOverlayNotifier,
        builder: (context, showColumnOverlay, _) {
          return Column(
            children: [
              if (!widget.hideTopbar)
                widget.topbar ??
                    const PreferredSize(
                        preferredSize: Size(0, 80), child: TopBar()),
              Expanded(
                  child: buildMainContent(
                      widget.useMainPadding, showColumnOverlay)),
            ],
          );
        });
  }

  Widget buildMainContent(bool useMainPadding, bool showColumnOverlay) {
    final mainContentPadding = ResponsiveLayout.pageHorizontalPadding(context);
    return Stack(
      children: [
        Padding(
          padding: EdgeInsets.only(
              bottom: widget.bottomBar != null ? kDefaultBottomHeight : 0.0),
          child: widget.tabs != null
              ? Container(
                  color: Theme.of(context).colorScheme.background,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.appBarStyle != AppBarStyle.none)
                        Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: mainContentPadding),
                          child:
                              _buildAppBar(context, ref) ?? SizedBox(height: 0),
                        ),
                      Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: mainContentPadding),
                        // The tabs are the page's, and carry its identifiers
                        // (constitution 11.4).
                        child: AppTabBar(
                          tabController: widget.tabController,
                          tabs: widget.tabs!,
                          identifier: 'page-tabs',
                          onTap: widget.onTabTap,
                        ),
                      ),
                      AppGap.medium(),
                      Expanded(
                        child: TabBarView(
                          controller: widget.tabController,
                          physics: NeverScrollableScrollPhysics(),
                          children: widget.tabContentViews!,
                        ),
                      ),
                    ],
                  ),
                )
              : AppPageView(
                  // appBar: _buildAppBar(context, ref),
                  padding: widget.padding,
                  onRefresh: widget.onRefresh,
                  scrollable: widget.scrollable,
                  scrollController: _scrollController,
                  bottomSheet: widget.bottomSheet,
                  bottomNavigationBar: widget.bottomNavigationBar,
                  background: Theme.of(context).colorScheme.background,
                  enableSafeArea: (
                    left: widget.enableSafeArea.left,
                    top: widget.enableSafeArea.top,
                    right: widget.enableSafeArea.right,
                    bottom: widget.enableSafeArea.bottom,
                  ),
                  useContentMainPadding: useMainPadding,
                  isOverlayVisible: showColumnOverlay,
                  child: (context, constraints) {
                    // The menu and the page content, side by side. On a
                    // scrolling page the content is fitted to [fitHeight],
                    // what is left of the window under the app bar.
                    Widget body({double? fitHeight}) {
                      final content =
                          widget.child?.call(context, constraints) ??
                              SizedBox.shrink();
                      final views = [
                        if (!ResponsiveLayout.isMobileLayout(context) &&
                            hasMenu()) ...[
                          SizedBox(
                            width: widget.largeMenu ? 4.col : 3.col,
                            child: AppCard(
                              child: _createMenuWidget(context),
                            ),
                          ),
                          const AppGap.gutter(),
                        ],
                        Expanded(
                            child: fitHeight == null
                                ? content
                                : FitOrGrow(height: fitHeight, child: content)),
                      ];
                      return SizedBox(
                        height: widget.pageContentType == PageContentType.fit
                            ? constraints.maxHeight
                            : null,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.start,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: widget.menuOnRight
                              ? views.reversed.toList()
                              : views,
                        ),
                      );
                    }

                    final appBar = widget.appBarStyle != AppBarStyle.none
                        ? _buildAppBar(context, ref) ?? SizedBox(height: 0)
                        : null;
                    // A scrolling page has no height limit, and an Expanded
                    // needs one. FillColumn gives the body at least the rest
                    // of the window instead, and the LayoutBuilder reads how
                    // much that is (#1864).
                    if (widget.scrollable ?? false) {
                      return FillColumn(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        fillIndex: appBar != null ? 1 : 0,
                        children: [
                          if (appBar != null) appBar,
                          LayoutBuilder(
                              builder: (_, slot) =>
                                  body(fitHeight: slot.minHeight)),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (appBar != null) appBar,
                        Expanded(child: body()),
                      ],
                    );
                  },
                ),
        ),
        _bottomWidget(context),
      ],
    );
  }

  bool isBackEnabled() => widget.backState == StyledBackState.enabled;

  bool hasMenu() => widget.menu != null || widget.menuWidget != null;

  LinksysAppBar? _buildAppBar(BuildContext context, WidgetRef ref) {
    final title = widget.title;
    switch (widget.appBarStyle) {
      case AppBarStyle.back:
        return LinksysAppBar.withBack(
          context: context,
          title: title == null
              ? null
              : Semantics(
                  label: 'page title',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        fit: FlexFit.loose,
                        child: AppText.titleLarge(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (widget.markLabel != null) ...[
                        const AppGap.small2(),
                        StatusLabel(label: widget.markLabel!),
                      ],
                    ],
                  ),
                ),
          toolbarHeight: widget.toolbarHeight,
          onBackTap: isBackEnabled()
              ? (widget.onBackTap ??
                  () {
                    // ref.read(navigationsProvider.notifier).pop();
                    context.pop();
                  })
              : null,
          showBack: widget.backState != StyledBackState.none,
          trailing: _buildActions(context),
        );
      case AppBarStyle.close:
        return LinksysAppBar.withClose(
          context: context,
          title: title == null
              ? null
              : Semantics(
                  label: 'page title',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText.titleLarge(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (widget.markLabel != null) ...[
                        const AppGap.small2(),
                        StatusLabel(label: widget.markLabel!),
                      ],
                    ],
                  ),
                ),
          toolbarHeight: widget.toolbarHeight,
          onBackTap: isBackEnabled()
              ? (widget.onBackTap ??
                  () {
                    // ref.read(navigationsProvider.notifier).pop();
                    context.pop();
                  })
              : null,
          showBack: widget.backState != StyledBackState.none,
          trailing: _buildActions(context),
        );
      case AppBarStyle.none:
        return null;
    }
  }

  List<Widget>? _buildActions(BuildContext context) {
    final actionWidgets =
        !hasMenu() || !ResponsiveLayout.isMobileLayout(context)
            ? widget.actions
            : [_createMenuAction(context), ...(widget.actions ?? [])];
    return actionWidgets?.expandIndexed<Widget>((index, element) sync* {
      if (index != actionWidgets.length - 1) {
        yield element;
        yield const AppGap.small2();
      } else {
        yield element;
      }
    }).toList();
  }

  Widget _bottomWidget(BuildContext context) {
    final bottomBar = widget.bottomBar;
    final onPositiveTap = bottomBar?.isPositiveEnabled == true
        ? () => bottomBar?.onPositiveTap.call()
        : null;
    Widget guardPositive(Widget button) =>
        bottomBar?.isWrite == true ? WriteGuard(child: button) : button;
    return widget.bottomBar != null
        ? Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              color: Theme.of(context).colorScheme.background,
              height: kDefaultBottomHeight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.only(top: 16.0),
                    child: Semantics(
                      identifier: 'page-bottom-bar',
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: ResponsiveLayout.pageHorizontalPadding(
                                context)),
                        child: Row(
                          children: [
                            if (ResponsiveLayout.isMobileLayout(context)) ...[
                              if (widget.bottomBar?.isNegitiveEnabled !=
                                  null) ...[
                                Expanded(
                                  child: AppOutlinedButton.fillWidth(
                                    widget.bottomBar?.negitiveLable ??
                                        loc(context).cancel,
                                    onTap:
                                        widget.bottomBar?.isNegitiveEnabled ==
                                                true
                                            ? () {
                                                widget.bottomBar?.onNegitiveTap
                                                    ?.call();
                                              }
                                            : null,
                                    color:
                                        Theme.of(context).colorScheme.outline,
                                    identifier:
                                        widget.bottomBar?.negativeIdentifier,
                                  ),
                                ),
                                const AppGap.medium(),
                              ],
                              Expanded(
                                child: guardPositive(AppFilledButton.fillWidth(
                                  widget.bottomBar?.positiveLabel ??
                                      loc(context).save,
                                  onTap: onPositiveTap,
                                  color:
                                      widget.bottomBar is InversePageBottomBar
                                          ? Theme.of(context).colorScheme.error
                                          : null,
                                  identifier:
                                      widget.bottomBar?.positiveIdentifier,
                                )),
                              ),
                            ],
                            if (!ResponsiveLayout.isMobileLayout(context)) ...[
                              if (widget.bottomBar?.isNegitiveEnabled !=
                                  null) ...[
                                AppOutlinedButton(
                                  widget.bottomBar?.negitiveLable ??
                                      loc(context).cancel,
                                  color: Theme.of(context).colorScheme.outline,
                                  identifier:
                                      widget.bottomBar?.negativeIdentifier,
                                  onTap: widget.bottomBar?.isNegitiveEnabled ==
                                          true
                                      ? () {
                                          widget.bottomBar?.onNegitiveTap
                                              ?.call();
                                        }
                                      : null,
                                ),
                                const AppGap.medium(),
                              ],
                              guardPositive(AppFilledButton(
                                widget.bottomBar?.positiveLabel ??
                                    loc(context).save,
                                identifier:
                                    widget.bottomBar?.positiveIdentifier,
                                onTap: onPositiveTap,
                                color: widget.bottomBar is InversePageBottomBar
                                    ? Theme.of(context).colorScheme.error
                                    : null,
                              )),
                            ],
                          ],
                        ),
                      ),
                    ),
                  )
                ],
              ),
            ),
          )
        : const Center();
  }

  Widget _createMenuAction(BuildContext context) {
    return AppIconButton.noPadding(
      icon: widget.menuIcon ?? LinksysIcons.moreHoriz,
      identifier: 'page-menu-open',
      onTap: () {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useRootNavigator: true,
          builder: (context) => Container(
              padding: const EdgeInsets.all(Spacing.large2),
              width: double.infinity,
              child: _createMenuWidget(context)),
        );
      },
    );
  }

  Widget _createMenuWidget(BuildContext context, [double? maxWidth]) {
    return Semantics(
      explicitChildNodes: true,
      identifier: 'page-menu',
      child: Container(
        constraints:
            maxWidth != null ? BoxConstraints(maxWidth: maxWidth) : null,
        child: widget.menuWidget ??
            Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(
                      left: 24.0, right: 24.0, top: 24.0, bottom: 0.0),
                  child: Semantics(
                      identifier: 'page-menu-title',
                      child: AppText.titleSmall(widget.menu?.title ?? '')),
                ),
                const AppGap.medium(),
                ...(widget.menu?.items ?? []).map(pageMenuItemTile)
              ],
            ),
      ),
    );
  }
}

/// One row of a page menu; a row that writes is blocked when writing is not
/// allowed. Shared by [StyledAppPageView] and StyledAppTabPageView.
Widget pageMenuItemTile(PageMenuItem e) {
  final tile = ListTile(
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(100))),
    leading: e.icon != null ? Icon(e.icon) : null,
    title: Semantics(
      // excludeSemantics: true,
      identifier: e.identifier,
      child: AppText.bodySmall(e.label),
    ),
    onTap: e.onTap,
  );
  return e.isWrite ? WriteGuard(child: tile) : tile;
}
