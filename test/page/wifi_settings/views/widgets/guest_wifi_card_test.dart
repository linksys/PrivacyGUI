import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/di.dart';
import 'package:privacy_gui/page/wifi_settings/providers/guest_wifi_item.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_list_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_state.dart';
import 'package:privacy_gui/page/wifi_settings/views/widgets/guest_wifi_card.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/_index.dart';
import '../../../../test_data/_index.dart';

const _ids = ['wifi-guest-enable', 'wifi-guest-name', 'wifi-guest-password'];

// E2E tests locate the guest network's controls by these (constitution 11.2,
// 11.3). The list shows one guest card, so they are fixed.
void main() {
  late MockWifiListNotifier mockNotifier;
  final state = WiFiState.fromMap(wifiListTestState);
  final enabled = state.guestWiFi.copyWith(isEnabled: true);

  mockDependencyRegister();

  setUp(() {
    mockNotifier = MockWifiListNotifier();
    when(mockNotifier.build()).thenReturn(state);
    when(getIt.get<ServiceHelper>().isSupportGuestNetwork(any))
        .thenReturn(true);
  });

  Future<void> pumpCard(WidgetTester tester, GuestWiFiItem guest) async {
    await tester.pumpWidget(testableSingleRoute(
      overrides: [wifiListProvider.overrideWith(() => mockNotifier)],
      locale: const Locale('en'),
      config: LinksysRouteConfig(noNaviRail: true),
      child: GuestWiFiCard(state: guest),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a test turns the guest network off by its identifier',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCard(tester, enabled);

    final found = identifierCounts(_ids);
    await tester.tap(find.bySemanticsIdentifier('wifi-guest-enable'));
    await tester.pumpAndSettle();
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(found.values, everyElement(1), reason: '$found');
    verify(mockNotifier.setWiFiEnabled(false)).called(1);
  });

  testWidgets('the name card opens the name modal', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCard(tester, enabled);

    await tester.tap(find.bySemanticsIdentifier('wifi-guest-name'));
    await tester.pumpAndSettle();
    final field = identifierCounts(['wifi-ssid-name-input']);
    semantics.dispose();

    expect(field, {'wifi-ssid-name-input': 1});
  });

  testWidgets('a guest network that is off shows only its switch',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCard(tester, enabled.copyWith(isEnabled: false));

    final found = identifierCounts(_ids);
    semantics.dispose();

    expect(found, {
      'wifi-guest-enable': 1,
      'wifi-guest-name': 0,
      'wifi-guest-password': 0,
    });
  });
}
