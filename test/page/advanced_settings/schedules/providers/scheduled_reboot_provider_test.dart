import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/actions/better_action.dart';
import 'package:privacy_gui/core/jnap/models/scheduled_reboot_settings.dart';
import 'package:privacy_gui/core/jnap/result/jnap_result.dart';
import 'package:privacy_gui/core/jnap/router_repository.dart';
import 'package:privacy_gui/page/advanced_settings/schedules/providers/scheduled_reboot_provider.dart';
import 'package:privacy_gui/page/advanced_settings/schedules/providers/scheduled_reboot_state.dart';

import '../../../../common/router_boundary.dart';

const _weekly = <String, dynamic>{
  'isEnabled': true,
  'frequency': 'Weekly',
  'timeMinutes': 210,
  'dayOfWeek': 'Sunday',
  'source': 'Subscriber',
  'isLockedByServiceProvider': false,
  'canUseServiceProviderSchedule': true,
  'nextRebootLocalTime': '2026-11-22T03:30',
  'lastChangedLocalTime': '2026-11-19T22:40',
  'lastOutcome': 'Completed',
  'lastOutcomeDetail': 'back_within=175',
  'lastOutcomeLocalTime': '2026-11-15T03:33',
  'lastRebootReason': 'Scheduled',
};

const _off = <String, dynamic>{
  'isEnabled': false,
  'source': 'None',
  'isLockedByServiceProvider': false,
  'canUseServiceProviderSchedule': false,
};

void main() {
  late RouterBoundary router;
  late ProviderContainer container;
  late ScheduledRebootNotifier notifier;

  ScheduledRebootState page() => container.read(scheduledRebootProvider);
  final realDefaultMinute = ScheduledRebootNotifier.defaultMinute;

  void boot(Map<String, dynamic> output) {
    router = RouterBoundary()
      ..holds(JNAPAction.getScheduledRebootSettings, output);
    container = ProviderContainer(overrides: [
      routerRepositoryProvider.overrideWithValue(router.repo),
    ]);
    notifier = container.read(scheduledRebootProvider.notifier);
    addTearDown(container.dispose);
  }

  tearDown(() {
    ScheduledRebootNotifier.defaultMinute = realDefaultMinute;
  });

  group('fetch', () {
    test('shows the schedule, its source and the last results', () async {
      boot(_weekly);
      await notifier.fetch(true);
      final s = page().settings;
      expect(s.schedule.isEnabled, isTrue);
      expect(s.schedule.frequency, ScheduledRebootFrequency.weekly);
      expect(s.schedule.timeMinutes, 210);
      expect(s.schedule.dayOfWeek, RebootDayOfWeek.sunday);
      expect(s.source, ScheduledRebootSource.subscriber);
      expect(s.canUseServiceProviderSchedule, isTrue);
      expect(s.nextRebootLocalTime, '2026-11-22T03:30');
      expect(s.lastOutcome, 'Completed');
      expect(s.lastRebootReason, 'Scheduled');
      expect(page().isReadOnly, isFalse);
    });

    test('is read-only while the service provider holds the lock', () async {
      boot({..._weekly, 'source': 'ServiceProvider', 'isLockedByServiceProvider': true});
      await notifier.fetch(true);
      expect(page().isReadOnly, isTrue);
      expect(page().settings.source, ScheduledRebootSource.serviceProvider);
    });
  });

  group('setEnabled', () {
    test('turning on with no router time picks a time 02:00-05:00 (REQ-2)',
        () async {
      ScheduledRebootNotifier.defaultMinute = () => 157;
      boot(_off);
      await notifier.fetch(true);
      notifier.setEnabled(true);
      expect(page().settings.schedule.isEnabled, isTrue);
      expect(page().settings.schedule.timeMinutes, 157);
    });

    test('turning back on keeps the router time', () async {
      ScheduledRebootNotifier.defaultMinute = () => 157;
      boot(_weekly);
      await notifier.fetch(true);
      notifier.setEnabled(false);
      notifier.setEnabled(true);
      expect(page().settings.schedule.timeMinutes, 210);
    });

    test('the real default time is always inside 02:00-05:00', () {
      final seen = <int>{};
      for (var i = 0; i < 500; i++) {
        final m = realDefaultMinute();
        expect(m, inInclusiveRange(120, 299));
        seen.add(m);
      }
      expect(seen.length, greaterThan(1), reason: 'spread, not one fixed minute');
    });
  });

  group('save', () {
    test('writes the subscriber schedule the router expects', () async {
      boot(_off);
      await notifier.fetch(true);
      notifier.setSchedule(const ScheduledRebootSchedule(
        isEnabled: true,
        frequency: ScheduledRebootFrequency.selectedDays,
        timeMinutes: 135,
        daysOfWeek: [RebootDayOfWeek.friday, RebootDayOfWeek.monday],
      ));
      await notifier.save();
      expect(router.payloadsOf(JNAPAction.setScheduledRebootSettings), [
        {
          'isEnabled': true,
          'frequency': 'SelectedDays',
          'timeMinutes': 135,
          // Router order: Sunday first.
          'daysOfWeek': ['Monday', 'Friday'],
        }
      ]);
    });

    test('turning off sends only isEnabled', () async {
      boot(_weekly);
      await notifier.fetch(true);
      notifier.setEnabled(false);
      await notifier.save();
      expect(router.payloadsOf(JNAPAction.setScheduledRebootSettings), [
        {'isEnabled': false}
      ]);
    });

    test('monthly on the last day', () async {
      boot(_off);
      await notifier.fetch(true);
      notifier.setSchedule(const ScheduledRebootSchedule(
        isEnabled: true,
        frequency: ScheduledRebootFrequency.monthly,
        timeMinutes: 60,
        isLastDayOfMonth: true,
      ));
      await notifier.save();
      expect(router.payloadsOf(JNAPAction.setScheduledRebootSettings).single,
          {'isEnabled': true, 'frequency': 'Monthly', 'timeMinutes': 60, 'isLastDayOfMonth': true});
    });

    test('reports a schedule the service provider has locked', () async {
      boot(_weekly);
      router.refuses(JNAPAction.setScheduledRebootSettings,
          result: 'ErrorLockedByServiceProvider');
      await notifier.fetch(true);
      notifier.setEnabled(false);
      await expectLater(
          notifier.save(),
          throwsA(isA<JNAPError>().having(
              (e) => e.result, 'result', 'ErrorLockedByServiceProvider')));
    });
  });

  test('"Use my provider\'s schedule" asks the router to revert', () async {
    boot(_weekly);
    router.holds(JNAPAction.revertToServiceProviderSchedule, {});
    await notifier.fetch(true);
    await notifier.revertToServiceProviderSchedule();
    expect(router.actions, contains(JNAPAction.revertToServiceProviderSchedule));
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
