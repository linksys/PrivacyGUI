// Instant Safety: safe browsing is the DNS servers the router's DHCP server
// hands out. The notifier reads them from the LAN settings and writes them
// back, against the router behind RouterRepository.
//
// Whether the router offers Fortinet comes from the poll's GetDeviceInfo, so
// that input is poll-shaped, through RecordingPolling (#1922 decodes the poll
// in one place; a test fed by the poll survives that). The save's error cases
// are in instant_safety_save_error_test.dart.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/jnap/actions/better_action.dart';
import 'package:privacy_gui/core/jnap/providers/polling_provider.dart';
import 'package:privacy_gui/core/jnap/result/jnap_result.dart';
import 'package:privacy_gui/core/jnap/router_repository.dart';
import 'package:privacy_gui/page/instant_safety/providers/instant_safety_provider.dart';
import 'package:privacy_gui/page/instant_safety/providers/instant_safety_state.dart';

import '../../../common/recording_polling.dart';
import '../../../common/router_boundary.dart';

// OpenDNS FamilyShield (#2095).
const _familyShield1 = '208.67.222.123';
const _familyShield2 = '208.67.220.123';
// The standard OpenDNS servers, which releases 1.2.9 to 1.3.6 wrote (#2095).
const _standardOpenDNS1 = '208.67.222.222';
const _standardOpenDNS2 = '208.67.220.220';
const _fortinet = '208.91.114.155';

const _wins = '192.168.1.5';

/// `GetLANSettings`, with the DNS and WINS servers the DHCP server hands out.
Map<String, dynamic> _lanSettings(
        {String? dns1, String? dns2, String? dns3, String? wins}) =>
    {
      'minNetworkPrefixLength': 16,
      'maxNetworkPrefixLength': 30,
      'minAllowedDHCPLeaseMinutes': 1,
      'maxAllowedDHCPLeaseMinutes': 525600,
      'maxDHCPReservationDescriptionLength': 63,
      'hostName': 'Linksys00042',
      'ipAddress': '192.168.1.1',
      'networkPrefixLength': 24,
      'isDHCPEnabled': true,
      'dhcpSettings': {
        'firstClientIPAddress': '192.168.1.100',
        'lastClientIPAddress': '192.168.1.149',
        'leaseMinutes': 1440,
        if (dns1 != null) 'dnsServer1': dns1,
        if (dns2 != null) 'dnsServer2': dns2,
        if (dns3 != null) 'dnsServer3': dns3,
        if (wins != null) 'winsServer': wins,
        'reservations': [
          {
            'macAddress': 'AA:BB:CC:DD:EE:01',
            'ipAddress': '192.168.1.120',
            'description': 'NAS',
          },
        ],
      },
    };

/// The SetLANSettings payload for [_lanSettings] with these DNS and WINS
/// servers. A server left out of it is one the router clears: the router
/// writes an omitted DHCP server as 0.0.0.0 (#1982).
Map<String, dynamic> _written(
        {String? dns1, String? dns2, String? dns3, String? wins}) =>
    {
      'ipAddress': '192.168.1.1',
      'networkPrefixLength': 24,
      'hostName': 'Linksys00042',
      'isDHCPEnabled': true,
      'dhcpSettings': {
        'lastClientIPAddress': '192.168.1.149',
        'leaseMinutes': 1440,
        'reservations': [
          {
            'macAddress': 'AA:BB:CC:DD:EE:01',
            'ipAddress': '192.168.1.120',
            'description': 'NAS',
          },
        ],
        'firstClientIPAddress': '192.168.1.100',
        if (dns1 != null) 'dnsServer1': dns1,
        if (dns2 != null) 'dnsServer2': dns2,
        if (dns3 != null) 'dnsServer3': dns3,
        if (wins != null) 'winsServer': wins,
      },
    };

/// GetDeviceInfo as the poll reports it.
JNAPSuccess _deviceInfo(String modelNumber, String firmwareVersion) =>
    JNAPSuccess(result: 'OK', output: {
      'manufacturer': 'Linksys',
      'modelNumber': modelNumber,
      'hardwareVersion': '1',
      'description': 'Velop',
      'serialNumber': '59A10M21C00042',
      'firmwareVersion': firmwareVersion,
      'firmwareDate': '2026-01-01T00:00:00Z',
      'services': const ['http://linksys.com/jnap/core/Core'],
    });

