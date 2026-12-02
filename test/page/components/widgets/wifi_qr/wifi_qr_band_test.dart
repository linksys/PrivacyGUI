import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/components/widgets/wifi_qr/wifi_qr_band.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_item.dart';
import 'package:privacy_gui/util/wifi_credential.dart';

/// Lower-case words and digits joined by single hyphens (constitution 11.3).
final _kebabCase = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

WiFiQRBand _band(String label) => WiFiQRBand(
      label: label,
      credential: WiFiCredential(
          ssid: 'Home', password: 'secret', type: SecurityType.wpa),
    );

// WiFiQRCards builds each band card's identifiers on this key (constitution
// 11.3). WiFi Settings and setup spell the same band differently, and an E2E
// test finds the card by the band, whichever surface shows it.
void main() {
  group('WiFiQRBand.identifierKey', () {
    test('is the same band key in WiFi Settings and in setup', () {
      expect(
        {
          for (final label in const [
            // WiFi Settings: the radio's band name.
            '2.4GHz', '5GHz', '5GHz_2', '6GHz',
            // Setup: PnpSetupView's band labels.
            '2.4 GHz', '5 GHz', '5 GHz-2', '6 GHz',
          ])
            label: _band(label).identifierKey,
        },
        {
          '2.4GHz': '2-4ghz',
          '5GHz': '5ghz',
          '5GHz_2': '5ghz-2',
          '6GHz': '6ghz',
          '2.4 GHz': '2-4ghz',
          '5 GHz': '5ghz',
          '5 GHz-2': '5ghz-2',
          '6 GHz': '6ghz',
        },
      );
    });

    test('is kebab case and different for every radio', () {
      final keys = [
        for (final radio in WifiRadioBand.values)
          _band(radio.bandName).identifierKey,
      ];

      expect(keys, everyElement(matches(_kebabCase)));
      expect(keys.toSet(), hasLength(keys.length));
    });
  });
}
