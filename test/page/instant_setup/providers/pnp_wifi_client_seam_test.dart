import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_band.dart';
import 'package:privacy_gui/page/instant_setup/models/pnp_wifi_write.dart';
import 'package:privacy_gui/page/instant_setup/providers/pnp_wifi_draft_provider.dart';
import 'package:privacy_gui/page/instant_setup/services/pnp_service.dart';

class _MockUspClient extends Mock implements UspClient {}

/// The one line that names a band's row (#2168). Everything else in this file
/// is the same before and after the row is retyped.
dynamic idOf(PnpWifiBand b) => b.ssidInstancePath;

/// The router the PnP wizard reads and writes: two radios, a main and a guest
/// SSID on each. The SSID names decide whether the wizard shows one network
/// or one per band.
class _Router {
  _Router({required String main24, required String main5}) {
    void ssid(int i, String name, bool enable, int radio, String alias) {
      values.addAll({
        'Device.WiFi.SSID.$i.SSID': name,
        'Device.WiFi.SSID.$i.Enable': enable,
        'Device.WiFi.SSID.$i.Status': enable ? 'Up' : 'Down',
        'Device.WiFi.SSID.$i.BSSID': 'AA:BB:CC:DD:EE:0$i',
        'Device.WiFi.SSID.$i.LowerLayers': 'Device.WiFi.Radio.$radio.',
        'Device.WiFi.SSID.$i.Alias': alias,
      });
    }

    void ap(int i, bool enable, String passphrase) {
      values.addAll({
        'Device.WiFi.AccessPoint.$i.Enable': enable,
        'Device.WiFi.AccessPoint.$i.Status': enable ? 'Enabled' : 'Disabled',
        'Device.WiFi.AccessPoint.$i.Security.ModesSupported':
            'WPA2-Personal,WPA3-Personal',
        'Device.WiFi.AccessPoint.$i.Security.ModeEnabled': 'WPA2-Personal',
        'Device.WiFi.AccessPoint.$i.Security.EncryptionMode': 'AES',
        'Device.WiFi.AccessPoint.$i.Security.KeyPassphrase': passphrase,
        'Device.WiFi.AccessPoint.$i.SSIDAdvertisementEnabled': true,
        'Device.WiFi.AccessPoint.$i.SSIDReference': 'Device.WiFi.SSID.$i.',
      });
    }

    void radio(int i, String band, int channel) {
      values.addAll({
        'Device.WiFi.Radio.$i.Enable': true,
        'Device.WiFi.Radio.$i.Status': 'Up',
        'Device.WiFi.Radio.$i.Channel': channel,
        'Device.WiFi.Radio.$i.ChannelsInUse': '$channel',
        'Device.WiFi.Radio.$i.OperatingFrequencyBand': band,
        'Device.WiFi.Radio.$i.OperatingChannelBandwidth': '20MHz',
        'Device.WiFi.Radio.$i.PossibleChannels': '1,6,11',
        'Device.WiFi.Radio.$i.OperatingStandards': 'n',
        'Device.WiFi.Radio.$i.SupportedStandards': 'b,g,n',
        'Device.WiFi.Radio.$i.TransmitPower': 100,
        'Device.WiFi.Radio.$i.MaxBitRate': 300,
        'Device.WiFi.Radio.$i.AutoChannelEnable': true,
        'Device.WiFi.Radio.$i.IEEE80211hEnabled': false,
        'Device.WiFi.Radio.$i.SupportedOperatingChannelBandwidths':
            'Auto,20MHz,40MHz',
      });
    }

    ssid(1, main24, true, 1, 'wifi-2g');
    ssid(2, main5, true, 2, 'wifi-5g');
    ssid(3, '$main24-Guest', false, 1, 'wifi-2g-guest');
    ssid(4, '$main5-Guest', false, 2, 'wifi-5g-guest');
    ap(1, true, 'mainpass1');
    ap(2, true, 'mainpass2');
    ap(3, false, 'guestpass1');
    ap(4, false, 'guestpass2');
    radio(1, '2.4GHz', 6);
    radio(2, '5GHz', 36);
  }

  final values = <String, dynamic>{};

  /// Every Set, in order.
  final sets = <Map<String, dynamic>>[];

  /// When false, a Set is answered but nothing changes.
  bool applies = true;

  void stub(_MockUspClient usp) {
    when(() => usp.get(any(), priority: any(named: 'priority')))
        .thenAnswer((inv) async {
      final paths = inv.positionalArguments[0] as List<String>;
      final first = paths.isNotEmpty ? paths.first : '';
      for (final table in const [
        'Device.WiFi.SSID.',
        'Device.WiFi.AccessPoint.',
        'Device.WiFi.Radio.',
      ]) {
        if (first.startsWith(table)) {
          return {
            for (final e in values.entries)
              if (e.key.startsWith(table)) e.key: e.value,
          };
        }
      }
      return <String, dynamic>{};
    });
    when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
        .thenAnswer((inv) async {
      final params =
          Map<String, dynamic>.from(inv.positionalArguments[0] as Map);
      sets.add(params);
      if (applies) values.addAll(params);
      return {
        'success': true,
        'result': {'data': <String, dynamic>{}},
      };
    });
  }
}

