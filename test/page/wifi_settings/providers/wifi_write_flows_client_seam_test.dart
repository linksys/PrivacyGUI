import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/wifi_settings/models/mlo_status.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_network_ui_model.dart';
import 'package:privacy_gui/page/wifi_settings/providers/mlo_status_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_advanced_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_settings_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_write_confirm_provider.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_advanced_service.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_settings_service.dart';

import '../../../mocks/test_data/usp_envelope_test_data.dart';
import '../../../mocks/test_data/wifi_settings_test_data.dart';

class _MockUspClient extends Mock implements UspClient {}

class _MockUspAuthCoordinator extends Mock implements UspAuthCoordinator {}

const _clientSteering = 'Device.X_LINKSYS_Mesh.ClientSteeringEnabled';

/// The Wi-Fi save flows as the router sees them (#2191): the real services,
/// notifiers and [wifiWriteConfirmProvider] over a mocked [UspClient] that
/// stands for one router ([_Router]). What each flow ends in — confirmed,
/// failed, or handed over to the recovery — and what reached the router are
/// asserted; nothing about how the write is carried between the service and
/// the provider is, so making that opaque cannot change what this pins
/// without it failing.
void main() {
  late _MockUspClient usp;
  late _Router router;

  setUpAll(() {
    registerFallbackValue(<String, dynamic>{});
    registerFallbackValue(<String>[]);
  });

  setUp(() {
    usp = _MockUspClient();
    router = _Router()..stub(usp);
  });

  /// Short timings, so each flow runs to its end without real waits.
  /// [deadline] is how long a write is read back before the save gives up.
  List<Override> timings(
          {Duration deadline = const Duration(milliseconds: 200)}) =>
      [
        wifiAnswerWindowProvider
            .overrideWithValue(const Duration(milliseconds: 50)),
        wifiReadBackIntervalProvider
            .overrideWithValue(const Duration(milliseconds: 10)),
        wifiSaveDeadlineProvider.overrideWithValue(deadline),
        wifiSaveHardLimitProvider.overrideWithValue(deadline * 2),
      ];

  List<Override> session() => [
        mutationGateProvider.overrideWithValue(MutationGate()),
        uspClientProvider.overrideWithValue(usp),
        uspAuthCoordinatorProvider.overrideWithValue(_MockUspAuthCoordinator()),
        mloStatusProvider.overrideWith((ref) async => MloStatus.inactive),
      ];

  group('Wi-Fi Settings page', () {
    ProviderContainer createContainer(
        {Duration deadline = const Duration(milliseconds: 200)}) {
      final container = ProviderContainer(overrides: [
        ...session(),
        ...timings(deadline: deadline),
        uspWifiSettingsServiceProvider
            .overrideWithValue(UspWifiSettingsService(usp)),
        wifiDataProvider.overrideWith(
            () => _FixedWifiData(WifiSettingsTestData.createTriBandWifiData())),
      ]);
      addTearDown(container.dispose);
      container.listen(uspWifiSettingsProvider, (_, __) {});
      container.listen(mloStatusProvider, (_, __) {});
      return container;
    }

    Future<UspWifiSettingsNotifier> loaded(ProviderContainer c) async {
      await c.read(wifiDataProvider.future);
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(c.read(uspWifiSettingsProvider).settings.current.networks,
          hasLength(6));
      return c.read(uspWifiSettingsProvider.notifier);
    }

    WifiNetworkUIModel network(ProviderContainer c, String band) => c
        .read(uspWifiSettingsProvider)
        .settings
        .current
        .networks
        .firstWhere((n) => n.band == band && !n.isGuest);

    bool isDirty(ProviderContainer c) =>
        c.read(uspWifiSettingsProvider).settings.isDirty;

    /// Renames the 5 GHz network on the per-network form: a save that changes
    /// something the router reads back.
    Future<UspWifiSettingsNotifier> renamed(ProviderContainer c) async {
      final notifier = await loaded(c);
      notifier.setQuickSetupEnabled(false);
      notifier.updateNetworkField(network(c, '5GHz').ssidRowId, ssid: 'Five');
      return notifier;
    }

    test('an answered save is confirmed and never read back', () async {
      final c = createContainer();
      final notifier = await renamed(c);

      await notifier.save();

      expect(router.sets, _pinRename);
      expect(router.gets, 0);
      expect(notifier.awaitsRouterRecovery, isFalse);
      expect(isDirty(c), isFalse);
    });

    test('a lost reply that landed is read back and confirmed', () async {
      router.answers = false;
      final c = createContainer();
      final notifier = await renamed(c);

      await notifier.save();

      expect(router.sets, _pinRename);
      expect(router.gets, _pinLandedReads);
      expect(notifier.awaitsRouterRecovery, isFalse);
      expect(isDirty(c), isFalse);
    });

    test('a lost reply that did not land fails and keeps the edit', () async {
      router
        ..answers = false
        ..lands = false;
      final c = createContainer();
      final notifier = await renamed(c);

      await expectLater(notifier.save(), throwsA(isA<UnexpectedError>()));

      expect(router.sets, _pinRename);
      expect(router.gets, greaterThan(0), reason: 'read back until the end');
      expect(notifier.awaitsRouterRecovery, isFalse);
      expect(isDirty(c), isTrue);
    });

    test(
        'a router away until the deadline hands the save to the recovery, '
        'which confirms it once the router is back', () async {
      router
        ..answers = false
        ..away = true;
      final c = createContainer();
      final notifier = await renamed(c);

      await notifier.save();

      expect(router.sets, _pinRename);
      expect(notifier.awaitsRouterRecovery, isTrue);
      expect(isDirty(c), isFalse, reason: 'marked saved while it waits');

      router.away = false;
      final before = router.gets;
      await notifier.confirmAfterRecovery();

      expect(router.gets - before, _pinRecoveryReads);
      expect(notifier.awaitsRouterRecovery, isFalse);
      expect(isDirty(c), isFalse);
      expect(router.sets, _pinRename, reason: 'the recovery writes nothing');
    });

    test(
        'a router back without the write fails the recovery and leaves the '
        'edit pending', () async {
      router
        ..answers = false
        ..lands = false
        ..away = true;
      final c = createContainer();
      final notifier = await renamed(c);

      await notifier.save();
      expect(notifier.awaitsRouterRecovery, isTrue);

      router.away = false;
      await expectLater(
          notifier.confirmAfterRecovery(), throwsA(isA<UnexpectedError>()));

      expect(notifier.awaitsRouterRecovery, isFalse);
      expect(isDirty(c), _pinDirtyAfterFailedRecovery);
      expect(router.sets, _pinRename);
    });

    test(
        'a password-only save whose reply is lost cannot be confirmed, is not '
        'read back, and fails at once rather than at the deadline', () async {
      router.answers = false;
      // A deadline no test waits for: failing at once is what passes.
      final c = createContainer(deadline: const Duration(minutes: 10));
      final notifier = await loaded(c);
      notifier.setQuickSetupEnabled(false);
      notifier.updateNetworkField(network(c, '2.4GHz').ssidRowId,
          password: 'new-pass-1234');

      await expectLater(notifier.save(), throwsA(isA<UnexpectedError>()));

      expect(router.sets, _pinPasswordOnly);
      expect(router.gets, 0);
      expect(isDirty(c), isTrue);
    }, timeout: const Timeout(Duration(seconds: 30)));
  });

  group('Dashboard writes', () {
    ProviderContainer createContainer() {
      final container = ProviderContainer(overrides: [
        ...session(),
        ...timings(),
        uspWifiSettingsServiceProvider
            .overrideWithValue(UspWifiSettingsService(usp)),
        wifiDataProvider.overrideWith(
            () => _FixedWifiData(WifiSettingsTestData.createTriBandWifiData())),
      ]);
      addTearDown(container.dispose);
      container.listen(uspWifiSettingsProvider, (_, __) {});
      container.listen(mloStatusProvider, (_, __) {});
      return container;
    }

    Future<UspWifiSettingsNotifier> loaded(ProviderContainer c) async {
      await c.read(wifiDataProvider.future);
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      return c.read(uspWifiSettingsProvider.notifier);
    }

    test('a name toggled off whose reply is lost is read back', () async {
      router.answers = false;
      final notifier = await loaded(createContainer());

      await notifier.toggleSsidsByName('Home', false);

      expect(router.sets, _pinToggle);
      expect(router.gets, _pinToggleReads);
    });

    test('a toggle the router did not take fails', () async {
      router
        ..answers = false
        ..lands = false;
      final notifier = await loaded(createContainer());

      await expectLater(notifier.toggleSsidsByName('Home', false),
          throwsA(isA<UnexpectedError>()));

      expect(router.sets, _pinToggle);
    });

    test('a name no network has sends nothing and says so', () async {
      final notifier = await loaded(createContainer());

      await expectLater(notifier.toggleSsidsByName('Nobody', true),
          throwsA(isA<InvalidInputError>()));

      expect(router.sets, isEmpty);
      expect(router.gets, 0);
    });

    test('a channel change whose reply is lost is read back', () async {
      router.answers = false;
      final c = createContainer();
      final notifier = await loaded(c);
      final radio = c
          .read(uspWifiSettingsProvider)
          .settings
          .current
          .networks
          .firstWhere((n) => n.band == '5GHz' && !n.isGuest)
          .radioRowId!;

      await notifier.updateRadioChannel(radio, channel: 44, autoChannel: false);

      expect(router.sets, _pinChannel);
      expect(router.gets, _pinChannelReads);
    });

    test('a channel change the router did not take fails', () async {
      router
        ..answers = false
        ..lands = false;
      final c = createContainer();
      final notifier = await loaded(c);
      final radio = c
          .read(uspWifiSettingsProvider)
          .settings
          .current
          .networks
          .firstWhere((n) => n.band == '5GHz' && !n.isGuest)
          .radioRowId!;

      await expectLater(
          notifier.updateRadioChannel(radio, channel: 44, autoChannel: false),
          throwsA(isA<UnexpectedError>()));

      expect(router.sets, _pinChannel);
    });
  });

  group('Wi-Fi Advanced tab', () {
    ProviderContainer createContainer() {
      final container = ProviderContainer(overrides: [
        ...session(),
        ...timings(),
        uspWifiAdvancedServiceProvider
            .overrideWithValue(UspWifiAdvancedService(usp)),
        // No MLO: a steering change is the whole write.
        deviceCapabilitiesProvider
            .overrideWithValue(DeviceCapabilities(const <DeviceCapability>{})),
        wifiDataProvider.overrideWith(
            () => _FixedWifiData(WifiSettingsTestData.createTriBandWifiData())),
      ]);
      addTearDown(container.dispose);
      container.listen(uspWifiAdvancedProvider, (_, __) {});
      return container;
    }

    Future<UspWifiAdvancedNotifier> loaded(ProviderContainer c) async {
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(c.read(uspWifiAdvancedProvider).status.isLoading, isFalse);
      return c.read(uspWifiAdvancedProvider.notifier);
    }

    bool isDirty(ProviderContainer c) =>
        c.read(uspWifiAdvancedProvider).settings.isDirty;

    test('an answered steering change is still read back, and confirmed',
        () async {
      final c = createContainer();
      final notifier = await loaded(c);
      final before = router.gets;
      notifier.setClientSteering(true);

      await notifier.save();

      expect(router.sets, [
        {_clientSteering: true},
      ]);
      expect(router.gets - before, _pinAdvancedReads);
      expect(isDirty(c), isFalse);
    });

    test('an answered steering change the router did not take fails', () async {
      router.lands = false;
      final c = createContainer();
      final notifier = await loaded(c);
      notifier.setClientSteering(true);

      await expectLater(notifier.save(), throwsA(isA<UnexpectedError>()));

      expect(router.sets, [
        {_clientSteering: true},
      ]);
      expect(isDirty(c), isFalse,
          reason: 'a failed save re-reads the tab, which then shows what the '
              'router holds rather than the edit');
    });

    test('a lost steering reply that landed is confirmed', () async {
      router.answers = false;
      final c = createContainer();
      final notifier = await loaded(c);
      notifier.setClientSteering(true);

      await notifier.save();

      expect(router.sets, [
        {_clientSteering: true},
      ]);
      expect(isDirty(c), isFalse);
    });
  });
}

