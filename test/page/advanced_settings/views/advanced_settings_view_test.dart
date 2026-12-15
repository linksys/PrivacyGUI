import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/advanced_settings/advanced_settings_view.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_provider.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_home_state.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/screen.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../mocks/dashboard_home_notifier_mocks.dart';
import '../../../test_data/dashboard_home_test_state.dart';

const _ids = [
  'advanced-settings-internet',
  'advanced-settings-local-network',
  'advanced-settings-static-routing',
  'advanced-settings-administration',
  'advanced-settings-firewall',
  'advanced-settings-dmz',
  'advanced-settings-apps-gaming',
];

// E2E tests open each Advanced Settings page by these (constitution 11.2,
// 11.3), on the desktop grid and the mobile list alike.
void main() {
  late MockDashboardHomeNotifier mockDashboardHome;

  mockDependencyRegister();

  setUp(() {
    mockDashboardHome = MockDashboardHomeNotifier();
  });

  Future<Map<String, int>> idsOn(
      WidgetTester tester, ScreenSize screen, Map<String, dynamic> home) async {
    when(mockDashboardHome.build())
        .thenReturn(DashboardHomeState.fromMap(home));
    final semantics = tester.ensureSemantics();
    await tester.setScreenSize(screen);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      child: const AdvancedSettingsView(),
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      overrides: [
        dashboardHomeProvider.overrideWith(() => mockDashboardHome),
      ],
    ));
    await tester.pumpAndSettle();
    final found = identifierCounts(_ids);
    semantics.dispose();
    return found;
  }

  for (final screen in [device480w, device1440w]) {
    testWidgets('each page has its card at ${screen.width.toInt()}w',
        (tester) async {
      final found = await idsOn(tester, screen, dashboardHomeStateData);

      expect(found.values, everyElement(1), reason: '$found');
    });
  }

  // An identifier does not change with state (constitution 11.3): the cards
  // that bridge mode disables keep theirs.
  testWidgets('a card disabled in bridge mode keeps its identifier',
      (tester) async {
    final found =
        await idsOn(tester, device1440w, dashboardHomeStateDataInBridge);

    expect(found.values, everyElement(1), reason: '$found');
  });
}