void main() {
  late RouterBoundary router;
  late ProviderContainer container;

  InstantSafetyNotifier notifier() =>
      container.read(instantSafetyProvider.notifier);
  InstantSafetyState page() => container.read(instantSafetyProvider);

  /// Opens the page on a router holding [lan], polled as [poll]; the
  /// notifier's own first read is let land, and the log cleared after it.
  Future<void> open(Map<String, dynamic> lan,
      {Map<JNAPAction, JNAPResult> poll = const {}}) async {
    router = RouterBoundary()..holds(JNAPAction.getLANSettings, lan);
    container = ProviderContainer(overrides: [
      routerRepositoryProvider.overrideWithValue(router.repo),
      pollingProvider.overrideWith(() => RecordingPolling(poll)),
    ]);
    addTearDown(container.dispose);
    container.read(instantSafetyProvider);
    await pumpEventQueue();
    router.sent.clear();
  }

  group('fetchLANSettings', () {
    test('reads OpenDNS when the first DNS server is FamilyShield', () async {
      await open(_lanSettings(dns1: _familyShield1, dns2: _familyShield2));

      await notifier().fetchLANSettings();

      expect(page().safeBrowsingType, InstantSafetyType.openDNS);
    });

    // #2095: a router holding the standard servers reads as off, and opening
    // the page does not move it to FamilyShield; turning it on again does.
    test(
        'reads it off when the router holds the standard OpenDNS servers, '
        'and opening the page writes nothing', () async {
      router = RouterBoundary()
        ..holds(JNAPAction.getLANSettings,
            _lanSettings(dns1: _standardOpenDNS1, dns2: _standardOpenDNS2));
      container = ProviderContainer(overrides: [
        routerRepositoryProvider.overrideWithValue(router.repo),
        pollingProvider.overrideWith(() => RecordingPolling()),
      ]);
      addTearDown(container.dispose);

      container.read(instantSafetyProvider);
      await pumpEventQueue();

      expect(page().safeBrowsingType, InstantSafetyType.off);
      expect(router.actions, [JNAPAction.getLANSettings]);
    });

    test('reads Fortinet when the first DNS server is Fortinet', () async {
      await open(_lanSettings(dns1: _fortinet));

      await notifier().fetchLANSettings();

      expect(page().safeBrowsingType, InstantSafetyType.fortinet);
    });

    test('reads it off for any other DNS server, and for none', () async {
      await open(_lanSettings(dns1: '8.8.8.8', dns2: _familyShield1));
      await notifier().fetchLANSettings();
      expect(page().safeBrowsingType, InstantSafetyType.off);

      router.holds(JNAPAction.getLANSettings, _lanSettings());
      await notifier().fetchLANSettings();
      expect(page().safeBrowsingType, InstantSafetyType.off);
    });

    test('keeps the LAN settings it read', () async {
      await open(_lanSettings(dns1: _familyShield1, dns2: _familyShield2));

      await notifier().fetchLANSettings();

      expect(page().lanSetting?.ipAddress, '192.168.1.1');
      expect(page().lanSetting?.dhcpSettings.dnsServer2, _familyShield2);
      expect(page().lanSetting?.dhcpSettings.reservations.single.description,
          'NAS');
    });

    test('offers Fortinet on no router: no model is on the list for it',
        () async {
      for (final model in ['MX62', 'MBE70', 'LN11', 'MX4200']) {
        await open(_lanSettings(), poll: {
          JNAPAction.getDeviceInfo: _deviceInfo(model, '9.9.9.999999'),
        });

        await notifier().fetchLANSettings();

        expect(page().hasFortinet, isFalse, reason: model);
      }
    });

    test('a refused read reaches the caller and leaves the page as it was',
        () async {
      await open(_lanSettings(dns1: _familyShield1));
      final before = page();
      router.refuses(JNAPAction.getLANSettings);

      await expectLater(
          notifier().fetchLANSettings(), throwsA(isA<JNAPError>()));

      expect(page(), same(before));
    });
  });

  group('setSafeBrowsing', () {
    test(
        "turning OpenDNS on writes FamilyShield's two servers, and the rest of "
        'the LAN as it was', () async {
      await open(_lanSettings());

      await notifier().setSafeBrowsing(InstantSafetyType.openDNS);

      expect(router.payloadsOf(JNAPAction.setLANSettings).single,
          _written(dns1: _familyShield1, dns2: _familyShield2));
    });

    test("turning Fortinet on writes Fortinet's server", () async {
      await open(_lanSettings());

      await notifier().setSafeBrowsing(InstantSafetyType.fortinet);

      expect(router.payloadsOf(JNAPAction.setLANSettings).single,
          _written(dns1: _fortinet));
    });

    test('turning it off hands out no DNS servers', () async {
      await open(_lanSettings(dns1: _familyShield1, dns2: _familyShield2));

      await notifier().setSafeBrowsing(InstantSafetyType.off);

      expect(router.payloadsOf(JNAPAction.setLANSettings).single, _written());
    });

    // #1982: the preset's servers are the only ones handed out. A slot it does
    // not set is cleared, or a client could use the old server to get past the
    // filter.
    test(
        'turning OpenDNS on clears a third DNS server, which OpenDNS does not '
        'set', () async {
      await open(
          _lanSettings(dns1: '8.8.8.8', dns2: '8.8.4.4', dns3: '1.1.1.1'));

      await notifier().setSafeBrowsing(InstantSafetyType.openDNS);

      expect(router.payloadsOf(JNAPAction.setLANSettings).single,
          _written(dns1: _familyShield1, dns2: _familyShield2));
    });

    test(
        'turning OpenDNS on over the standard OpenDNS servers writes '
        'FamilyShield', () async {
      await open(
          _lanSettings(dns1: _standardOpenDNS1, dns2: _standardOpenDNS2));

      await notifier().setSafeBrowsing(InstantSafetyType.openDNS);

      expect(router.payloadsOf(JNAPAction.setLANSettings).single,
          _written(dns1: _familyShield1, dns2: _familyShield2));
    });

    test('switching from OpenDNS to Fortinet leaves no OpenDNS server behind',
        () async {
      await open(_lanSettings(dns1: _familyShield1, dns2: _familyShield2));

      await notifier().setSafeBrowsing(InstantSafetyType.fortinet);

      expect(router.payloadsOf(JNAPAction.setLANSettings).single,
          _written(dns1: _fortinet));
    });

    // #1982: safe browsing is about DNS only, so the WINS server is written
    // back as it was read, on and off.
    test('turning it on keeps the WINS server', () async {
      await open(_lanSettings(dns1: '8.8.8.8', wins: _wins));

      await notifier().setSafeBrowsing(InstantSafetyType.openDNS);

      expect(router.payloadsOf(JNAPAction.setLANSettings).single,
          _written(dns1: _familyShield1, dns2: _familyShield2, wins: _wins));
    });

    test('turning it off keeps the WINS server', () async {
      await open(_lanSettings(
          dns1: _familyShield1, dns2: _familyShield2, wins: _wins));

      await notifier().setSafeBrowsing(InstantSafetyType.off);

      expect(router.payloadsOf(JNAPAction.setLANSettings).single,
          _written(wins: _wins));
    });

    test('reads the LAN settings back after the save', () async {
      await open(_lanSettings());
      router.holds(JNAPAction.getLANSettings,
          _lanSettings(dns1: _familyShield1, dns2: _familyShield2));

      await notifier().setSafeBrowsing(InstantSafetyType.openDNS);

      expect(router.actions,
          [JNAPAction.setLANSettings, JNAPAction.getLANSettings]);
      expect(page().safeBrowsingType, InstantSafetyType.openDNS);
    });

    test('a refused save reads nothing back', () async {
      await open(_lanSettings());
      router.refuses(JNAPAction.setLANSettings);

      await expectLater(notifier().setSafeBrowsing(InstantSafetyType.openDNS),
          throwsA(isA<SafeBrowsingError>()));

      expect(router.actions, [JNAPAction.setLANSettings]);
      expect(page().safeBrowsingType, InstantSafetyType.off);
    });

    test('saves nothing before the LAN settings have been read', () async {
      router = RouterBoundary()
        ..holds(JNAPAction.getLANSettings, _lanSettings());
      container = ProviderContainer(overrides: [
        routerRepositoryProvider.overrideWithValue(router.repo),
        pollingProvider.overrideWith(() => RecordingPolling()),
      ]);
      addTearDown(container.dispose);

      // Straight after the page opens: the notifier's own first read has been
      // sent, but has not landed.
      final saving = notifier().setSafeBrowsing(InstantSafetyType.openDNS);

      await expectLater(
        saving,
        throwsA(isA<SafeBrowsingError>()
            .having((e) => e.message, 'message', 'Lan settings NULL')),
      );
      await pumpEventQueue();
      expect(router.actions, isNot(contains(JNAPAction.setLANSettings)));
    });
  });
}
