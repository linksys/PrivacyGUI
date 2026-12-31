import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/models/data_elements_encodings.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/generated/wi_fi_radios.g.dart';
import 'package:privacy_gui/generated/wi_fi_ssids.g.dart';
import 'package:privacy_gui/page/_shared/models/wifi_radio_ui_model.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_data_service.dart';

class MockUspClient extends Mock implements UspClient {}

/// Raw USP response map for a dual-band radio setup (2.4 GHz + 5 GHz).
Map<String, dynamic> _buildRadiosResponse() => {
      'Device.WiFi.Radio.1.Enable': true,
      'Device.WiFi.Radio.1.Status': 'Up',
      'Device.WiFi.Radio.1.Channel': 6,
      'Device.WiFi.Radio.1.ChannelsInUse': '6',
      'Device.WiFi.Radio.1.OperatingFrequencyBand': '2.4GHz',
      'Device.WiFi.Radio.1.OperatingChannelBandwidth': '20MHz',
      'Device.WiFi.Radio.1.PossibleChannels': '1,6,11',
      'Device.WiFi.Radio.1.OperatingStandards': 'n',
      'Device.WiFi.Radio.1.SupportedStandards': 'b,g,n',
      'Device.WiFi.Radio.1.TransmitPower': 100,
      'Device.WiFi.Radio.1.MaxBitRate': 300,
      'Device.WiFi.Radio.1.AutoChannelEnable': true,
      'Device.WiFi.Radio.1.IEEE80211hEnabled': false,
      'Device.WiFi.Radio.1.SupportedOperatingChannelBandwidths':
          'Auto,20MHz,40MHz',
      'Device.WiFi.Radio.2.Enable': true,
      'Device.WiFi.Radio.2.Status': 'Up',
      'Device.WiFi.Radio.2.Channel': 36,
      'Device.WiFi.Radio.2.ChannelsInUse': '36',
      'Device.WiFi.Radio.2.OperatingFrequencyBand': '5GHz',
      'Device.WiFi.Radio.2.OperatingChannelBandwidth': '80MHz',
      'Device.WiFi.Radio.2.PossibleChannels': '36,40,44,48',
      'Device.WiFi.Radio.2.OperatingStandards': 'ax',
      'Device.WiFi.Radio.2.SupportedStandards': 'a,n,ac,ax',
      'Device.WiFi.Radio.2.TransmitPower': 100,
      'Device.WiFi.Radio.2.MaxBitRate': 2400,
      'Device.WiFi.Radio.2.AutoChannelEnable': false,
      'Device.WiFi.Radio.2.IEEE80211hEnabled': false,
      'Device.WiFi.Radio.2.SupportedOperatingChannelBandwidths':
          'Auto,20MHz,40MHz,80MHz',
    };

/// Raw USP response map for 3 SSIDs (2 main + 1 guest).
Map<String, dynamic> _buildSsidsResponse() => {
      'Device.WiFi.SSID.1.SSID': 'Home',
      'Device.WiFi.SSID.1.Enable': true,
      'Device.WiFi.SSID.1.Status': 'Up',
      'Device.WiFi.SSID.1.BSSID': 'AA:BB:CC:DD:EE:01',
      'Device.WiFi.SSID.1.LowerLayers': 'Device.WiFi.Radio.1.',
      'Device.WiFi.SSID.1.Alias': 'wifi-2g',
      'Device.WiFi.SSID.2.SSID': 'Home',
      'Device.WiFi.SSID.2.Enable': true,
      'Device.WiFi.SSID.2.Status': 'Up',
      'Device.WiFi.SSID.2.BSSID': 'AA:BB:CC:DD:EE:02',
      'Device.WiFi.SSID.2.LowerLayers': 'Device.WiFi.Radio.2.',
      'Device.WiFi.SSID.2.Alias': 'wifi-5g',
      'Device.WiFi.SSID.3.SSID': 'Home-Guest',
      'Device.WiFi.SSID.3.Enable': true,
      'Device.WiFi.SSID.3.Status': 'Up',
      'Device.WiFi.SSID.3.BSSID': 'AA:BB:CC:DD:EE:03',
      'Device.WiFi.SSID.3.LowerLayers': 'Device.WiFi.Radio.1.',
      'Device.WiFi.SSID.3.Alias': 'wifi-2g-guest',
    };

