import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/components/ui_kit_page_view.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/data/mutation_gate.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/_shared/components/layout_blocks.dart';
import 'package:privacy_gui/page/wifi_settings/models/mlo_status.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_advanced_settings.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_advanced_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_settings_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';
import 'package:privacy_gui/page/_shared/models/wifi_radio_ui_model.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_write_confirm_provider.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_mesh_mlo_data_service.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_advanced_service.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_settings_service.dart';
import 'package:privacy_gui/page/wifi_settings/views/usp_wifi_settings_view.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../layout_gate/families/page_surface_family.dart';
import '../../../mocks/provider_overrides/mock_wifi_settings.dart';
import '../../../mocks/test_data/scenes/wifi_settings_scene_data.dart';
import '../../../mocks/test_data/wifi_settings_test_data.dart';
import '../../../util/app_test_fonts.dart';

class MockUspMeshMloDataService extends Mock implements UspMeshMloDataService {}

const _mlo = 'Device.X_LINKSYS_Mesh.MLOEnabled';
const _node = 'Device.X_LINKSYS_Mesh.NodeSteeringEnabled';
const _client = 'Device.X_LINKSYS_Mesh.ClientSteeringEnabled';
const _dfs2 = 'Device.WiFi.Radio.2.IEEE80211hEnabled';

