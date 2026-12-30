import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:privacy_gui/page/_shared/components/visible_tooltip.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/components/layout_blocks.dart';
import 'package:privacy_gui/page/_shared/components/usp_status_dot.dart';
import 'package:privacy_gui/util/network_utils.dart';
import 'package:ui_kit_library/ui_kit.dart';

// =============================================================================
// Card Header
// =============================================================================

/// Standard card header with icon and title.
class DetailCardHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget? trailing;

  const DetailCardHeader({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 20, color: colorScheme.primary),
        AppGap.sm(),
        Expanded(child: AppText.titleMedium(title)),
        if (trailing != null) trailing!,
      ],
    );
  }
}

// =============================================================================
// Status Badge
// =============================================================================

/// Pill-shaped status badge showing Online/Offline state.
class DetailStatusBadge extends StatelessWidget {
  final bool isActive;
  final String? activeLabel;
  final String? inactiveLabel;

  /// Stable E2E hook, mapped to `flt-semantics-identifier` on the web — same
  /// contract as `AppTag.identifier` in the kit.
  ///
  /// The badge's own text is the state, and it is translated in 26 locales, so
  /// a spec asserting liveness has nothing else to match on. With the hook the
  /// element is locatable and the state is read from the text inside it.
  ///
  /// Applied only when non-null: the wrapper introduces a semantics container,
  /// and call sites that do not ask for a hook keep the tree they had.
  final String? identifier;

  const DetailStatusBadge({
    super.key,
    required this.isActive,
    this.activeLabel,
    this.inactiveLabel,
    this.identifier,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final badge = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: isActive
            ? colorScheme.primaryContainer
            : colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppSpacing.md),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          UspStatusDot(isActive: isActive, size: 8),
          AppGap.xs(),
          AppText.labelMedium(
            isActive
                ? (activeLabel ?? loc(context).online)
                : (inactiveLabel ?? loc(context).offline),
            color: isActive
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );

    if (identifier == null) return badge;
    // `container: true` so the identifier owns a node of its own instead of
    // merging into whatever the call site wrapped the badge in.
    return Semantics(
      identifier: identifier,
      container: true,
      child: badge,
    );
  }
}

// =============================================================================
// Info Tiles
// =============================================================================

/// Info tile with icon, label, and value (vertical layout).
class DetailInfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const DetailInfoTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: colorScheme.onSurfaceVariant),
        AppGap.sm(),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText.labelSmall(label, color: colorScheme.onSurfaceVariant),
              AppText.bodyMedium(value),
            ],
          ),
        ),
      ],
    );
  }
}

/// Info tile with optional tap action and trailing widget.
class DetailNavigableTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Widget? trailing;
  final VoidCallback? onTap;

  const DetailNavigableTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: colorScheme.onSurfaceVariant),
        AppGap.sm(),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText.labelSmall(label, color: colorScheme.onSurfaceVariant),
              AppText.bodyMedium(value),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );

    if (onTap == null) return content;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.xs),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
        child: content,
      ),
    );
  }
}

/// Info tile with copyable value.
class DetailCopyableTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  /// Optional widget that replaces the default leading [Icon] (e.g. an
  /// [Ipv6ScopeBadge] carrying its own tooltip/semantics).
  final Widget? leading;

  const DetailCopyableTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        leading ?? Icon(icon, size: 16, color: colorScheme.onSurfaceVariant),
        AppGap.sm(),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText.labelSmall(label, color: colorScheme.onSurfaceVariant),
              DetailCopyableText(text: value),
            ],
          ),
        ),
      ],
    );
  }
}

/// Compact info tile with background (for grouped display).
class DetailCompactInfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const DetailCompactInfoTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppSpacing.sm),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: colorScheme.onSurfaceVariant),
          AppGap.sm(),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText.labelSmall(label, color: colorScheme.onSurfaceVariant),
                AppText.bodyMedium(value),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Copyable Text
// =============================================================================

/// Text that can be tapped to copy to clipboard.
/// A detail page's title name with an edit pen right after it (#1691), as
/// [DetailCopyableText] puts its copy icon after the value. The pen is a UI Kit
/// [AppIconButton], so its touch target meets the 44×44 floor while the glyph
/// stays small. Without [onEdit] the name is shown alone.
class DetailEditableName extends StatelessWidget {
  final String name;

