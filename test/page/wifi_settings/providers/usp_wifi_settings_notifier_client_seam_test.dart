import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/page/wifi_settings/models/mlo_status.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_network_ui_model.dart';
import 'package:privacy_gui/page/wifi_settings/providers/mlo_status_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_settings_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_write_confirm_provider.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_settings_service.dart';

import '../../../mocks/test_data/wifi_settings_test_data.dart';

class _MockUspClient extends Mock implements UspClient {}

class _MockUspAuthCoordinator extends Mock implements UspAuthCoordinator {}

/// The one line that names a network's row (#2168). Everything else in this
/// file is the same before and after the row is retyped.
dynamic idOf(WifiNetworkUIModel n) => n.ssidInstancePath;

/// The Wi-Fi Settings page's writes as the router receives them: the real
/// [UspWifiSettingsService] and notifier over a mocked [UspClient], from the
/// tri-band fixture's codegen tables. Only what reaches [UspClient.set] is
/// asserted, so retyping the network rows (#2168) cannot change what this
/// pins without it failing.
void main() {
  late _MockUspClient usp;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  setUp(() {
    usp = _MockUspClient();
    when(() => usp.isAuthenticated).thenReturn(true);
    when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
        .thenAnswer((_) async => {
              'success': true,
              'result': {'data': <String, dynamic>{}},
            });
  });

  ProviderContainer createContainer() {
    final container = ProviderContainer(overrides: [
      uspWifiSettingsServiceProvider
          .overrideWithValue(UspWifiSettingsService(usp)),
      mutationGateProvider.overrideWithValue(MutationGate()),
      uspClientProvider.overrideWithValue(usp),
      uspAuthCoordinatorProvider.overrideWithValue(_MockUspAuthCoordinator()),
      wifiDataProvider.overrideWith(
          () => _FixedWifiData(WifiSettingsTestData.createTriBandWifiData())),
      wifiAnswerWindowProvider
          .overrideWithValue(const Duration(milliseconds: 50)),
      wifiReadBackIntervalProvider
          .overrideWithValue(const Duration(milliseconds: 10)),
      wifiSaveDeadlineProvider
          .overrideWithValue(const Duration(milliseconds: 200)),
      mloStatusProvider.overrideWith((ref) async => MloStatus.inactive),
    ]);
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

  List<WifiNetworkUIModel> networks(ProviderContainer c) =>
      c.read(uspWifiSettingsProvider).settings.current.networks;

  WifiNetworkUIModel network(ProviderContainer c, String band,
          {bool guest = false}) =>
      networks(c).firstWhere((n) => n.band == band && n.isGuest == guest);

  List<Map<String, dynamic>> sets() => [
        for (final c in verify(() =>
                usp.set(captureAny(), allowPartial: any(named: 'allowPartial')))
            .captured)
          Map<String, dynamic>.from(c as Map),
      ];

  test(
      'an advanced save writes each edited network by its own SSID, access '
      'point and radio rows', () async {
    final c = createContainer();
    final notifier = await loaded(c);
    notifier.setQuickSetupEnabled(false);

    final five = network(c, '5GHz');
    notifier.updateNetworkField(idOf(five),
        ssid: 'Five',
        password: 'five-pass-123',
        broadcastSsid: false,
        channel: 44,
        autoChannel: false,
        channelBandwidth: '40MHz');
    final sixGuest = network(c, '6GHz', guest: true);
    notifier.updateNetworkField(idOf(sixGuest), enabled: true);

    expect(notifier.effectiveNetwork(idOf(five))?.ssid, 'Five');
    expect(notifier.effectiveNetwork(idOf(sixGuest))?.enabled, isTrue);

    await notifier.save();

    expect(sets(), [
      {
        'Device.WiFi.SSID.2.Enable': true,
        'Device.WiFi.SSID.2.SSID': 'Five',
        'Device.WiFi.AccessPoint.2.Security.ModeEnabled': 'WPA3-Personal',
        'Device.WiFi.AccessPoint.2.Security.KeyPassphrase': 'five-pass-123',
        'Device.WiFi.AccessPoint.2.SSIDAdvertisementEnabled': false,
        'Device.WiFi.Radio.2.OperatingStandards': 'ax',
        'Device.WiFi.Radio.2.OperatingChannelBandwidth': '40MHz',
        'Device.WiFi.Radio.2.AutoChannelEnable': false,
        'Device.WiFi.Radio.2.Channel': 44,
        'Device.WiFi.SSID.6.Enable': true,
        'Device.WiFi.SSID.6.SSID': 'Home-Guest',
        'Device.WiFi.AccessPoint.6.Enable': true,
      },
    ]);
    c.dispose();
  });

  test('the name check finds a clash by the network it is asked about',
      () async {
    final c = createContainer();
    final notifier = await loaded(c);
    notifier.setQuickSetupEnabled(false);

    final twoGuest = network(c, '2.4GHz', guest: true);
    final five = network(c, '5GHz');
    expect(notifier.networkSsidWouldClash(idOf(twoGuest), five.ssid), isTrue);
    expect(notifier.networkSsidWouldClash(idOf(twoGuest), 'Unique'), isFalse);
    expect(notifier.networkSsidWouldClash(idOf(five), 'Another'), isFalse);
    c.dispose();
  });

  test('a quick setup save fans out to every network of the group', () async {
    final c = createContainer();
    final notifier = await loaded(c);
    notifier.setQuickSetupEnabled(true);

    notifier.updateQuickSetupField(
        isGuest: false, ssid: 'Quick', password: 'quick-pass-123');
    notifier.updateQuickSetupField(isGuest: true, enabled: true);
    await notifier.save();

    expect(sets(), [
      {
        'Device.WiFi.SSID.1.SSID': 'Quick',
        'Device.WiFi.SSID.1.Enable': true,
        'Device.WiFi.SSID.2.SSID': 'Quick',
        'Device.WiFi.SSID.2.Enable': true,
        'Device.WiFi.SSID.3.SSID': 'Quick',
        'Device.WiFi.SSID.3.Enable': true,
        'Device.WiFi.AccessPoint.1.Security.ModeEnabled': 'WPA2-Personal',
        'Device.WiFi.AccessPoint.1.Security.KeyPassphrase': 'quick-pass-123',
        'Device.WiFi.AccessPoint.2.Security.ModeEnabled': 'WPA3-Personal',
        'Device.WiFi.AccessPoint.2.Security.KeyPassphrase': 'quick-pass-123',
        'Device.WiFi.AccessPoint.3.Security.ModeEnabled': 'WPA3-Personal',
        'Device.WiFi.AccessPoint.3.Security.KeyPassphrase': 'quick-pass-123',
        'Device.WiFi.SSID.4.SSID': 'Home-Guest',
        'Device.WiFi.SSID.4.Enable': true,
        'Device.WiFi.SSID.5.SSID': 'Home-Guest',
        'Device.WiFi.SSID.5.Enable': true,
        'Device.WiFi.SSID.6.SSID': 'Home-Guest',
        'Device.WiFi.SSID.6.Enable': true,
        'Device.WiFi.AccessPoint.4.Enable': true,
        'Device.WiFi.AccessPoint.5.Enable': true,
        'Device.WiFi.AccessPoint.6.Enable': true,
      },
    ]);
    c.dispose();
  });

  test('toggling a name turns every network with it on or off', () async {
    final c = createContainer();
    final notifier = await loaded(c);

    await notifier.toggleSsidsByName('Home', false);

    expect(sets(), [
      {
        'Device.WiFi.SSID.1.Enable': false,
        'Device.WiFi.SSID.2.Enable': false,
        'Device.WiFi.SSID.3.Enable': false,
        'Device.WiFi.AccessPoint.1.Enable': false,
        'Device.WiFi.AccessPoint.2.Enable': false,
        'Device.WiFi.AccessPoint.3.Enable': false,
      },
    ]);
    c.dispose();
  });
}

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
