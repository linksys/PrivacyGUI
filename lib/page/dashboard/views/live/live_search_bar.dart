import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_provider.dart';
import 'package:privacy_gui/page/devices/views/components/usp_device_filter_panel.dart';
import 'package:privacy_gui/page/topology/helpers/node_identifier.dart';
import 'package:privacy_gui/page/topology/helpers/topology_subtitle.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// Live's search (#2153): a field, and a button that opens the device list's
/// filter, which marks on the map the devices it keeps. On the map, at every
/// width ([LiveMapSearch]).
///
/// One button, so a narrow map's top holds a field and an icon whatever the
/// language; the filter opens in a popup with the room it needs. The map's
/// owner turns [query] and the filter into a highlight; a search wins while it
/// has text.
class LiveSearchBar extends StatefulWidget {
  const LiveSearchBar({
    super.key,
    required this.query,
    required this.onSubmitted,
  });

  /// The search, shared with the map's owner.
  final ValueNotifier<String> query;

  /// Enter in the search: the owner picks the first of what matches.
  final VoidCallback onSubmitted;

  @override
  State<LiveSearchBar> createState() => _LiveSearchBarState();
}

class _LiveSearchBarState extends State<LiveSearchBar> {
  late final _text = TextEditingController(text: widget.query.value);

  @override
  void initState() {
    super.initState();
    widget.query.addListener(_followQuery);
  }

  @override
  void dispose() {
    widget.query.removeListener(_followQuery);
    _text.dispose();
    super.dispose();
  }

  /// The clear button empties the search from outside the field.
  void _followQuery() {
    if (_text.text != widget.query.value) _text.text = widget.query.value;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: AppTextField(
            controller: _text,
            identifier: 'dashboard-live-search',
            // Filled: on the map, which would show through an outline alone.
            fillColor: Theme.of(context).colorScheme.surface,
            hintText: loc(context).searchByNameMacIp,
            textInputAction: TextInputAction.search,
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: _text.text.isEmpty
                ? null
                : AppIconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    identifier: 'dashboard-live-search-clear',
                    tooltip: loc(context).clear,
                    styleVariant: ButtonStyleVariant.text,
                    size: AppButtonSize.small,
                    onTap: () => widget.query.value = '',
                  ),
            onChanged: (value) => widget.query.value = value,
            onSubmitted: (_) => widget.onSubmitted(),
          ),
        ),
        AppGap.sm(),
        const LiveFilterButton(),
      ],
    );
  }
}

/// Opens the device list's filter in a popup (#2153), status included, on the
/// filter state the device list keeps. Says how many dimensions are set.
class LiveFilterButton extends ConsumerStatefulWidget {
  const LiveFilterButton({super.key});

  /// The popup's width where the screen has room for it.
  static const popupWidth = 360.0;

  @override
  ConsumerState<LiveFilterButton> createState() => _LiveFilterButtonState();
}

class _LiveFilterButtonState extends ConsumerState<LiveFilterButton> {
  final _popup = AppPopupController();

  void _toggle() => _popup.isOpen ? _popup.close() : _popup.open();

  @override
  Widget build(BuildContext context) {
    final count = ref.watch(
      deviceFilterConfigProvider.select((filter) => filter.activeCount),
    );
    return AppPopupButton(
      controller: _popup,
      maxWidth: LiveFilterButton.popupWidth,
      maxHeight: 520,
      button: Stack(
        clipBehavior: Clip.none,
        children: [
          AppIconButton(
            icon: const Icon(Icons.filter_list),
            identifier: 'dashboard-live-filter',
            tooltip: loc(context).filters,
            styleVariant: ButtonStyleVariant.text,
            onTap: _toggle,
          ),
          if (count > 0)
            PositionedDirectional(
              top: -4,
              end: -4,
              child: IgnorePointer(
                child: AppBadge(
                  key: const ValueKey('dashboard-live-filter-count'),
                  label: '$count',
                ),
              ),
            ),
        ],
      ),
      builder: (_) => const LiveFilterPopup(),
    );
  }
}

/// What the filter button opens: the device list's filter, status included.
class LiveFilterPopup extends StatelessWidget {
  const LiveFilterPopup({super.key});

  @override
  Widget build(BuildContext context) {
    return const SingleChildScrollView(
      padding: EdgeInsets.all(AppSpacing.md),
      child: UspDeviceFilterContent(showStatus: true),
    );
  }
}

