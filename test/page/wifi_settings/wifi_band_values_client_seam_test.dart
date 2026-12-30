import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/data/data_invalidation_provider.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/sse_operation_awaiter.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/channel_finder/cards/channel_finder_card.dart';
import 'package:privacy_gui/page/channel_finder/providers/channel_finder_provider.dart';
import 'package:privacy_gui/page/channel_finder/services/channel_finder_service.dart';
import 'package:privacy_gui/page/dashboard/views/dialogs/wifi_channel_dialog.dart';
import 'package:privacy_gui/page/instant_setup/services/pnp_service.dart';
import 'package:privacy_gui/page/statistics/views/sections/stats_wifi_channels_section.dart';
import 'package:privacy_gui/page/wifi_settings/cards/usp_wifi_networks_card.dart';
import 'package:privacy_gui/page/wifi_settings/cards/usp_wifi_status_card.dart';
import 'package:privacy_gui/page/wifi_settings/models/mlo_status.dart';
import 'package:privacy_gui/page/wifi_settings/providers/mlo_status_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_advanced_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_settings_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_write_confirm_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';
import 'package:privacy_gui/page/wifi_settings/views/components/wifi_network_card.dart';
import 'package:privacy_gui/page/wifi_settings/views/tabs/wifi_advanced_tab.dart';
import 'package:privacy_gui/page/wifi_settings/views/tabs/wifi_list_tab.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../mocks/test_data/channel_finder_test_data.dart';
import '../../util/diagnostics_seam.dart' show screenOf;

class _MockUspClient extends Mock implements UspClient {}

class _MockUspAuthCoordinator extends Mock implements UspAuthCoordinator {}

class _MockSseOperationAwaiter extends Mock implements SseOperationAwaiter {}

typedef _CF = ChannelFinderTestData;

final _theme = AppTheme.create(
  brightness: Brightness.light,
  seedColor: Colors.blue,
  designThemeBuilder: (c) => CustomDesignTheme.fromJson({'style': 'flat'}),
);

// ---------------------------------------------------------------------------
// The router: one radio per reported band, each with one main network of its
// own name (so Quick Setup is off and the list shows a card per band). Every
// radio reports the same channels, standards and bit rate, so whatever
// differs between them on screen comes from the band alone.
// ---------------------------------------------------------------------------

Map<String, dynamic> _radios(List<String> bands,
        {int channel = 36, bool dfs = false}) =>
    {
      for (final (i, band) in bands.indexed) ...{
        'Device.WiFi.Radio.${i + 1}.Enable': true,
        'Device.WiFi.Radio.${i + 1}.Status': 'Up',
        'Device.WiFi.Radio.${i + 1}.Channel': channel,
        'Device.WiFi.Radio.${i + 1}.ChannelsInUse': '$channel',
        'Device.WiFi.Radio.${i + 1}.OperatingFrequencyBand': band,
        'Device.WiFi.Radio.${i + 1}.OperatingChannelBandwidth': '20MHz',
        'Device.WiFi.Radio.${i + 1}.PossibleChannels': '1,6,11,36,52,100,149',
        'Device.WiFi.Radio.${i + 1}.OperatingStandards': 'ax',
        'Device.WiFi.Radio.${i + 1}.SupportedStandards': 'a,n,ac,ax',
        'Device.WiFi.Radio.${i + 1}.TransmitPower': 100,
        'Device.WiFi.Radio.${i + 1}.MaxBitRate': 1200,
        'Device.WiFi.Radio.${i + 1}.AutoChannelEnable': false,
        'Device.WiFi.Radio.${i + 1}.IEEE80211hEnabled': dfs,
        'Device.WiFi.Radio.${i + 1}.SupportedOperatingChannelBandwidths': '',
      },
    };

Map<String, dynamic> _ssids(int count) => {
      for (var i = 1; i <= count; i++) ...{
        'Device.WiFi.SSID.$i.SSID': 'Net-$i',
        'Device.WiFi.SSID.$i.Enable': true,
        'Device.WiFi.SSID.$i.Status': 'Up',
        'Device.WiFi.SSID.$i.BSSID': 'AA:BB:CC:DD:EE:0$i',
        'Device.WiFi.SSID.$i.LowerLayers': 'Device.WiFi.Radio.$i.',
        'Device.WiFi.SSID.$i.Alias': 'wifi-$i',
      },
    };

Map<String, dynamic> _accessPoints(int count) => {
      for (var i = 1; i <= count; i++) ...{
        'Device.WiFi.AccessPoint.$i.Enable': true,
        'Device.WiFi.AccessPoint.$i.Status': 'Enabled',
        'Device.WiFi.AccessPoint.$i.Security.ModesSupported':
            'WPA2-Personal,WPA3-Personal',
        'Device.WiFi.AccessPoint.$i.Security.ModeEnabled': 'WPA2-Personal',
        'Device.WiFi.AccessPoint.$i.Security.EncryptionMode': 'AES',
        'Device.WiFi.AccessPoint.$i.Security.KeyPassphrase': 'password$i',
        'Device.WiFi.AccessPoint.$i.SSIDAdvertisementEnabled': true,
        'Device.WiFi.AccessPoint.$i.SSIDReference': 'Device.WiFi.SSID.$i.',
      },
    };

