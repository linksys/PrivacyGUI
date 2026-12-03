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

/// One dot of a light's picture: its colour, and whether it pulses.
typedef AddNodesLightDot = ({Color color, bool pulsing});

// The light's own colours, from 1.x's node-light pictures (ui_kit's
// `node_light_*.svg`), so the dots look like the lights 1.x's guide showed.
// Green, which those pictures lack, is ui_kit's success green.
const _off = Color(0xFF74777F);
const _blue = Color(0xFF005BC1);
const _white = Color(0xFFFFFFFF);
const _yellow = Color(0xFFF9BD22);
const _red = Color(0xFFBA1A1A);
const _green = AppPalette.success;

/// Every light the guide lists, in the order it lists them: a label that names
/// the colour and the pattern, what the light means and what to do, and its
/// picture — a dot per colour it shows, pulsing where the light pulses.
///
/// Read from lsledd's state table on FL-WRT 2.0, not from 1.x's guide. Three
/// things differ from 1.x: a node ready to add pulses blue rather than staying
/// solid, a node turns steady white whenever its WAN is up, set up or not, and
/// the light is steady red while the reset button is held. States the firmware
/// lists but never enters are left out.
///
/// Each label names the pattern in words, so the guide reads without colour
/// (REQ-9e); the dots are for the reader who can see it. Public so the layout
/// gate measures exactly what the guide shows.
List<({String label, String description, List<AddNodesLightDot> dots})>
    addNodesLightGuideLights(AppLocalizations l) => [
          (
            label: l.addNodesLightOff,
            description: l.addNodesLightOffDesc,
            dots: const [(color: _off, pulsing: false)],
          ),
          (
            label: l.addNodesLightBlue,
            description: l.addNodesLightBlueDesc,
            dots: const [(color: _blue, pulsing: true)],
          ),
          (
            label: l.addNodesLightWhitePulsing,
            description: l.addNodesLightWhitePulsingDesc,
            dots: const [(color: _white, pulsing: true)],
          ),
          (
            label: l.addNodesLightWhiteSteady,
            description: l.addNodesLightWhiteSteadyDesc,
            dots: const [(color: _white, pulsing: false)],
          ),
          (
            label: l.addNodesLightYellowPulsing,
            description: l.addNodesLightYellowPulsingDesc,
            dots: const [(color: _yellow, pulsing: true)],
          ),
          (
            label: l.addNodesLightRedSteady,
            description: l.addNodesLightRedSteadyDesc,
            dots: const [(color: _red, pulsing: false)],
          ),
          (
            label: l.addNodesLightRedPulsing,
            description: l.addNodesLightRedPulsingDesc,
            dots: const [(color: _red, pulsing: true)],
          ),
          (
            label: l.addNodesLightTestResult,
            description: l.addNodesLightTestResultDesc,
            dots: const [
              (color: _green, pulsing: false),
              (color: _yellow, pulsing: false),
            ],
          ),
        ];

/// The width of a light's picture: room for two dots side by side, so every
/// label starts at the same place.
const _pictureWidth = 46.0;

/// The light guide's content: [addNodesLightGuideLights], each light's picture
/// beside its words, then how to factory reset a node.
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
          for (final (i, light) in addNodesLightGuideLights(l).indexed) ...[
            if (i > 0) AppGap.lg(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _pictureWidth,
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: AppSpacing.xs,
                    children: [
                      for (final dot in light.dots) _dot(context, dot),
                    ],
                  ),
                ),
                AppGap.md(),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText.titleSmall(light.label),
                      AppGap.xs(),
                      AppText.bodyMedium(light.description),
                    ],
                  ),
                ),
              ],
            ),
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

  /// One dot of a light's picture, ringed so a white light shows on a light
  /// surface as well as on a dark one; ui_kit's [AppBreathDot] has no border of
  /// its own yet (linksys/privacyGUI-UI-kit#134 asks for one; drop this ring
  /// when it ships). A pulsing dot uses the dot's own pulse, a 1.5 s fade each way,
  /// which is the 3 s cycle lsledd pulses at; with reduced motion it rests
  /// fully lit.
  ///
  /// The dot is drawn over an unlit light, so a pulse dims towards it as the
  /// real light does. The pulse fades the dot's opacity, so over the page it
  /// would fade into the page instead: at its dimmest a white dot on a light
  /// surface is the surface, and white pulsing looked the same as white
  /// steady.
  Widget _dot(BuildContext context, AddNodesLightDot dot) => DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Theme.of(context).colorScheme.outline,
            width: 1.5,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: _off,
            ),
            child: AppBreathDot(
              color: dot.color,
              size: 14,
              animation: dot.pulsing
                  ? BreathDotAnimation.pulse
                  : BreathDotAnimation.none,
              showGlow: false,
            ),
          ),
        ),
      );
}
