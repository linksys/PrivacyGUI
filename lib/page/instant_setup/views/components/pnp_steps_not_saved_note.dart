import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/_shared/components/layout_blocks.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_providers.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_setting_step_pages.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// On Your Network: the steps whose own write failed at the save, which setup
/// carried on without (#1901), each with its page's note. Nothing when every
/// step was saved.
class PnpStepsNotSavedNote extends ConsumerWidget {
  const PnpStepsNotSavedNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = ref.watch(pnpProvider.select((s) => s.stepsNotSaved));
    final notes = [
      for (final id in ids)
        if (pnpSettingStepPage(id).notSavedNote case final note?) note(context),
    ];
    if (notes.isEmpty) return const SizedBox.shrink();
    final color = Theme.of(context).colorScheme.error;
    return LayoutBlock(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, note) in notes.indexed) ...[
            if (i > 0) AppGap.sm(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon.font(Icons.info_outline, color: color, size: 20),
                AppGap.sm(),
                Expanded(child: AppText.bodySmall(note, color: color)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
