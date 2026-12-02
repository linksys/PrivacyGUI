import 'package:flutter/material.dart';

class StatefulPopupMenuItem<T> extends PopupMenuEntry<T> {
  const StatefulPopupMenuItem({
    Key? key,
    this.enabled = true,
    this.height = kMinInteractiveDimension,
    required this.child,
    this.onTap,
    this.padding,
    this.expandChild = false,
    this.identifier,
  }) : super(key: key);

  /// Whether the user can interact with this item.
  final bool enabled;

  /// The height of the menu item.
  ///
  /// Defaults to [kMinInteractiveDimension] pixels.
  @override
  final double height;

  final VoidCallback? onTap;
  final EdgeInsets? padding;
  final bool expandChild;

  /// The item's identifier (constitution 11.2), from its caller. It is on the
  /// item whether or not the item is enabled (constitution 11.3).
  final String? identifier;

  /// The widget below this widget in the tree.
  final Widget child;

  @override
  State<StatefulPopupMenuItem<T>> createState() =>
      _StatefulPopupMenuItemState<T>();

  @override
  bool represents(T? value) =>
      false; // Crucial: Doesn't represent a value, so it won't trigger onSelected
}

class _StatefulPopupMenuItemState<T> extends State<StatefulPopupMenuItem<T>> {
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    final EdgeInsetsGeometry padding = widget.padding ??
        (theme.useMaterial3
            ? const EdgeInsets.symmetric(horizontal: 12.0)
            : const EdgeInsets.symmetric(horizontal: 16.0));

    final Widget itemContent = widget.expandChild
        ? widget.child
        : Align(
            alignment: AlignmentDirectional.centerStart, child: widget.child);

    // This is the core layout that mimics PopupMenuItem.
    Widget item = ConstrainedBox(
      constraints: BoxConstraints(minHeight: widget.height),
      child: Padding(
        key: const Key('menu item padding'),
        padding: padding,
        child: itemContent,
      ),
    );

    // Only an enabled item gets the InkWell, for the ripple effect without
    // closing the menu.
    if (widget.enabled) {
      item = InkWell(
        onTap: widget.onTap,
        canRequestFocus: false, // Prevents the item from being focused.
        child: item,
      );
    }

    // A raw InkWell, so the identifier is on a node of its own (constitution
    // 11.1.2).
    return Semantics(
      container: true,
      identifier: widget.identifier,
      child: item,
    );
  }
}