// Read from a run on the base (d671ab46b).
const _pinRename = [
  {'Device.WiFi.SSID.2.Enable': true, 'Device.WiFi.SSID.2.SSID': 'Five'},
];
const _pinPasswordOnly = [
  {
    'Device.WiFi.AccessPoint.1.Security.ModeEnabled': 'WPA2-Personal',
    'Device.WiFi.AccessPoint.1.Security.KeyPassphrase': 'new-pass-1234',
  },
];
const _pinToggle = [
  {
    'Device.WiFi.SSID.1.Enable': false,
    'Device.WiFi.SSID.2.Enable': false,
    'Device.WiFi.SSID.3.Enable': false,
    'Device.WiFi.AccessPoint.1.Enable': false,
    'Device.WiFi.AccessPoint.2.Enable': false,
    'Device.WiFi.AccessPoint.3.Enable': false,
  },
];
const _pinChannel = [
  {
    'Device.WiFi.Radio.2.Channel': 44,
    'Device.WiFi.Radio.2.AutoChannelEnable': false,
  },
];
const _pinLandedReads = 1;
const _pinRecoveryReads = 1;

/// The SSID and the AccessPoint tables, one GET each.
const _pinToggleReads = 2;
const _pinChannelReads = 1;
const _pinAdvancedReads = 3;
const _pinDirtyAfterFailedRecovery = false;

