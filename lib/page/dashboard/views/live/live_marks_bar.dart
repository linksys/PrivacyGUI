import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/components/device_category_ui.dart';
import 'package:privacy_gui/page/dashboard/models/live_marks.dart';
import 'package:privacy_gui/page/dashboard/providers/live_tags_provider.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/topology/helpers/topology_subtitle.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// What a chip says for a derived mark (#2153). The band names and MLO are the
/// same in every language.
String liveMarkLabel(BuildContext context, LiveMark mark) =>
    switch (mark.kind) {
      LiveMarkKind.attention => loc(context).topologyNeedsAttention,
      LiveMarkKind.offlineDevices => loc(context).offline,
      LiveMarkKind.weakSignal => loc(context).weakSignal,
      LiveMarkKind.wired => loc(context).wired,
      LiveMarkKind.band24 => '2.4 GHz',
      LiveMarkKind.band5 => '5 GHz',
      LiveMarkKind.band6 => '6 GHz',
      LiveMarkKind.mlo => 'MLO',
      LiveMarkKind.deviceType => mark.category!.resolveLabel(context),
    };

/// One chip: the mark it turns on, and what it says.
typedef _Chip = ({String id, String label});

/// The top of Live's panel under its header (#2153): a search, and the marks
/// the user can put on the map — the ones derived from the network, then the
/// user's own tags, each with how many items it marks.
///
/// One mark at a time: typing turns a chip off, and a chip clears the search.
/// The map's owner turns [query] and the stored mark into a highlight.
class LiveMarksBar extends ConsumerStatefulWidget {
  const LiveMarksBar({
    super.key,
    required this.query,
    required this.topology,
    required this.onSubmitted,
    this.autofocus = false,
  });

  /// The search, shared with the map's owner.
  final ValueNotifier<String> query;

  /// The graph the map draws now. See `LiveDashboardPane.topology`.
  final GraphData? Function() topology;

  /// Enter in the search: the owner picks the first of what matches.
  final VoidCallback onSubmitted;

  /// Focuses the search as it appears: the map's search button opens the
  /// drawer for it.
  final bool autofocus;

  @override
  ConsumerState<LiveMarksBar> createState() => _LiveMarksBarState();
}

class _LiveMarksBarState extends ConsumerState<LiveMarksBar> {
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

  /// A chip clears the search from outside the field.
  void _followQuery() {
    if (_text.text != widget.query.value) _text.text = widget.query.value;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final topology = widget.topology();
    final network = ref.watch(devicesDataProvider).valueOrNull?.meshNetwork;
    final tags =
        ref.watch(liveTagsProvider).valueOrNull ?? const LiveTagsState();
    final derived = topology == null || network == null
        ? const <LiveMark>[]
        : liveDerivedMarks(topology: topology, network: network);
    final chips = <_Chip>[
      for (final mark in derived)
        (
          id: mark.id,
          label: '${liveMarkLabel(context, mark)} (${mark.itemIds.length})',
        ),
      for (final tag in tags.tags)
        (
          id: tag.id,
          label: '${tag.name} '
              '(${topology == null ? 0 : liveItemsForMacs(topology, tags.devicesOf(tag.id)).length})',
        ),
    ];
    final active = chips.indexWhere((chip) => chip.id == tags.activeMark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _text,
          identifier: 'dashboard-live-search',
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
        AppGap.sm(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: chips.isEmpty
                  ? const SizedBox.shrink()
                  : AppChipGroup(
                      chips: [
                        for (final chip in chips)
                          ChipItem(
                            label: chip.label,
                            identifier: 'dashboard-live-mark-${chip.id}',
                          ),
                      ],
                      selectedIndices: active < 0 ? const {} : {active},
                      selectionMode: ChipSelectionMode.single,
                      wrap: true,
                      size: ChipSize.compact,
                      // A single-selection group reports a tap on the chip
                      // that is on as that chip again, which turns it off.
                      onSelectionChanged: (selected) {
                        if (selected.isEmpty) return;
                        final id = chips[selected.first].id;
                        widget.query.value = '';
                        ref
                            .read(liveTagsProvider.notifier)
                            .setActiveMark(id == tags.activeMark ? null : id);
                      },
                    ),
            ),
            AppIconButton(
              icon: const Icon(Icons.sell_outlined, size: 20),
              identifier: 'dashboard-live-tags',
              tooltip: loc(context).liveTagsManage,
              styleVariant: ButtonStyleVariant.text,
              size: AppButtonSize.small,
              onTap: () => showLiveTagsDialog(context),
            ),
          ],
        ),
      ],
    );
  }
}

/// What a search several items match lists in the panel (#2153), in the
/// map's own order. Tapping one picks it.
class LiveSearchResults extends StatelessWidget {
  const LiveSearchResults({
    super.key,
    required this.results,
    required this.onPick,
    required this.scrolls,
  });

  final List<GraphNode> results;
  final ValueChanged<String> onPick;
  final bool scrolls;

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
        return AppListTile(
          identifier: 'dashboard-live-result-$index',
          title: AppText.bodyMedium(node.name),
          subtitle: subtitle.isEmpty ? null : AppText.bodySmall(subtitle),
          onTap: () => onPick(node.id),
        );
      },
    );
  }
}

