import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/instant_safety/models/safe_browsing_ui_model.dart';

void main() {
  group('SafeBrowsingUIModel.openDnsServers', () {
    // OpenDNS FamilyShield's two nameservers, as OpenDNS's setup guide lists
    // them (opendns.com/setupguide/?url=familyshield). The standard servers,
    // 208.67.222.222 and 208.67.220.220, do not block adult content without an
    // OpenDNS account (#2096).
    test('turning Instant Safety on writes FamilyShield', () {
      expect(
        SafeBrowsingUIModel.openDnsServers,
        '208.67.222.123,208.67.220.123',
      );
    });

    test('every locale shows the servers it writes', () {
      // The page prints `openDnsServers` under the switch, so a locale that
      // still names the old servers tells the user something the router
      // does not hold.
      for (final locale in AppLocalizations.supportedLocales) {
        final shown = lookupAppLocalizations(locale).openDnsServers;
        for (final server in SafeBrowsingUIModel.openDnsServers.split(',')) {
          expect(shown, contains(server), reason: '$locale');
        }
      }
    });
  });

  group('SafeBrowsingUIModel — isOpenDns', () {
    test('FamilyShield as the first server is OpenDNS', () {
      expect(
        SafeBrowsingUIModel.isOpenDns('208.67.222.123,208.67.220.123'),
        isTrue,
      );
    });

    test('the standard OpenDNS servers read as off', () {
      // What 2.x wrote before #2096. They never blocked adult content, so a
      // router holding them reads as off, and turning it on writes FamilyShield.
      expect(
        SafeBrowsingUIModel.isOpenDns('208.67.222.222,208.67.220.220'),
        isFalse,
      );
    });

    test('the first server alone decides, whitespace aside', () {
      expect(SafeBrowsingUIModel.isOpenDns(' 208.67.222.123 '), isTrue);
      expect(SafeBrowsingUIModel.isOpenDns('208.67.222.123,8.8.8.8'), isTrue);
    });

    test('OpenDNS in second place is not OpenDNS', () {
      expect(SafeBrowsingUIModel.isOpenDns('8.8.8.8,208.67.222.123'), isFalse);
    });

    test('no DNS servers is not OpenDNS', () {
      expect(SafeBrowsingUIModel.isOpenDns(''), isFalse);
    });
  });

  group('SafeBrowsingUIModel.fromDnsServers', () {
    test('FamilyShield reads as OpenDNS, keeping the raw value', () {
      expect(
        SafeBrowsingUIModel.fromDnsServers('208.67.222.123,208.67.220.123'),
        const SafeBrowsingUIModel(
          type: SafeBrowsingType.openDNS,
          currentDnsServers: '208.67.222.123,208.67.220.123',
        ),
      );
    });

    test('the standard OpenDNS servers read as off, keeping the raw value', () {
      expect(
        SafeBrowsingUIModel.fromDnsServers('208.67.222.222,208.67.220.220'),
        const SafeBrowsingUIModel(
          type: SafeBrowsingType.off,
          currentDnsServers: '208.67.222.222,208.67.220.220',
        ),
      );
    });

    test('any other servers read as off', () {
      expect(
        SafeBrowsingUIModel.fromDnsServers('8.8.8.8'),
        const SafeBrowsingUIModel(
          type: SafeBrowsingType.off,
          currentDnsServers: '8.8.8.8',
        ),
      );
    });
  });
}