/// The bands the router reports, one radio each, in its order.
final _cases = <String, List<String>>{
  'tri-band': ['2.4GHz', '5GHz', '6GHz'],
  'spelled with spaces and lower case': ['2.4 ghz', '5 GHz', '6g'],
  'reported 6, 5, 2.4': ['6GHz', '5GHz', '2.4GHz'],
  'a band the contract does not name': ['2.4GHz', '5GHz', '60GHz'],
  'no band': ['2.4GHz', '5GHz', ''],
};

/// What the router reports about Wi-Fi bands, and what the pages do with it:
/// the real Wi-Fi data and settings services and notifiers over a mocked
/// [UspClient], the real Wi-Fi list and advanced tabs, the Wi-Fi status and
/// networks cards, the statistics channels section, the channel dialog, the
/// DFS save, and PnP's wizard data (#2189).
///
/// Pinned on `23c7e33e8` before the band's meaning moves out of the page
/// models, views and helpers into one value the services set. Values outside
/// the contract (`60GHz`, an empty band) are pinned too: some of them are
/// meant to change (decided on #2189: they read as unknown).
void main() {
  late _MockUspClient usp;

  late List<Map<String, dynamic>> sets;

  void routerWith(List<String> bands, {int channel = 36, bool dfs = false}) {
    Future<Map<String, dynamic>> answer(Invocation inv) async {
      final paths = inv.positionalArguments[0] as List<String>;
      final first = paths.isNotEmpty ? paths.first : '';
      if (first.startsWith('Device.WiFi.Radio.')) {
        return _radios(bands, channel: channel, dfs: dfs);
      }
      if (first.startsWith('Device.WiFi.SSID.')) return _ssids(bands.length);
      if (first.startsWith('Device.WiFi.AccessPoint.') &&
          !first.contains('AssociatedDevice')) {
        return _accessPoints(bands.length);
      }
      if (first.startsWith('Device.X_LINKSYS_Mesh.')) {
        return {
          'Device.X_LINKSYS_Mesh.ClientSteeringEnabled': false,
          'Device.X_LINKSYS_Mesh.NodeSteeringEnabled': false,
          'Device.X_LINKSYS_Mesh.MLOEnabled': true,
          'Device.X_LINKSYS_Mesh.MLOStatus': 'Inactive',
        };
      }
      return <String, dynamic>{};
    }

    when(() => usp.get(any())).thenAnswer(answer);
    when(() => usp.get(any(), priority: any(named: 'priority')))
        .thenAnswer(answer);
    when(() => usp.get(any(), fresh: any(named: 'fresh'))).thenAnswer(answer);
  }

  setUpAll(() {
    registerFallbackValue(<String, dynamic>{});
    registerFallbackValue(Duration.zero);
  });

  setUp(() {
    usp = _MockUspClient();
    sets = [];
    when(() => usp.isAuthenticated).thenReturn(true);
    when(() => usp.set(any(), allowPartial: any(named: 'allowPartial')))
        .thenAnswer((inv) async {
      sets.add(Map<String, dynamic>.from(inv.positionalArguments.first as Map));
      return {
        'success': true,
        'result': {'data': <String, dynamic>{}},
      };
    });
  });

  ProviderContainer containerFor([List<Override> extra = const []]) {
    final container = ProviderContainer(overrides: [
      ...extra,
      deviceCapabilitiesProvider.overrideWithValue(
          DeviceCapabilities(const {DeviceCapability.wifiMlo})),
      wifiAnswerWindowProvider
          .overrideWithValue(const Duration(milliseconds: 50)),
      wifiReadBackIntervalProvider
          .overrideWithValue(const Duration(milliseconds: 10)),
      wifiSaveDeadlineProvider
          .overrideWithValue(const Duration(milliseconds: 200)),
      uspClientProvider.overrideWithValue(usp),
      uspAuthCoordinatorProvider.overrideWithValue(_MockUspAuthCoordinator()),
      mutationGateProvider.overrideWithValue(MutationGate()),
      dataInvalidationProvider.overrideWith((ref) => const Stream.empty()),
      mloStatusProvider.overrideWith((ref) async => MloStatus.inactive),
    ]);
    addTearDown(container.dispose);
    container.listen(uspWifiSettingsProvider, (_, __) {});
    return container;
  }

  Future<void> pump(
    WidgetTester tester,
    ProviderContainer container,
    Widget child, {
    bool scroll = true,
  }) async {
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // The edit dialogs close through the router.
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => Scaffold(
          body: scroll ? SingleChildScrollView(child: child) : child,
        ),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: _theme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final MapEntry(key: name, value: bands) in _cases.entries) {
    group(name, () {
      setUp(() => routerWith(bands));

      testWidgets('the Wi-Fi list: cards, and each card\'s channel widths',
          (tester) async {
        final container = containerFor();
        await pump(tester, container, const UspWifiListTab(), scroll: false);
        final list = screenOf(tester, find.byType(UspWifiListTab));
        final widths = <String>[];
        final cards = find.byType(WifiNetworkCard);
        for (var i = 0; i < cards.evaluate().length; i++) {
          await tester.tap(find.descendant(
            of: cards.at(i),
            matching: find.text('Channel Width'),
          ));
          await tester.pumpAndSettle();
          widths.add(
              screenOf(tester, find.byType(AppRadioList<String>)).join(' / '));
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
        }
        pin('list', name, [...list, '--- widths', ...widths]);
      });

      testWidgets('the Wi-Fi status card: each radio\'s bars', (tester) async {
        final container = containerFor();
        await pump(tester, container, const UspWifiStatusCard(), scroll: false);
        final card = find.byType(UspWifiStatusCard);
        pin('status card', name, [
          ...screenOf(tester, card),
          '--- bars',
          for (final loader in tester.widgetList<AppLoader>(
              find.descendant(of: card, matching: find.byType(AppLoader))))
            '${loader.value?.toStringAsFixed(4)}',
        ]);
      });

      testWidgets('the Wi-Fi networks card: each network\'s band badges',
          (tester) async {
        final container = containerFor();
        await pump(tester, container, const UspWifiNetworksCard(),
            scroll: false);
        pin('networks card', name,
            screenOf(tester, find.byType(UspWifiNetworksCard)));
      });

      testWidgets('the channel finder card before a scan', (tester) async {
        final container = containerFor();
        await pump(tester, container, const ChannelFinderCard(), scroll: false);
        pin('channel finder', name,
            screenOf(tester, find.byType(ChannelFinderCard)));
      });

      testWidgets('the statistics channels section', (tester) async {
        final container = containerFor();
        await pump(tester, container, const StatsWifiChannelsSection());
        pin('statistics', name,
            screenOf(tester, find.byType(StatsWifiChannelsSection)));
      });

      testWidgets('the channel dialog for each radio, DFS on', (tester) async {
        routerWith(bands, dfs: true);
        final container = containerFor();
        final data = await container.read(wifiDataProvider.future);
        final out = <String>[];
        for (final radio in data.radioModels) {
          await pump(tester, container, WifiChannelDialog(radio: radio),
              scroll: false);
          final dropdown =
              tester.widget<AppDropdown<int>>(find.byType(AppDropdown<int>));
          out.add([
            ...screenOf(tester, find.byType(WifiChannelDialog)).take(1),
            for (final item in dropdown.items) dropdown.itemAsString!(item),
          ].join(' / '));
        }
        pin('channel dialog', name, out);
      });

      testWidgets('the advanced tab with MLO inactive', (tester) async {
        final container = containerFor();
        container.listen(uspWifiAdvancedProvider, (_, __) {});
        await pump(tester, container, const UspWifiAdvancedTab());
        pin('advanced', name,
            screenOf(tester, find.byType(UspWifiAdvancedTab)));
      });

      test('turning DFS off with every radio on channel 52: what is written',
          () async {
        routerWith(bands, channel: 52, dfs: true);
        final container = containerFor();
        container.listen(uspWifiAdvancedProvider, (_, __) {});
        final notifier = container.read(uspWifiAdvancedProvider.notifier);
        await notifier.fetch();
        notifier.setDfsEnabled(false);
        try {
          await notifier.save();
        } catch (_) {
          // The read-back sees the router unchanged; only the write matters.
        }
        pin('dfs off', name, [
          for (final (i, set) in sets.indexed)
            for (final MapEntry(:key, :value) in set.entries)
              'set $i: $key = $value',
        ]);
      });

      test('PnP: the bands the wizard offers, in order', () async {
        final data = await PnpService(usp).fetchWizardData();
        pin('pnp', name, [
          for (final band in data.main.bands)
            '${band.bandName} (${band.frequency})',
        ]);
      });
    });
  }
  // A scan, on the channel finder's own router (ChannelFinderTestData): two
  // radios, Radio.1 and Radio.2, with the bands each case names.
  final scanCases = <String, (String, String)>{
    'scan: 2.4GHz / 5GHz': ('2.4GHz', '5GHz'),
    'scan: spelled 2.4 ghz / 5 GHz': ('2.4 ghz', '5 GHz'),
    'scan: 2.4GHz / 60GHz': ('2.4GHz', '60GHz'),
  };
  for (final MapEntry(key: name, value: (band1, band2)) in scanCases.entries) {
    testWidgets('$name: the channel finder card before and after',
        (tester) async {
      final radios = <String, dynamic>{
        for (final MapEntry(:key, :value) in _CF.radiosRows().entries)
          key: key == 'Device.WiFi.Radio.1.OperatingFrequencyBand'
              ? band1
              : key == 'Device.WiFi.Radio.2.OperatingFrequencyBand'
                  ? band2
                  : value,
      };
      final scans = {
        ..._CF.scanResultRows(
            radioPath: _CF.dataElements5,
            instance: 1,
            timeStamp: '2026-11-26T10:54:36.854579844Z',
            utilization: {36: 10, 40: 2, 44: 10, 48: 11, 149: 10}),
        ..._CF.scanResultRows(
            radioPath: _CF.dataElements24,
            instance: 1,
            timeStamp: '2026-11-26T10:56:44.90625725Z',
            utilization: {1: 60, 6: 84, 11: 52}),
      };
      Future<Map<String, dynamic>> answer(Invocation inv) async {
        final paths = inv.positionalArguments[0] as List<String>;
        final first = paths.isNotEmpty ? paths.first : '';
        if (first.startsWith('Device.WiFi.Radio.')) return radios;
        if (first.startsWith('Device.WiFi.SSID.')) return _CF.ssidsRows();
        if (first.startsWith('Device.WiFi.AccessPoint.') &&
            !first.contains('AssociatedDevice')) {
          return _accessPoints(2);
        }
        if (paths.any((p) => p.contains('.ScanResult.'))) return scans;
        if (paths.any((p) => p.endsWith('ControllerID'))) {
          return _CF.networkInfoRows();
        }
        if (first.startsWith('Device.WiFi.DataElements.')) {
          return _CF.dataElementsRows();
        }
        return <String, dynamic>{};
      }

      when(() => usp.get(any())).thenAnswer(answer);
      when(() => usp.get(any(), priority: any(named: 'priority')))
          .thenAnswer(answer);
      when(() => usp.get(any(), fresh: any(named: 'fresh'))).thenAnswer(answer);
      when(() => usp.operate(any(), args: any(named: 'args')))
          .thenAnswer((_) async => <String, dynamic>{});
      final awaiter = _MockSseOperationAwaiter();
      when(() => awaiter.execute(
            operateCommand: any(named: 'operateCommand'),
            referencePath: any(named: 'referencePath'),
            timeout: any(named: 'timeout'),
          )).thenAnswer((_) async => _CF.neighborScanResult([
            _CF.neighbor(channel: 48, ssid: 'Lobby', signal: -45),
            _CF.neighbor(
                radio: 'Device.WiFi.Radio.1',
                channel: 1,
                ssid: 'Cafe',
                signal: -52),
          ]));
      final container = containerFor([
        channelFinderServiceProvider.overrideWithValue(ChannelFinderService(
          usp,
          awaiter,
          isLiveUpdatesConnected: () => true,
          timings: const ChannelFinderTimings(
            neighborScanTimeout: Duration(seconds: 90),
            channelScanFirstRead: Duration.zero,
            channelScanReadInterval: Duration.zero,
            channelScanTimeout: Duration.zero,
          ),
        )),
      ]);
      await pump(tester, container, const ChannelFinderCard(), scroll: false);
      final before = screenOf(tester, find.byType(ChannelFinderCard));
      await tester.runAsync(
          () => container.read(channelFinderProvider.notifier).scan());
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      pin('channel finder scan', name, [
        ...before,
        '--- after the scan',
        // The scan is stamped with the wall clock (DateTime.now()).
        for (final line in screenOf(tester, find.byType(ChannelFinderCard)))
          line.startsWith('Last scan: ') ? 'Last scan: (time)' : line,
      ]);
    });
  }
}