  /// What a screen reader announces for the pen.
  final String editLabel;

  /// The pen's E2E hook.
  final String identifier;

  final VoidCallback? onEdit;

  const DetailEditableName({
    super.key,
    required this.name,
    required this.editLabel,
    required this.identifier,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final title = AppText.titleLarge(name);
    if (onEdit == null) return title;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: title),
        // Named under the pointer too: an icon alone does not say what it
        // renames (2026-12-30).
        withVisibleTooltip(
          editLabel,
          AppIconButton.small(
            icon: AppIcon.font(Icons.edit, size: 16),
            styleVariant: ButtonStyleVariant.text,
            semanticLabel: editLabel,
            tooltip: editLabel,
            identifier: identifier,
            onTap: onEdit,
          ),
        ),
      ],
    );
  }
}

class DetailCopyableText extends StatelessWidget {
  final String text;

  const DetailCopyableText({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        Clipboard.setData(ClipboardData(text: text));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(loc(context).copiedValue(text)),
            duration: const Duration(seconds: 1),
          ),
        );
      },
      borderRadius: BorderRadius.circular(AppSpacing.xxs),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: AppText.bodyMedium(text)),
          AppGap.xs(),
          Icon(
            Icons.copy,
            size: 14,
            color: Theme.of(context).colorScheme.primary,
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Speed Card
// =============================================================================

/// Card displaying speed value with auto-formatted unit.
class DetailSpeedCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final int speedKbps; // TR-181 rates are in kbps
  final Color color;

  const DetailSpeedCard({
    super.key,
    required this.icon,
    required this.label,
    required this.speedKbps,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final (:value, :unit) = NetworkUtils.formatSpeedWithUnit(speedKbps);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppSpacing.sm),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              AppGap.xs(),
              // The label takes the space the icon leaves instead of its
              // natural width. The node-detail page lays two of these cards
              // side by side in half-width Expandeds, where a long translation
              // (`fr` needed 192dp for `download` in a 172dp row) overflowed
              // (#1302); the value below carries the number, so shortening the
              // caption loses nothing, and one line keeps sibling cards the
              // same height. The device-detail page stacks its two cards full
              // width instead (#1686), so its longer "last rate" captions fit;
              // see `usp_device_detail_speed_card_overflow_test.dart`.
              Expanded(
                child: AppText.labelSmall(
                  label,
                  color: color,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          AppGap.xs(),
          AppText.titleLarge(value),
          AppText.labelSmall(
            unit,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Info Block — Groups multiple info tiles with Block pattern
// =============================================================================

/// Block wrapper for grouping related info tiles.
///
/// Use this to wrap multiple [DetailInfoTile], [DetailCopyableTile], etc.
/// within an [AppCard] to create visual separation between info groups.
class DetailInfoBlock extends StatelessWidget {
  final List<Widget> children;

  const DetailInfoBlock({
    super.key,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBlock(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1) AppGap.md(),
          ],
        ],
      ),
    );
  }
}

// =============================================================================
// Empty State Block
// =============================================================================

/// A visual empty state block with icon and message.
///
/// Use for empty lists (devices, nodes, etc.) to provide clear feedback.
class DetailEmptyBlock extends StatelessWidget {
  final IconData icon;
  final String message;
  final String? subtitle;

  const DetailEmptyBlock({
    super.key,
    this.icon = Icons.devices_other,
    required this.message,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBlock(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 100,
              color: colorScheme.onSurfaceVariant,
            ),
            AppGap.lg(),
            AppText.bodyMedium(
              message,
              color: colorScheme.onSurfaceVariant,
            ),
            if (subtitle != null) ...[
              AppGap.xs(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: AppText.bodySmall(
                  subtitle!,
                  color: colorScheme.onSurfaceVariant,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Grid Layout Helpers
// =============================================================================

/// A row of two equal-width cards with height alignment.
class DetailGridRow extends StatelessWidget {
  final Widget left;
  final Widget right;

  const DetailGridRow({
    super.key,
    required this.left,
    required this.right,
  });

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          AppGap.gutter(),
          Expanded(child: right),
        ],
      ),
    );
  }
}