/// The PnP wizard's Wi-Fi write as the router receives it: the real
/// [PnpService] reads the wizard's data from a mocked [UspClient], the real
/// step drafts edit it the way the Wi-Fi and guest steps do, and the real
/// service writes and reads it back. Only what reaches the client is asserted
/// (the Sets, and whether the read-back finds the write), so retyping the
/// bands' rows (#2168) cannot change what this pins without it failing.
void main() {
  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  Future<
      ({
        ProviderContainer c,
        PnpService svc,
        PnpMainWifiDraftNotifier main,
        PnpGuestWifiDraftNotifier guest,
      })> start(_Router router) async {
    final usp = _MockUspClient();
    router.stub(usp);
    final svc = PnpService(usp);
    final data = await svc.fetchWizardData();
    final c = ProviderContainer();
    c.listen(pnpMainWifiDraftProvider, (_, __) {});
    c.listen(pnpGuestWifiDraftProvider, (_, __) {});
    final main = c.read(pnpMainWifiDraftProvider.notifier)..begin(data);
    final guest = c.read(pnpGuestWifiDraftProvider.notifier)..begin(data);
    return (c: c, svc: svc, main: main, guest: guest);
  }

  PnpWifiWrite writeOf(ProviderContainer c) => PnpWifiWrite(
        main: c.read(pnpMainWifiDraftProvider).settings,
        guest: c.read(pnpGuestWifiDraftProvider).settings,
      );

  PnpWifiBand band(List<PnpWifiBand> bands, String frequency) =>
      bands.firstWhere((b) => b.frequency == frequency);

  group('one network per band', () {
    Future<
        ({
          ProviderContainer c,
          PnpService svc,
        })> edited(_Router router) async {
      final s = await start(router);
      final mainBands = s.c.read(pnpMainWifiDraftProvider).current.bands;
      expect(s.c.read(pnpMainWifiDraftProvider).current.splitMode, isTrue);
      s.main.setBandSsid(idOf(band(mainBands, '5GHz')), 'Five');
      s.main.setBandPassword(idOf(band(mainBands, '5GHz')), 'five-pass-123');
      final guestBands = s.c.read(pnpGuestWifiDraftProvider).current.bands;
      expect(s.c.read(pnpGuestWifiDraftProvider).current.splitMode, isTrue);
      s.guest.setEnabled(true);
      s.guest.setBandSsid(idOf(band(guestBands, '2.4GHz')), 'Guest-Two');
      s.guest
          .setBandPassword(idOf(band(guestBands, '2.4GHz')), 'guest-pass-123');
      return (c: s.c, svc: s.svc);
    }

    test('the save writes each edited band by its own SSID and AccessPoint',
        () async {
      final router = _Router(main24: 'Home-24', main5: 'Home-5');
      final s = await edited(router);

      await s.svc.saveWifi(writeOf(s.c));

      expect(router.sets, [
        {
          'Device.WiFi.SSID.3.SSID': 'Guest-Two',
          'Device.WiFi.SSID.3.Enable': true,
          'Device.WiFi.AccessPoint.3.Enable': true,
          'Device.WiFi.AccessPoint.3.Security.KeyPassphrase': 'guest-pass-123',
          'Device.WiFi.SSID.4.Enable': true,
          'Device.WiFi.AccessPoint.4.Enable': true,
          'Device.WiFi.SSID.2.SSID': 'Five',
          'Device.WiFi.AccessPoint.2.Security.KeyPassphrase': 'five-pass-123',
        },
      ]);
      s.c.dispose();
    });

    test('the read-back finds the write, and only when the router took it',
        () async {
      final took = _Router(main24: 'Home-24', main5: 'Home-5');
      final s1 = await edited(took);
      await s1.svc.saveWifi(writeOf(s1.c));
      expect(await s1.svc.isWifiApplied(writeOf(s1.c)), isTrue);
      s1.c.dispose();

      final kept = _Router(main24: 'Home-24', main5: 'Home-5')..applies = false;
      final s2 = await edited(kept);
      await s2.svc.saveWifi(writeOf(s2.c));
      expect(await s2.svc.isWifiApplied(writeOf(s2.c)), isFalse);
      s2.c.dispose();
    });
  });

  group('one network for every band', () {
    Future<({ProviderContainer c, PnpService svc})> edited(
        _Router router) async {
      final s = await start(router);
      expect(s.c.read(pnpMainWifiDraftProvider).current.splitMode, isFalse);
      s.main.setSsid('Uni');
      s.main.setPassword('uni-pass-123');
      s.guest.setEnabled(true);
      s.guest.setSsid('Uni-Guest');
      return (c: s.c, svc: s.svc);
    }

    test('the save writes the network to every band', () async {
      final router = _Router(main24: 'Home', main5: 'Home');
      final s = await edited(router);

      await s.svc.saveWifi(writeOf(s.c));

      expect(router.sets, [
        {
          'Device.WiFi.SSID.3.SSID': 'Uni-Guest',
          'Device.WiFi.SSID.3.Enable': true,
          'Device.WiFi.SSID.4.SSID': 'Uni-Guest',
          'Device.WiFi.SSID.4.Enable': true,
          'Device.WiFi.AccessPoint.3.Enable': true,
          'Device.WiFi.AccessPoint.4.Enable': true,
          'Device.WiFi.SSID.1.SSID': 'Uni',
          'Device.WiFi.SSID.2.SSID': 'Uni',
          'Device.WiFi.AccessPoint.1.Security.KeyPassphrase': 'uni-pass-123',
          'Device.WiFi.AccessPoint.2.Security.KeyPassphrase': 'uni-pass-123',
        },
      ]);
      s.c.dispose();
    });

    test('the read-back finds the write, and only when the router took it',
        () async {
      final took = _Router(main24: 'Home', main5: 'Home');
      final s1 = await edited(took);
      await s1.svc.saveWifi(writeOf(s1.c));
      expect(await s1.svc.isWifiApplied(writeOf(s1.c)), isTrue);
      s1.c.dispose();

      final kept = _Router(main24: 'Home', main5: 'Home')..applies = false;
      final s2 = await edited(kept);
      await s2.svc.saveWifi(writeOf(s2.c));
      expect(await s2.svc.isWifiApplied(writeOf(s2.c)), isFalse);
      s2.c.dispose();
    });
  });
}
