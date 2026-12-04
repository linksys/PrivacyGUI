import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/wifi_settings/_wifi_settings.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_state.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_view_provider.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';
import '../../../mocks/_index.dart';
import '../../../mocks/wifi_view_notifier_mocks.dart';
import '../../../test_data/_index.dart';

const _switchIds = [
  'wifi-advanced-client-steering',
  'wifi-advanced-node-steering',
  'wifi-advanced-dfs',
  'wifi-advanced-mlo',
  'wifi-advanced-iptv',
];

// E2E tests locate the advanced settings' controls by these (constitution
// 11.2, 11.3). The first four are 2.x's.
void main() {
  late MockWiFiViewNotifier mockWiFiViewNotifier;
  late MockWifiListNotifier mockWiFiListNotifier;
  late MockWifiAdvancedSettingsNotifier mockNotifier;

  // Every setting is on, IPTV included.
  final allOn = WifiAdvancedSettingsState.fromMap(
      wifiAdvancedSettingsIptvEnabledTestState);

  mockDependencyRegister();

  setUp(() {
    mockWiFiViewNotifier = MockWiFiViewNotifier();
    mockWiFiListNotifier = MockWifiListNotifier();
    mockNotifier = MockWifiAdvancedSettingsNotifier();
    when(mockWiFiViewNotifier.build()).thenReturn(WiFiViewState());
    when(mockWiFiListNotifier.build())
        .thenReturn(WiFiState.fromMap(wifiListTestState));
  });

  // [edited] is what the user is editing; the router reports [saved].
  Future<void> pumpView(
    WidgetTester tester, {
    required WifiAdvancedSettingsState edited,
    required WifiAdvancedSettingsState saved,
  }) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    when(mockNotifier.build()).thenReturn(edited);
    when(mockNotifier.fetch(any)).thenAnswer((_) async => saved);
    await tester.pumpWidget(testableSingleRoute(
      overrides: [
        wifiViewProvider.overrideWith(() => mockWiFiViewNotifier),
        wifiListProvider.overrideWith(() => mockWiFiListNotifier),
        wifiAdvancedProvider.overrideWith(() => mockNotifier),
      ],
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      child: const WifiAdvancedSettingsView(),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a test turns a setting off by its identifier', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpView(tester, edited: allOn, saved: allOn);

    final found = identifierCounts([..._switchIds, 'wifi-advanced-dfs-info']);
    await tester.tap(find.bySemanticsIdentifier('wifi-advanced-iptv'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
    verify(mockNotifier.setIptvEnabled(false)).called(1);
  });

  // The identifier is on the DFS description; its link is the node under it
  // that a tap acts on, as a browser shows it (AppStyledText).
  testWidgets('the DFS link inside its identifier opens the DFS explanation',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpView(tester, edited: allOn, saved: allOn);

    final link = find.semantics.descendant(
      of: find.semantics
          .byPredicate((node) => node.identifier == 'wifi-advanced-dfs-info'),
      matching: find.semantics.byPredicate(
          (node) => node.getSemanticsData().hasAction(SemanticsAction.tap)),
    );
    final links = link.evaluate().length;
    tester.semantics.tap(link);
    await tester.pumpAndSettle();
    final ok = identifierCounts(['dialog-ok']);
    await tester.tap(find.bySemanticsIdentifier('dialog-ok'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(links, 1);
    expect(ok, {'dialog-ok': 1});
    expect(find.byType(AlertDialog), findsNothing);
  });

  group('the DFS confirmation', () {
    const ids = ['wifi-advanced-dfs-cancel', 'wifi-advanced-dfs-ok'];

    testWidgets('a test answers it by identifiers', (tester) async {
      final semantics = tester.ensureSemantics();
      // Turning DFS on asks first.
      await pumpView(
        tester,
        edited: allOn,
        saved: allOn.copyWith(isDFSEnabled: false),
      );

      await tester.tap(find.bySemanticsIdentifier('page-save'));
      await tester.pumpAndSettle();
      final shown = identifierCounts(ids);
      await tester.tap(find.bySemanticsIdentifier('wifi-advanced-dfs-cancel'));
      await tester.pumpAndSettle();
      final left = identifierCounts(ids);
      semantics.dispose();

      expect(shown.values, everyElement(1), reason: '$shown');
      expect(left.values, everyElement(0), reason: '$left');
      verifyNever(mockNotifier.save());
    });
  });
}
