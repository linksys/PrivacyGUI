import 'package:flutter/material.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/components/layout_blocks/setting_blocks.dart';
import 'package:privacy_gui/page/dashboard/models/dashboard_style.dart';
import 'package:privacy_gui/page/dashboard/models/usp_dashboard_preset.dart';
import 'package:privacy_gui/page/dashboard/views/components/card_and_preset_names.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// Shows a dialog for selecting a dashboard preset.
///
/// Offers [UspDashboardPreset.selectable], which excludes
/// [UspDashboardPreset.remote] — that one is forced by Remote Assistance, never
/// chosen (#1492).
///
/// [currentPreset] only drives the initial highlight, and is not filtered: pass
/// a preset that is not selectable and the dialog simply opens with nothing
/// highlighted, still able to return that preset from Apply.
///
/// Returns the chosen [UspDashboardPreset], or null if cancelled.
Future<UspDashboardPreset?> showPresetSelectionDialog(
  BuildContext context, {
  UspDashboardPreset? currentPreset,
}) async {
  final chosen = await _showPresetDialog(
    context,
    currentPreset: currentPreset,
    offerLive: false,
  );
  return chosen?.preset;
}

/// What the first-run picker returns: the cards, and how to show them.
typedef PresetSelection = ({UspDashboardPreset preset, DashboardStyle style});

/// The picker a first run opens, which also offers Live (#2145).
///
/// Only here: from the settings panel the user is already looking at the
/// dashboard, and switches between the grid and Live in its header bar. Live
/// starts switched off, because it is offered rather than the default.
///
/// Returns the chosen preset and style, or null if cancelled.
Future<PresetSelection?> showFirstRunPresetDialog(BuildContext context) =>
    _showPresetDialog(context, offerLive: true);

Future<PresetSelection?> _showPresetDialog(
  BuildContext context, {
  UspDashboardPreset? currentPreset,
  required bool offerLive,
}) {
  return showAppDialog<PresetSelection>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => _PresetSelectionDialog(
      currentPreset: currentPreset,
      offerLive: offerLive,
    ),
  );
}

class _PresetSelectionDialog extends StatefulWidget {
  const _PresetSelectionDialog({this.currentPreset, required this.offerLive});

  final UspDashboardPreset? currentPreset;
  final bool offerLive;

  @override
  State<_PresetSelectionDialog> createState() => _PresetSelectionDialogState();
}

class _PresetSelectionDialogState extends State<_PresetSelectionDialog> {
  late UspDashboardPreset? _selected;
  bool _live = false;

  @override
  void initState() {
    super.initState();
    _selected = widget.currentPreset;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AppDialog(
      titleText: 'Choose Dashboard Style',
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText.bodySmall(
            'Select a layout that suits your needs. '
            'You can customise it further with drag-and-drop editing.',
          ),
          const SizedBox(height: 16),
          ...UspDashboardPreset.selectable.map((preset) {
            final isSelected = _selected == preset;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Semantics(
                identifier: 'preset-${preset.name}',
                button: true,
                selected: isSelected,
                child: _PresetCard(
                  preset: preset,
                  isSelected: isSelected,
                  onTap: () => setState(() => _selected = preset),
                  colorScheme: colorScheme,
                ),
              ),
            );
          }),
          if (widget.offerLive) ...[
            const SizedBox(height: 8),
            SwitchBlock(
              identifier: 'dashboard-style-live-switch',
              label: loc(context).dashboardLiveStyle,
              icon: Icons.hub_outlined,
              value: _live,
              onChanged: (live) => setState(() => _live = live),
            ),
          ],
        ],
      ),
      actions: [
        AppButton(
          identifier: 'preset-cancel',
          label: loc(context).cancel,
          onTap: () => Navigator.pop(context),
        ),
        AppButton.primary(
          identifier: 'preset-apply',
          label: loc(context).apply,
          onTap: _selected != null
              ? () => Navigator.pop<PresetSelection>(context, (
                    preset: _selected!,
                    style: _live ? DashboardStyle.live : DashboardStyle.grid,
                  ))
              : null,
        ),
      ],
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({
    required this.preset,
    required this.isSelected,
    required this.onTap,
    required this.colorScheme,
  });

  final UspDashboardPreset preset;
  final bool isSelected;
  final VoidCallback onTap;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color:
                  isSelected ? colorScheme.primary : colorScheme.outlineVariant,
              width: isSelected ? 2 : 1,
            ),
            color:
                isSelected ? colorScheme.primary.withValues(alpha: 0.08) : null,
          ),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(
                preset.icon,
                size: 28,
                color: isSelected ? colorScheme.primary : colorScheme.onSurface,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: AppText.titleSmall(
                            preset.resolveName(loc(context)),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: AppText.labelSmall(
                            '${preset.cardIds.length}',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    AppText.bodySmall(
                      preset.resolveDescription(loc(context)),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (isSelected) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_circle, color: colorScheme.primary, size: 20),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
