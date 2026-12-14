import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/components/localizations/service_error_localizations.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The hour [hour] (0–23) as this locale writes a time of day: `8:00 PM`,
/// `20:00`, `午後8:00`.
String nightModeHourLabel(BuildContext context, int hour) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: hour, minute: 0),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

/// Changes the network-wide light setting (#1900, REQ-9c): Always on,
/// Always off, or Night mode between two whole hours.
///
/// Opened from the router's node detail page. Save calls [onSave] and stays
/// open, with a busy Save button, until it finishes: a save is up to three
/// Sets and a read. It then pops `true`; a save that landed but could not be
/// read back pops its [SavedButUnconfirmedError], for the caller to report.
/// A failed save keeps the dialog open and says why, the user's choice still
/// in it, so Save retries; the page behind already shows what the router
/// holds after it. Cancel pops null, and the dialog cannot be dismissed while
/// saving.
///
/// Night mode starts from the hours the router holds, when they are one
/// window, otherwise from 8 PM to 8 AM. A schedule this dialog cannot show as
/// one window opens as Night mode with that default and a note that saving
/// replaces it.
class NightModeDialog extends StatefulWidget {
  const NightModeDialog({
    super.key,
    required this.initial,
    required this.onSave,
    this.routerHolds,
  });

  /// What the router holds (`NightModeSetting.of`).
  final NightModeSetting initial;

  /// Writes the chosen setting. Throws to report a failure.
  final Future<void> Function(NightModeSetting target) onSave;

  /// What the router holds now, asked after a failed save, which reads the
  /// router again before it throws. The dialog shows it under the error, so
  /// the user sees what a save that stopped part-way left (#1900). Null, or
  /// a null answer, shows nothing.
  final NightModeSetting? Function()? routerHolds;

  @override
  State<NightModeDialog> createState() => _NightModeDialogState();
}

class _NightModeDialogState extends State<NightModeDialog> {
  late NightModeChoice _choice = widget.initial.choice;
  late int _startHour =
      (widget.initial.window ?? NightModeWindow.byDefault).startHour;
  late int _endHour =
      (widget.initial.window ?? NightModeWindow.byDefault).endHour;
  bool _saving = false;
  String? _saveError;

  /// Whether a save failed since the dialog opened. The router may then hold
  /// something other than [NightModeDialog.initial] — a save that stopped
  /// part-way can leave night mode off — so any valid choice is worth
  /// sending, the one the dialog opened on included.
  bool _failed = false;

  /// What the router held after the last failed save, when it could be read.
  NightModeSetting? _routerNow;

  bool get _unrepresentable =>
      widget.initial.choice == NightModeChoice.scheduled &&
      widget.initial.window == null;

  /// A window needs two different hours: the same hour twice would be an
  /// empty window, or the whole day, which is Always off.
  bool get _sameHours =>
      _choice == NightModeChoice.scheduled && _startHour == _endHour;

  /// The setting to save, or null while the hours are the same.
  NightModeSetting? get _target => switch (_choice) {
        NightModeChoice.on => const NightModeSetting.on(),
        NightModeChoice.off => const NightModeSetting.off(),
        NightModeChoice.scheduled => _sameHours
            ? null
            : NightModeSetting.scheduled(NightModeWindow(_startHour, _endHour)),
      };

  /// Whether Save would change anything. A schedule that is not one window
  /// is always replaced, so Night mode on one is a change.
  bool get _isChanged {
    final target = _target;
    if (target == null) return false;
    if (_failed) return true;
    if (target.choice != widget.initial.choice) return true;
    return target.choice == NightModeChoice.scheduled &&
        target.window != widget.initial.window;
  }

  Future<void> _save(NightModeSetting target) async {
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await widget.onSave(target);
      if (mounted) context.pop(true);
    } on SavedButUnconfirmedError catch (e) {
      // It landed: closing is right, and Save again would rewrite it.
      if (mounted) context.pop(e);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failed = true;
        _saveError = localizeServiceError(context, e);
        _routerNow = widget.routerHolds?.call();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Not dismissible mid-save: closing it would drop the save's result and
    // any error. The barrier and Esc both go through this pop.
    return PopScope(canPop: !_saving, child: _buildDialog(context));
  }

