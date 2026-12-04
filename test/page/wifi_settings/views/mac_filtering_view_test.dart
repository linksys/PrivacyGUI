import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/instant_device/providers/device_list_provider.dart';
import 'package:privacy_gui/page/instant_device/providers/device_list_state.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_provider.dart';
import 'package:privacy_gui/page/instant_privacy/providers/instant_privacy_state.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_view_provider.dart';
import 'package:privacy_gui/page/wifi_settings/views/mac_filtering_view.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/di.dart';
import '../../../common/semantics_identifiers.dart';
import '../../../common/testable_router.dart';
import '../../../mocks/_index.dart';
import '../../../mocks/wifi_view_notifier_mocks.dart';
import '../../../test_data/_index.dart';

// E2E tests locate MAC Filtering's controls by these (constitution 11.2,
// 11.3). `mac-filter-enable` is 2.x's.
void main() {
  late MockInstantPrivacyNotifier mockPrivacyNotifier;
  late MockDeviceListNotifier mockDeviceListNotifier;
  late MockWiFiViewNotifier mockWiFiViewNotifier;
  final off = InstantPrivacyState.fromMap(instantPrivacyTestState);

  mockDependencyRegister();

  setUp(() {
    mockPrivacyNotifier = MockInstantPrivacyNotifier();
    mockDeviceListNotifier = MockDeviceListNotifier();
    mockWiFiViewNotifier = MockWiFiViewNotifier();
    when(mockPrivacyNotifier.build()).thenReturn(off);
    when(mockPrivacyNotifier.fetch(fetchRemote: anyNamed('fetchRemote')))
        .thenAnswer((_) async => off);
    when(mockPrivacyNotifier.doPolling()).thenAnswer((_) async {});
    when(mockDeviceListNotifier.build())
        .thenReturn(DeviceListState.fromMap(instantPrivacyDeviceListTestState));
    when(mockWiFiViewNotifier.build()).thenReturn(WiFiViewState());
  });

  testWidgets('a test turns MAC filtering on by its identifier',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(1280, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      overrides: [
        instantPrivacyProvider.overrideWith(() => mockPrivacyNotifier),
        deviceListProvider.overrideWith(() => mockDeviceListNotifier),
        wifiViewProvider.overrideWith(() => mockWiFiViewNotifier),
      ],
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      child: const MacFilteringView(),
    ));
    await tester.pumpAndSettle();

    final found = identifierCounts(['mac-filter-enable', 'mac-filter-devices']);
    await tester.tap(find.bySemanticsIdentifier('mac-filter-enable'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(off.settings.mode, MacFilterMode.disabled);
    expect(found.values, everyElement(1), reason: '$found');
    verify(mockPrivacyNotifier.setAccess(MacFilterMode.deny)).called(1);
  });
}