/// Raw USP response map for 3 access points.
Map<String, dynamic> _buildAccessPointsResponse() => {
      'Device.WiFi.AccessPoint.1.Enable': true,
      'Device.WiFi.AccessPoint.1.Status': 'Enabled',
      'Device.WiFi.AccessPoint.1.Security.ModesSupported':
          'None,WPA2-Personal,WPA3-Personal',
      'Device.WiFi.AccessPoint.1.Security.ModeEnabled': 'WPA2-Personal',
      'Device.WiFi.AccessPoint.1.Security.EncryptionMode': 'AES',
      'Device.WiFi.AccessPoint.1.Security.KeyPassphrase': 'password123',
      'Device.WiFi.AccessPoint.1.SSIDAdvertisementEnabled': true,
      'Device.WiFi.AccessPoint.1.SSIDReference': 'Device.WiFi.SSID.1.',
      'Device.WiFi.AccessPoint.2.Enable': true,
      'Device.WiFi.AccessPoint.2.Status': 'Enabled',
      'Device.WiFi.AccessPoint.2.Security.ModesSupported':
          'WPA2-Personal,WPA3-Personal',
      'Device.WiFi.AccessPoint.2.Security.ModeEnabled': 'WPA3-Personal',
      'Device.WiFi.AccessPoint.2.Security.EncryptionMode': 'AES',
      'Device.WiFi.AccessPoint.2.Security.KeyPassphrase': 'password456',
      'Device.WiFi.AccessPoint.2.SSIDAdvertisementEnabled': true,
      'Device.WiFi.AccessPoint.2.SSIDReference': 'Device.WiFi.SSID.2.',
      'Device.WiFi.AccessPoint.3.Enable': true,
      'Device.WiFi.AccessPoint.3.Status': 'Enabled',
      'Device.WiFi.AccessPoint.3.Security.ModesSupported':
          'None,WPA2-Personal,WPA3-Personal',
      'Device.WiFi.AccessPoint.3.Security.ModeEnabled': 'WPA2-Personal',
      'Device.WiFi.AccessPoint.3.Security.EncryptionMode': 'AES',
      'Device.WiFi.AccessPoint.3.Security.KeyPassphrase': 'guestpass',
      'Device.WiFi.AccessPoint.3.SSIDAdvertisementEnabled': true,
      'Device.WiFi.AccessPoint.3.SSIDReference': 'Device.WiFi.SSID.3.',
    };

/// DataElements radios as FW 2.0.4.26103108 numbers them (#1295, bench
/// 2026-11-09): `Radio.1` is the 5 GHz radio and `Radio.2` the 2.4 GHz one —
/// the reverse of `Device.WiFi.Radio` — and each `ID` is that radio's MAC in
/// lower case, equal to its primary SSID's `BSSID` ([_buildSsidsResponse]).
Map<String, dynamic> _buildDataElementsRadiosResponse() => {
      'Device.WiFi.DataElements.Network.Device.1.Radio.1.ID':
          'aa:bb:cc:dd:ee:02',
      'Device.WiFi.DataElements.Network.Device.1.Radio.1.Utilization': '11',
      'Device.WiFi.DataElements.Network.Device.1.Radio.2.ID':
          'aa:bb:cc:dd:ee:01',
      'Device.WiFi.DataElements.Network.Device.1.Radio.2.Utilization': '46',
    };

/// DataElements radios as FW 2.0.4.26111304 reports them (#1911, bench
/// 2026-11-23): the 2.4 GHz radio's `ID` is not the BSSID of any SSID on it
/// (`72:12:13:21:55:03` against the main SSID's `74:12:13:21:55:03`). Only the
/// BSSes under it carry the BSSIDs that `Device.WiFi.SSID` reports. The 5 GHz
/// radio's `ID` happens to equal its main BSSID, as it did on 26103108.
Map<String, dynamic> _buildDataElementsRadiosWithBssResponse() => {
      'Device.WiFi.DataElements.Network.Device.1.Radio.1.ID':
          'aa:bb:cc:dd:ee:02',
      'Device.WiFi.DataElements.Network.Device.1.Radio.1.Utilization': '11',
      'Device.WiFi.DataElements.Network.Device.1.Radio.1.BSS.1.BSSID':
          'aa:bb:cc:dd:ee:02',
      'Device.WiFi.DataElements.Network.Device.1.Radio.2.ID':
          'a8:bb:cc:dd:ee:01',
      'Device.WiFi.DataElements.Network.Device.1.Radio.2.Utilization': '46',
      'Device.WiFi.DataElements.Network.Device.1.Radio.2.BSS.1.BSSID':
          'aa:bb:cc:dd:ee:01',
      'Device.WiFi.DataElements.Network.Device.1.Radio.2.BSS.2.BSSID':
          'aa:bb:cc:dd:ee:03',
    };

/// Stubs `mockUsp.get()` to return the right response based on the requested
/// paths. Each codegen `.fetch()` requests distinct base paths, so we can
/// dispatch based on the first path element. [radios] replaces the radio
/// table and [dataElements] the DataElements radio leaves;
/// [dataElementsFails] makes the DataElements read throw instead.
void _stubAllFetches(
  MockUspClient mockUsp, {
  Map<String, dynamic>? radios,
  Map<String, dynamic>? dataElements,
  bool dataElementsFails = false,
}) {
  when(() => mockUsp.get(any(), priority: any(named: 'priority')))
      .thenAnswer((invocation) async {
    final paths = invocation.positionalArguments[0] as List<String>;
    final first = paths.isNotEmpty ? paths.first : '';
    if (first.startsWith('Device.WiFi.DataElements.')) {
      if (dataElementsFails) throw Exception('USP timeout');
      return dataElements ?? _buildDataElementsRadiosResponse();
    } else if (first.startsWith('Device.WiFi.Radio.')) {
      return radios ?? _buildRadiosResponse();
    } else if (first.startsWith('Device.WiFi.SSID.')) {
      return _buildSsidsResponse();
    } else if (first.startsWith('Device.WiFi.AccessPoint.') &&
        first.contains('AssociatedDevice')) {
      // WifiClients paths
      return <String, dynamic>{};
    } else if (first.startsWith('Device.WiFi.AccessPoint.')) {
      return _buildAccessPointsResponse();
    }
    return <String, dynamic>{};
  });
}