/// The router behind the mocked [UspClient]: what it holds and how it treats
/// a write.
///
/// A SET is recorded in [sets]; if it [lands], its values become what the
/// router holds (a passphrase still reads back empty, as TR-181 does). With
/// [answers] false its reply is lost the way a Wi-Fi reload loses it:
/// `UspClient` throws the unanswered write (#1666). While [away], every GET
/// fails to connect, as when a rename takes the browser off the network. A GET
/// answers with everything the router holds; each generated `fetch` picks its
/// own leaves out of it.
class _Router {
  final Map<String, dynamic> leaves = _triBandLeaves();
  final sets = <Map<String, dynamic>>[];
  var gets = 0;
  bool lands = true;
  bool answers = true;
  bool away = false;

  void stub(_MockUspClient usp) {
    when(() => usp.isAuthenticated).thenReturn(true);
    when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
        .thenAnswer((inv) async {
      final params =
          Map<String, dynamic>.from(inv.positionalArguments.first as Map);
      sets.add(params);
      if (lands) {
        for (final e in params.entries) {
          if (!e.key.endsWith('KeyPassphrase')) leaves[e.key] = e.value;
        }
      }
      if (!answers) throw UspEnvelopeTestData.unansweredWrite('Set');
      return {
        'success': true,
        'result': {'data': <String, dynamic>{}},
      };
    });
    when(() => usp.get(any())).thenAnswer((_) async {
      gets++;
      if (away) throw _unreachableGet();
      return Map<String, dynamic>.of(leaves);
    });
  }
}