/// The WiFi Advanced tab on the real page: what its switches show, and what a
/// save does with them — steering (#1661) and MLO (#1692) beside DFS.
///
/// The Advanced notifier is the real one over a mocked service, so a tap on a
/// switch and a tap on Save go through the code a user's would. The Set the
/// save builds is the real service's [UspWifiAdvancedService.planSave]; only
/// sending it and reading it back go through the mock.
///
/// **Untagged on purpose** so `run_tests.sh` runs it.
void main() {
  late MockUspWifiAdvancedService svc;
  late MockUspMeshMloDataService mloData;
  late List<RecoveryContext> recoveries;
  late List<Map<String, dynamic>> sets;
  late MloStatus mloStatus;

  setUpAll(() async {
    await loadAppFonts();
    registerFallbackValue(<String, dynamic>{});
    registerFallbackValue(const WifiAdvancedSettings.empty());
  });

  setUp(() {
    svc = MockUspWifiAdvancedService();
    mloData = MockUspMeshMloDataService();
    recoveries = [];
    sets = [];
    mloStatus = MloStatus.disabled;
    when(() => svc.fetchIeee80211h())
        .thenAnswer((_) async => {uspRowId('Device.WiFi.Radio.2.'): false});
    when(() => svc.fetchSteering())
        .thenAnswer((_) async => (clientSteering: false, nodeSteering: true));
    when(() => svc.fetchMloEnabled()).thenAnswer((_) async => false);
    when(() => mloData.fetchStatus()).thenAnswer((_) async => mloStatus);
    stubRealPlanSave(svc, send: (params) async {
      sets.add(params);
      return WifiWriteOutcome.confirmed;
    });
    when(() => svc.isApplied(any())).thenAnswer((_) async => true);
  });

  Finder switchWith(String identifier) => find
      .byWidgetPredicate((w) => w is AppSwitch && w.identifier == identifier);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    int tab = 1,
    bool mloOffered = true,
    List<WifiRadioUIModel> radios = const [],
  }) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(pageSurfaceHost(
      view: UspWifiSettingsView(initialTab: tab),
      locale: const Locale('en'),
      overrides: [
        // The WiFi tab is a fixed fixture; Advanced is the real notifier.
        uspWifiSettingsProvider
            .overrideWith(() => FixedWifiSettingsNotifier(editDirtyState)),
        uspWifiAdvancedProvider.overrideWith(UspWifiAdvancedNotifier.new),
        uspWifiAdvancedServiceProvider.overrideWithValue(svc),
        uspMeshMloDataServiceProvider.overrideWithValue(mloData),
        mutationGateProvider.overrideWithValue(MutationGate()),
        deviceCapabilitiesProvider.overrideWithValue(
            DeviceCapabilities({if (mloOffered) DeviceCapability.wifiMlo})),
        // A save that restarts Wi-Fi waits this long before reading back.
        mloRestartSettleProvider.overrideWithValue(Duration.zero),
        wifiReadBackIntervalProvider
            .overrideWithValue(const Duration(milliseconds: 10)),
        // The router's radios, as each test passes them: the MLO hint names
        // the bands from them (#2085), and a save that restarts Wi-Fi
        // re-reads L1 afterwards. None is parked on a DFS channel.
        wifiDataProvider.overrideWith(() => _RadiosWifiDataNotifier(radios)),
        appConnectionStateProvider
            .overrideWith(() => _RecordingConnectionNotifier(recoveries)),
      ],
    ));
    await settle(tester);
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(AppButton, 'Save'));
    await settle(tester);
  }

  group('UspWifiSettingsView - Advanced tab', () {
    testWidgets('the switches show the values read from the router',
        (tester) async {
      await pumpPage(tester);

      expect(find.text('Client Steering'), findsOneWidget);
      expect(find.text('Node Steering'), findsOneWidget);
      expect(find.text('Multi-Link Operation'), findsOneWidget);
      bool valueOf(String id) => tester.widget<AppSwitch>(switchWith(id)).value;
      expect(valueOf('wifi-advanced-client-steering'), isFalse);
      expect(valueOf('wifi-advanced-node-steering'), isTrue);
      expect(valueOf('wifi-advanced-mlo'), isFalse);
      expect(switchWith('wifi-advanced-dfs'), findsOneWidget);
    });

    testWidgets('links to Channel Finder below the switches (#1778)',
        (tester) async {
      await pumpPage(tester);

      final link = find.byWidgetPredicate((w) =>
          w is NavLinkBlock && w.identifier == 'wifi-advanced-channel-finder');
      expect(link, findsOneWidget);
      expect(tester.widget<NavLinkBlock>(link).title, 'Channel Finder');
    });

    testWidgets('a router without MLO has no MLO card, and the rest stays',
        (tester) async {
      await pumpPage(tester, mloOffered: false);

      expect(switchWith('wifi-advanced-mlo'), findsNothing);
      expect(find.text('Multi-Link Operation'), findsNothing);
      expect(switchWith('wifi-advanced-client-steering'), findsOneWidget);
      expect(switchWith('wifi-advanced-dfs'), findsOneWidget);
      verifyNever(() => svc.fetchMloEnabled());
      verifyNever(() => mloData.fetchStatus());
    });

    // LinksysWRT#578: DFS is the 5 GHz radio's 802.11h (#1973).
    testWidgets(
        'a router with no 5 GHz radio has no DFS card, and the rest '
        'stays', (tester) async {
      when(() => svc.fetchIeee80211h())
          .thenAnswer((_) => realIeee80211hRead(const {
                'Device.WiFi.Radio.1.IEEE80211hEnabled': true,
                'Device.WiFi.Radio.1.OperatingFrequencyBand': '2.4GHz',
                'Device.WiFi.Radio.3.IEEE80211hEnabled': true,
                'Device.WiFi.Radio.3.OperatingFrequencyBand': '6GHz',
              }));
      await pumpPage(tester);

      expect(switchWith('wifi-advanced-dfs'), findsNothing);
      expect(find.text('Dynamic Frequency Selection (DFS)'), findsNothing);
      expect(switchWith('wifi-advanced-client-steering'), findsOneWidget);
      expect(switchWith('wifi-advanced-mlo'), findsOneWidget);
    });

    testWidgets('the status the router reports is shown on the card',
        (tester) async {
      mloStatus = MloStatus.active;
      await pumpPage(tester);

      expect(find.text('Active'), findsOneWidget);
      expect(find.textContaining('WPA3'), findsNothing,
          reason: 'the hint is for Inactive only');
    });

    testWidgets("Inactive says why, in FW's words", (tester) async {
      mloStatus = MloStatus.inactive;
      await pumpPage(tester);

      expect(find.text('Inactive'), findsOneWidget);
      expect(
          find.text('Use the same Wi-Fi name, password and WPA3 security on '
              '2.4 GHz and 5 GHz.'),
          findsOneWidget);
    });

    // #2085: on a tri-band router the 6 GHz band is part of the MLD too.
    testWidgets('Inactive on a dual-band router names 2.4 and 5 GHz',
        (tester) async {
      mloStatus = MloStatus.inactive;
      await pumpPage(tester,
          radios: WifiSettingsTestData.createRadioUIModels());

      expect(
          find.text('Use the same Wi-Fi name, password and WPA3 security on '
              '2.4 GHz and 5 GHz.'),
          findsOneWidget);
    });

    testWidgets('Inactive on a tri-band router names 6 GHz as well',
        (tester) async {
      mloStatus = MloStatus.inactive;
      await pumpPage(tester, radios: [
        ...WifiSettingsTestData.createRadioUIModels(),
        WifiSettingsTestData.createRadioUIModel(
            instancePath: 'Device.WiFi.Radio.3.', band: '6GHz'),
      ]);

      expect(
          find.text('Use the same Wi-Fi name, password and WPA3 security on '
              '2.4 GHz, 5 GHz and 6 GHz.'),
          findsOneWidget);
    });

    testWidgets('a refresh reads the status again', (tester) async {
      // Inactive on WPA2; the user fixes it on another device, then refreshes.
      mloStatus = MloStatus.inactive;
      await pumpPage(tester);
      expect(find.text('Inactive'), findsOneWidget);

      mloStatus = MloStatus.active;
      // The page's pull-to-refresh, called the way the page view calls it.
      await tester
          .widget<UiKitPageView>(find.byType(UiKitPageView))
          .onRefresh!();
      await settle(tester);

      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Inactive'), findsNothing);
    });

    testWidgets(
        'a steering-only save writes one Set and waits for no reconnect',
        (tester) async {
      await pumpPage(tester);

      await tester.tap(switchWith('wifi-advanced-client-steering'));
      await settle(tester);
      await save(tester);

      expect(sets, [
        {_client: true}
      ]);
      expect(recoveries, isEmpty,
          reason: 'steering is applied without a radio restart, so the browser '
              'never loses the router and there is nothing to wait for');
      expect(find.text('WiFi settings saved'), findsOneWidget);
    });

    testWidgets('a save that changes DFS still waits for the radios',
        (tester) async {
      await pumpPage(tester);

      await tester.tap(switchWith('wifi-advanced-dfs'));
      await settle(tester);
      await save(tester);

      expect(recoveries.map((r) => r.trigger),
          [RecoveryTrigger.operationalWifiChange]);
    });

    testWidgets('an MLO-only save waits for the Wi-Fi restart too',
        (tester) async {
      await pumpPage(tester);

      await tester.tap(switchWith('wifi-advanced-mlo'));
      await settle(tester);
      await save(tester);

      expect(sets, [
        {_mlo: true}
      ]);
      expect(recoveries.map((r) => r.trigger),
          [RecoveryTrigger.operationalWifiChange],
          reason: 'FWDEV#201: an MLO change restarts Wi-Fi for about 60 s');
    });

    testWidgets(
        'MLO, DFS and steering changed together: one Set, one reconnect wait',
        (tester) async {
      await pumpPage(tester);

      await tester.tap(switchWith('wifi-advanced-node-steering'));
      await tester.tap(switchWith('wifi-advanced-mlo'));
      await tester.tap(switchWith('wifi-advanced-dfs'));
      await settle(tester);
      // On WPA2 bands the switch turns on but MLO cannot run (bench).
      mloStatus = MloStatus.inactive;
      await save(tester);

      expect(sets, [
        {_node: false, _mlo: true, _dfs2: true}
      ]);
      expect(recoveries.map((r) => r.trigger),
          [RecoveryTrigger.operationalWifiChange],
          reason: 'MLO restarts Wi-Fi as DFS does');
      expect(find.text('WiFi settings saved'), findsOneWidget);
      expect(find.text('Inactive'), findsOneWidget,
          reason: 'the status is read again after the restart');
    });
  });
}

/// The radios the router reports, and nothing else: no client, no DFS
/// channel to park on.
class _RadiosWifiDataNotifier extends WifiDataNotifier {
  _RadiosWifiDataNotifier(this.radios);

  final List<WifiRadioUIModel> radios;

  @override
  Future<WifiData> build() async =>
      WifiData(codegenContext: WifiCodegenContext.empty, radioModels: radios);
}

/// Records every recovery the page asks for and declines it, so the test can
/// see whether a save waited for the router without a dialog to drive.
class _RecordingConnectionNotifier extends AppConnectionStateNotifier {
  _RecordingConnectionNotifier(this.calls);

  final List<RecoveryContext> calls;

  @override
  bool enterWaiting({required RecoveryContext context}) {
    calls.add(context);
    return false;
  }
}
