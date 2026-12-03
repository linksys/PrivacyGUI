import 'package:equatable/equatable.dart';

/// How often the network reboots (JNAP ScheduledRebootFrequency).
enum ScheduledRebootFrequency {
  daily('Daily'),
  selectedDays('SelectedDays'),
  weekly('Weekly'),
  monthly('Monthly');

  const ScheduledRebootFrequency(this.value);
  final String value;

  static ScheduledRebootFrequency? fromValue(String? value) => values
      .where((e) => e.value == value)
      .firstOrNull;
}

/// Days of the week as the router names them (JNAP DayOfWeek).
/// [weekday] follows DateTime.weekday (Monday = 1 ... Sunday = 7).
enum RebootDayOfWeek {
  sunday('Sunday', DateTime.sunday),
  monday('Monday', DateTime.monday),
  tuesday('Tuesday', DateTime.tuesday),
  wednesday('Wednesday', DateTime.wednesday),
  thursday('Thursday', DateTime.thursday),
  friday('Friday', DateTime.friday),
  saturday('Saturday', DateTime.saturday);

  const RebootDayOfWeek(this.value, this.weekday);
  final String value;
  final int weekday;

  static RebootDayOfWeek? fromValue(String? value) =>
      values.where((e) => e.value == value).firstOrNull;
}

/// Who set the current schedule (JNAP ScheduledRebootSource).
enum ScheduledRebootSource {
  none('None'),
  subscriber('Subscriber'),
  serviceProvider('ServiceProvider');

  const ScheduledRebootSource(this.value);
  final String value;

  static ScheduledRebootSource fromValue(String? value) =>
      values.where((e) => e.value == value).firstOrNull ?? none;
}

/// The schedule the subscriber edits: what SetScheduledRebootSettings2 takes.
class ScheduledRebootSchedule extends Equatable {
  const ScheduledRebootSchedule({
    required this.isEnabled,
    this.frequency = ScheduledRebootFrequency.daily,
    this.timeMinutes = 180,
    this.daysOfWeek = const [],
    this.dayOfWeek = RebootDayOfWeek.sunday,
    this.dayOfMonth = 1,
    this.isLastDayOfMonth = false,
  });

  final bool isEnabled;
  final ScheduledRebootFrequency frequency;

  /// Minute of the day in the router's local time, 0-1439.
  final int timeMinutes;
  final List<RebootDayOfWeek> daysOfWeek;
  final RebootDayOfWeek dayOfWeek;

  /// 1-28 when [isLastDayOfMonth] is false.
  final int dayOfMonth;
  final bool isLastDayOfMonth;

  ScheduledRebootSchedule copyWith({
    bool? isEnabled,
    ScheduledRebootFrequency? frequency,
    int? timeMinutes,
    List<RebootDayOfWeek>? daysOfWeek,
    RebootDayOfWeek? dayOfWeek,
    int? dayOfMonth,
    bool? isLastDayOfMonth,
  }) {
    return ScheduledRebootSchedule(
      isEnabled: isEnabled ?? this.isEnabled,
      frequency: frequency ?? this.frequency,
      timeMinutes: timeMinutes ?? this.timeMinutes,
      daysOfWeek: daysOfWeek ?? this.daysOfWeek,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      dayOfMonth: dayOfMonth ?? this.dayOfMonth,
      isLastDayOfMonth: isLastDayOfMonth ?? this.isLastDayOfMonth,
    );
  }

  /// Valid enough to send: the router validates again.
  bool get isValid {
    if (!isEnabled) return true;
    if (timeMinutes < 0 || timeMinutes > 1439) return false;
    switch (frequency) {
      case ScheduledRebootFrequency.selectedDays:
        return daysOfWeek.isNotEmpty;
      case ScheduledRebootFrequency.monthly:
        return isLastDayOfMonth || (dayOfMonth >= 1 && dayOfMonth <= 28);
      default:
        return true;
    }
  }

  /// Input for SetScheduledRebootSettings2.
  Map<String, dynamic> toMap() {
    if (!isEnabled) return {'isEnabled': false};
    final map = <String, dynamic>{
      'isEnabled': true,
      'frequency': frequency.value,
      'timeMinutes': timeMinutes,
    };
    switch (frequency) {
      case ScheduledRebootFrequency.selectedDays:
        // Router order: Sunday first.
        map['daysOfWeek'] = RebootDayOfWeek.values
            .where(daysOfWeek.contains)
            .map((e) => e.value)
            .toList();
        break;
      case ScheduledRebootFrequency.weekly:
        map['dayOfWeek'] = dayOfWeek.value;
        break;
      case ScheduledRebootFrequency.monthly:
        if (isLastDayOfMonth) {
          map['isLastDayOfMonth'] = true;
        } else {
          map['dayOfMonth'] = dayOfMonth;
        }
        break;
      case ScheduledRebootFrequency.daily:
        break;
    }
    return map;
  }

