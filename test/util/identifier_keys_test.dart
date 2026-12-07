// The keys in util/identifier_keys.dart that tell repeated controls apart in
// their identifiers (constitution 11.3). An E2E test works each key out from
// the data it set up, so every value here is one a test relies on.

import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_item.dart';
import 'package:privacy_gui/util/identifier_keys.dart';

/// Lower-case words and digits joined by single hyphens (constitution 11.3).
final _kebabCase = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

void main() {
  group('identifierSlug', () {
    test('lower-cases the text and joins its words with hyphens', () {
      expect(identifierSlug('2.4GHz'), '2-4ghz');
      expect(identifierSlug('Ethernet'), 'ethernet');
      expect(identifierSlug('  My Wi-Fi!  '), 'my-wi-fi');
    });

    test('leaves nothing of a text with no Latin letter or digit', () {
      expect(identifierSlug('家裡'), '');
    });
  });

  group('macIdentifierKey', () {
    test('is the MAC\'s hex digits, in lower case', () {
      expect(macIdentifierKey('A4:83:E7:0B:1C:2D'), 'a483e70b1c2d');
    });

    test('reads a MAC written with hyphens as the same key', () {
      expect(macIdentifierKey('a4-83-e7-0b-1c-2d'), 'a483e70b1c2d');
    });

    test('is empty for no MAC', () {
      expect(macIdentifierKey(''), '');
    });
  });

  group('nameIdentifierKey', () {
    test('is an ASCII name in kebab case', () {
      expect(nameIdentifierKey('Linksys03041'), 'linksys03041');
      expect(nameIdentifierKey('Linksys03041-guest'), 'linksys03041-guest');
      expect(nameIdentifierKey('My Wi-Fi 5G!'), 'my-wi-fi-5g');
    });

    // Kebab case would keep only the Latin letters and digits of a name with
    // other characters, and two such names can share those. These values are
    // worked out outside Dart, with Python's hashlib, so they are the ones an
    // E2E test's Node crypto gives.
    test(
        'is 8 hex digits of the SHA-256 of the name\'s UTF-8 bytes when it '
        'has a non-ASCII character', () {
      expect(nameIdentifierKey('家裡'), '1e49c458');
      expect(nameIdentifierKey('陳家_WiFi'), '04560a8b');
      expect(nameIdentifierKey('訪客_WiFi'), '877149e4');
      expect(nameIdentifierKey('家裡5G'), 'd7e0759e');
      expect(nameIdentifierKey('客廳5G'), '10cd3728');
    });

    test(
        'is 8 hex digits of the SHA-256 of the name\'s UTF-8 bytes when kebab '
        'case leaves nothing', () {
      expect(nameIdentifierKey('___'), 'bda25155');
    });

    // UTF-8 in hex took 6 characters for each CJK character, with no bound.
    test('is 8 characters long however long a non-ASCII name is', () {
      expect(nameIdentifierKey('家' * 32), hasLength(8));
    });

    // A router that reports no guest network leaves its name empty.
    test('is none for no name at all', () {
      expect(nameIdentifierKey(''), 'none');
    });
  });

  group('nodeIdentifierKey', () {
    test('is the node\'s MAC through macIdentifierKey', () {
      expect(
        nodeIdentifierKey(
            '6c73112b-b6d1-4bfd-9a8c-80691abb46cc', '80:69:1A:BB:46:CC'),
        '80691abb46cc',
      );
    });

    // An old router that does not support GetDevices3 may report no MAC.
    test('is the node\'s ID, in lower case, for a node with no MAC', () {
      expect(
        nodeIdentifierKey('9D3F1A2B-0C4E-4F5A-8B6C-7D8E9F0A1B2C', ''),
        '9d3f1a2b-0c4e-4f5a-8b6c-7d8e9f0a1b2c',
      );
    });

    // The chip of the devices whose node is not known stands for no node.
    test('is unknown for no node', () {
      expect(nodeIdentifierKey('', ''), 'unknown');
    });
  });

  // WiFi Settings and setup spell the same band differently, and an E2E test
  // finds a band's controls by the band, whichever surface shows them.
  group('bandIdentifierKey', () {
    test('is the same band key in WiFi Settings and in setup', () {
      expect(
        {
          for (final label in const [
            // WiFi Settings: the radio's band name.
            '2.4GHz', '5GHz', '5GHz_2', '6GHz',
            // Setup: PnpSetupView's band labels.
            '2.4 GHz', '5 GHz', '5 GHz-2', '6 GHz',
          ])
            label: bandIdentifierKey(label),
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
          bandIdentifierKey(radio.bandName),
      ];

      expect(keys, everyElement(matches(_kebabCase)));
      expect(keys.toSet(), hasLength(keys.length));
    });
  });

  group('protocolIdentifierKey', () {
    // The JNAP value, never the translated title getProtocolTitle gives.
    test('is the protocol\'s JNAP value in lower case', () {
      expect(protocolIdentifierKey('TCP'), 'tcp');
      expect(protocolIdentifierKey('UDP'), 'udp');
      expect(protocolIdentifierKey('Both'), 'both');
    });
  });
}