/// The tags a device carries, in its Live panel (#2153): every tag the user
/// has, and the ones this device carries selected. Tapping one gives it or
/// takes it off.
class LiveDeviceTags extends ConsumerWidget {
  const LiveDeviceTags({super.key, required this.mac});

  final String mac;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tags =
        ref.watch(liveTagsProvider).valueOrNull ?? const LiveTagsState();
    final carried = tags.tagsOf(mac);
    final notifier = ref.read(liveTagsProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: AppText.titleSmall(loc(context).liveTags)),
            AppIconButton(
              icon: const Icon(Icons.sell_outlined, size: 20),
              identifier: 'dashboard-live-device-tags-manage',
              tooltip: loc(context).liveTagsManage,
              styleVariant: ButtonStyleVariant.text,
              size: AppButtonSize.small,
              onTap: () => showLiveTagsDialog(context),
            ),
          ],
        ),
        if (tags.tags.isNotEmpty) ...[
          AppGap.sm(),
          AppChipGroup(
            chips: [
              for (final tag in tags.tags)
                ChipItem(
                  label: tag.name,
                  identifier: 'dashboard-live-device-tag-${tag.id}',
                ),
            ],
            selectedIndices: {
              for (var i = 0; i < tags.tags.length; i++)
                if (carried.contains(tags.tags[i].id)) i,
            },
            selectionMode: ChipSelectionMode.multiple,
            wrap: true,
            size: ChipSize.compact,
            onSelectionChanged: (selected) {
              for (var i = 0; i < tags.tags.length; i++) {
                final id = tags.tags[i].id;
                final on = selected.contains(i);
                if (on && !carried.contains(id)) notifier.assign(id, mac);
                if (!on && carried.contains(id)) notifier.unassign(id, mac);
              }
            },
          ),
        ],
      ],
    );
  }
}

/// Makes, renames and deletes the user's tags (#2153).
Future<void> showLiveTagsDialog(BuildContext context) => showAppDialog<void>(
      context: context,
      builder: (_) => const _LiveTagsDialog(),
    );

class _LiveTagsDialog extends ConsumerStatefulWidget {
  const _LiveTagsDialog();

  @override
  ConsumerState<_LiveTagsDialog> createState() => _LiveTagsDialogState();
}

class _LiveTagsDialogState extends ConsumerState<_LiveTagsDialog> {
  final _newTag = TextEditingController();

  @override
  void dispose() {
    _newTag.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final made = await ref.read(liveTagsProvider.notifier).create(_newTag.text);
    if (made != null) _newTag.clear();
  }

  @override
  Widget build(BuildContext context) {
    final tags =
        ref.watch(liveTagsProvider).valueOrNull ?? const LiveTagsState();
    return AppDialog(
      titleText: loc(context).liveTagsManage,
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final tag in tags.tags) ...[
            // Keyed by the tag, so a delete above does not hand this row the
            // next tag's field.
            _LiveTagRow(key: ValueKey(tag.id), tag: tag),
            AppGap.sm(),
          ],
          Row(
            children: [
              Expanded(
                child: AppTextField(
                  controller: _newTag,
                  identifier: 'dashboard-live-tag-new',
                  hintText: loc(context).liveTagNew,
                  onSubmitted: (_) => _add(),
                ),
              ),
              AppGap.sm(),
              AppButton.text(
                identifier: 'dashboard-live-tag-add',
                label: loc(context).add,
                onTap: _add,
              ),
            ],
          ),
        ],
      ),
      actions: [
        AppButton.text(
          identifier: 'dashboard-live-tags-done',
          label: loc(context).done,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// One tag in the dialog: its name, renamed on Enter, and its delete.
class _LiveTagRow extends ConsumerStatefulWidget {
  const _LiveTagRow({super.key, required this.tag});

  final LiveTag tag;

  @override
  ConsumerState<_LiveTagRow> createState() => _LiveTagRowState();
}

class _LiveTagRowState extends ConsumerState<_LiveTagRow> {
  late final _name = TextEditingController(text: widget.tag.name);

  @override
  void didUpdateWidget(_LiveTagRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tag.name != widget.tag.name) _name.text = widget.tag.name;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(liveTagsProvider.notifier);
    final id = widget.tag.id;
    return Row(
      children: [
        Expanded(
          child: AppTextField(
            controller: _name,
            identifier: 'dashboard-live-tag-name-$id',
            onSubmitted: (name) async {
              // A refused name goes back to the tag's own.
              if (!await notifier.rename(id, name)) {
                _name.text = widget.tag.name;
              }
            },
          ),
        ),
        AppIconButton(
          icon: const Icon(Icons.delete_outline, size: 20),
          identifier: 'dashboard-live-tag-delete-$id',
          tooltip: loc(context).delete,
          styleVariant: ButtonStyleVariant.text,
          size: AppButtonSize.small,
          onTap: () => notifier.delete(id),
        ),
      ],
    );
  }
}
