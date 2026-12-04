import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/instant_device/providers/device_list_provider.dart';
import 'package:privacy_gui/page/instant_device/providers/device_list_state.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_provider.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_state.dart';
import 'package:privacy_gui/page/wifi_settings/_wifi_settings.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_state.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_view_provider.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';
import '../../../mocks/_index.dart';
import '../../../mocks/wifi_view_notifier_mocks.dart';
import '../../../test_data/_index.dart';

const _tabIds = [
  'wifi-tab-list',
  'wifi-tab-advanced',
  'wifi-tab-mac-filtering',
];

// E2E tests switch the WiFi page's tabs by these (constitution 11.2, 11.3).
// A raw Tab takes no identifier, so each is wrapped (issue #1937,
// Precedents).
void main() {
  late MockWiFiViewNotifier mockWiFiViewNotifier;
  late MockWifiListNotifier mockWiFiListNotifier;
  late MockWifiAdvancedSettingsNotifier mockWiFiAdvancedSettingsNotifier;
  late MockInstantPrivacyNotifier mockInstantPrivacyNotifier;
  late MockDeviceListNotifier mockDeviceListNotifier;

  final wifi = WiFiState.fromMap(wifiListTestState);
  final advanced =
      WifiAdvancedSettingsState.fromMap(wifiAdvancedSettingsTestState);
  final privacy = InstantPrivacyState.fromMap(instantPrivacyTestState);

  mockDependencyRegister();

  setUp(() {
    mockWiFiViewNotifier = MockWiFiViewNotifier();
    mockWiFiListNotifier = MockWifiListNotifier();
    mockWiFiAdvancedSettingsNotifier = MockWifiAdvancedSettingsNotifier();
    mockInstantPrivacyNotifier = MockInstantPrivacyNotifier();
    mockDeviceListNotifier = MockDeviceListNotifier();

    when(mockWiFiViewNotifier.build()).thenReturn(WiFiViewState());
    when(mockWiFiListNotifier.build()).thenReturn(wifi);
    when(mockWiFiListNotifier.fetch()).thenAnswer((_) async => wifi);
    when(mockWiFiAdvancedSettingsNotifier.build()).thenReturn(advanced);
    when(mockWiFiAdvancedSettingsNotifier.fetch(any))
        .thenAnswer((_) async => advanced);
    when(mockInstantPrivacyNotifier.build()).thenReturn(privacy);
    when(mockInstantPrivacyNotifier.fetch(fetchRemote: anyNamed('fetchRemote')))
        .thenAnswer((_) async => privacy);
    when(mockInstantPrivacyNotifier.doPolling()).thenAnswer((_) async {});
    when(mockDeviceListNotifier.build())
        .thenReturn(DeviceListState.fromMap(instantPrivacyDeviceListTestState));
  });

  testWidgets('a test switches tabs by identifiers', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(1280, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      overrides: [
        wifiViewProvider.overrideWith(() => mockWiFiViewNotifier),
        wifiListProvider.overrideWith(() => mockWiFiListNotifier),
        wifiAdvancedProvider
            .overrideWith(() => mockWiFiAdvancedSettingsNotifier),
        instantPrivacyProvider.overrideWith(() => mockInstantPrivacyNotifier),
        deviceListProvider.overrideWith(() => mockDeviceListNotifier),
      ],
      locale: const Locale('en'),
      child: const WiFiMainView(),
    ));
    await tester.pumpAndSettle();

    final tabs = identifierCounts(_tabIds);
    final onList = identifierCounts(['wifi-quick-setup']);
    await tester.tap(find.bySemanticsIdentifier('wifi-tab-advanced'));
    await tester.pumpAndSettle();
    final onAdvanced = identifierCounts(['wifi-advanced-dfs']);
    await tester.tap(find.bySemanticsIdentifier('wifi-tab-mac-filtering'));
    await tester.pumpAndSettle();
    final onMacFiltering = identifierCounts(['mac-filter-enable']);
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(tabs.values, everyElement(1), reason: '$tabs');
    expect(onList, {'wifi-quick-setup': 1});
    expect(onAdvanced, {'wifi-advanced-dfs': 1});
    expect(onMacFiltering, {'mac-filter-enable': 1});
  });
}
