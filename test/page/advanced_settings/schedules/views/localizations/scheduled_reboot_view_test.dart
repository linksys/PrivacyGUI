import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/models/scheduled_reboot_settings.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/advanced_settings/_advanced_settings.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../../common/test_responsive_widget.dart';
import '../../../../../common/testable_router.dart';
import '../../../../../common/di.dart';
import '../../../../../mocks/scheduled_reboot_notifier_mocks.dart';

ScheduledRebootState _state(Map<String, dynamic> map) =>
    ScheduledRebootState(settings: ScheduledRebootSettings.fromMap(map));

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

void main() {
  late MockScheduledRebootNotifier mockNotifier;

  mockDependencyRegister();

  void holds(Map<String, dynamic> map) {
    when(mockNotifier.build()).thenReturn(_state(map));
    when(mockNotifier.fetch(any)).thenAnswer((_) async => _state(map));
  }

  setUp(() {
    mockNotifier = MockScheduledRebootNotifier();
  });

  Future<void> pump(WidgetTester tester, locale) async {
    await tester.pumpWidget(testableSingleRoute(
      child: const ScheduledRebootView(),
      config: LinksysRouteConfig(column: ColumnGrid(column: 9)),
      locale: locale,
      overrides: [scheduledRebootProvider.overrideWith(() => mockNotifier)],
    ));
    await tester.pumpAndSettle();
  }

  testLocalizations('Scheduled reboot - weekly, completed',
      (tester, locale) async {
    holds(_weekly);
    await pump(tester, locale);
    final l = lookupAppLocalizations(locale);
    expect(find.text(l.scheduledRebootPoweredOffNote), findsOneWidget);
    expect(find.text(l.scheduledRebootUseProviderSchedule), findsOneWidget);
    expect(find.text(l.scheduledRebootManaged), findsNothing);
  });

  testLocalizations('Scheduled reboot - selected days, skipped',
      (tester, locale) async {
    holds({
      ..._weekly,
      'frequency': 'SelectedDays',
      'daysOfWeek': ['Monday', 'Wednesday', 'Friday'],
      'lastOutcome': 'Skipped',
      'lastOutcomeDetail': 'daily_limit',
    });
    await pump(tester, locale);
    // The reason is shown under the outcome, in the same row.
    expect(
        find.textContaining(
            lookupAppLocalizations(locale).scheduledRebootDetailDailyLimit),
        findsOneWidget);
  });

  testLocalizations('Scheduled reboot - not completed, Wi-Fi late',
      (tester, locale) async {
    holds({
      ..._weekly,
      'lastOutcome': 'NotCompleted',
      'lastOutcomeDetail': 'wifi,node:9D568C2D-3EC4-43AF-9AE8-741213323974',
    });
    await pump(tester, locale);
    expect(
        find.textContaining(
            lookupAppLocalizations(locale).scheduledRebootDetailWifi),
        findsOneWidget);
  });

  testLocalizations('Scheduled reboot - not completed, satellite Wi-Fi late',
      (tester, locale) async {
    holds({
      ..._weekly,
      'lastOutcome': 'NotCompleted',
      'lastOutcomeDetail': 'wifi:9D568C2D-3EC4-43AF-9AE8-741213323974',
    });
    await pump(tester, locale);
    expect(
        find.textContaining(
            lookupAppLocalizations(locale).scheduledRebootDetailWifi),
        findsOneWidget);
  });

  testLocalizations(
      'Scheduled reboot - not completed, node missing and satellite Wi-Fi late',
      (tester, locale) async {
    holds({
      ..._weekly,
      'lastOutcome': 'NotCompleted',
      'lastOutcomeDetail':
          'node:9D568C2D-3EC4-43AF-9AE8-741213323974,wifi:11111111-2222-3333-4444-555555555555',
    });
    await pump(tester, locale);
    final l = lookupAppLocalizations(locale);
    expect(find.textContaining(l.scheduledRebootDetailNodes), findsOneWidget);
    expect(find.textContaining(l.scheduledRebootDetailWifi), findsNothing);
  });

  testLocalizations('Scheduled reboot - off', (tester, locale) async {
    holds(const {
      'isEnabled': false,
      'source': 'None',
      'isLockedByServiceProvider': false,
      'canUseServiceProviderSchedule': false,
    });
    await pump(tester, locale);
    expect(find.text(lookupAppLocalizations(locale).scheduledRebootFrequency),
        findsNothing);
  });

  testLocalizations('Scheduled reboot - managed by the service provider',
      (tester, locale) async {
    holds({
      ..._weekly,
      'source': 'ServiceProvider',
      'isLockedByServiceProvider': true,
      'canUseServiceProviderSchedule': false,
      'lastRebootReason': 'ServiceProvider',
    });
    await pump(tester, locale);
    final l = lookupAppLocalizations(locale);
    expect(find.text(l.scheduledRebootManaged), findsOneWidget);
    expect(find.text(l.scheduledRebootUseProviderSchedule), findsNothing);
  });
}