/// What a search several items match lists under the search, on the map
/// (#2153), in the map's own order: as tall as its rows, and scrolled within
/// the height its host leaves it. Tapping one picks it; pointing at one, or
/// tabbing to it, makes it the one mark on the map while it lasts (#2145).
class LiveSearchResults extends StatelessWidget {
  const LiveSearchResults({
    super.key,
    required this.results,
    required this.onPick,
    this.onHover,
  });

  final List<GraphNode> results;
  final ValueChanged<String> onPick;

  /// The row pointed at or focused (its item's id), or none any more (null).
  final ValueChanged<String?>? onHover;

  @override
  Widget build(BuildContext context) {
    return AppSurface(
      variant: SurfaceVariant.elevated,
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.all(AppSpacing.sm),
        itemCount: results.length,
        separatorBuilder: (_, __) => AppGap.sm(),
        itemBuilder: (context, index) {
          final node = results[index];
          final subtitle = TopologySubtitle.build(context, node);
          // The tile takes only a tap, so the row says where the pointer and
          // the keyboard are from around it. Focus asks for no focus of its
          // own: it hears the tile's.
          return Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (focused) => onHover?.call(focused ? node.id : null),
            child: MouseRegion(
              onEnter: (_) => onHover?.call(node.id),
              onExit: (_) => onHover?.call(null),
              child: AppListTile(
                // The row's key is its item's, not its place in the list
                // (constitution Article XVI §16.3).
                identifier:
                    'dashboard-live-result-${topologyNodeIdentifierKey(node.identifier, node.id)}',
                title: AppText.bodyMedium(node.name),
                subtitle: subtitle.isEmpty ? null : AppText.bodySmall(subtitle),
                onTap: () => onPick(node.id),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Live's search on the map (#2153), at every width (Austin, 2026-12-23): the
/// bar at the map's top start, and under it the results while a search lists
/// several. Nothing opens it, and what marks the map is in sight on it. At the
/// map's far end, level with the bar, [atEnd].
///
/// Takes the room it is given, which the map takes the pointer in everywhere
/// around the bar, the results and [atEnd]. The bar keeps its height however
/// little room is left; the results scroll within what is left under it.
class LiveMapSearch extends StatelessWidget {
  const LiveMapSearch({
    super.key,
    required this.query,
    required this.onSubmitted,
    required this.results,
    required this.onPick,
    this.onHover,
    this.menu,
    this.title,
    this.atEnd,
  });

  /// The bar's widest, and the results': wide enough for a field that shows
  /// what is typed, narrow enough to leave a desktop's map in sight beside it.
  static const maxWidth = 360.0;

  /// The search, shared with the map's owner.
  final ValueNotifier<String> query;

  /// Enter in the search: the owner picks the first of what matches.
  final VoidCallback onSubmitted;

  /// What to list under the bar: none while a search lists nothing, or while
  /// what it listed was picked.
  final List<GraphNode> results;

  final ValueChanged<String> onPick;

  /// See [LiveSearchResults.onHover].
  final ValueChanged<String?>? onHover;

  /// What leads the row, before the title: the drawer's button (#2202), the
  /// shell's top bar being gone. At its own width.
  final Widget? menu;

  /// The product's title, between [menu] and the bar (#2202): drawn where it
  /// leaves the bar [minBarBesideTitle], and left out where it does not — a
  /// phone's map, or a tablet's beside its panel. The drawer's own top has it.
  final String? title;

  /// The least the bar keeps beside the title: a field that shows some of
  /// its hint, and the filter's button.
  static const minBarBesideTitle = 240.0;

  /// What [menu] and [atEnd] are taken to need, to decide on the title: an
  /// icon button's tap target. The layout itself measures them.
  static const _buttonRoom = kMinInteractiveDimension;

  /// The map's own button at its far end, level with the bar: the cards,
  /// below a desktop. The bar leaves it room.
  final Widget? atEnd;

  /// Whether [title] leaves the bar [minBarBesideTitle] in [width], measured
  /// in the style it is drawn in.
  bool _titleFits(BuildContext context, String title, double width) {
    const gap = AppSpacing.sm;
    final painter = TextPainter(
      text:
          TextSpan(text: title, style: Theme.of(context).textTheme.titleLarge),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final titleWidth = painter.width;
    painter.dispose();
    final room = width -
        (menu == null ? 0 : _buttonRoom + gap) -
        (atEnd == null ? 0 : _buttonRoom + gap) -
        titleWidth -
        gap;
    return room >= minBarBesideTitle;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final title = this.title;
        final showTitle =
            title != null && _titleFits(context, title, constraints.maxWidth);
        return _layout(context, showTitle ? title : null);
      },
    );
  }

  Widget _layout(BuildContext context, String? title) {
    return CustomMultiChildLayout(
      delegate: _MapSearchLayout(
        gap: AppSpacing.sm,
        maxBarWidth: maxWidth,
        textDirection: Directionality.of(context),
      ),
      children: [
        if (menu case final menu?)
          LayoutId(id: _MapSearchSlot.menu, child: menu),
        if (title != null)
          LayoutId(
            id: _MapSearchSlot.title,
            child: Semantics(
              header: true,
              child: AppText.titleLarge(title, maxLines: 1),
            ),
          ),
        LayoutId(
          id: _MapSearchSlot.bar,
          child: LiveSearchBar(query: query, onSubmitted: onSubmitted),
        ),
        if (atEnd case final atEnd?)
          LayoutId(id: _MapSearchSlot.end, child: atEnd),
        if (results.isNotEmpty)
          LayoutId(
            id: _MapSearchSlot.results,
            child: LiveSearchResults(
              results: results,
              onPick: onPick,
              onHover: onHover,
            ),
          ),
      ],
    );
  }
}

/// [LiveMapSearch]'s children, as [_MapSearchLayout] places them.
enum _MapSearchSlot { menu, title, bar, end, results }

/// The menu and the title at the start, at their own widths; the bar after
/// them, at its own height whatever the room, and as wide as [maxBarWidth] or
/// what they and the end's button leave; the button at the end; the menu, the
/// title and the button level with the bar; the results under the bar in what
/// room is left. A phone's sheet raised high leaves less than the bar, and
/// covers it.
class _MapSearchLayout extends MultiChildLayoutDelegate {
  _MapSearchLayout({
    required this.gap,
    required this.maxBarWidth,
    required this.textDirection,
  });

  final double gap;
  final double maxBarWidth;
  final TextDirection textDirection;

  @override
  void performLayout(Size size) {
    final ltr = textDirection == TextDirection.ltr;
    final endSize = hasChild(_MapSearchSlot.end)
        ? layoutChild(_MapSearchSlot.end, BoxConstraints.loose(size))
        : null;
    // What leads, start to end, each at its own width.
    final leads = <(_MapSearchSlot, Size)>[
      for (final slot in [_MapSearchSlot.menu, _MapSearchSlot.title])
        if (hasChild(slot))
          (slot, layoutChild(slot, BoxConstraints.loose(size))),
    ];
    final leadRoom =
        leads.fold(0.0, (room, lead) => room + lead.$2.width + gap);
    final room =
        size.width - leadRoom - (endSize == null ? 0 : endSize.width + gap);
    final barWidth = math.min(maxBarWidth, math.max(0.0, room));
    final barSize = layoutChild(
        _MapSearchSlot.bar, BoxConstraints.tightFor(width: barWidth));
    final barX = ltr ? leadRoom : size.width - leadRoom - barWidth;
    positionChild(_MapSearchSlot.bar, Offset(barX, 0));
    var x = 0.0;
    for (final (slot, leadSize) in leads) {
      positionChild(
        slot,
        Offset(ltr ? x : size.width - x - leadSize.width,
            math.max(0.0, (barSize.height - leadSize.height) / 2)),
      );
      x += leadSize.width + gap;
    }
    if (endSize != null) {
      positionChild(
        _MapSearchSlot.end,
        Offset(ltr ? size.width - endSize.width : 0,
            math.max(0.0, (barSize.height - endSize.height) / 2)),
      );
    }
    if (hasChild(_MapSearchSlot.results)) {
      final top = barSize.height + gap;
      layoutChild(
        _MapSearchSlot.results,
        BoxConstraints(
          minWidth: barWidth,
          maxWidth: barWidth,
          maxHeight: math.max(0.0, size.height - top),
        ),
      );
      positionChild(_MapSearchSlot.results, Offset(barX, top));
    }
  }

  @override
  bool shouldRelayout(_MapSearchLayout oldDelegate) =>
      gap != oldDelegate.gap ||
      maxBarWidth != oldDelegate.maxBarWidth ||
      textDirection != oldDelegate.textDirection;
}
