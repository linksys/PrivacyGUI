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

void main() {
  late MockScheduledRebootNotifier mockNotifier;

  mockDependencyRegister();

  setUp(() {
    mockNotifier = MockScheduledRebootNotifier();
    final state = ScheduledRebootState(
        settings: ScheduledRebootSettings.fromMap(const {
      'isEnabled': true,
      'frequency': 'Daily',
      'timeMinutes': 165,
      'source': 'ServiceProvider',
      'nextRebootLocalTime': '2026-11-20T02:45',
    }));
    when(mockNotifier.build()).thenReturn(state);
    when(mockNotifier.fetch(any)).thenAnswer((_) async => state);
  });

  testLocalizations('Schedules - scheduled reboot item', (tester, locale) async {
    await tester.pumpWidget(testableSingleRoute(
      child: const SchedulesView(),
      config: LinksysRouteConfig(column: ColumnGrid(column: 9)),
      locale: locale,
      overrides: [scheduledRebootProvider.overrideWith(() => mockNotifier)],
    ));
    await tester.pumpAndSettle();
    expect(find.text(lookupAppLocalizations(locale).scheduledReboot),
        findsOneWidget);
    // AC-17: the item has its own switch.
    expect(find.bySemanticsIdentifier('schedules-reboot-toggle'), findsOneWidget);
  });
}