/// What `UspClient.get` throws when the browser cannot reach the router.
Object _unreachableGet() {
  try {
    UspClient.extractGetResult(UspEnvelopeTestData.failedAsAWhole(
      const [],
      errorCode: 9999,
      errorMessage: 'Transport error: HTTP error: error sending request: '
          'JsValue(TypeError: Failed to fetch)',
    ));
  } catch (e) {
    return e;
  }
  throw StateError('UspClient.extractGetResult did not throw');
}

/// The tri-band fixture's tables as the router's leaves, plus the mesh
/// switches the Advanced tab reads.
Map<String, dynamic> _triBandLeaves() => {
      for (final s in WifiSettingsTestData.createTriBandSsids().items) ...{
        '${s.instancePath}SSID': s.ssid,
        '${s.instancePath}Enable': s.enable,
        '${s.instancePath}Status': s.status,
        '${s.instancePath}BSSID': s.bssid,
        '${s.instancePath}LowerLayers': s.lowerLayers,
      },
      for (final a
          in WifiSettingsTestData.createTriBandAccessPoints().items) ...{
        '${a.instancePath}Enable': a.enable,
        '${a.instancePath}Status': a.status,
        '${a.instancePath}Security.ModesSupported': a.modesSupported,
        '${a.instancePath}Security.ModeEnabled': a.securityModeEnabled,
        '${a.instancePath}Security.EncryptionMode': a.encryptionMode,
        '${a.instancePath}Security.KeyPassphrase': '',
        '${a.instancePath}SSIDAdvertisementEnabled': a.ssidAdvertisementEnabled,
        '${a.instancePath}SSIDReference': a.ssidReference,
      },
      for (final r in WifiSettingsTestData.createTriBandRadios().items) ...{
        '${r.instancePath}Enable': r.enable,
        '${r.instancePath}Status': r.status,
        '${r.instancePath}Channel': r.channel,
        '${r.instancePath}ChannelsInUse': r.channelsInUse,
        '${r.instancePath}OperatingFrequencyBand': r.operatingFrequencyBand,
        '${r.instancePath}OperatingChannelBandwidth':
            r.operatingChannelBandwidth,
        '${r.instancePath}PossibleChannels': r.possibleChannels,
        '${r.instancePath}OperatingStandards': r.operatingStandards,
        '${r.instancePath}SupportedStandards': r.supportedStandards,
        '${r.instancePath}TransmitPower': r.transmitPower,
        '${r.instancePath}MaxBitRate': r.maxBitRate,
        '${r.instancePath}AutoChannelEnable': r.autoChannelEnable,
        '${r.instancePath}IEEE80211hEnabled': r.ieee80211hEnabled,
        '${r.instancePath}SupportedOperatingChannelBandwidths':
            r.supportedOperatingChannelBandwidths,
      },
      _clientSteering: false,
      'Device.X_LINKSYS_Mesh.NodeSteeringEnabled': false,
      'Device.X_LINKSYS_Mesh.MLOEnabled': false,
      'Device.X_LINKSYS_Mesh.MLOStatus': 'Disabled',
    };

class _FixedWifiData extends AsyncNotifier<WifiData>
    implements WifiDataNotifier {
  _FixedWifiData(this._data);

  final WifiData _data;

  @override
  Future<WifiData> build() async => _data;

  @override
  Future<void> refreshUtilization() async {}

  @override
  Future<void> refreshUtilizationOrThrow() async {}
}
