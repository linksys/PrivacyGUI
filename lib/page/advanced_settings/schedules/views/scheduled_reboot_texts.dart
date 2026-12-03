import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:privacy_gui/core/jnap/models/scheduled_reboot_settings.dart';
import 'package:privacy_gui/localization/localization_hook.dart';

/// Text for the scheduled reboot item. Times come from the router already in
/// its local time ("YYYY-MM-DDTHH:MM" or minutes past midnight), so nothing
/// here converts time zones: it only formats for the viewer's locale.
class ScheduledRebootTexts {
  ScheduledRebootTexts(this.context);

  final BuildContext context;

  String get _locale => Localizations.localeOf(context).toLanguageTag();

  String timeOfDay(int minutes) =>
      DateFormat.jm(_locale).format(DateTime(2000, 1, 1, minutes ~/ 60, minutes % 60));

  /// A router-local "YYYY-MM-DDTHH:MM" as a date and time, or null.
  String? routerLocal(String? value) {
    final parsed = value == null ? null : DateTime.tryParse(value);
    if (parsed == null) return null;
    return '${DateFormat.yMMMEd(_locale).format(parsed)} ${DateFormat.jm(_locale).format(parsed)}';
  }

  String dayName(RebootDayOfWeek day) {
    // 2023-01-01 was a Sunday.
    final offset = day.weekday % 7;
    return DateFormat.EEEE(_locale).format(DateTime(2023, 1, 1 + offset));
  }

  String frequencyName(ScheduledRebootFrequency f) => switch (f) {
        ScheduledRebootFrequency.daily => loc(context).scheduledRebootDaily,
        ScheduledRebootFrequency.selectedDays =>
          loc(context).scheduledRebootSelectedDays,
        ScheduledRebootFrequency.weekly => loc(context).scheduledRebootWeekly,
        ScheduledRebootFrequency.monthly => loc(context).scheduledRebootMonthly,
      };

  /// "Whole network, every Sunday at 3:00 AM" (REQ-3).
  String summary(ScheduledRebootSchedule s) {
    if (!s.isEnabled) return loc(context).scheduledRebootOff;
    final time = timeOfDay(s.timeMinutes);
    return switch (s.frequency) {
      ScheduledRebootFrequency.daily =>
        loc(context).scheduledRebootSummaryDaily(time),
      ScheduledRebootFrequency.selectedDays =>
        loc(context).scheduledRebootSummarySelectedDays(
            RebootDayOfWeek.values
                .where(s.daysOfWeek.contains)
                .map(dayName)
                .join(', '),
            time),
      ScheduledRebootFrequency.weekly =>
        loc(context).scheduledRebootSummaryWeekly(dayName(s.dayOfWeek), time),
      ScheduledRebootFrequency.monthly => s.isLastDayOfMonth
          ? loc(context).scheduledRebootSummaryMonthlyLast(time)
          : loc(context)
              .scheduledRebootSummaryMonthly('${s.dayOfMonth}', time),
    };
  }

  String lastChanged(ScheduledRebootSettings settings) {
    final time = routerLocal(settings.lastChangedLocalTime) ?? '';
    return settings.source == ScheduledRebootSource.subscriber
        ? loc(context).scheduledRebootChangedByYou(time)
        : loc(context).scheduledRebootChangedByProvider(time);
  }

  String outcome(ScheduledRebootSettings settings) {
    final time = routerLocal(settings.lastOutcomeLocalTime) ?? '';
    return switch (settings.lastOutcome) {
      'Completed' => loc(context).scheduledRebootOutcomeCompleted(time),
      'NotCompleted' => loc(context).scheduledRebootOutcomeNotCompleted(time),
      'Skipped' => loc(context).scheduledRebootOutcomeSkipped(time),
      'Missed' => loc(context).scheduledRebootOutcomeMissed(time),
      'Disabled' => loc(context).scheduledRebootOutcomeDisabled(time),
      _ => loc(context).scheduledRebootOutcomeNone,
    };
  }

  /// A plain-language reason for a skipped or incomplete reboot, if known.
  String? outcomeDetail(ScheduledRebootSettings settings) {
    final detail = settings.lastOutcomeDetail ?? '';
    if (settings.lastOutcome == 'NotCompleted') {
      // Late parts are listed internet first, so an ISP outage leads.
      if (detail.startsWith('internet')) {
        return loc(context).scheduledRebootDetailInternet;
      }
      final parts = detail.split(',');
      // The router's own Wi-Fi first, then a node that never came back,
      // then a satellite whose Wi-Fi was late ("wifi:<id>").
      if (parts.contains('wifi')) return loc(context).scheduledRebootDetailWifi;
      if (parts.any((part) => part.startsWith('node:'))) {
        return loc(context).scheduledRebootDetailNodes;
      }
      if (parts.any((part) => part.startsWith('wifi:'))) {
        return loc(context).scheduledRebootDetailWifi;
      }
      return null;
    }
    if (settings.lastOutcome == 'Skipped') {
      return switch (detail) {
        'clock_not_confirmed' => loc(context).scheduledRebootDetailClock,
        'critical_operation' =>
          loc(context).scheduledRebootDetailCriticalOperation,
        'rebooted_recently' =>
          loc(context).scheduledRebootDetailRebootedRecently,
        'daily_limit' => loc(context).scheduledRebootDetailDailyLimit,
        _ => null,
      };
    }
    return null;
  }

  String? cause(String? reason) => switch (reason) {
        'Scheduled' => loc(context).scheduledRebootCauseScheduled,
        'User' => loc(context).scheduledRebootCauseUser,
        'FirmwareUpdate' => loc(context).scheduledRebootCauseFirmwareUpdate,
        'ServiceProvider' => loc(context).scheduledRebootCauseServiceProvider,
        'CrashOrWatchdog' => loc(context).scheduledRebootCauseCrashOrWatchdog,
        'PowerLoss' => loc(context).scheduledRebootCausePowerLoss,
        'Unknown' => loc(context).scheduledRebootCauseUnknown,
        _ => null,
      };
}
