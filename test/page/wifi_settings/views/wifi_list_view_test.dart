import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/wifi_settings/_wifi_settings.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_state.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_view_provider.dart';
import 'package:privacy_gui/page/wifi_settings/views/wifi_list_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';
import '../../../mocks/_index.dart';
import '../../../mocks/wifi_view_notifier_mocks.dart';
import '../../../test_data/_index.dart';

// E2E tests locate the WiFi list's own controls by these (constitution 11.2,
// 11.3). The band and guest cards carry their own (main_wifi_card_test.dart,
// guest_wifi_card_test.dart).
void main() {
  late MockWiFiViewNotifier mockWiFiViewNotifier;
  late MockWifiListNotifier mockWiFiListNotifier;
  late MockWifiAdvancedSettingsNotifier mockWiFiAdvancedSettingsNotifier;

  final saved = WiFiState.fromMap(wifiListTestState);

  mockDependencyRegister();

  setUp(() {
    mockWiFiViewNotifier = MockWiFiViewNotifier();
    mockWiFiListNotifier = MockWifiListNotifier();
    mockWiFiAdvancedSettingsNotifier = MockWifiAdvancedSettingsNotifier();
    when(mockWiFiViewNotifier.build()).thenReturn(WiFiViewState());
    when(mockWiFiAdvancedSettingsNotifier.build()).thenReturn(
        WifiAdvancedSettingsState.fromMap(wifiAdvancedSettingsTestState));
  });

  // [edited] is the state the user is editing; the router broadcasts [saved].
  Future<void> pumpList(WidgetTester tester, WiFiState edited) async {
    await tester.binding.setSurfaceSize(const Size(1280, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    when(mockWiFiListNotifier.build()).thenReturn(edited);
    when(mockWiFiListNotifier.fetch()).thenAnswer((_) async => saved);
    await tester.pumpWidget(testableSingleRoute(
      overrides: [
        wifiViewProvider.overrideWith(() => mockWiFiViewNotifier),
        wifiListProvider.overrideWith(() => mockWiFiListNotifier),
        wifiAdvancedProvider
            .overrideWith(() => mockWiFiAdvancedSettingsNotifier),
      ],
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      child: const WiFiListView(),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a test turns Quick Setup on by its identifier', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpList(tester, saved);

    final found = identifierCounts(['wifi-quick-setup']);
    await tester.tap(find.bySemanticsIdentifier('wifi-quick-setup'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found, {'wifi-quick-setup': 1});
    verify(mockWiFiListNotifier.setSimpleMode(true)).called(1);
  });

  group('the save confirmation', () {
    const ids = ['wifi-save-cancel', 'wifi-save-ok'];
    final edited = saved.copyWith(
      mainWiFi: [
        saved.mainWiFi.first.copyWith(ssid: 'MyNewWiFi'),
        ...saved.mainWiFi.skip(1),
      ],
    );

    testWidgets('a test answers it by identifiers', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpList(tester, edited);

      await tester.tap(find.bySemanticsIdentifier('page-save'));
      await tester.pumpAndSettle();
      final shown = identifierCounts(ids);
      await tester.tap(find.bySemanticsIdentifier('wifi-save-cancel'));
      await tester.pumpAndSettle();
      final left = identifierCounts(ids);
      semantics.dispose();

      expect(shown.values, everyElement(1), reason: '$shown');
      expect(left.values, everyElement(0), reason: '$left');
      verifyNever(mockWiFiListNotifier.save());
    });
  });
}
