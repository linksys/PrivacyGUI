import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/di.dart';
import 'package:privacy_gui/page/advanced_settings/advanced_settings_view.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_provider.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_state.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/test_responsive_widget.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/dashboard_home_notifier_mocks.dart';
import '../../../../test_data/dashboard_home_test_state.dart';
import '../../../../common/di.dart';

void main() {
  late DashboardHomeNotifier mockDashboardHomeNotifier;

  mockDependencyRegister();
  ServiceHelper mockServiceHelper = getIt.get<ServiceHelper>();
  setUp(() {
    mockDashboardHomeNotifier = MockDashboardHomeNotifier();
  });

  testLocalizations('AdvancedSettings - init', (tester, locale) async {
    when(mockDashboardHomeNotifier.build())
        .thenReturn(DashboardHomeState.fromMap(dashboardHomeStateData));
    final widget = testableSingleRoute(
      config: LinksysRouteConfig(column: ColumnGrid(column: 9)),
      overrides: [
        dashboardHomeProvider.overrideWith(() => mockDashboardHomeNotifier),
      ],
      locale: locale,
      child: const AdvancedSettingsView(),
    );
    await tester.pumpWidget(widget);
  });

  testLocalizations('AdvancedSettings - birdge mode', (tester, locale) async {
    when(mockDashboardHomeNotifier.build())
        .thenReturn(DashboardHomeState.fromMap(dashboardHomeStateDataInBridge));
    final widget = testableSingleRoute(
      config: LinksysRouteConfig(column: ColumnGrid(column: 9)),
      overrides: [
        dashboardHomeProvider.overrideWith(() => mockDashboardHomeNotifier),
      ],
      locale: locale,
      child: const AdvancedSettingsView(),
    );
    await tester.pumpWidget(widget);
  });

  testLocalizations('AdvancedSettings - with Schedules', (tester, locale) async {
    when(mockDashboardHomeNotifier.build())
        .thenReturn(DashboardHomeState.fromMap(dashboardHomeStateData));
    when(mockServiceHelper.isSupportScheduledReboot()).thenReturn(true);
    addTearDown(() =>
        when(mockServiceHelper.isSupportScheduledReboot()).thenReturn(false));
    final widget = testableSingleRoute(
      config: LinksysRouteConfig(column: ColumnGrid(column: 9)),
      overrides: [
        dashboardHomeProvider.overrideWith(() => mockDashboardHomeNotifier),
      ],
      locale: locale,
      child: const AdvancedSettingsView(),
    );
    await tester.pumpWidget(widget);
    await tester.pumpAndSettle();
    expect(find.text(lookupAppLocalizations(locale).schedules), findsOneWidget);
  });
}