/// Stubs fetches for a single 5 GHz radio whose `PossibleChannels` value is
/// [possibleChannels]. Used to exercise the shared `parsePossibleChannels` via
/// the public `fetch()` entry point.
void _stubRadioWithPossibleChannels(
  MockUspClient mockUsp,
  String possibleChannels,
) {
  when(() => mockUsp.get(any(), priority: any(named: 'priority')))
      .thenAnswer((invocation) async {
    final paths = invocation.positionalArguments[0] as List<String>;
    final first = paths.isNotEmpty ? paths.first : '';
    if (first.startsWith('Device.WiFi.Radio.')) {
      return {
        'Device.WiFi.Radio.1.Enable': true,
        'Device.WiFi.Radio.1.Status': 'Up',
        'Device.WiFi.Radio.1.Channel': 36,
        'Device.WiFi.Radio.1.ChannelsInUse': '36',
        'Device.WiFi.Radio.1.OperatingFrequencyBand': '5GHz',
        'Device.WiFi.Radio.1.OperatingChannelBandwidth': '80MHz',
        'Device.WiFi.Radio.1.PossibleChannels': possibleChannels,
        'Device.WiFi.Radio.1.OperatingStandards': 'ax',
        'Device.WiFi.Radio.1.SupportedStandards': 'a,n,ac,ax',
        'Device.WiFi.Radio.1.TransmitPower': 100,
        'Device.WiFi.Radio.1.MaxBitRate': 2400,
        'Device.WiFi.Radio.1.AutoChannelEnable': false,
        'Device.WiFi.Radio.1.IEEE80211hEnabled': false,
        'Device.WiFi.Radio.1.SupportedOperatingChannelBandwidths':
            'Auto,20MHz,40MHz,80MHz',
      };
    }
    // A router is never just a radio: with empty SSID / AccessPoint tables
    // `fetch` reads it as one answering mid-reload and throws.
    if (first.startsWith('Device.WiFi.SSID.')) return _buildSsidsResponse();
    if (first.startsWith('Device.WiFi.AccessPoint.') &&
        !first.contains('AssociatedDevice')) {
      return _buildAccessPointsResponse();
    }
    return <String, dynamic>{};
  });
}