  Widget _buildDialog(BuildContext context) {
    final l = loc(context);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return AppDialog(
      // The hour pickers and the notes under them outgrow a short window;
      // scrolling the content keeps Save on screen.
      scrollable: true,
      title: AppText.titleLarge(l.nodeLightTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText.bodyMedium(l.nodeLightAppliesToAll),
          AppGap.md(),
          AppRadioList<NightModeChoice>(
            selected: _choice,
            onChanged: (_, value) {
              if (value == null || _saving) return;
              setState(() => _choice = value);
            },
            items: [
              AppRadioListItem(
                identifier: 'node-light-always-on',
                title: l.nodeLightAlwaysOn,
                value: NightModeChoice.on,
                descriptionWidget:
                    AppText.bodySmall(l.nodeLightAlwaysOnDesc, color: muted),
              ),
              AppRadioListItem(
                identifier: 'node-light-always-off',
                title: l.nodeLightAlwaysOff,
                value: NightModeChoice.off,
                descriptionWidget:
                    AppText.bodySmall(l.nodeLightAlwaysOffDesc, color: muted),
              ),
              AppRadioListItem(
                identifier: 'node-light-night-mode',
                title: l.nodeLightNightMode,
                value: NightModeChoice.scheduled,
                descriptionWidget:
                    AppText.bodySmall(l.nodeLightNightModeDesc, color: muted),
                expandedWidget: _choice == NightModeChoice.scheduled
                    ? _buildHours(context)
                    : null,
              ),
            ],
          ),
          if (_saveError != null) ...[
            AppGap.md(),
            AppText.bodySmall(
              _saveError!,
              color: Theme.of(context).colorScheme.error,
            ),
          ],
          if (_routerNow case final now?) ...[
            AppGap.sm(),
            AppText.bodySmall(l.nodeLightRouterNow, color: muted),
            AppText.labelMedium(nightModeChoiceLabel(context, now.choice)),
            AppText.bodySmall(nightModeSummary(context, now), color: muted),
          ],
        ],
      ),
      actions: [
        AppButton.text(
          identifier: 'node-light-cancel',
          label: l.cancel,
          onTap: _saving ? null : () => context.pop(),
        ),
        AppButton.primary(
          identifier: 'node-light-save',
          label: l.save,
          isLoading: _saving,
          onTap: !_isChanged || _saving ? null : () => _save(_target!),
        ),
      ],
    );
  }

  Widget _buildHours(BuildContext context) {
    final l = loc(context);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // `Wrap`, not a `Row`: both labels are translated, and on a phone
        // the two pickers do not fit side by side in every locale.
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          children: [
            _HourPicker(
              identifier: 'node-light-off-at',
              label: l.nodeLightTurnOffAt,
              hour: _startHour,
              onChanged: _saving ? null : (h) => setState(() => _startHour = h),
            ),
            _HourPicker(
              identifier: 'node-light-on-at',
              label: l.nodeLightTurnOnAt,
              hour: _endHour,
              errorText: _sameHours ? l.nodeLightSameHours : null,
              onChanged: _saving ? null : (h) => setState(() => _endHour = h),
            ),
          ],
        ),
        AppGap.sm(),
        AppText.bodySmall(l.nodeLightRouterTime, color: muted),
        if (_unrepresentable) ...[
          AppGap.sm(),
          AppText.bodySmall(l.nodeLightScheduleElsewhere, color: muted),
        ],
      ],
    );
  }
}

/// One hour picker with its label above it. The label is drawn here rather
/// than through [AppDropdown.label], which the dropdown does not show once it
/// holds a value, and the two pickers are told apart only by their labels.
class _HourPicker extends StatelessWidget {
  const _HourPicker({
    required this.identifier,
    required this.label,
    required this.hour,
    required this.onChanged,
    this.errorText,
  });

  static final _hours = List<int>.generate(24, (h) => h);

  final String identifier;
  final String label;
  final int hour;
  final ValueChanged<int>? onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return SizedBox(
      width: 160,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppText.labelMedium(label),
          AppGap.xs(),
          AppDropdown<int>(
            identifier: identifier,
            label: label,
            items: _hours,
            value: hour,
            itemAsString: (h) => nightModeHourLabel(context, h),
            itemIdentifier: (h) => '$identifier-$h',
            errorText: errorText,
            errorDisplayMode: AppErrorDisplayMode.text,
            onChanged: onChanged == null
                ? null
                : (h) {
                    if (h != null) onChanged(h);
                  },
          ),
        ],
      ),
    );
  }
}

/// The name of [choice], as the card and the dialog show it.
String nightModeChoiceLabel(BuildContext context, NightModeChoice choice) {
  final l = loc(context);
  return switch (choice) {
    NightModeChoice.on => l.nodeLightAlwaysOn,
    NightModeChoice.off => l.nodeLightAlwaysOff,
    NightModeChoice.scheduled => l.nodeLightNightMode,
  };
}

/// One line on what [setting] does: the hours for a window, otherwise what
/// the choice means.
String nightModeSummary(BuildContext context, NightModeSetting setting) {
  final l = loc(context);
  final window = setting.window;
  return switch (setting.choice) {
    NightModeChoice.on => l.nodeLightAlwaysOnDesc,
    NightModeChoice.off => l.nodeLightAlwaysOffDesc,
    NightModeChoice.scheduled => window == null
        ? l.nodeLightScheduleElsewhere
        : l.nodeLightOffFromTo(
            nightModeHourLabel(context, window.startHour),
            nightModeHourLabel(context, window.endHour),
          ),
  };
}
