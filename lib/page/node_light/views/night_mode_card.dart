import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/shortcuts/snack_bar.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/components/detail_widgets.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/night_mode_provider.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';
import 'package:privacy_gui/page/node_light/views/night_mode_dialog.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The network-wide light setting on the router's node detail page (#1900,
/// REQ-9c): what the router holds, and Change.
///
/// The caller shows it only for the router, and only when the router has a
/// `night_mode_LED` row. The setting applies to every node, and the card says
/// so.
class NightModeCard extends ConsumerWidget {
  const NightModeCard({super.key, required this.light});

  /// The router's `night_mode_LED` row as last read.
  final NightModeLightUIModel light;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = loc(context);
    final setting = NightModeSetting.of(light);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return SizedBox(
      width: double.infinity,
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DetailCardHeader(
              icon: Icons.nightlight_outlined,
              title: l.nodeLightTitle,
            ),
            AppGap.md(),
            AppText.labelLarge(nightModeChoiceLabel(context, setting.choice)),
            AppGap.xs(),
            AppText.bodyMedium(nightModeSummary(context, setting)),
            AppGap.xs(),
            AppText.bodySmall(l.nodeLightAppliesToAll, color: muted),
            AppGap.md(),
            AppButton.primaryOutline(
              identifier: 'node-light-change',
              label: l.change,
              onTap: () => _change(context, ref, setting),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _change(
      BuildContext context, WidgetRef ref, NightModeSetting setting) async {
    final result = await showAppDialog<Object>(
      context: context,
      builder: (_) => NightModeDialog(
        initial: setting,
        onSave: (target) => ref.read(nightModeProvider.notifier).save(target),
        routerHolds: () {
          final light = ref.read(nodeLightDataProvider).valueOrNull?.nightMode;
          return light == null ? null : NightModeSetting.of(light);
        },
      ),
    );
    if (!context.mounted) return;
    if (result == true) {
      showSuccessSnackBar(context, loc(context).changesSaved);
    } else if (result is SavedButUnconfirmedError) {
      showSaveErrorSnackBar(context, result);
    }
  }
}