/// Compares [actual] with what the base showed for [kind] / [name].
void pin(String kind, String name, List<String> actual) {
  final expected = _expected[kind]?[name];
  expect(expected, isNotNull, reason: 'no expectation for $kind / $name');
  expect(actual, expected);
}

// Read from a run on the base (23c7e33e8). A case missing here fails.
// Changed on purpose since (#2189, a band outside the contract is unknown):
// for 60GHz, the list's band name, the status card's bit-rate scale, the
// networks card's badge and PnP's band name.
const _expected = <String, Map<String, List<String>>>{
  'list': {
    'tri-band': [
      'icon:eedd',
      'Quick Setup',
      'Apply the same WiFi settings to all bands at once',
      'Main',
      '2.4 GHz',
      'Name',
      'Net-1',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      'Main',
      '5 GHz',
      'Name',
      'Net-2',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      'Main',
      '6 GHz',
      'Name',
      'Net-3',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      '--- widths',
      'Auto / 7 channels available / icon:circle / 20MHz / 7 channels available / 40MHz',
      'Auto / 5 channels available / icon:circle / 20MHz / 5 channels available / 40MHz / 80MHz / 160MHz',
      'Auto / 7 channels available / icon:circle / 20MHz / 7 channels available / 40MHz / 80MHz / 160MHz',
    ],
    'spelled with spaces and lower case': [
      'icon:eedd',
      'Quick Setup',
      'Apply the same WiFi settings to all bands at once',
      'Main',
      '2.4 GHz',
      'Name',
      'Net-1',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      'Main',
      '5 GHz',
      'Name',
      'Net-2',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      'Main',
      '6 GHz',
      'Name',
      'Net-3',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      '--- widths',
      'Auto / 7 channels available / icon:circle / 20MHz / 7 channels available / 40MHz',
      'Auto / 5 channels available / icon:circle / 20MHz / 5 channels available / 40MHz / 80MHz / 160MHz',
      'Auto / 7 channels available / icon:circle / 20MHz / 7 channels available / 40MHz / 80MHz / 160MHz',
    ],
    'reported 6, 5, 2.4': [
      'icon:eedd',
      'Quick Setup',
      'Apply the same WiFi settings to all bands at once',
      'Main',
      '2.4 GHz',
      'Name',
      'Net-3',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      'Main',
      '5 GHz',
      'Name',
      'Net-2',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      'Main',
      '6 GHz',
      'Name',
      'Net-1',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      '--- widths',
      'Auto / 7 channels available / icon:circle / 20MHz / 7 channels available / 40MHz',
      'Auto / 5 channels available / icon:circle / 20MHz / 5 channels available / 40MHz / 80MHz / 160MHz',
      'Auto / 7 channels available / icon:circle / 20MHz / 7 channels available / 40MHz / 80MHz / 160MHz',
    ],
    'a band the contract does not name': [
      'icon:eedd',
      'Quick Setup',
      'Apply the same WiFi settings to all bands at once',
      'Main',
      '2.4 GHz',
      'Name',
      'Net-1',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      'Main',
      '5 GHz',
      'Name',
      'Net-2',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      'Main',
      '60GHz',
      'Name',
      'Net-3',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      '--- widths',
      'Auto / 7 channels available / icon:circle / 20MHz / 7 channels available / 40MHz',
      'Auto / 5 channels available / icon:circle / 20MHz / 5 channels available / 40MHz / 80MHz / 160MHz',
      'Auto / 7 channels available / icon:circle / 20MHz / 7 channels available / 40MHz / 80MHz / 160MHz',
    ],
    'no band': [
      'icon:eedd',
      'Quick Setup',
      'Apply the same WiFi settings to all bands at once',
      'Main',
      '2.4 GHz',
      'Name',
      'Net-1',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      'Main',
      '5 GHz',
      'Name',
      'Net-2',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      'Main',
      'Unknown',
      'Name',
      'Net-3',
      'icon:e048',
      'Password',
      '••••••••••••',
      'icon:e048',
      'Security mode',
      'WPA2-Personal',
      'icon:e048',
      'WiFi Mode',
      'Mixed',
      'icon:e048',
      'Broadcast SSID',
      'Channel Width',
      '20MHz',
      'icon:e048',
      'Channel',
      '36',
      'icon:e048',
      '--- widths',
      'Auto / 7 channels available / icon:circle / 20MHz / 7 channels available / 40MHz',
      'Auto / 5 channels available / icon:circle / 20MHz / 5 channels available / 40MHz / 80MHz / 160MHz',
      'Auto / 7 channels available / icon:circle / 20MHz / 7 channels available / 40MHz / 80MHz / 160MHz',
    ],
  },
  'status card': {
    'tri-band': [
      'WiFi Status',
      '3 / 3 radios',
      'Radio: 2.4GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-1',
      'WPA2-Personal',
      'AES',
      'Radio: 5GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-2',
      'WPA2-Personal',
      'AES',
      'Radio: 6GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-3',
      'WPA2-Personal',
      'AES',
      'View details',
      'icon:e09b',
      '--- bars',
      '1.0000',
      '1.0000',
      '1.0000',
      '0.2500',
      '1.0000',
      '0.1250',
    ],
    'spelled with spaces and lower case': [
      'WiFi Status',
      '3 / 3 radios',
      'Radio: 2.4GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-1',
      'WPA2-Personal',
      'AES',
      'Radio: 5GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-2',
      'WPA2-Personal',
      'AES',
      'Radio: 6GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-3',
      'WPA2-Personal',
      'AES',
      'View details',
      'icon:e09b',
      '--- bars',
      '1.0000',
      '1.0000',
      '1.0000',
      '0.2500',
      '1.0000',
      '0.1250',
    ],
    'reported 6, 5, 2.4': [
      'WiFi Status',
      '3 / 3 radios',
      'Radio: 6GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-1',
      'WPA2-Personal',
      'AES',
      'Radio: 5GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-2',
      'WPA2-Personal',
      'AES',
      'Radio: 2.4GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-3',
      'WPA2-Personal',
      'AES',
      'View details',
      'icon:e09b',
      '--- bars',
      '1.0000',
      '0.1250',
      '1.0000',
      '0.2500',
      '1.0000',
      '1.0000',
    ],
    'a band the contract does not name': [
      'WiFi Status',
      '3 / 3 radios',
      'Radio: 2.4GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-1',
      'WPA2-Personal',
      'AES',
      'Radio: 5GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-2',
      'WPA2-Personal',
      'AES',
      'Radio: 60GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-3',
      'WPA2-Personal',
      'AES',
      'View details',
      'icon:e09b',
      '--- bars',
      '1.0000',
      '1.0000',
      '1.0000',
      '0.2500',
      '1.0000',
      '1.0000',
    ],
    'no band': [
      'WiFi Status',
      '3 / 3 radios',
      'Radio: 2.4GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-1',
      'WPA2-Personal',
      'AES',
      'Radio: 5GHz',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-2',
      'WPA2-Personal',
      'AES',
      'Radio: ',
      'Tx Power',
      '100%',
      'Bit Rate',
      '1200 Mbps',
      'Channel',
      '36',
      'icon:e21a',
      'Bandwidth',
      '20MHz',
      'Standards',
      'a,n,ac,ax',
      'Access Points',
      'Net-3',
      'WPA2-Personal',
      'AES',
      'View details',
      'icon:e09b',
      '--- bars',
      '1.0000',
      '1.0000',
      '1.0000',
      '0.2500',
      '1.0000',
      '1.0000',
    ],
  },
  'networks card': {
    'tri-band': [
      'WiFi Networks',
      'Net-1',
      '2.4G',
      'icon:devices',
      '0',
      'Net-2',
      '5G',
      'icon:devices',
      '0',
      'Net-3',
      '6G',
      'icon:devices',
      '0',
      '3 items',
      '·',
      'View all',
      'icon:e09b',
    ],
    'spelled with spaces and lower case': [
      'WiFi Networks',
      'Net-1',
      '2.4G',
      'icon:devices',
      '0',
      'Net-2',
      '5G',
      'icon:devices',
      '0',
      'Net-3',
      '6G',
      'icon:devices',
      '0',
      '3 items',
      '·',
      'View all',
      'icon:e09b',
    ],
    'reported 6, 5, 2.4': [
      'WiFi Networks',
      'Net-1',
      '6G',
      'icon:devices',
      '0',
      'Net-2',
      '5G',
      'icon:devices',
      '0',
      'Net-3',
      '2.4G',
      'icon:devices',
      '0',
      '3 items',
      '·',
      'View all',
      'icon:e09b',
    ],
    'a band the contract does not name': [
      'WiFi Networks',
      'Net-1',
      '2.4G',
      'icon:devices',
      '0',
      'Net-2',
      '5G',
      'icon:devices',
      '0',
      'Net-3',
      '60GHz',
      'icon:devices',
      '0',
      '3 items',
      '·',
      'View all',
      'icon:e09b',
    ],
    'no band': [
      'WiFi Networks',
      'Net-1',
      '2.4G',
      'icon:devices',
      '0',
      'Net-2',
      '5G',
      'icon:devices',
      '0',
      'Net-3',
      '',
      'icon:devices',
      '0',
      '3 items',
      '·',
      'View all',
      'icon:e09b',
    ],
  },
  'channel finder': {
    'tri-band': [
      'Channel Finder',
      'No scan yet. Scan to see how busy each channel is.',
      'Auto Channel',
      '2.4GHz · Off',
      '5GHz · Off',
      '6GHz · Off',
      'Scan',
      'View details',
      'icon:e09b',
    ],
    'spelled with spaces and lower case': [
      'Channel Finder',
      'No scan yet. Scan to see how busy each channel is.',
      'Auto Channel',
      '2.4GHz · Off',
      '5GHz · Off',
      '6GHz · Off',
      'Scan',
      'View details',
      'icon:e09b',
    ],
    'reported 6, 5, 2.4': [
      'Channel Finder',
      'No scan yet. Scan to see how busy each channel is.',
      'Auto Channel',
      '2.4GHz · Off',
      '5GHz · Off',
      '6GHz · Off',
      'Scan',
      'View details',
      'icon:e09b',
    ],
    'a band the contract does not name': [
      'Channel Finder',
      'No scan yet. Scan to see how busy each channel is.',
      'Auto Channel',
      '2.4GHz · Off',
      '5GHz · Off',
      '60GHz · Off',
      'Scan',
      'View details',
      'icon:e09b',
    ],
    'no band': [
      'Channel Finder',
      'No scan yet. Scan to see how busy each channel is.',
      'Auto Channel',
      '2.4GHz · Off',
      '5GHz · Off',
      ' · Off',
      'Scan',
      'View details',
      'icon:e09b',
    ],
  },
  'statistics': {
    'tri-band': [
      'WiFi Channels',
      'Radio channel allocation and client distribution',
      '2.4GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
      '5GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
      '6GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
    ],
    'spelled with spaces and lower case': [
      'WiFi Channels',
      'Radio channel allocation and client distribution',
      '2.4GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
      '5GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
      '6GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
    ],
    'reported 6, 5, 2.4': [
      'WiFi Channels',
      'Radio channel allocation and client distribution',
      '6GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
      '5GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
      '2.4GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
    ],
    'a band the contract does not name': [
      'WiFi Channels',
      'Radio channel allocation and client distribution',
      '2.4GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
      '5GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
      '60GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
    ],
    'no band': [
      'WiFi Channels',
      'Radio channel allocation and client distribution',
      '2.4GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
      '5GHz',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
      '',
      'icon:e015',
      '0',
      'Channel 36  ·  20MHz',
      'SNR: —',
    ],
  },
  'channel dialog': {
    'tri-band': [
      'Channel — 2.4GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 / 100 / 149',
      'Channel — 5GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 · DFS / 100 · DFS / 149',
      'Channel — 6GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 / 100 / 149',
    ],
    'spelled with spaces and lower case': [
      'Channel — 2.4GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 / 100 / 149',
      'Channel — 5GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 · DFS / 100 · DFS / 149',
      'Channel — 6GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 / 100 / 149',
    ],
    'reported 6, 5, 2.4': [
      'Channel — 6GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 / 100 / 149',
      'Channel — 5GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 · DFS / 100 · DFS / 149',
      'Channel — 2.4GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 / 100 / 149',
    ],
    'a band the contract does not name': [
      'Channel — 2.4GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 / 100 / 149',
      'Channel — 5GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 · DFS / 100 · DFS / 149',
      'Channel — 60GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 / 100 / 149',
    ],
    'no band': [
      'Channel — 2.4GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 / 100 / 149',
      'Channel — 5GHz / Auto (recommended) / 1 / 6 / 11 / 36 / 52 · DFS / 100 · DFS / 149',
      'Channel —  / Auto (recommended) / 1 / 6 / 11 / 36 / 52 / 100 / 149',
    ],
  },
  'advanced': {
    'tri-band': [
      'Client Steering',
      'Allow your network to guide WiFi devices to a better connection across nodes and frequency bands.',
      'Node Steering',
      'Allow mesh nodes using wireless backhaul to switch to a better connection through another node.',
      'Dynamic Frequency Selection (DFS)',
      'Enables IEEE 802.11h on 5 GHz radios, which activates both Dynamic Frequency Selection (DFS) and Transmit Power Control (TPC).\n\nDFS allows the router to use 5 GHz channels shared with radar systems. If a radar signal is detected, the router will automatically switch to an unoccupied channel, which may cause a brief interruption in connectivity.',
      'Multi-Link Operation',
      'Inactive',
      'Allow devices to use multiple bands and frequency channels simultaneously. This increases speed, reduces latency, and makes for a more reliable connection.',
      'Use the same Wi-Fi name, password and WPA3 security on 2.4 GHz, 5 GHz and 6 GHz.',
      'Channel Finder',
      'See how busy each WiFi channel is around your router.',
      'icon:chevron_right',
    ],
    'spelled with spaces and lower case': [
      'Client Steering',
      'Allow your network to guide WiFi devices to a better connection across nodes and frequency bands.',
      'Node Steering',
      'Allow mesh nodes using wireless backhaul to switch to a better connection through another node.',
      'Dynamic Frequency Selection (DFS)',
      'Enables IEEE 802.11h on 5 GHz radios, which activates both Dynamic Frequency Selection (DFS) and Transmit Power Control (TPC).\n\nDFS allows the router to use 5 GHz channels shared with radar systems. If a radar signal is detected, the router will automatically switch to an unoccupied channel, which may cause a brief interruption in connectivity.',
      'Multi-Link Operation',
      'Inactive',
      'Allow devices to use multiple bands and frequency channels simultaneously. This increases speed, reduces latency, and makes for a more reliable connection.',
      'Use the same Wi-Fi name, password and WPA3 security on 2.4 GHz, 5 GHz and 6 GHz.',
      'Channel Finder',
      'See how busy each WiFi channel is around your router.',
      'icon:chevron_right',
    ],
    'reported 6, 5, 2.4': [
      'Client Steering',
      'Allow your network to guide WiFi devices to a better connection across nodes and frequency bands.',
      'Node Steering',
      'Allow mesh nodes using wireless backhaul to switch to a better connection through another node.',
      'Dynamic Frequency Selection (DFS)',
      'Enables IEEE 802.11h on 5 GHz radios, which activates both Dynamic Frequency Selection (DFS) and Transmit Power Control (TPC).\n\nDFS allows the router to use 5 GHz channels shared with radar systems. If a radar signal is detected, the router will automatically switch to an unoccupied channel, which may cause a brief interruption in connectivity.',
      'Multi-Link Operation',
      'Inactive',
      'Allow devices to use multiple bands and frequency channels simultaneously. This increases speed, reduces latency, and makes for a more reliable connection.',
      'Use the same Wi-Fi name, password and WPA3 security on 2.4 GHz, 5 GHz and 6 GHz.',
      'Channel Finder',
      'See how busy each WiFi channel is around your router.',
      'icon:chevron_right',
    ],
    'a band the contract does not name': [
      'Client Steering',
      'Allow your network to guide WiFi devices to a better connection across nodes and frequency bands.',
      'Node Steering',
      'Allow mesh nodes using wireless backhaul to switch to a better connection through another node.',
      'Dynamic Frequency Selection (DFS)',
      'Enables IEEE 802.11h on 5 GHz radios, which activates both Dynamic Frequency Selection (DFS) and Transmit Power Control (TPC).\n\nDFS allows the router to use 5 GHz channels shared with radar systems. If a radar signal is detected, the router will automatically switch to an unoccupied channel, which may cause a brief interruption in connectivity.',
      'Multi-Link Operation',
      'Inactive',
      'Allow devices to use multiple bands and frequency channels simultaneously. This increases speed, reduces latency, and makes for a more reliable connection.',
      'Use the same Wi-Fi name, password and WPA3 security on 2.4 GHz and 5 GHz.',
      'Channel Finder',
      'See how busy each WiFi channel is around your router.',
      'icon:chevron_right',
    ],
    'no band': [
      'Client Steering',
      'Allow your network to guide WiFi devices to a better connection across nodes and frequency bands.',
      'Node Steering',
      'Allow mesh nodes using wireless backhaul to switch to a better connection through another node.',
      'Dynamic Frequency Selection (DFS)',
      'Enables IEEE 802.11h on 5 GHz radios, which activates both Dynamic Frequency Selection (DFS) and Transmit Power Control (TPC).\n\nDFS allows the router to use 5 GHz channels shared with radar systems. If a radar signal is detected, the router will automatically switch to an unoccupied channel, which may cause a brief interruption in connectivity.',
      'Multi-Link Operation',
      'Inactive',
      'Allow devices to use multiple bands and frequency channels simultaneously. This increases speed, reduces latency, and makes for a more reliable connection.',
      'Use the same Wi-Fi name, password and WPA3 security on 2.4 GHz and 5 GHz.',
      'Channel Finder',
      'See how busy each WiFi channel is around your router.',
      'icon:chevron_right',
    ],
  },
  'dfs off': {
    'tri-band': [
      'set 0: Device.WiFi.Radio.2.IEEE80211hEnabled = false',
      'set 0: Device.WiFi.Radio.2.AutoChannelEnable = true',
    ],
    'spelled with spaces and lower case': [
      'set 0: Device.WiFi.Radio.2.IEEE80211hEnabled = false',
      'set 0: Device.WiFi.Radio.2.AutoChannelEnable = true',
    ],
    'reported 6, 5, 2.4': [
      'set 0: Device.WiFi.Radio.2.IEEE80211hEnabled = false',
      'set 0: Device.WiFi.Radio.2.AutoChannelEnable = true',
    ],
    'a band the contract does not name': [
      'set 0: Device.WiFi.Radio.2.IEEE80211hEnabled = false',
      'set 0: Device.WiFi.Radio.2.AutoChannelEnable = true',
    ],
    'no band': [
      'set 0: Device.WiFi.Radio.2.IEEE80211hEnabled = false',
      'set 0: Device.WiFi.Radio.2.AutoChannelEnable = true',
    ],
  },
  'pnp': {
    'tri-band': [
      '2.4 GHz (2.4GHz)',
      '5 GHz (5GHz)',
      '6 GHz (6GHz)',
    ],
    'spelled with spaces and lower case': [
      '2.4 GHz (2.4 ghz)',
      '5 GHz (5 GHz)',
      '6 GHz (6g)',
    ],
    'reported 6, 5, 2.4': [
      '2.4 GHz (2.4GHz)',
      '5 GHz (5GHz)',
      '6 GHz (6GHz)',
    ],
    'a band the contract does not name': [
      '2.4 GHz (2.4GHz)',
      '5 GHz (5GHz)',
      '60GHz (60GHz)',
    ],
    'no band': [
      '2.4 GHz (2.4GHz)',
      '5 GHz (5GHz)',
      ' ()',
    ],
  },
  'channel finder scan': {
    'scan: 2.4GHz / 5GHz': [
      'Channel Finder',
      'No scan yet. Scan to see how busy each channel is.',
      'Auto Channel',
      '5GHz · Off',
      'Scan',
      'View details',
      'icon:e09b',
      '--- after the scan',
      'Channel Finder',
      '2.4GHz',
      'Busyness not measured',
      'Channel 1 · 1 network',
      '5GHz',
      'Busyness not measured',
      'Channel 48 · 1 network',
      'Auto Channel',
      'Off',
      'Scan again',
      'Last scan: (time)',
      'View details',
      'icon:e09b',
    ],
    'scan: spelled 2.4 ghz / 5 GHz': [
      'Channel Finder',
      'No scan yet. Scan to see how busy each channel is.',
      'Auto Channel',
      '5GHz · Off',
      'Scan',
      'View details',
      'icon:e09b',
      '--- after the scan',
      'Channel Finder',
      '2.4 ghz',
      'Busyness not measured',
      'Channel 1 · 1 network',
      '5 GHz',
      'Busyness not measured',
      'Channel 48 · 1 network',
      'Auto Channel',
      'Off',
      'Scan again',
      'Last scan: (time)',
      'View details',
      'icon:e09b',
    ],
    'scan: 2.4GHz / 60GHz': [
      'Channel Finder',
      'No scan yet. Scan to see how busy each channel is.',
      'Auto Channel',
      '60GHz · Off',
      'Scan',
      'View details',
      'icon:e09b',
      '--- after the scan',
      'Channel Finder',
      '2.4GHz',
      'Busyness not measured',
      'Channel 1 · 1 network',
      '60GHz',
      'Busyness not measured',
      'Channel 48 · 1 network',
      'Auto Channel',
      'Off',
      'Scan again',
      'Last scan: (time)',
      'View details',
      'icon:e09b',
    ],
  },
};