  @override
  List<Object?> get props => [
        isEnabled,
        frequency,
        timeMinutes,
        daysOfWeek,
        dayOfWeek,
        dayOfMonth,
        isLastDayOfMonth,
      ];
}

/// Output of GetScheduledRebootSettings2.
class ScheduledRebootSettings extends Equatable {
  const ScheduledRebootSettings({
    required this.schedule,
    this.source = ScheduledRebootSource.none,
    this.isLockedByServiceProvider = false,
    this.canUseServiceProviderSchedule = false,
    this.nextRebootLocalTime,
    this.lastChangedLocalTime,
    this.lastOutcome,
    this.lastOutcomeDetail,
    this.lastOutcomeLocalTime,
    this.lastRebootReason,
    this.hasRouterTime = false,
  });

  final ScheduledRebootSchedule schedule;

  /// The router reported a reboot time (it keeps none while the schedule is off).
  final bool hasRouterTime;
  final ScheduledRebootSource source;
  final bool isLockedByServiceProvider;
  final bool canUseServiceProviderSchedule;

  /// Router-local "YYYY-MM-DDTHH:MM" strings; never converted by the UI.
  final String? nextRebootLocalTime;
  final String? lastChangedLocalTime;
  final String? lastOutcome;
  final String? lastOutcomeDetail;
  final String? lastOutcomeLocalTime;
  final String? lastRebootReason;

  factory ScheduledRebootSettings.fromMap(Map<String, dynamic> map) {
    final isEnabled = map['isEnabled'] == true;
    final days = (map['daysOfWeek'] as List?)
            ?.map((e) => RebootDayOfWeek.fromValue(e as String?))
            .whereType<RebootDayOfWeek>()
            .toList() ??
        const <RebootDayOfWeek>[];
    final schedule = ScheduledRebootSchedule(
      isEnabled: isEnabled,
      frequency: ScheduledRebootFrequency.fromValue(map['frequency']) ??
          ScheduledRebootFrequency.daily,
      timeMinutes: (map['timeMinutes'] as int?) ?? 180,
      daysOfWeek: days,
      dayOfWeek: RebootDayOfWeek.fromValue(map['dayOfWeek']) ??
          RebootDayOfWeek.sunday,
      dayOfMonth: (map['dayOfMonth'] as int?) ?? 1,
      isLastDayOfMonth: map['isLastDayOfMonth'] == true,
    );
    return ScheduledRebootSettings(
      schedule: schedule,
      source: ScheduledRebootSource.fromValue(map['source']),
      isLockedByServiceProvider: map['isLockedByServiceProvider'] == true,
      canUseServiceProviderSchedule:
          map['canUseServiceProviderSchedule'] == true,
      nextRebootLocalTime: map['nextRebootLocalTime'] as String?,
      lastChangedLocalTime: map['lastChangedLocalTime'] as String?,
      lastOutcome: map['lastOutcome'] as String?,
      lastOutcomeDetail: map['lastOutcomeDetail'] as String?,
      lastOutcomeLocalTime: map['lastOutcomeLocalTime'] as String?,
      lastRebootReason: map['lastRebootReason'] as String?,
      hasRouterTime: map['timeMinutes'] is int,
    );
  }

  ScheduledRebootSettings copyWith({ScheduledRebootSchedule? schedule}) {
    return ScheduledRebootSettings(
      schedule: schedule ?? this.schedule,
      source: source,
      isLockedByServiceProvider: isLockedByServiceProvider,
      canUseServiceProviderSchedule: canUseServiceProviderSchedule,
      nextRebootLocalTime: nextRebootLocalTime,
      lastChangedLocalTime: lastChangedLocalTime,
      lastOutcome: lastOutcome,
      lastOutcomeDetail: lastOutcomeDetail,
      lastOutcomeLocalTime: lastOutcomeLocalTime,
      lastRebootReason: lastRebootReason,
      hasRouterTime: hasRouterTime,
    );
  }

  @override
  List<Object?> get props => [
        schedule,
        source,
        isLockedByServiceProvider,
        canUseServiceProviderSchedule,
        nextRebootLocalTime,
        lastChangedLocalTime,
        lastOutcome,
        lastOutcomeDetail,
        lastOutcomeLocalTime,
        lastRebootReason,
        hasRouterTime,
      ];
}
