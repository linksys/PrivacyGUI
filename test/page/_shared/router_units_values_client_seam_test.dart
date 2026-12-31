import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/data/data_invalidation_provider.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/sse_operation_awaiter.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/models/system_monitor_state.dart';
import 'package:privacy_gui/page/_shared/providers/card_tab_state_provider.dart';
import 'package:privacy_gui/page/_shared/providers/usp_system_monitor_notifier.dart';
import 'package:privacy_gui/page/admin/providers/system_info_data_provider.dart';
import 'package:privacy_gui/page/channel_finder/cards/channel_finder_card.dart';
import 'package:privacy_gui/page/channel_finder/providers/channel_finder_provider.dart';
import 'package:privacy_gui/page/channel_finder/services/channel_finder_service.dart';
import 'package:privacy_gui/page/channel_finder/views/components/channel_finder_chart.dart';
import 'package:privacy_gui/page/channel_finder/views/components/channel_finder_content.dart';
import 'package:privacy_gui/page/dashboard/providers/dashboard_domain_ready_provider.dart';
import 'package:privacy_gui/page/dashboard/views/components/usp_system_status_card.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/statistics/views/sections/stats_system_gauges_section.dart';
import 'package:privacy_gui/page/statistics/views/sections/stats_wifi_speed_section.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_result.dart';
import 'package:privacy_gui/page/unified_diagnostics/models/diagnostic_state.dart';
import 'package:privacy_gui/page/unified_diagnostics/services/diagnostic_report_service.dart';
import 'package:privacy_gui/page/unified_diagnostics/views/widgets/diagnostic_result_card.dart';
import 'package:privacy_gui/page/wifi_settings/cards/usp_wifi_performance_card.dart';
import 'package:privacy_gui/page/wifi_settings/models/mlo_status.dart';
import 'package:privacy_gui/page/wifi_settings/providers/mlo_status_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../mocks/provider_overrides/mock_devices.dart';
import '../../mocks/test_data/channel_finder_test_data.dart';
import '../../mocks/test_data/devices_test_data.dart';
import '../../util/diagnostics_seam.dart' show screenOf;

class _MockUspClient extends Mock implements UspClient {}

class _MockUspAuthCoordinator extends Mock implements UspAuthCoordinator {}

class _MockSseOperationAwaiter extends Mock implements SseOperationAwaiter {}

class _Authenticated extends AppConnectionStateNotifier {
  @override
  AppConnectionState build() => AppConnectionState.authenticated;
}

typedef _CF = ChannelFinderTestData;

final _theme = AppTheme.create(
  brightness: Brightness.light,
  seedColor: Colors.blue,
  designThemeBuilder: (c) => CustomDesignTheme.fromJson({'style': 'flat'}),
);

Map<String, dynamic> _accessPoints(int count) => {
      for (var i = 1; i <= count; i++) ...{
        'Device.WiFi.AccessPoint.$i.Enable': true,
        'Device.WiFi.AccessPoint.$i.Status': 'Enabled',
        'Device.WiFi.AccessPoint.$i.Security.ModesSupported': 'WPA2-Personal',
        'Device.WiFi.AccessPoint.$i.Security.ModeEnabled': 'WPA2-Personal',
        'Device.WiFi.AccessPoint.$i.Security.EncryptionMode': 'AES',
        'Device.WiFi.AccessPoint.$i.Security.KeyPassphrase': 'password$i',
        'Device.WiFi.AccessPoint.$i.SSIDAdvertisementEnabled': true,
        'Device.WiFi.AccessPoint.$i.SSIDReference': 'Device.WiFi.SSID.$i.',
      },
    };

/// What the router reports about how busy channels are, on DataElements'
/// 0–255 scale: each radio's `Utilization` when the Wi-Fi data is read and
/// when the Channels tab reads it again (as the router sends it; null is no
/// leaf), and one channel scan per band (channel → value). Channel Finder's
/// router: 2.4 GHz on channel 1, 5 GHz on 48.
typedef _Busy = ({
  String? radio5,
  String? radio24,
  String? reread5,
  String? reread24,
  Map<int, int> scan5,
  Map<int, int> scan24,
});

final _busyCases = <String, _Busy>{
  'the edges of the scale': (
    radio5: '128',
    radio24: '127',
    reread5: '255',
    reread24: '0',
    scan5: {36: 0, 40: 127, 44: 128, 48: 255, 149: 64},
    scan24: {1: 127, 6: 128, 11: 255},
  ),
  'in use busy, others idle': (
    radio5: '64',
    radio24: '200',
    reread5: '1',
    reread24: '254',
    scan5: {36: 200, 40: 1, 44: 254, 48: 100, 149: 126},
    scan24: {1: 200, 6: 2, 11: 51},
  ),
  'no reading': (
    radio5: null,
    radio24: '256',
    reread5: '',
    reread24: null,
    scan5: {36: 10},
    scan24: {6: 30},
  ),
};

