import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/admin/providers/system_info_data_provider.dart';
import 'package:privacy_gui/page/dashboard/views/components/usp_system_status_card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../../mocks/provider_overrides/mock_dashboard_cards.dart';
import '../../../../mocks/test_data/system_info_test_data.dart';
import '../../../../mocks/test_data/system_monitor_test_data.dart';

final _testTheme = AppTheme.create(
  brightness: Brightness.light,
  seedColor: Colors.blue,
  designThemeBuilder: (c) => CustomDesignTheme.fromJson({'style': 'flat'}),
);

// The reporter's M60 in #1144: MemTotal 422528 kB, MemFree 88248 kB. Total −
// Free reads 79% by counting reclaimable cache as used; the router's own
// MemUtilization read 63% that boot.
const _totalKb = 422528;
const _freeKb = 88248;

Widget _card({required int? memoryUtilization}) => ProviderScope(
      overrides: cardOverrides(
        systemInfoData: SystemInfoData(
          model: SystemInfoTestData.create(
            totalMemory: _totalKb,
            freeMemory: _freeKb,
            memoryUtilization: memoryUtilization,
          ),
        ),
        systemMonitorState: SystemMonitorTestData.state([
          SystemMonitorTestData.snapshot(
            memoryPercent: memoryUtilization,
            totalMemoryKb: _totalKb,
            freeMemoryKb: _freeKb,
          ),
        ]),
      ),
      child: MaterialApp(
        theme: _testTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: SizedBox(width: 400, height: 520, child: UspSystemStatusCard()),
        ),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('UspSystemStatusCard Monitor tab — memory (#1144)', () {
    testWidgets('shows the router\'s MemUtilization, not Total − Free',
        (tester) async {
      await tester.pumpWidget(_card(memoryUtilization: 63));
      await tester.pumpAndSettle();

      expect(find.text('63%'), findsOneWidget); // the gauge
      expect(find.text('79%'), findsNothing);
      // 422528 × 63 / 100 = 266193 KB used, of 422528 KB.
      expect(find.text('260 MB / 413 MB used'), findsOneWidget);
      expect(find.text('Memory: 63%'), findsOneWidget); // the legend
    });

    testWidgets('reads -- when the router does not report MemUtilization',
        (tester) async {
      await tester.pumpWidget(_card(memoryUtilization: null));
      await tester.pumpAndSettle();

      expect(find.text('--'), findsOneWidget); // the gauge
      expect(find.text('79%'), findsNothing);
      expect(find.text('-- / 413 MB used'), findsOneWidget);
      expect(find.text('Memory: --%'), findsOneWidget); // the legend
    });
  });
}
