import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/ui_kit_page_view.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/components/layout_blocks.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_night_mode_draft_state.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_night_mode_draft_provider.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_setting_steps_provider.dart';
import 'package:privacy_gui/page/instant_setup/views/components/pnp_step_footer.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/views/night_mode_dialog.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The PnP wizard's Night Mode step: one switch, as in 1.0 (#1901, REQ-9c).
///
/// In the plan only when the router has a `night_mode_LED` row. Its edits go
/// to the step's draft ([pnpNightModeDraftProvider]); the flow writes it before
/// the Wi-Fi, and a failure there does not stop setup (#1901). The hours are
/// changed later on the router's node detail page (#1900), which the step says.
class PnpNightModeStepView extends ConsumerWidget {
  const PnpNightModeStepView({super.key});

  /// This step's id in the plan.
  static const stepId = kPnpNightModeStepId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = loc(context);
    final draft = ref.watch(pnpNightModeDraftProvider);
    final edit = ref.read(pnpNightModeDraftProvider.notifier);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return UiKitPageView.innerPage(
      scrollable: true,
      useMainPadding: false,
      child: (context, constraints) => Column(
        // In a Column so the card wraps its content, as on the other steps.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppCard(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppText.titleMedium(l.nodeLightNightMode),
                  AppGap.sm(),
                  AppText.bodyMedium(l.pnpNightModeDesc(l.networkTopology)),
                  AppGap.xl(),
                  LayoutBlock(
                    child: Row(
                      children: [
                        Expanded(
                          child: AppText.labelLarge(l.pnpNightModeSwitch),
                        ),
                        AppGap.md(),
                        AppSwitch(
                          value: draft.current.on,
                          identifier: 'pnp-night-mode-enabled',
                          onChanged: edit.setOn,
                        ),
                      ],
                    ),
                  ),
                  AppGap.sm(),
                  AppText.bodySmall(pnpNightModeSummary(context, draft),
                      color: muted),
                  AppGap.xxxl(),
                  const PnpStepFooter(stepId: PnpNightModeStepView.stepId),
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
}

/// What the switch's position means, on one line.
///
/// On as the router had it: what the router keeps, its own hours included —
/// and for a schedule that is not one window, that the router keeps it, since
/// Save writes nothing there (the node detail's "saving replaces it" is not
/// true here). Turned on: the 1.0 window Save will write, 8 PM → 8 AM. Off:
/// the lights work as usual.
@visibleForTesting
String pnpNightModeSummary(BuildContext context, PnpNightModeDraftState draft) {
  final l = loc(context);
  if (!draft.current.on) return l.nodeLightAlwaysOnDesc;
  final holds = draft.settings.original.routerHolds;
  if (draft.settings.original.on && holds != null) {
    if (holds.choice == NightModeChoice.scheduled && holds.window == null) {
      return l.pnpNightModeKeepsSchedule;
    }
    return nightModeSummary(context, holds);
  }
  return nightModeSummary(
      context, const NightModeSetting.scheduled(NightModeWindow.byDefault));
}