/// `Device.DeviceInfo.MemoryStatus.Total` and `.Free`, in KiB, as the router
/// sends them.
final _memoryCases = <String, (String, String)>{
  '512 MiB, half free': ('524288', '262144'),
  'sizes that do not divide': ('1000000', '123456'),
  'all free': ('2097152', '2097152'),
  'more free than total': ('100', '200'),
  'nothing reported': ('0', '0'),
};

/// Each Wi-Fi client's `LastDataDownlinkRate` and `LastDataUplinkRate`, in
/// kbps, as the router sends them.
final _rateCases = <String, List<(String, String)>>{
  'four clients': [
    ('866700', '400000'),
    ('1000', '999'),
    ('2402000', '1'),
    ('0', ''),
  ],
};

/// How busy channels are, memory and Wi-Fi client rates: what the router
/// reports in its own units, and every figure the pages show from them. The
/// real Wi-Fi data, Channel Finder, system info and system monitor services
/// and notifiers over a mocked [UspClient], and the real cards, sections and
/// the diagnostics congestion step (#2190).
///
/// Pinned on `ae645c42a` before the 0–255 scale and KiB leave the page models
/// and views for values the services set.
void main() {
  late _MockUspClient usp;

  setUpAll(() {
    registerFallbackValue(<String, dynamic>{});
    registerFallbackValue(Duration.zero);
  });

  setUp(() {
    usp = _MockUspClient();
    when(() => usp.isAuthenticated).thenReturn(true);
  });

  void answerWith(Map<String, dynamic> Function(List<String> paths) rows) {
    Future<Map<String, dynamic>> answer(Invocation inv) async =>
        rows(inv.positionalArguments[0] as List<String>);
    when(() => usp.get(any())).thenAnswer(answer);
    when(() => usp.get(any(), priority: any(named: 'priority')))
        .thenAnswer(answer);
    when(() => usp.get(any(), fresh: any(named: 'fresh'))).thenAnswer(answer);
  }

  ProviderContainer containerFor([List<Override> extra = const []]) {
    final container = ProviderContainer(overrides: [
      ...extra,
      deviceCapabilitiesProvider
          .overrideWithValue(DeviceCapabilities(const <DeviceCapability>{})),
      uspClientProvider.overrideWithValue(usp),
      uspAuthCoordinatorProvider.overrideWithValue(_MockUspAuthCoordinator()),
      mutationGateProvider.overrideWithValue(MutationGate()),
      dataInvalidationProvider.overrideWith((ref) => const Stream.empty()),
      mloStatusProvider.overrideWith((ref) async => MloStatus.inactive),
      devicesDataProvider.overrideWith(() =>
          FixedDevicesDataNotifier(DevicesTestData.createSimpleDevicesData())),
    ]);
    addTearDown(container.dispose);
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

  /// Every [AppLoader] under [scope]: its value and which theme colour it is.
  List<String> loadersOf(WidgetTester tester, Finder scope) {
    final context = tester.element(scope);
    final theme = Theme.of(context);
    final names = {
      theme.extension<AppColorScheme>()?.semanticWarning: 'warning',
      theme.colorScheme.error: 'error',
      theme.colorScheme.primary: 'primary',
      theme.colorScheme.outline: 'outline',
    };
    return [
      for (final loader in tester.widgetList<AppLoader>(
          find.descendant(of: scope, matching: find.byType(AppLoader))))
        '${loader.value?.toStringAsFixed(4)} '
            '${names[loader.color] ?? loader.color}',
    ];
  }

  // -------------------------------------------------------------------------
  // How busy channels are
  // -------------------------------------------------------------------------

  for (final MapEntry(key: name, value: c) in _busyCases.entries) {
    group('busy: $name', () {
      var reread = false;
      var scanned = false;

      setUp(() {
        reread = false;
        scanned = false;
        final scans = {
          ..._CF.scanResultRows(
              radioPath: _CF.dataElements5,
              instance: 1,
              timeStamp: '2026-11-26T10:54:36.854579844Z',
              utilization: c.scan5),
          ..._CF.scanResultRows(
              radioPath: _CF.dataElements24,
              instance: 1,
              timeStamp: '2026-11-26T10:56:44.90625725Z',
              utilization: c.scan24),
        };
        answerWith((paths) {
          final first = paths.isNotEmpty ? paths.first : '';
          if (first.startsWith('Device.WiFi.Radio.')) return _CF.radiosRows();
          if (first.startsWith('Device.WiFi.SSID.')) return _CF.ssidsRows();
          if (first.startsWith('Device.WiFi.AccessPoint.') &&
              !first.contains('AssociatedDevice')) {
            return _accessPoints(2);
          }
          // No scan result before the scan, so the one after it is new.
          if (paths.any((p) => p.contains('.ScanResult.'))) {
            return scanned ? scans : <String, dynamic>{};
          }
          if (paths.any((p) => p.endsWith('ControllerID'))) {
            return _CF.networkInfoRows();
          }
          if (first.startsWith('Device.WiFi.DataElements.')) {
            final five = reread ? c.reread5 : c.radio5;
            final two = reread ? c.reread24 : c.radio24;
            return {
              ..._CF.dataElementsRows(),
              if (five != null) '${_CF.dataElements5}Utilization': five,
              if (two != null) '${_CF.dataElements24}Utilization': two,
            };
          }
          return <String, dynamic>{};
        });
        when(() => usp.operate(any(), args: any(named: 'args')))
            .thenAnswer((_) async {
          scanned = true;
          return <String, dynamic>{};
        });
      });

      testWidgets('Channel Finder: the card and the page after a scan',
          (tester) async {
        final awaiter = _MockSseOperationAwaiter();
        when(() => awaiter.execute(
              operateCommand: any(named: 'operateCommand'),
              referencePath: any(named: 'referencePath'),
              timeout: any(named: 'timeout'),
            )).thenAnswer((_) async => _CF.neighborScanResult([
              _CF.neighbor(channel: 48, ssid: 'Lobby', signal: -45),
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
        await tester.runAsync(
            () => container.read(channelFinderProvider.notifier).scan());
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        final card = find.byType(ChannelFinderCard);
        final out = <String>[
          // The scan is stamped with the wall clock (DateTime.now()).
          for (final line in screenOf(tester, card))
            line.startsWith('Last scan: ') ? 'Last scan: (time)' : line,
          '--- bars',
          ...loadersOf(tester, card),
        ];

        final state = container.read(channelFinderProvider);
        await pump(tester, container,
            ChannelFinderContent(state: state, onScan: () {}));
        final page = find.byType(ChannelFinderContent);
        for (final band in state.lastResult!.bands) {
          await tester.tap(find.descendant(
              of: find.byType(AppTabs), matching: find.text(band.band)));
          await tester.pumpAndSettle();
          final bars = splitChannelBars(band);
          out.addAll([
            '--- page, ${band.band}',
            for (final line in screenOf(tester, page))
              if (!line.startsWith('Last scan')) line,
            '--- bars',
            ...loadersOf(tester, page),
            '--- chart',
            'in use ${bars.inUse}',
            'busy ${bars.busy}',
            'other ${bars.other}',
          ]);
        }
        pin('channel finder', name, out);
      });

      testWidgets(
          'Wi-Fi radios: the congestion step, its card and report line, '
          'and the performance card\'s Channels tab', (tester) async {
        final container = containerFor();
        final out = <String>[];
        void congestion(String when) {
          final radios = container.read(wifiDataProvider).requireValue;
          final step =
              ChannelCongestionCheckUIModel.fromRadios(radios.radioModels);
          out.addAll([
            '--- $when',
            for (final radio in radios.radioModels)
              'radio ${radio.band}: ${radio.utilizationPercent}',
            'severity ${step.severity.name}, congested ${step.isCongested}',
            'busiest ${step.busiest?.band} ${step.busiest?.utilizationPercent}',
            for (final r in step.radios)
              '${r.band} ch ${r.channel}: ${r.utilizationPercent} '
                  'busy ${r.isBusy}',
            for (final line in const DiagnosticReportService()
                .buildTextReport(UnifiedDiagnosticsState(results: [step]))
                .split('\n'))
              if (line.contains('busy')) line.trim(),
          ]);
        }

        await tester.runAsync(() => container.read(wifiDataProvider.future));
        congestion('read');
        reread = true;
        await tester.runAsync(() => container
            .read(wifiDataProvider.notifier)
            .refreshUtilizationOrThrow());
        congestion('read again');
        final step = ChannelCongestionCheckUIModel.fromRadios(
            container.read(wifiDataProvider).requireValue.radioModels);
        await pump(tester, container, DiagnosticResultCard(result: step));
        out
          ..add('--- result card')
          ..addAll(screenOf(tester, find.byType(DiagnosticResultCard)));

        container
            .read(cardTabIndexProvider('wifi_performance').notifier)
            .state = 2;
        await pump(tester, container, const UspWifiPerformanceCard(),
            scroll: false);
        out
          ..add('--- performance card, Channels')
          ..addAll(screenOf(tester, find.byType(UspWifiPerformanceCard)));
        // The tab re-reads every minute while it is on screen. Its timer is
        // cancelled when the tab's provider is disposed, on a later frame of
        // the same provider scope.
        await pump(tester, container, const SizedBox());
        pin('wifi radios', name, out);
      });
    });
  }

  // -------------------------------------------------------------------------
  // Memory
  // -------------------------------------------------------------------------

  for (final MapEntry(key: name, value: (total, free))
      in _memoryCases.entries) {
    testWidgets(
        'memory: $name — the system info, the status card and the '
        'statistics gauges, before and after the monitor reads',
        (tester) async {
      answerWith((paths) => paths.contains('Device.DeviceInfo.Manufacturer')
          ? {
              'Device.DeviceInfo.Manufacturer': 'Linksys',
              'Device.DeviceInfo.ModelName': 'M60',
              'Device.DeviceInfo.SerialNumber': 'SN1',
              'Device.DeviceInfo.HardwareVersion': '1',
              'Device.DeviceInfo.SoftwareVersion': '2.0.4',
              'Device.DeviceInfo.UpTime': '3600',
              'Device.DeviceInfo.MemoryStatus.Total': total,
              'Device.DeviceInfo.MemoryStatus.Free': free,
              'Device.DeviceInfo.ProcessStatus.CPUUsage': '12',
              'Device.DeviceInfo.ActiveFirmwareImage': '',
              'Device.DeviceInfo.BootFirmwareImage': '',
            }
          : <String, dynamic>{});
      final container = containerFor([
        appConnectionStateProvider.overrideWith(_Authenticated.new),
        // Never ready, so the monitor reads only when asked.
        dashboardDomainReadyProvider
            .overrideWith((ref) => Completer<void>().future),
      ]);
      final info = (await tester
              .runAsync(() => container.read(systemInfoDataProvider.future)))!
          .model;
      final out = <String>[
        'total ${info.formattedTotalMemory}, free ${info.formattedFreeMemory}, '
            'used ${info.formattedUsedMemory}, ${info.memoryPercent}%',
      ];

      Future<void> show(String when) async {
        await pump(
            tester,
            container,
            const Column(children: [
              SizedBox(height: 600, child: UspSystemStatusCard()),
              StatsSystemGaugesSection(),
            ]));
        out
          ..add('--- $when: status card')
          ..addAll(screenOf(tester, find.byType(UspSystemStatusCard)))
          ..add('--- $when: gauges')
          ..addAll(screenOf(tester, find.byType(StatsSystemGaugesSection)));
      }

      await show('no snapshot');
      await tester.runAsync(
          () => container.read(uspSystemMonitorProvider.notifier).fetchNow());
      await show('after the monitor reads');
      container.read(uspSystemMonitorProvider.notifier).pushSnapshot(
          SystemSnapshot.fromSystemInfo(info, timestamp: DateTime(2026)));
      await show('after the system info is pushed');
      await tester.pumpWidget(const SizedBox());
      pin('memory', name, out);
    });
  }

  // -------------------------------------------------------------------------
  // Wi-Fi client rates
  // -------------------------------------------------------------------------

  for (final MapEntry(key: name, value: rates) in _rateCases.entries) {
    testWidgets('rates: $name — the statistics Wi-Fi client speed chart',
        (tester) async {
      answerWith((paths) {
        final first = paths.isNotEmpty ? paths.first : '';
        if (first.startsWith('Device.WiFi.Radio.')) return _CF.radiosRows();
        if (first.startsWith('Device.WiFi.SSID.')) return _CF.ssidsRows();
        if (first.startsWith('Device.WiFi.AccessPoint.') &&
            !first.contains('AssociatedDevice')) {
          return _accessPoints(2);
        }
        if (first.contains('AssociatedDevice')) {
          return {
            for (final (i, (down, up)) in rates.indexed) ...{
              'Device.WiFi.AccessPoint.2.AssociatedDevice.${i + 1}.MACAddress':
                  'AA:00:00:00:00:0${i + 1}',
              'Device.WiFi.AccessPoint.2.AssociatedDevice.${i + 1}.SignalStrength':
                  '-50',
              'Device.WiFi.AccessPoint.2.AssociatedDevice.${i + 1}.Noise':
                  '-95',
              'Device.WiFi.AccessPoint.2.AssociatedDevice.${i + 1}.LastDataDownlinkRate':
                  down,
              'Device.WiFi.AccessPoint.2.AssociatedDevice.${i + 1}.LastDataUplinkRate':
                  up,
              'Device.WiFi.AccessPoint.2.AssociatedDevice.${i + 1}.Active':
                  true,
            },
          };
        }
        return <String, dynamic>{};
      });
      final container = containerFor();
      await tester.runAsync(() => container.read(wifiDataProvider.future));
      await pump(tester, container,
          const SizedBox(height: 500, child: StatsWifiSpeedSection()));
      final chart = tester.widget<AppBarChart>(find.byType(AppBarChart));
      pin('rates', name, [
        'x ${chart.xLabels}',
        for (final series in chart.series) '${series.label} ${series.data}',
        '--- screen',
        ...screenOf(tester, find.byType(StatsWifiSpeedSection)),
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

// Read from a run on the base (ae645c42a). A case missing here fails.
const _expected = <String, Map<String, List<String>>>{
  'channel finder': {
    'the edges of the scale': [
      'Channel Finder',
      '2.4GHz',
      '50% busy',
      'Channel 1 · No networks',
      '5GHz',
      '100% busy',
      'Channel 48 · 1 network',
      'Auto Channel',
      'Off',
      'Scan again',
      'Last scan: (time)',
      'View details',
      'icon:e09b',
      '--- bars',
      '0.4980 primary',
      '1.0000 warning',
      '--- page, 2.4GHz',
      'See how busy each WiFi channel is around your router.',
      'icon:info_outline',
      'A scan takes about 45 seconds. WiFi may pause briefly while it runs.',
      'Scan again',
      '2.4GHz',
      '50% busy',
      'Channel 1 · No networks',
      '5GHz',
      '100% busy',
      'Channel 48 · 1 network',
      '2.4GHz',
      '5GHz',
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
      '7',
      '8',
      '9',
      '10',
      '11',
      '0%',
      '50%',
      '100%',
      'In use',
      '50% busy or more',
      'Other channels',
      'Channel 1',
      'In use',
      '50% busy',
      'icon:e024',
      'No networks',
      'Channel 2',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 3',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 4',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 5',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 6',
      '50% busy',
      'icon:e024',
      'No networks',
      'Channel 7',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 8',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 9',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 10',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 11',
      '100% busy',
      'icon:e024',
      'No networks',
      '--- bars',
      '0.4980 primary',
      '1.0000 warning',
      '0.4980 primary',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.5020 warning',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '1.0000 warning',
      '--- chart',
      'in use [50.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]',
      'busy [0.0, 0.0, 0.0, 0.0, 0.0, 50.0, 0.0, 0.0, 0.0, 0.0, 100.0]',
      'other [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]',
      '--- page, 5GHz',
      'See how busy each WiFi channel is around your router.',
      'icon:info_outline',
      'A scan takes about 45 seconds. WiFi may pause briefly while it runs.',
      'Scan again',
      '2.4GHz',
      '50% busy',
      'Channel 1 · No networks',
      '5GHz',
      '100% busy',
      'Channel 48 · 1 network',
      '2.4GHz',
      '5GHz',
      '36',
      '40',
      '44',
      '48',
      '149',
      '0%',
      '50%',
      '100%',
      'In use',
      '50% busy or more',
      'Other channels',
      'Channel 36',
      '0% busy',
      'icon:e024',
      'No networks',
      'Channel 40',
      '50% busy',
      'icon:e024',
      'No networks',
      'Channel 44',
      '50% busy',
      'icon:e024',
      'No networks',
      'Channel 48',
      'In use',
      '100% busy',
      'icon:e024',
      '1 network · Strongest -45 dBm',
      'Channel 149',
      '25% busy',
      'icon:e024',
      'No networks',
      '--- bars',
      '0.4980 primary',
      '1.0000 warning',
      '0.0000 outline',
      '0.4980 outline',
      '0.5020 warning',
      '1.0000 warning',
      '0.2510 outline',
      '--- chart',
      'in use [0.0, 0.0, 0.0, 0.0, 0.0]',
      'busy [0.0, 0.0, 50.0, 100.0, 0.0]',
      'other [0.0, 50.0, 0.0, 0.0, 25.0]',
    ],
    'in use busy, others idle': [
      'Channel Finder',
      '2.4GHz',
      '78% busy',
      'Channel 1 · No networks',
      '5GHz',
      '39% busy',
      'Channel 48 · 1 network',
      'Auto Channel',
      'Off',
      'Scan again',
      'Last scan: (time)',
      'View details',
      'icon:e09b',
      '--- bars',
      '0.7843 warning',
      '0.3922 primary',
      '--- page, 2.4GHz',
      'See how busy each WiFi channel is around your router.',
      'icon:info_outline',
      'A scan takes about 45 seconds. WiFi may pause briefly while it runs.',
      'Scan again',
      '2.4GHz',
      '78% busy',
      'Channel 1 · No networks',
      '5GHz',
      '39% busy',
      'Channel 48 · 1 network',
      '2.4GHz',
      '5GHz',
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
      '7',
      '8',
      '9',
      '10',
      '11',
      '0%',
      '50%',
      '100%',
      'In use',
      '50% busy or more',
      'Other channels',
      'Channel 1',
      'In use',
      '78% busy',
      'icon:e024',
      'No networks',
      'Channel 2',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 3',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 4',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 5',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 6',
      '1% busy',
      'icon:e024',
      'No networks',
      'Channel 7',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 8',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 9',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 10',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 11',
      '20% busy',
      'icon:e024',
      'No networks',
      '--- bars',
      '0.7843 warning',
      '0.3922 primary',
      '0.7843 warning',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0078 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.2000 outline',
      '--- chart',
      'in use [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]',
      'busy [78.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]',
      'other [0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 20.0]',
      '--- page, 5GHz',
      'See how busy each WiFi channel is around your router.',
      'icon:info_outline',
      'A scan takes about 45 seconds. WiFi may pause briefly while it runs.',
      'Scan again',
      '2.4GHz',
      '78% busy',
      'Channel 1 · No networks',
      '5GHz',
      '39% busy',
      'Channel 48 · 1 network',
      '2.4GHz',
      '5GHz',
      '36',
      '40',
      '44',
      '48',
      '149',
      '0%',
      '50%',
      '100%',
      'In use',
      '50% busy or more',
      'Other channels',
      'Channel 36',
      '78% busy',
      'icon:e024',
      'No networks',
      'Channel 40',
      '0% busy',
      'icon:e024',
      'No networks',
      'Channel 44',
      '100% busy',
      'icon:e024',
      'No networks',
      'Channel 48',
      'In use',
      '39% busy',
      'icon:e024',
      '1 network · Strongest -45 dBm',
      'Channel 149',
      '49% busy',
      'icon:e024',
      'No networks',
      '--- bars',
      '0.7843 warning',
      '0.3922 primary',
      '0.7843 warning',
      '0.0039 outline',
      '0.9961 warning',
      '0.3922 primary',
      '0.4941 outline',
      '--- chart',
      'in use [0.0, 0.0, 0.0, 39.0, 0.0]',
      'busy [78.0, 0.0, 100.0, 0.0, 0.0]',
      'other [0.0, 0.0, 0.0, 0.0, 49.0]',
    ],
    'no reading': [
      'Channel Finder',
      '2.4GHz',
      'Busyness not measured',
      'Channel 1 · No networks',
      '5GHz',
      'Busyness not measured',
      'Channel 48 · 1 network',
      'Auto Channel',
      'Off',
      'Scan again',
      'Last scan: (time)',
      'View details',
      'icon:e09b',
      '--- bars',
      '0.0000 outline',
      '0.0000 outline',
      '--- page, 2.4GHz',
      'See how busy each WiFi channel is around your router.',
      'icon:info_outline',
      'A scan takes about 45 seconds. WiFi may pause briefly while it runs.',
      'Scan again',
      '2.4GHz',
      'Busyness not measured',
      'Channel 1 · No networks',
      '5GHz',
      'Busyness not measured',
      'Channel 48 · 1 network',
      '2.4GHz',
      '5GHz',
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
      '7',
      '8',
      '9',
      '10',
      '11',
      '0%',
      '50%',
      '100%',
      'In use',
      '50% busy or more',
      'Other channels',
      'Channel 1',
      'In use',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 2',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 3',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 4',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 5',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 6',
      '12% busy',
      'icon:e024',
      'No networks',
      'Channel 7',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 8',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 9',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 10',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 11',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      '--- bars',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.1176 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '--- chart',
      'in use [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]',
      'busy [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]',
      'other [0.0, 0.0, 0.0, 0.0, 0.0, 12.0, 0.0, 0.0, 0.0, 0.0, 0.0]',
      '--- page, 5GHz',
      'See how busy each WiFi channel is around your router.',
      'icon:info_outline',
      'A scan takes about 45 seconds. WiFi may pause briefly while it runs.',
      'Scan again',
      '2.4GHz',
      'Busyness not measured',
      'Channel 1 · No networks',
      '5GHz',
      'Busyness not measured',
      'Channel 48 · 1 network',
      '2.4GHz',
      '5GHz',
      '36',
      '40',
      '44',
      '48',
      '149',
      '0%',
      '50%',
      '100%',
      'In use',
      '50% busy or more',
      'Other channels',
      'Channel 36',
      '4% busy',
      'icon:e024',
      'No networks',
      'Channel 40',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 44',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      'Channel 48',
      'In use',
      'Busyness not measured',
      'icon:e024',
      '1 network · Strongest -45 dBm',
      'Channel 149',
      'Busyness not measured',
      'icon:e024',
      'No networks',
      '--- bars',
      '0.0000 outline',
      '0.0000 outline',
      '0.0392 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '0.0000 outline',
      '--- chart',
      'in use [0.0, 0.0, 0.0, 0.0, 0.0]',
      'busy [0.0, 0.0, 0.0, 0.0, 0.0]',
      'other [4.0, 0.0, 0.0, 0.0, 0.0]',
    ],
  },
  'wifi radios': {
    'the edges of the scale': [
      '--- read',
      'radio 2.4GHz: 50',
      'radio 5GHz: 50',
      'severity warning, congested true',
      'busiest 5GHz 50',
      '2.4GHz ch 1: 50 busy false',
      '5GHz ch 48: 50 busy true',
      '2.4GHz: channel 1, 50% busy; 5GHz: channel 48, 50% busy',
      '--- read again',
      'radio 2.4GHz: 0',
      'radio 5GHz: 100',
      'severity warning, congested true',
      'busiest 5GHz 100',
      '2.4GHz ch 1: 0 busy false',
      '5GHz ch 48: 100 busy true',
      '2.4GHz: channel 1, 0% busy; 5GHz: channel 48, 100% busy',
      '--- result card',
      'Channel Congestion',
      'icon:warning_amber_outlined',
      'Warning',
      '100',
      '%',
      'Busiest: channel 48 on 5GHz',
      'icon:info_outline',
      '--- performance card, Channels',
      'WiFi Performance',
      '1 clients',
      'Signal',
      'Speed',
      'Channels',
      '2.4GHz',
      'icon:e015',
      '0',
      'Channel 1 (Auto)  ·  20MHz',
      'SNR: —',
      'Channel utilization: 0%',
      '5GHz',
      'icon:e015',
      '1',
      'Channel 48  ·  80MHz',
      'SNR: —',
      'Channel utilization: 100%',
    ],
    'in use busy, others idle': [
      '--- read',
      'radio 2.4GHz: 78',
      'radio 5GHz: 25',
      'severity warning, congested true',
      'busiest 2.4GHz 78',
      '2.4GHz ch 1: 78 busy true',
      '5GHz ch 48: 25 busy false',
      '2.4GHz: channel 1, 78% busy; 5GHz: channel 48, 25% busy',
      '--- read again',
      'radio 2.4GHz: 100',
      'radio 5GHz: 0',
      'severity warning, congested true',
      'busiest 2.4GHz 100',
      '2.4GHz ch 1: 100 busy true',
      '5GHz ch 48: 0 busy false',
      '2.4GHz: channel 1, 100% busy; 5GHz: channel 48, 0% busy',
      '--- result card',
      'Channel Congestion',
      'icon:warning_amber_outlined',
      'Warning',
      '100',
      '%',
      'Busiest: channel 1 on 2.4GHz',
      'icon:info_outline',
      '--- performance card, Channels',
      'WiFi Performance',
      '1 clients',
      'Signal',
      'Speed',
      'Channels',
      '2.4GHz',
      'icon:e015',
      '0',
      'Channel 1 (Auto)  ·  20MHz',
      'SNR: —',
      'Channel utilization: 100%',
      '5GHz',
      'icon:e015',
      '1',
      'Channel 48  ·  80MHz',
      'SNR: —',
      'Channel utilization: 0%',
    ],
    'no reading': [
      '--- read',
      'radio 2.4GHz: null',
      'radio 5GHz: null',
      'severity skipped, congested false',
      'busiest null null',
      '2.4GHz ch 1: null busy false',
      '5GHz ch 48: null busy false',
      '2.4GHz: channel 1, --% busy; 5GHz: channel 48, --% busy',
      '--- read again',
      'radio 2.4GHz: null',
      'radio 5GHz: null',
      'severity skipped, congested false',
      'busiest null null',
      '2.4GHz ch 1: null busy false',
      '5GHz ch 48: null busy false',
      '2.4GHz: channel 1, --% busy; 5GHz: channel 48, --% busy',
      '--- result card',
      'Channel Congestion',
      'icon:remove_circle_outline',
      'Skipped',
      '--',
      'No channel reading',
      'icon:info_outline',
      '--- performance card, Channels',
      'WiFi Performance',
      '1 clients',
      'Signal',
      'Speed',
      'Channels',
      '2.4GHz',
      'icon:e015',
      '0',
      'Channel 1 (Auto)  ·  20MHz',
      'SNR: —',
      'Channel utilization: —',
      '5GHz',
      'icon:e015',
      '1',
      'Channel 48  ·  80MHz',
      'SNR: —',
      'Channel utilization: —',
    ],
  },
  'memory': {
    '512 MiB, half free': [
      'total 512 MB, free 256 MB, used 256 MB, 50%',
      '--- no snapshot: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '50%',
      'Memory',
      '256 MB / 512 MB used',
      'CPU: --%',
      'Memory: --%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- no snapshot: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '50%',
      'Memory',
      '256 MB / 512 MB used',
      'CPU: --%',
      'Memory: --%',
      '--- after the monitor reads: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h',
      '12%',
      'CPU',
      '50%',
      'Memory',
      '256 MB / 512 MB used',
      'CPU: 12%',
      'Memory: 50%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- after the monitor reads: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '50%',
      'Memory',
      '256 MB / 512 MB used',
      'CPU: 12%',
      'Memory: 50%',
      '--- after the system info is pushed: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h',
      '12%',
      'CPU',
      '50%',
      'Memory',
      '256 MB / 512 MB used',
      'CPU: 12%',
      'Memory: 50%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- after the system info is pushed: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '50%',
      'Memory',
      '256 MB / 512 MB used',
      'CPU: 12%',
      'Memory: 50%',
    ],
    'sizes that do not divide': [
      'total 977 MB, free 121 MB, used 856 MB, 88%',
      '--- no snapshot: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '88%',
      'Memory',
      '856 MB / 977 MB used',
      'CPU: --%',
      'Memory: --%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- no snapshot: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '88%',
      'Memory',
      '856 MB / 977 MB used',
      'CPU: --%',
      'Memory: --%',
      '--- after the monitor reads: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h',
      '12%',
      'CPU',
      '88%',
      'Memory',
      '856 MB / 977 MB used',
      'CPU: 12%',
      'Memory: 88%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- after the monitor reads: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '88%',
      'Memory',
      '856 MB / 977 MB used',
      'CPU: 12%',
      'Memory: 88%',
      '--- after the system info is pushed: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h',
      '12%',
      'CPU',
      '88%',
      'Memory',
      '856 MB / 977 MB used',
      'CPU: 12%',
      'Memory: 88%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- after the system info is pushed: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '88%',
      'Memory',
      '856 MB / 977 MB used',
      'CPU: 12%',
      'Memory: 88%',
    ],
    'all free': [
      'total 2.0 GB, free 2.0 GB, used 0.0 B, 0%',
      '--- no snapshot: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 2.0 GB used',
      'CPU: --%',
      'Memory: --%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- no snapshot: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 2.0 GB used',
      'CPU: --%',
      'Memory: --%',
      '--- after the monitor reads: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 2.0 GB used',
      'CPU: 12%',
      'Memory: 0%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- after the monitor reads: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 2.0 GB used',
      'CPU: 12%',
      'Memory: 0%',
      '--- after the system info is pushed: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 2.0 GB used',
      'CPU: 12%',
      'Memory: 0%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- after the system info is pushed: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 2.0 GB used',
      'CPU: 12%',
      'Memory: 0%',
    ],
    'more free than total': [
      'total 100 KB, free 200 KB, used 0.0 B, 0%',
      '--- no snapshot: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 100 KB used',
      'CPU: --%',
      'Memory: --%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- no snapshot: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 100 KB used',
      'CPU: --%',
      'Memory: --%',
      '--- after the monitor reads: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '-102400.0 B / 100 KB used',
      'CPU: 12%',
      'Memory: 0%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- after the monitor reads: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '-102400.0 B / 100 KB used',
      'CPU: 12%',
      'Memory: 0%',
      '--- after the system info is pushed: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '-102400.0 B / 100 KB used',
      'CPU: 12%',
      'Memory: 0%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- after the system info is pushed: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '-102400.0 B / 100 KB used',
      'CPU: 12%',
      'Memory: 0%',
    ],
    'nothing reported': [
      'total 0.0 B, free 0.0 B, used 0.0 B, 0%',
      '--- no snapshot: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 0.0 B used',
      'CPU: --%',
      'Memory: --%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- no snapshot: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 0.0 B used',
      'CPU: --%',
      'Memory: --%',
      '--- after the monitor reads: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 0.0 B used',
      'CPU: 12%',
      'Memory: 0%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- after the monitor reads: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 0.0 B used',
      'CPU: 12%',
      'Memory: 0%',
      '--- after the system info is pushed: status card',
      'System Status',
      'icon:timer_outlined',
      'Monitor',
      'Trends',
      'Distribution',
      'Correlation',
      'Uptime',
      '1h',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 0.0 B used',
      'CPU: 12%',
      'Memory: 0%',
      'icon:e0c1',
      '30s',
      'View details',
      'icon:e09b',
      '--- after the system info is pushed: gauges',
      'CPU & Memory',
      'Current resource utilization',
      'Uptime',
      '1h 0m',
      '12%',
      'CPU',
      '0%',
      'Memory',
      '0.0 B / 0.0 B used',
      'CPU: 12%',
      'Memory: 0%',
    ],
  },
  'rates': {
    'four clients': [
      'x [AA:00:00:…, AA:00:00:…, AA:00:00:…, AA:00:00:…]',
      'Downlink [866.7, 1.0, 2402.0, 0.0]',
      'Uplink [400.0, 0.999, 0.001, 0.0]',
      '--- screen',
      'WiFi Client Speed',
      'Downlink/Uplink rates per client',
      'AA:00:00:…',
      'AA:00:00:…',
      'AA:00:00:…',
      'AA:00:00:…',
      '0 Mbps',
      '500 Mbps',
      '1000 Mbps',
      '1500 Mbps',
      '2000 Mbps',
      '2500 Mbps',
      '2642 Mbps',
      'Downlink',
      'Uplink',
    ],
  },
};
