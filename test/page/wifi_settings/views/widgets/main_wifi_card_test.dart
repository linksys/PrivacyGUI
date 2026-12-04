import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/page/components/widgets/wifi_qr/wifi_qr_band.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_item.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_list_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_state.dart';
import 'package:privacy_gui/page/wifi_settings/views/widgets/main_wifi_card.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/util/wifi_credential.dart';

import '../../../../common/di.dart';
import '../../../../common/semantics_identifiers.dart';
import '../../../../common/testable_router.dart';
import '../../../../mocks/_index.dart';
import '../../../../test_data/_index.dart';

/// What a band's card shows while the band is on, keyed by [band].
List<String> _cardIds(String band) => [
      'wifi-enable-$band',
      'wifi-name-$band',
      'wifi-password-$band',
      'wifi-security-mode-$band',
      'wifi-mode-$band',
      'wifi-broadcast-$band',
      'wifi-channel-width-$band',
      'wifi-channel-$band',
    ];

void main() {
  group('wifiBandIdentifierKey', () {
    test('is the band name in lower case, each other run of symbols a hyphen',
        () {
      expect(wifiBandIdentifierKey(WifiRadioBand.radio_24), '2-4ghz');
      expect(wifiBandIdentifierKey(WifiRadioBand.radio_5_1), '5ghz');
      expect(wifiBandIdentifierKey(WifiRadioBand.radio_5_2), '5ghz-2');
      expect(wifiBandIdentifierKey(WifiRadioBand.radio_6), '6ghz');
    });

    // WiFi Settings' QR cards are built with the band name as their label, so
    // a band's card and its QR card carry one key.
    test('is the key the band\'s QR card gets', () {
      for (final band in WifiRadioBand.values) {
        final qrBand = WiFiQRBand(
          label: band.bandName,
          credential: const WiFiCredential(
              ssid: 'ssid', password: 'password', type: SecurityType.wpa),
        );
        expect(wifiBandIdentifierKey(band), qrBand.identifierKey,
            reason: band.bandName);
      }
    });
  });

  // E2E tests locate a band's controls by these (constitution 11.2, 11.3).
  // The list shows one card per band, so each identifier ends in the band's
  // key.
  group('MainWiFiCard identifiers', () {
    late MockWifiListNotifier mockNotifier;
    final state = WiFiState.fromMap(wifiListTestState);
    final radios = state.mainWiFi;

    mockDependencyRegister();

    setUp(() {
      mockNotifier = MockWifiListNotifier();
      when(mockNotifier.build()).thenReturn(state);
    });

    Future<void> pumpCards(WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testableSingleRoute(
        overrides: [wifiListProvider.overrideWith(() => mockNotifier)],
        locale: const Locale('en'),
        config: LinksysRouteConfig(noNaviRail: true),
        child: SingleChildScrollView(
          child: Column(children: [
            for (final radio in radios)
              MainWiFiCard(radio: radio, canBeDisable: true),
          ]),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('each band\'s controls carry the band\'s key', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpCards(tester);

      final ids = [..._cardIds('2-4ghz'), ..._cardIds('5ghz')];
      final found = identifierCounts(ids);
      await tester.tap(find.bySemanticsIdentifier('wifi-enable-5ghz'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('wifi-broadcast-2-4ghz'));
      await tester.pumpAndSettle();
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(radios.map((e) => e.radioID),
          [WifiRadioBand.radio_24, WifiRadioBand.radio_5_1]);
      expect(found.values, everyElement(1), reason: '$found');
      verify(mockNotifier.setWiFiEnabled(false, WifiRadioBand.radio_5_1))
          .called(1);
      verify(mockNotifier.setEnableBoardcast(false, WifiRadioBand.radio_24))
          .called(1);
    });

    testWidgets('a band\'s setting card opens its dialog', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpCards(tester);

      await tester.tap(find.bySemanticsIdentifier('wifi-channel-5ghz'));
      await tester.pumpAndSettle();
      final channelList = identifierCounts(['wifi-channel']);
      semantics.dispose();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(channelList, {'wifi-channel': 1});
    });
  });
}
