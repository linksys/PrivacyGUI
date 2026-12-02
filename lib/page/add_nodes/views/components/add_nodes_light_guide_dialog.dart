import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// Opens the node light guide (#2022): what each light on a node means on
/// LinksysWRT 2.0, and what to do about it.
Future<void> showAddNodesLightGuide(BuildContext context) =>
    showSimpleAppDialog<void>(
      context,
      title: loc(context).addNodesLightDifferentColor,
      scrollable: true,
      content: const _AddNodesLightGuide(),
      actions: [
        AppButton.text(
          label: loc(context).close,
          identifier: 'add-nodes-light-guide-close',
          onTap: () => context.pop(),
        ),
      ],
    );

/// Every light the guide lists, in the order it lists them: a label that names
/// the colour and the pattern, and what the light means and what to do.
///
/// Read from lsledd's state table on FL-WRT 2.0, not from 1.x's guide. Three
/// things differ from 1.x: a node ready to add pulses blue rather than staying
/// solid, a node turns steady white whenever its WAN is up, set up or not, and
/// the light is steady red while the reset button is held. States the firmware
/// lists but never enters are left out.
///
/// Each label names the pattern in words, so the guide reads without colour
/// (REQ-9e). Public so the layout gate measures exactly what the guide shows.
List<(String label, String description)> addNodesLightGuideLights(
        AppLocalizations l) =>
    [
      (l.addNodesLightOff, l.addNodesLightOffDesc),
      (l.addNodesLightBlue, l.addNodesLightBlueDesc),
      (l.addNodesLightWhitePulsing, l.addNodesLightWhitePulsingDesc),
      (l.addNodesLightWhiteSteady, l.addNodesLightWhiteSteadyDesc),
      (l.addNodesLightYellowPulsing, l.addNodesLightYellowPulsingDesc),
      (l.addNodesLightRedSteady, l.addNodesLightRedSteadyDesc),
      (l.addNodesLightRedPulsing, l.addNodesLightRedPulsingDesc),
      (l.addNodesLightTestResult, l.addNodesLightTestResultDesc),
    ];

/// The light guide's content: [addNodesLightGuideLights], then how to factory
/// reset a node.
class _AddNodesLightGuide extends StatelessWidget {
  const _AddNodesLightGuide();

  @override
  Widget build(BuildContext context) {
    final l = loc(context);
    return Semantics(
      identifier: 'add-nodes-light-guide-dialog',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (label, description))
              in addNodesLightGuideLights(l).indexed) ...[
            if (i > 0) AppGap.lg(),
            AppText.titleSmall(label),
            AppGap.xs(),
            AppText.bodyMedium(description),
          ],
          // Two of the lights above end in a factory reset. On 2.0 the light
          // stays steady red while the button is held, and a node that is
          // ready pulses blue: neither matches 1.x's steps.
          AppGap.xl(),
          AppText.titleSmall(l.addNodesLightResetTitle),
          AppGap.sm(),
          AppBulletList(
            style: AppBulletStyle.number,
            children: [
              AppText.bodyMedium(l.addNodesLightResetStep1),
              AppText.bodyMedium(l.addNodesLightResetStep2),
            ],
          ),
        ],
      ),
    );
  }
}
