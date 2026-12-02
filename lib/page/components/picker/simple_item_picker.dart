import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/components/styled/styled_page_view.dart';
import 'package:privacy_gui/page/components/views/arguments_view.dart';
import 'package:privacygui_widgets/widgets/_widgets.dart';
import 'package:privacygui_widgets/widgets/page/layout/basic_layout.dart';

class Item {
  final String title;
  final String description;
  final String id;

  const Item({
    required this.title,
    this.description = '',
    required this.id,
  });

  /// The key of the item's identifier (constitution 11.3): [id] in lower
  /// case, with each run of characters that are not letters or digits made a
  /// hyphen, such as `static-ip`. It never comes from [title], which is
  /// translated.
  String get identifierKey => id
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  Item copyWith({
    String? title,
    String? description,
    String? id,
  }) {
    return Item(
      title: title ?? this.title,
      description: description ?? this.description,
      id: id ?? this.id,
    );
  }
}

class SimpleItemPickerView extends ArgumentsConsumerStatefulView {
  /// The picker's identifier, from its caller: each item is
  /// `{identifier}-item-{key}`, its key from [Item.identifierKey]
  /// (constitution 11.3).
  final String? identifier;

  const SimpleItemPickerView({super.key, super.args, this.identifier});

  @override
  ConsumerState<SimpleItemPickerView> createState() =>
      _SimpleItemPickerViewState();
}

class _SimpleItemPickerViewState extends ConsumerState<SimpleItemPickerView> {
  late final List<Item> _items;
  late final List<String> _disabled;
  String _selected = '';

  @override
  void initState() {
    _items = widget.args['items'] ?? [];
    _disabled = widget.args['disabled'] ?? [];
    _selected = widget.args['selected'] ?? '';
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return StyledAppPageView(
      title: loc(context).connectionType,
      child: (context, constraints) => AppBasicLayout(
        content: Column(
          children: [
            const AppGap.large2(),
            ..._items.map((item) {
              final identifier = widget.identifier;
              // A raw InkWell, so the identifier is on a node of its own
              // (constitution 11.1.2).
              return Semantics(
                container: true,
                identifier: identifier == null
                    ? null
                    : '$identifier-item-${item.identifierKey}',
                child: InkWell(
                  onTap: _disabled.contains(item.id)
                      ? null
                      : () {
                          setState(() {
                            _selected = item.id;
                          });
                          context.pop(_selected);
                        },
                  child: AppPanelWithValueCheck(
                    title: item.title,
                    description: item.description,
                    valueText: ' ',
                    isChecked: item.id == _selected,
                  ),
                ),
              );
            }).toList(),
          ],
        ),
      ),
    );
  }
}