void main() {
  late MockUspClient mockUsp;
  late UspWifiDataService svc;

  setUp(() {
    mockUsp = MockUspClient();
    svc = UspWifiDataService(mockUsp);
  });

  // -------------------------------------------------------------------------
  // fetch — success
  // -------------------------------------------------------------------------

  group('fetch', () {
    test('returns result with all fields populated', () async {
      _stubAllFetches(mockUsp);

      final result = await svc.fetch();

      // codegenContext
      expect(result.codegenContext.raw.radios.items.length, 2);
      expect(result.codegenContext.raw.ssids.items.length, 3);
      expect(result.codegenContext.raw.accessPoints.items.length, 3);

      // radioModels built from 2 radios
      expect(result.radioModels.length, 2);
      expect(result.radioModels[0].band, '2.4GHz');
      expect(result.radioModels[1].band, '5GHz');

      // wifiClientMap (empty since no clients stubbed)
      expect(result.wifiClientMap, isEmpty);
    });

    test(
        'SSIDs with no access points is a failed read — the router answered '
        'mid-reload, and a form built from it shows no security', () async {
      // Bench round 4, 2026-10-07 (M60, 2.0.2): 3 s after a Wi-Fi save's
      // recovery passed, the re-read returned 4 SSIDs, 0 APs, 2 radios. The
      // page rendered it — no password, no security mode — and nothing read
      // again to correct it.
      when(() => mockUsp.get(any(), priority: any(named: 'priority')))
          .thenAnswer((invocation) async {
        final first = (invocation.positionalArguments[0] as List<String>).first;
        if (first.startsWith('Device.WiFi.Radio.')) {
          return _buildRadiosResponse();
        }
        if (first.startsWith('Device.WiFi.SSID.')) return _buildSsidsResponse();
        return <String, dynamic>{};
      });

      expect(() => svc.fetch(), throwsA(isA<ServiceError>()));
    });

    // usp-codegen 0.18 returns every row, including one with every value
    // blank, which 0.17 dropped (#1654). Each table gets one here.
    // Every leaf is present, as the router reports it, with a blank value.
    Map<String, dynamic> blankRows() => {
          for (final key in _buildRadiosResponse().keys)
            if (key.startsWith('Device.WiFi.Radio.1.'))
              key.replaceFirst('Radio.1.', 'Radio.9.'): '',
          for (final key in _buildSsidsResponse().keys)
            if (key.startsWith('Device.WiFi.SSID.1.'))
              key.replaceFirst('SSID.1.', 'SSID.9.'): '',
          for (final key in _buildAccessPointsResponse().keys)
            if (key.startsWith('Device.WiFi.AccessPoint.1.'))
              key.replaceFirst('AccessPoint.1.', 'AccessPoint.9.'): '',
        };

    test('a row with every value blank is no radio, SSID or access point',
        () async {
      final blank = blankRows();
      when(() => mockUsp.get(any(), priority: any(named: 'priority')))
          .thenAnswer((invocation) async {
        final first = (invocation.positionalArguments[0] as List<String>).first;
        if (first.contains('AssociatedDevice')) return <String, dynamic>{};
        Map<String, dynamic> withBlank(Map<String, dynamic> base, String t) => {
              ...base,
              for (final e in blank.entries)
                if (e.key.startsWith(t)) e.key: e.value,
            };
        if (first.startsWith('Device.WiFi.Radio.')) {
          return withBlank(_buildRadiosResponse(), 'Device.WiFi.Radio.');
        }
        if (first.startsWith('Device.WiFi.SSID.')) {
          return withBlank(_buildSsidsResponse(), 'Device.WiFi.SSID.');
        }
        return withBlank(
            _buildAccessPointsResponse(), 'Device.WiFi.AccessPoint.');
      });

      final result = await svc.fetch();

      expect(result.codegenContext.raw.radios.items.length, 2);
      expect(result.codegenContext.raw.ssids.items.length, 3);
      expect(result.codegenContext.raw.accessPoints.items.length, 3);
      expect(result.radioModels.length, 2);
    });

    test('a table of only blank access points is a failed read, as before',
        () async {
      final blank = blankRows();
      when(() => mockUsp.get(any(), priority: any(named: 'priority')))
          .thenAnswer((invocation) async {
        final first = (invocation.positionalArguments[0] as List<String>).first;
        if (first.startsWith('Device.WiFi.Radio.')) {
          return _buildRadiosResponse();
        }
        if (first.startsWith('Device.WiFi.SSID.')) return _buildSsidsResponse();
        if (first.contains('AssociatedDevice')) return <String, dynamic>{};
        return {
          for (final e in blank.entries)
            if (e.key.startsWith('Device.WiFi.AccessPoint.')) e.key: e.value,
        };
      });

      expect(() => svc.fetch(), throwsA(isA<ServiceError>()));
    });

    test('a read the request throttler gave up on stays a TimeoutError',
        () async {
      // What `UspClient.get` throws when the throttler's per-request window
      // runs out (#1831). This service maps everything it catches, which used
      // to turn the timeout into an UnexpectedError.
      when(() => mockUsp.get(any(), priority: any(named: 'priority')))
          .thenThrow(const TimeoutError(detail: 'request exceeded 15s'));

      await expectLater(svc.fetch(), throwsA(isA<TimeoutError>()));
    });

    test('maps USP error to ServiceError on fetch failure', () async {
      when(() => mockUsp.get(any(), priority: any(named: 'priority')))
          .thenThrow(Exception('USP timeout'));

      expect(() => svc.fetch(), throwsA(isA<ServiceError>()));
    });
  });

  // -------------------------------------------------------------------------
  // fetchUtilizationByRadio — the Channels tab's refresh (#1295)
  // -------------------------------------------------------------------------

  group('fetchUtilizationByRadio', () {
    test(
        'returns each radio\'s new reading by its row, matched by '
        'MAC', () async {
      _stubAllFetches(mockUsp);
      final context = (await svc.fetch()).codegenContext;
      _stubAllFetches(mockUsp, dataElements: {
        ..._buildDataElementsRadiosResponse(),
        'Device.WiFi.DataElements.Network.Device.1.Radio.2.Utilization': '58',
      });

      expect(await svc.fetchUtilizationByRadio(context), {
        uspRowId('Device.WiFi.Radio.1.'): utilizationShareOf(58),
        uspRowId('Device.WiFi.Radio.2.'): utilizationShareOf(11),
      });
    });

    test(
        'a radio whose ID is not its SSID\'s BSSID is matched through the '
        'BSSIDs of its BSSes', () async {
      _stubAllFetches(mockUsp);
      final context = (await svc.fetch()).codegenContext;
      _stubAllFetches(mockUsp,
          dataElements: _buildDataElementsRadiosWithBssResponse());

      expect(await svc.fetchUtilizationByRadio(context), {
        uspRowId('Device.WiFi.Radio.1.'): utilizationShareOf(46),
        uspRowId('Device.WiFi.Radio.2.'): utilizationShareOf(11),
      });
    });

    test('a failed read is a ServiceError, not "nothing reported"', () async {
      // The caller keeps the readings it has on a failure; an empty map would
      // tell it every radio reported none and wipe them to unknown.
      _stubAllFetches(mockUsp);
      final context = (await svc.fetch()).codegenContext;
      _stubAllFetches(mockUsp, dataElementsFails: true);

      await expectLater(
          svc.fetchUtilizationByRadio(context), throwsA(isA<ServiceError>()));
    });

    test(
        'a read that returns no DataElements radio at all is a ServiceError '
        'too', () async {
      // A path the router does not answer reads as absent, not as an error
      // (#1212), and DataElements may come back empty while prplMesh restarts
      // (inferred, not measured). Taking that as "every radio reported none"
      // would wipe every reading to unknown for a minute; as with an empty
      // Wi-Fi table in `fetch`, it is a failed read, and the caller keeps what
      // it has (PR #1796 review).
      _stubAllFetches(mockUsp);
      final context = (await svc.fetch()).codegenContext;
      _stubAllFetches(mockUsp, dataElements: const {});

      await expectLater(
          svc.fetchUtilizationByRadio(context), throwsA(isA<ServiceError>()));
    });

    test(
        'radios that are present but report no usable value are not a failed '
        'read: each of them is unknown', () async {
      // What FW was asked to send for an unmeasured radio (#1295): the leaf,
      // empty. Taking that as a failed read would keep the last readings on
      // screen for as long as FW sends it (PR #1796 review, round 2).
      _stubAllFetches(mockUsp);
      final context = (await svc.fetch()).codegenContext;
      _stubAllFetches(mockUsp, dataElements: {
        ..._buildDataElementsRadiosResponse(),
        'Device.WiFi.DataElements.Network.Device.1.Radio.1.Utilization': '',
        'Device.WiFi.DataElements.Network.Device.1.Radio.2.Utilization': '',
      });

      expect(await svc.fetchUtilizationByRadio(context), isEmpty);
    });
  });

  // -------------------------------------------------------------------------
  // radio UI models — radio-AP cross-reference
  // -------------------------------------------------------------------------

  group('radio UI models', () {
    test('groups access points under correct radio', () async {
      _stubAllFetches(mockUsp);

      final result = await svc.fetch();

      // Radio 1 (2.4GHz): SSID.1 + SSID.3 (guest) → AP.1 + AP.3
      final radio1 = result.radioModels[0];
      expect(radio1.accessPoints.length, 2);
      expect(radio1.accessPoints[0].ssidName, 'Home');
      expect(radio1.accessPoints[1].ssidName, 'Home-Guest');
      // Guest detection via alias suffix (-guest), not instance ordering.
      expect(radio1.accessPoints[0].isGuest, isFalse);
      expect(radio1.accessPoints[1].isGuest, isTrue);

      // Radio 2 (5GHz): SSID.2 → AP.2
      final radio2 = result.radioModels[1];
      expect(radio2.accessPoints.length, 1);
      expect(radio2.accessPoints[0].ssidName, 'Home');
    });

    test('populates radio fields correctly', () async {
      _stubAllFetches(mockUsp);

      final result = await svc.fetch();

      final radio1 = result.radioModels[0];
      expect(radio1.channel, 6);
      expect(radio1.autoChannelEnable, true);
      expect(radio1.channelBandwidth, '20MHz');
      expect(radio1.enable, true);
      expect(radio1.maxBitRate, 300);

      final radio2 = result.radioModels[1];
      expect(radio2.channel, 36);
      expect(radio2.autoChannelEnable, false);
      expect(radio2.channelBandwidth, '80MHz');
      expect(radio2.maxBitRate, 2400);
    });

    // #1782, measured on 2.0.4.26103108 (#1295): set to 40, hostapd's
    // 20/40 MHz coexistence check moved the radio to 36. `Channel` keeps 40.
    test('the channel in use is ChannelsInUse; the configured one is Channel',
        () async {
      _stubAllFetches(mockUsp, radios: {
        ..._buildRadiosResponse(),
        'Device.WiFi.Radio.2.Channel': 40,
        'Device.WiFi.Radio.2.ChannelsInUse': '36',
      });

      final radio2 = (await svc.fetch()).radioModels[1];

      expect(radio2.channel, 40);
      expect(radio2.channelInUse, 36);
    });

    test('a ChannelsInUse that is not one number is unknown, not Channel',
        () async {
      _stubAllFetches(mockUsp, radios: {
        ..._buildRadiosResponse(),
        'Device.WiFi.Radio.1.ChannelsInUse': '',
        'Device.WiFi.Radio.2.ChannelsInUse': '36,40',
      });

      final radios = (await svc.fetch()).radioModels;

      expect(radios[0].channelInUse, isNull);
      expect(radios[1].channelInUse, isNull);
    });

    // #1295: DataElements numbers its radios the other way round from
    // `Device.WiFi.Radio`, so a match by instance number would give each radio
    // the other one's utilization.
    test('utilization is matched to its radio by MAC, not by instance number',
        () async {
      _stubAllFetches(mockUsp);

      final radios = (await svc.fetch()).radioModels;

      expect(radios[0].band, '2.4GHz');
      expect(radios[0].utilizationShare, utilizationShareOf(46));
      expect(radios[1].band, '5GHz');
      expect(radios[1].utilizationShare, utilizationShareOf(11));
    });

    test('a radio no DataElements radio carries the MAC of is unknown',
        () async {
      // Only the 5 GHz radio, plus a satellite's radio whose MAC no local SSID
      // has: the satellite's reading must not land on the unmatched radio.
      _stubAllFetches(mockUsp, dataElements: {
        'Device.WiFi.DataElements.Network.Device.1.Radio.1.ID':
            'aa:bb:cc:dd:ee:02',
        'Device.WiFi.DataElements.Network.Device.1.Radio.1.Utilization': '11',
        'Device.WiFi.DataElements.Network.Device.2.Radio.1.ID':
            'aa:bb:cc:dd:ee:99',
        'Device.WiFi.DataElements.Network.Device.2.Radio.1.Utilization': '200',
      });

      final radios = (await svc.fetch()).radioModels;

      expect(radios[0].utilizationShare, isNull);
      expect(radios[1].utilizationShare, utilizationShareOf(11));
    });

    // #1911: on FW 2.0.4.26111304 the 2.4 GHz radio showed "—" because its
    // DataElements `ID` is not its main SSID's BSSID.
    test(
        'a 2.4 GHz radio whose DataElements ID is not its SSID\'s BSSID gets '
        'its utilization through a BSS on it', () async {
      _stubAllFetches(mockUsp,
          dataElements: _buildDataElementsRadiosWithBssResponse());

      final radios = (await svc.fetch()).radioModels;

      expect(radios[0].band, '2.4GHz');
      expect(radios[0].utilizationShare, utilizationShareOf(46));
      expect(radios[1].band, '5GHz');
      expect(radios[1].utilizationShare, utilizationShareOf(11));
    });

    test('a satellite\'s BSSes do not lend their reading to a local radio',
        () async {
      // Only the local 5 GHz radio, plus a satellite radio with BSS rows whose
      // BSSIDs no local SSID has.
      _stubAllFetches(mockUsp, dataElements: {
        'Device.WiFi.DataElements.Network.Device.1.Radio.1.ID':
            'aa:bb:cc:dd:ee:02',
        'Device.WiFi.DataElements.Network.Device.1.Radio.1.Utilization': '11',
        'Device.WiFi.DataElements.Network.Device.2.Radio.1.ID':
            'aa:bb:cc:dd:ee:99',
        'Device.WiFi.DataElements.Network.Device.2.Radio.1.Utilization': '200',
        'Device.WiFi.DataElements.Network.Device.2.Radio.1.BSS.1.BSSID':
            'aa:bb:cc:dd:ee:98',
      });

      final radios = (await svc.fetch()).radioModels;

      expect(radios[0].utilizationShare, isNull);
      expect(radios[1].utilizationShare, utilizationShareOf(11));
    });

    test('a reading outside 0–255 is unknown, not over 100 % or negative',
        () async {
      // TR-181 types `Utilization` as unsignedInt[:255].
      _stubAllFetches(mockUsp, dataElements: {
        ..._buildDataElementsRadiosResponse(),
        'Device.WiFi.DataElements.Network.Device.1.Radio.1.Utilization': '300',
        'Device.WiFi.DataElements.Network.Device.1.Radio.2.Utilization': '-1',
      });

      final radios = (await svc.fetch()).radioModels;

      expect(radios.map((r) => r.utilizationShare), [null, null]);
    });

    test('a reported 0 is a reading of 0, not unknown', () async {
      // FW 2.0.4 reports 0 on every DataElements radio metric for hours after
      // a boot (bench 2026-11-11). Whether that means "not measured" is FW's to
      // say; until it does, the app shows what the router reports.
      _stubAllFetches(mockUsp, dataElements: {
        ..._buildDataElementsRadiosResponse(),
        'Device.WiFi.DataElements.Network.Device.1.Radio.1.Utilization': '0',
      });

      final radios = (await svc.fetch()).radioModels;

      expect(radios[1].utilizationShare, utilizationShareOf(0));
    });

    test(
        'a failed DataElements read leaves utilization unknown and the rest of '
        'the WiFi data as it was', () async {
      _stubAllFetches(mockUsp);
      final healthy = await svc.fetch();
      _stubAllFetches(mockUsp, dataElementsFails: true);

      final radios = (await svc.fetch()).radioModels;

      expect(radios.map((r) => r.utilizationShare), [null, null]);
      expect(radios.map((r) => r.band), healthy.radioModels.map((r) => r.band));
      expect(radios.map((r) => r.accessPoints.length),
          healthy.radioModels.map((r) => r.accessPoints.length));
    });

    test('threads IEEE80211hEnabled into radio model isDfsEnabled', () async {
      _stubAllFetches(mockUsp);

      final result = await svc.fetch();

      // Both stub radios have IEEE80211hEnabled = false. The dashboard radio
      // model carries the per-radio DFS flag verbatim (channel filtering happens
      // in the channel dialog, not here).
      expect(result.radioModels[0].isDfsEnabled, isFalse);
      expect(result.radioModels[1].isDfsEnabled, isFalse);
    });

    test('AC7: enriches possibleChannels from PossibleChannels at fetch time',
        () async {
      _stubAllFetches(mockUsp);

      final result = await svc.fetch();

      // Radio 1 stub PossibleChannels = "1,6,11"; Radio 2 = "36,40,44,48".
      expect(result.radioModels[0].possibleChannels, [1, 6, 11]);
      expect(result.radioModels[1].possibleChannels, [36, 40, 44, 48]);
    });

    test(
        'every table empty is a failed read — a router always has a radio, '
        'and this is what it answers mid-reload', () async {
      // Bench round 5, 2026-10-07 (M60, 2.0.2): 1 s after a Wi-Fi save's
      // recovery passed, the Radio, SSID and AccessPoint GETs all came back
      // with no rows. Returned as data, it was cached as "no networks", and
      // the page opened on it 8 s later. Thrown, the orchestrator re-reads it.
      when(() => mockUsp.get(any(), priority: any(named: 'priority')))
          .thenAnswer((_) async => <String, dynamic>{});

      expect(() => svc.fetch(), throwsA(isA<ServiceError>()));
    });

    test('radios but no SSIDs is a failed read too', () async {
      when(() => mockUsp.get(any(), priority: any(named: 'priority')))
          .thenAnswer((invocation) async {
        final first = (invocation.positionalArguments[0] as List<String>).first;
        return first.startsWith('Device.WiFi.Radio.')
            ? _buildRadiosResponse()
            : <String, dynamic>{};
      });

      expect(() => svc.fetch(), throwsA(isA<ServiceError>()));
    });
  });

  // -------------------------------------------------------------------------
  // PossibleChannels parsing — range notation, sentinels, malformed tokens
  // (W-3 / W-4). Exercises the shared parsePossibleChannels via fetch().
  // -------------------------------------------------------------------------

  group('PossibleChannels parsing', () {
    test('expands mixed range + single notation ("1-3,6")', () async {
      _stubRadioWithPossibleChannels(mockUsp, '1-3,6');

      final result = await svc.fetch();

      expect(result.radioModels.single.possibleChannels, [1, 2, 3, 6]);
    });

    test('expands full range notation ("1-13")', () async {
      _stubRadioWithPossibleChannels(mockUsp, '1-13');

      final result = await svc.fetch();

      expect(
        result.radioModels.single.possibleChannels,
        [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13],
      );
    });

    test('inverted range ("11-1") degrades to empty without throwing',
        () async {
      _stubRadioWithPossibleChannels(mockUsp, '11-1');

      final result = await svc.fetch();

      expect(result.radioModels.single.possibleChannels, isEmpty);
    });

    test('filters out TR-181 "0" auto/any sentinel ("0,1,6,11")', () async {
      _stubRadioWithPossibleChannels(mockUsp, '0,1,6,11');

      final result = await svc.fetch();

      expect(result.radioModels.single.possibleChannels, [1, 6, 11]);
    });

    test('skips malformed range token ("1-2-3") without throwing', () async {
      _stubRadioWithPossibleChannels(mockUsp, '1-2-3');

      final result = await svc.fetch();

      // The malformed token yields nothing; parsing does not throw.
      expect(result.radioModels.single.possibleChannels, isEmpty);
    });
  });

  // -------------------------------------------------------------------------
  // buildBssidToBandMap
  // -------------------------------------------------------------------------

  group('buildBssidToBandMap', () {
    test('maps BSSID to band via SSID.LowerLayers → Radio', () {
      final ssids = WiFiSsids(items: [
        WiFiSsid(
          instancePath: 'Device.WiFi.SSID.1.',
          ssid: 'Home',
          enable: true,
          status: 'Up',
          bssid: 'AA:BB:CC:DD:EE:01',
          lowerLayers: 'Device.WiFi.Radio.1.',
        ),
        WiFiSsid(
          instancePath: 'Device.WiFi.SSID.2.',
          ssid: 'Home',
          enable: true,
          status: 'Up',
          bssid: 'AA:BB:CC:DD:EE:02',
          lowerLayers: 'Device.WiFi.Radio.2.',
        ),
      ]);
      final radios = WiFiRadios(items: [
        WiFiRadio(
          instancePath: 'Device.WiFi.Radio.1.',
          enable: true,
          status: 'Up',
          channel: 6,
          channelsInUse: '6',
          operatingFrequencyBand: '2.4GHz',
          operatingChannelBandwidth: '20MHz',
          possibleChannels: '1,6,11',
          operatingStandards: 'n',
          supportedStandards: 'b,g,n',
          transmitPower: 100,
          maxBitRate: 300,
          autoChannelEnable: true,
          ieee80211hEnabled: false,
          supportedOperatingChannelBandwidths: '20MHz,40MHz',
        ),
        WiFiRadio(
          instancePath: 'Device.WiFi.Radio.2.',
          enable: true,
          status: 'Up',
          channel: 36,
          channelsInUse: '36',
          operatingFrequencyBand: '5GHz',
          operatingChannelBandwidth: '80MHz',
          possibleChannels: '36,40,44,48',
          operatingStandards: 'ax',
          supportedStandards: 'a,n,ac,ax',
          transmitPower: 100,
          maxBitRate: 2400,
          autoChannelEnable: false,
          ieee80211hEnabled: false,
          supportedOperatingChannelBandwidths: '20MHz,40MHz,80MHz',
        ),
      ]);

      final result =
          UspWifiDataService.buildBssidToBandMap(ssids: ssids, radios: radios);

      expect(result, {
        'AA:BB:CC:DD:EE:01': '2.4GHz',
        'AA:BB:CC:DD:EE:02': '5GHz',
      });
    });

    test('normalizes BSSID to uppercase', () {
      final ssids = WiFiSsids(items: [
        WiFiSsid(
          instancePath: 'Device.WiFi.SSID.1.',
          ssid: 'Home',
          enable: true,
          status: 'Up',
          bssid: 'aa:bb:cc:dd:ee:01', // lowercase
          lowerLayers: 'Device.WiFi.Radio.1.',
        ),
      ]);
      final radios = WiFiRadios(items: [
        WiFiRadio(
          instancePath: 'Device.WiFi.Radio.1.',
          enable: true,
          status: 'Up',
          channel: 6,
          channelsInUse: '6',
          operatingFrequencyBand: '2.4GHz',
          operatingChannelBandwidth: '20MHz',
          possibleChannels: '1,6,11',
          operatingStandards: 'n',
          supportedStandards: 'b,g,n',
          transmitPower: 100,
          maxBitRate: 300,
          autoChannelEnable: true,
          ieee80211hEnabled: false,
          supportedOperatingChannelBandwidths: '20MHz,40MHz',
        ),
      ]);

      final result =
          UspWifiDataService.buildBssidToBandMap(ssids: ssids, radios: radios);

      expect(result.keys.single, 'AA:BB:CC:DD:EE:01');
    });

    test('skips SSID with empty BSSID', () {
      final ssids = WiFiSsids(items: [
        WiFiSsid(
          instancePath: 'Device.WiFi.SSID.1.',
          ssid: 'Home',
          enable: true,
          status: 'Up',
          bssid: '', // empty
          lowerLayers: 'Device.WiFi.Radio.1.',
        ),
      ]);
      final radios = WiFiRadios(items: [
        WiFiRadio(
          instancePath: 'Device.WiFi.Radio.1.',
          enable: true,
          status: 'Up',
          channel: 6,
          channelsInUse: '6',
          operatingFrequencyBand: '2.4GHz',
          operatingChannelBandwidth: '20MHz',
          possibleChannels: '1,6,11',
          operatingStandards: 'n',
          supportedStandards: 'b,g,n',
          transmitPower: 100,
          maxBitRate: 300,
          autoChannelEnable: true,
          ieee80211hEnabled: false,
          supportedOperatingChannelBandwidths: '20MHz,40MHz',
        ),
      ]);

      final result =
          UspWifiDataService.buildBssidToBandMap(ssids: ssids, radios: radios);

      expect(result, isEmpty);
    });

    test('returns empty map when no radios', () {
      final ssids = WiFiSsids(items: [
        WiFiSsid(
          instancePath: 'Device.WiFi.SSID.1.',
          ssid: 'Home',
          enable: true,
          status: 'Up',
          bssid: 'AA:BB:CC:DD:EE:01',
          lowerLayers: 'Device.WiFi.Radio.1.',
        ),
      ]);
      final radios = WiFiRadios(items: []);

      final result =
          UspWifiDataService.buildBssidToBandMap(ssids: ssids, radios: radios);

      expect(result, isEmpty);
    });
  });

  // -------------------------------------------------------------------------
  // The router's scheduled channel check (#2010, linksys/FWDEV#324)
  // -------------------------------------------------------------------------

  group('scheduled channel check', () {
    test('reads the check time and outcome, the reason and the last change',
        () async {
      _stubAllFetches(mockUsp, radios: {
        ..._buildRadiosResponse(),
        'Device.WiFi.Radio.2.X_LINKSYS_AutoChannelCheckTime':
            '2026-12-11T02:00:07Z',
        'Device.WiFi.Radio.2.X_LINKSYS_AutoChannelCheckResult': 'Changed',
        'Device.WiFi.Radio.2.ChannelLastSelectionReason': 'Auto_Refresh',
        'Device.WiFi.Radio.2.ChannelLastChange': '3600',
      });
      final now = DateTime.utc(2026, 12, 12, 9);

      final radio = await withClock(
          Clock.fixed(now), () async => (await svc.fetch()).radioModels[1]);

      expect(radio.autoChannelCheckTime, DateTime.utc(2026, 12, 11, 2, 0, 7));
      expect(radio.autoChannelCheckResult, AutoChannelCheckResult.changed);
      expect(radio.channelSelectionReason, ChannelSelectionReason.autoRefresh);
      // ChannelLastChange is an age at the read, so it becomes a time.
      expect(radio.channelLastChangedAt,
          now.subtract(const Duration(seconds: 3600)));
    });

    // linksys/usp_framework#133: "0001-01-01T00:00:00Z until the first check".
    test('the 0001-01-01 time before the first check is no time', () async {
      _stubAllFetches(mockUsp, radios: {
        ..._buildRadiosResponse(),
        'Device.WiFi.Radio.1.X_LINKSYS_AutoChannelCheckTime':
            '0001-01-01T00:00:00Z',
        'Device.WiFi.Radio.1.X_LINKSYS_AutoChannelCheckResult': 'None',
      });

      final radio = (await svc.fetch()).radioModels[0];

      expect(radio.autoChannelCheckTime, isNull);
      expect(radio.autoChannelCheckResult, AutoChannelCheckResult.none);
    });

    test('a radio without the four leaves reads all four as unknown', () async {
      _stubAllFetches(mockUsp);

      final radios = (await svc.fetch()).radioModels;

      for (final radio in radios) {
        expect(radio.autoChannelCheckTime, isNull);
        expect(radio.autoChannelCheckResult, isNull);
        expect(radio.channelSelectionReason, isNull);
        expect(radio.channelLastChangedAt, isNull);
      }
    });

    test(
        'a reason TR-181 does not define is Unknown, and an outcome the '
        'firmware does not report is no outcome', () async {
      _stubAllFetches(mockUsp, radios: {
        ..._buildRadiosResponse(),
        'Device.WiFi.Radio.1.ChannelLastSelectionReason': 'Auto_Other',
        'Device.WiFi.Radio.1.X_LINKSYS_AutoChannelCheckResult': 'Skipped',
      });

      final radio = (await svc.fetch()).radioModels[0];

      expect(radio.channelSelectionReason, ChannelSelectionReason.unknown);
      expect(radio.autoChannelCheckResult, isNull);
    });
  });
}
