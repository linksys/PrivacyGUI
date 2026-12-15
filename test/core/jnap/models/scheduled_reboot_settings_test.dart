import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/models/scheduled_reboot_settings.dart';

void main() {
  group('ScheduledRebootSettings.fromMap', () {
    test('reads a weekly schedule and the router-local times', () {
      final s = ScheduledRebootSettings.fromMap(const {
        'isEnabled': true,
        'frequency': 'Weekly',
        'timeMinutes': 210,
        'dayOfWeek': 'Saturday',
        'source': 'ServiceProvider',
        'isLockedByServiceProvider': true,
        'nextRebootLocalTime': '2026-11-21T03:30',
      });
      expect(s.schedule.frequency, ScheduledRebootFrequency.weekly);
      expect(s.schedule.dayOfWeek, RebootDayOfWeek.saturday);
      expect(s.schedule.timeMinutes, 210);
      expect(s.source, ScheduledRebootSource.serviceProvider);
      expect(s.isLockedByServiceProvider, isTrue);
      expect(s.nextRebootLocalTime, '2026-11-21T03:30');
      expect(s.hasRouterTime, isTrue);
    });

    test('an off schedule has no router time and an unknown source is None', () {
      final s = ScheduledRebootSettings.fromMap(const {'isEnabled': false, 'source': 'Other'});
      expect(s.schedule.isEnabled, isFalse);
      expect(s.hasRouterTime, isFalse);
      expect(s.source, ScheduledRebootSource.none);
    });

    test('unknown days are ignored', () {
      final s = ScheduledRebootSettings.fromMap(const {
        'isEnabled': true,
        'frequency': 'SelectedDays',
        'timeMinutes': 60,
        'daysOfWeek': ['Monday', 'Funday'],
      });
      expect(s.schedule.daysOfWeek, [RebootDayOfWeek.monday]);
    });
  });

  group('ScheduledRebootSchedule.toMap', () {
    test('selected days go in router order, Sunday first', () {
      const s = ScheduledRebootSchedule(
          isEnabled: true,
          frequency: ScheduledRebootFrequency.selectedDays,
          timeMinutes: 0,
          daysOfWeek: [RebootDayOfWeek.saturday, RebootDayOfWeek.sunday]);
      expect(s.toMap()['daysOfWeek'], ['Sunday', 'Saturday']);
    });
    test('only the field the frequency uses is sent', () {
      const s = ScheduledRebootSchedule(
          isEnabled: true,
          frequency: ScheduledRebootFrequency.daily,
          timeMinutes: 90,
          daysOfWeek: [RebootDayOfWeek.monday]);
      expect(s.toMap(), {'isEnabled': true, 'frequency': 'Daily', 'timeMinutes': 90});
    });
    test('day of month or the last day', () {
      const m = ScheduledRebootSchedule(
          isEnabled: true, frequency: ScheduledRebootFrequency.monthly, dayOfMonth: 12);
      expect(m.toMap()['dayOfMonth'], 12);
      expect(m.copyWith(isLastDayOfMonth: true).toMap().containsKey('dayOfMonth'), isFalse);
    });
  });

  group('ScheduledRebootSchedule.isValid', () {
    test('selected days needs a day', () {
      const s = ScheduledRebootSchedule(
          isEnabled: true, frequency: ScheduledRebootFrequency.selectedDays);
      expect(s.isValid, isFalse);
      expect(s.copyWith(daysOfWeek: [RebootDayOfWeek.monday]).isValid, isTrue);
    });
    test('day of month is 1-28 unless it is the last day', () {
      const s = ScheduledRebootSchedule(
          isEnabled: true,
          frequency: ScheduledRebootFrequency.monthly,
          dayOfMonth: 29);
      expect(s.isValid, isFalse);
      expect(s.copyWith(isLastDayOfMonth: true).isValid, isTrue);
    });
    test('off is always valid', () {
      expect(
          const ScheduledRebootSchedule(isEnabled: false, timeMinutes: 9999)
              .isValid,
          isTrue);
    });
  });
}
