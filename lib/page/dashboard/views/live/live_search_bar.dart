import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_provider.dart';
import 'package:privacy_gui/page/devices/views/components/usp_device_filter_panel.dart';
import 'package:privacy_gui/page/topology/helpers/topology_subtitle.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The top of Live's panel under its header (#2153): a search, and a button
/// that opens the device list's filter, which marks on the map the devices it
/// keeps.
///
/// One button, so the panel's narrow top holds a field and an icon whatever
/// the language; the filter opens in a popup with the room it needs. The map's
/// owner turns [query] and the filter into a highlight; a search wins while it
/// has text.
class LiveSearchBar extends StatefulWidget {
  const LiveSearchBar({
    super.key,
    required this.query,
    required this.onSubmitted,
    this.autofocus = false,
    this.focusNode,
  });

  /// The search, shared with the map's owner.
  final ValueNotifier<String> query;

  /// Enter in the search: the owner picks the first of what matches.
  final VoidCallback onSubmitted;

  /// Focuses the search as it appears: the map's search button opens the
  /// drawer for it.
  final bool autofocus;

  /// The field's focus, for a host that keeps the search on screen and
  /// focuses it later: the phone's sheet, which is always there.
  final FocusNode? focusNode;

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
            focusNode: widget.focusNode,
            hintText: loc(context).searchByNameMacIp,
            autofocus: widget.autofocus,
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

/// What a search several items match lists in the panel (#2153), in the
/// map's own order. Tapping one picks it; pointing at one, or tabbing to it,
/// makes it the one mark on the map while it lasts (#2145).
class LiveSearchResults extends StatelessWidget {
  const LiveSearchResults({
    super.key,
    required this.results,
    required this.onPick,
    required this.scrolls,
    this.onHover,
  });

  final List<GraphNode> results;
  final ValueChanged<String> onPick;
  final bool scrolls;

  /// The row pointed at or focused (its item's id), or none any more (null).
  final ValueChanged<String?>? onHover;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      shrinkWrap: !scrolls,
      physics: scrolls ? null : const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.lg),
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
              identifier: 'dashboard-live-result-$index',
              title: AppText.bodyMedium(node.name),
              subtitle: subtitle.isEmpty ? null : AppText.bodySmall(subtitle),
              onTap: () => onPick(node.id),
            ),
          ),
        );
      },
    );
  }
}
