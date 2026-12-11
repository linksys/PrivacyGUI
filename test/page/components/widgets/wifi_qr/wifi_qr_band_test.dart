import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/components/widgets/wifi_qr/wifi_qr_band.dart';
import 'package:privacy_gui/util/identifier_keys.dart';
import 'package:privacy_gui/util/wifi_credential.dart';

WiFiQRBand _band(String label) => WiFiQRBand(
      label: label,
      credential: WiFiCredential(
          ssid: 'Home', password: 'secret', type: SecurityType.wpa),
    );

// WiFiQRCards builds each band card's identifiers on this key (constitution
// 11.3). The band's other controls, in WiFi Settings and in setup, take the
// same key from bandIdentifierKey, so an E2E test finds a band's QR card and
// its other controls by one key.
void main() {
  group('WiFiQRBand.identifierKey', () {
    test('is the band key of its label', () {
      for (final label in const ['2.4GHz', '5 GHz-2', '6GHz']) {
        expect(_band(label).identifierKey, bandIdentifierKey(label));
      }
    });
  });
}
