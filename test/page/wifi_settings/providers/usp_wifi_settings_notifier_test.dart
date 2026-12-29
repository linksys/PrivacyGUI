import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/constants/error_code.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/bridge_request_throttler.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/generated/wi_fi_access_points.g.dart';
import 'package:privacy_gui/generated/wi_fi_radios.g.dart';
import 'package:privacy_gui/generated/wi_fi_ssids.g.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_network_ui_model.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_settings_settings.dart';
import 'package:privacy_gui/page/wifi_settings/models/wifi_settings_status.dart';
import 'package:privacy_gui/page/wifi_settings/models/mlo_status.dart';
import 'package:privacy_gui/page/wifi_settings/providers/mlo_status_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/usp_wifi_settings_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_data_provider.dart';
import 'package:privacy_gui/page/wifi_settings/providers/wifi_write_confirm_provider.dart';
import 'package:privacy_gui/page/wifi_settings/services/usp_wifi_settings_service.dart';

import '../../../../test/mocks/test_data/wifi_settings_test_data.dart';

class MockUspWifiSettingsService extends Mock
    implements UspWifiSettingsService {}

class MockUspClient extends Mock implements UspClient {}

class MockUspAuthCoordinator extends Mock implements UspAuthCoordinator {}

const _written = {'Device.WiFi.SSID.1.SSID': 'Changed'};

/// A plan whose one SET the router answers.
WifiWritePlan confirmedPlan() => WifiWritePlan(
      params: _written,
      send: () async => WifiWriteOutcome.confirmed,
    );

void main() {
  late MockUspWifiSettingsService mockService;
  late MockUspClient mockUsp;
  late MockUspAuthCoordinator mockAuthCoordinator;

  setUpAll(() {
    registerFallbackValue(const WiFiSsids(items: []));
    registerFallbackValue(const WiFiAccessPoints(items: []));
    registerFallbackValue(const WiFiRadios(items: []));
    registerFallbackValue(<WifiNetworkUIModel>[]);
    registerFallbackValue(WifiSettingsSettings.empty());
    registerFallbackValue(const WifiSettingsStatus());
    registerFallbackValue(<String, dynamic>{});
  });

  setUp(() {
    mockService = MockUspWifiSettingsService();
    mockUsp = MockUspClient();
    mockAuthCoordinator = MockUspAuthCoordinator();
    when(() => mockUsp.isAuthenticated).thenReturn(true);
  });

  /// How many times the L1 MLO status was built.
  var mloStatusReads = 0;
  setUp(() => mloStatusReads = 0);

  ProviderContainer createContainer({
    WifiData? wifiData,
    WifiDataNotifier Function()? wifiNotifier,
  }) {
    final data = wifiData ?? WifiSettingsTestData.createWifiData();
    final container = ProviderContainer(
      overrides: [
        uspWifiSettingsServiceProvider.overrideWithValue(mockService),
        uspMutationLockProvider.overrideWithValue(UspMutationLock()),
        uspClientProvider.overrideWithValue(mockUsp),
        uspAuthCoordinatorProvider.overrideWithValue(mockAuthCoordinator),
        wifiDataProvider
            .overrideWith(wifiNotifier ?? () => _FakeWifiDataNotifier(data)),
        // Short timings, so the read-back path runs without real waits.
        wifiAnswerWindowProvider
            .overrideWithValue(const Duration(milliseconds: 50)),
        wifiReadBackIntervalProvider
            .overrideWithValue(const Duration(milliseconds: 10)),
        wifiSaveDeadlineProvider
            .overrideWithValue(const Duration(milliseconds: 200)),
        // Counts reads of the L1 MLO status, so a test can tell it was
        // invalidated (#1692).
        mloStatusProvider.overrideWith((ref) async {
          mloStatusReads++;
          return MloStatus.inactive;
        }),
      ],
    );
    container.listen(uspWifiSettingsProvider, (_, __) {});
    container.listen(mloStatusProvider, (_, __) {});
    return container;
  }

  group('UspWifiSettingsNotifier', () {
    // -----------------------------------------------------------------------
    // build / performFetch
    // -----------------------------------------------------------------------

    test('build returns initial loading state', () async {
      final networks = WifiSettingsTestData.createNetworks();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: WifiSettingsTestData.createQuickSetupAggregate(),
        guest: null,
        isQuickSetup: true,
      ));

      final container = createContainer();
      final state = container.read(uspWifiSettingsProvider);

      expect(state.status.isLoading, isTrue);
      expect(state.settings.current.networks, isEmpty);

      // Let microtask (Future.microtask in build) complete before disposing
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);
      container.dispose();
    });

    test('fetch populates networks from L1 wifi data', () async {
      final networks = WifiSettingsTestData.createNetworks();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: WifiSettingsTestData.createQuickSetupAggregate(),
        guest: null,
        isQuickSetup: true,
      ));

      final container = createContainer();
      // Wait for microtask (Future.microtask in build) + fetch
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final state = container.read(uspWifiSettingsProvider);
      expect(state.settings.current.networks, hasLength(3));
      expect(state.status.isLoading, isFalse);
      container.dispose();
    });

    test('fetch sets error status when USP service unavailable', () async {
      final container = ProviderContainer(
        overrides: [
          uspWifiSettingsServiceProvider.overrideWithValue(mockService),
          uspMutationLockProvider.overrideWithValue(UspMutationLock()),
          uspClientProvider.overrideWithValue(null),
          uspAuthCoordinatorProvider.overrideWithValue(mockAuthCoordinator),
          wifiDataProvider.overrideWith(() =>
              _FakeWifiDataNotifier(WifiSettingsTestData.createWifiData())),
        ],
      );
      container.listen(uspWifiSettingsProvider, (_, __) {});
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final state = container.read(uspWifiSettingsProvider);
      expect(state.status.error, isA<ServiceNotInitializedError>());
      container.dispose();
    });

    // Regression: issue #1119. The provider must NOT gate its fetch on the raw
    // usp.isAuthenticated flag — in Remote Assistance that flag stays false by
    // design (authToken bypass), yet the WiFi data layer serves fine. Auth is
    // enforced by the router, not here.
    test('fetch proceeds when usp.isAuthenticated is false (RA bypass)',
        () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      final networks = WifiSettingsTestData.createNetworks();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: WifiSettingsTestData.createQuickSetupAggregate(),
        guest: null,
        isQuickSetup: true,
      ));

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final state = container.read(uspWifiSettingsProvider);
      expect(state.status.error, isNull);
      expect(state.settings.current.networks, hasLength(3));
      expect(state.status.isLoading, isFalse);
      container.dispose();
    });

    // -----------------------------------------------------------------------
    // updateNetworkField
    // -----------------------------------------------------------------------

    test('updateNetworkField changes SSID for target network', () async {
      final networks = WifiSettingsTestData.createNetworks();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: WifiSettingsTestData.createQuickSetupAggregate(),
        guest: null,
        isQuickSetup: true,
      ));

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      notifier.updateNetworkField('Device.WiFi.SSID.1.', ssid: 'NewSSID');

      final state = container.read(uspWifiSettingsProvider);
      final n1 = state.settings.current.networks
          .firstWhere((n) => n.ssidInstancePath == 'Device.WiFi.SSID.1.');
      expect(n1.ssid, 'NewSSID');
      expect(state.isDirty, isTrue);
      container.dispose();
    });

    test(
        'updateNetworkField auto-resets channel to auto when bandwidth changes and channel invalid',
        () async {
      final networks = [
        WifiSettingsTestData.createNetworkUIModel(
          ssidInstancePath: 'Device.WiFi.SSID.1.',
          band: '5GHz',
          channel: 100,
          autoChannelEnable: false,
          availableChannelsPerBandwidth: {
            '20MHz': [36, 40, 44, 48, 100, 104],
            '80MHz': [36, 40, 44, 48],
          },
        ),
      ];
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: null,
        guest: null,
        isQuickSetup: true,
      ));

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      // Channel 100 is valid for 20MHz but not 80MHz
      notifier.updateNetworkField('Device.WiFi.SSID.1.',
          channelBandwidth: '80MHz');

      final state = container.read(uspWifiSettingsProvider);
      final n1 = state.settings.current.networks.first;
      // Should auto-reset to auto channel since 100 is not in 80MHz list
      expect(n1.autoChannelEnable, isTrue);
      container.dispose();
    });

    // -----------------------------------------------------------------------
    // setQuickSetupEnabled
    // -----------------------------------------------------------------------

    test(
        'setQuickSetupEnabled initializes quick setup settings from aggregates',
        () async {
      final networks = WifiSettingsTestData.createNetworks();
      final mainAggregate = WifiSettingsTestData.createQuickSetupAggregate();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: mainAggregate,
        guest: null,
        isQuickSetup: false,
      ));

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      notifier.setQuickSetupEnabled(true);

      final state = container.read(uspWifiSettingsProvider);
      expect(state.settings.current.quickSetupEnabled, isTrue);
      expect(state.settings.current.quickSetupMain, isNotNull);
      expect(state.settings.current.quickSetupMain!.ssid, 'Home');
      expect(state.settings.current.quickSetupMain!.password, isEmpty);
      container.dispose();
    });

    test('setQuickSetupEnabled does not make state dirty', () async {
      final networks = WifiSettingsTestData.createNetworks();
      final mainAggregate = WifiSettingsTestData.createQuickSetupAggregate();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: mainAggregate,
        guest: null,
        isQuickSetup: false,
      ));

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      notifier.setQuickSetupEnabled(true);

      expect(notifier.isDirty(), isFalse);

      final state = container.read(uspWifiSettingsProvider);
      expect(state.settings.original.quickSetupMain, isNotNull);
      expect(state.settings.original.quickSetupMain,
          state.settings.current.quickSetupMain);
      container.dispose();
    });

    test('updateQuickSetupField makes state dirty after setQuickSetupEnabled',
        () async {
      final networks = WifiSettingsTestData.createNetworks();
      final mainAggregate = WifiSettingsTestData.createQuickSetupAggregate();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: mainAggregate,
        guest: null,
        isQuickSetup: false,
      ));

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      notifier.setQuickSetupEnabled(true);
      expect(notifier.isDirty(), isFalse);

      notifier.updateQuickSetupField(
        isGuest: false,
        securityMode: 'WPA3-Personal',
      );
      expect(notifier.isDirty(), isTrue);
      container.dispose();
    });

    test('setQuickSetupEnabled(false) clears quick setup settings', () async {
      final networks = WifiSettingsTestData.createNetworks();
      final mainAggregate = WifiSettingsTestData.createQuickSetupAggregate();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: mainAggregate,
        guest: null,
        isQuickSetup: false,
      ));

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      notifier.setQuickSetupEnabled(true);
      notifier.setQuickSetupEnabled(false);

      final state = container.read(uspWifiSettingsProvider);
      expect(state.settings.current.quickSetupEnabled, isFalse);
      expect(state.settings.current.quickSetupMain, isNull);
      expect(state.settings.current.quickSetupGuest, isNull);
      container.dispose();
    });

    // -----------------------------------------------------------------------
    // updateQuickSetupField
    // -----------------------------------------------------------------------

    test('updateQuickSetupField updates main group fields', () async {
      final networks = WifiSettingsTestData.createNetworks();
      final mainAggregate = WifiSettingsTestData.createQuickSetupAggregate();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: mainAggregate,
        guest: null,
        isQuickSetup: true,
      ));

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      notifier.updateQuickSetupField(
        isGuest: false,
        ssid: 'NewSSID',
        password: 'newpass1',
      );

      final state = container.read(uspWifiSettingsProvider);
      expect(state.settings.current.quickSetupMain!.ssid, 'NewSSID');
      expect(state.settings.current.quickSetupMain!.password, 'newpass1');
      container.dispose();
    });

    // -----------------------------------------------------------------------
    // Quick Setup: does a mode change ask for a password? (#1720)
    // -----------------------------------------------------------------------

    group('a Quick Setup mode change', () {
      // createNetworks(): main 2.4 GHz WPA2, main 5 GHz WPA3, guest WPA2.
      List<WifiNetworkUIModel> withMain5GhzOpen() => [
            for (final n in WifiSettingsTestData.createNetworks())
              !n.isGuest && n.band == '5GHz'
                  ? n.copyWith(securityMode: 'None')
                  : n,
          ];

      /// Loads [networks] with the main card showing the first network's mode
      /// (WPA2), as `buildQuickSetupNetworks` does.
      Future<ProviderContainer> load(
        List<WifiNetworkUIModel> networks, {
        required bool quickSetupOnLoad,
        WifiDataNotifier Function()? wifiNotifier,
      }) async {
        when(() => mockService.buildWifiNetworks(
              ssids: any(named: 'ssids'),
              accessPoints: any(named: 'accessPoints'),
              radios: any(named: 'radios'),
            )).thenReturn(networks);
        when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
          main: WifiSettingsTestData.createQuickSetupAggregate(
            supportedSecurityModes: const [
              'None',
              'WPA2-Personal',
              'WPA3-Personal',
            ],
          ),
          guest: null,
          isQuickSetup: quickSetupOnLoad,
        ));
        final container = createContainer(wifiNotifier: wifiNotifier);
        await Future.delayed(Duration.zero);
        await Future.delayed(Duration.zero);
        return container;
      }

      bool canSaveAfterSwitchingToWpa3(ProviderContainer container) {
        container.read(uspWifiSettingsProvider.notifier).updateQuickSetupField(
            isGuest: false, securityMode: 'WPA3-Personal');
        return container.read(uspWifiSettingsProvider).canSave;
      }

      test('saves without a password when every main band has one', () async {
        final container = await load(WifiSettingsTestData.createNetworks(),
            quickSetupOnLoad: false);
        container
            .read(uspWifiSettingsProvider.notifier)
            .setQuickSetupEnabled(true);

        expect(canSaveAfterSwitchingToWpa3(container), isTrue);
        container.dispose();
      });

      test(
          'asks for a password when a main band is open, though the card shows '
          'WPA2 (Quick Setup switched on)', () async {
        final container =
            await load(withMain5GhzOpen(), quickSetupOnLoad: false);
        container
            .read(uspWifiSettingsProvider.notifier)
            .setQuickSetupEnabled(true);

        expect(canSaveAfterSwitchingToWpa3(container), isFalse);
        container.dispose();
      });

      test(
          'asks for a password when a main band is open, though the card shows '
          'WPA2 (Quick Setup on from the load)', () async {
        final container =
            await load(withMain5GhzOpen(), quickSetupOnLoad: true);

        expect(canSaveAfterSwitchingToWpa3(container), isFalse);
        container.dispose();
      });

      test(
          'asks for a password after a save to open whose read-back failed: '
          'the page keeps what was written, flag and all', () async {
        when(() => mockService.saveQuickSetup(
              original: any(named: 'original'),
              current: any(named: 'current'),
              status: any(named: 'status'),
            )).thenReturn(confirmedPlan());
        final refresh = _ThrowOnRefresh();
        final container = await load(WifiSettingsTestData.createNetworks(),
            quickSetupOnLoad: true, wifiNotifier: () => refresh);
        final notifier = container.read(uspWifiSettingsProvider.notifier);

        notifier.updateQuickSetupField(isGuest: false, securityMode: 'None');
        await notifier.save();
        refresh.failNext = true;
        await expectLater(notifier.readBackAfterRecovery(),
            throwsA(isA<SavedButUnconfirmedError>()));
        expect(refresh.failures, greaterThan(0),
            reason: 'the read-back must actually have failed');
        expect(
            container
                .read(uspWifiSettingsProvider)
                .settings
                .original
                .quickSetupMain!
                .securityMode,
            'None',
            reason: 'the premise: what was written is the new baseline');

        notifier.updateQuickSetupField(
            isGuest: false, securityMode: 'WPA2-Personal');
        expect(container.read(uspWifiSettingsProvider).canSave, isFalse);
        container.dispose();
      });

      test(
          'a password-only save after a mode change whose read-back failed '
          'writes the mode that was saved, not the one each band was read with',
          () async {
        // Both main bands on WPA2, so the card shows WPA2.
        final networks = [
          for (final n in WifiSettingsTestData.createNetworks())
            !n.isGuest && n.band == '5GHz'
                ? n.copyWith(securityMode: 'WPA2-Personal')
                : n,
        ];
        // The real planner behind the mock, so the test sees what each SET
        // would carry; the SET itself is answered without a router.
        final planner = UspWifiSettingsService(mockUsp);
        final plans = <WifiWritePlan>[];
        when(() => mockService.saveQuickSetup(
              original: any(named: 'original'),
              current: any(named: 'current'),
              status: any(named: 'status'),
            )).thenAnswer((inv) {
          final plan = planner.saveQuickSetup(
            original: inv.namedArguments[#original] as WifiSettingsSettings,
            current: inv.namedArguments[#current] as WifiSettingsSettings,
            status: inv.namedArguments[#status] as WifiSettingsStatus,
          );
          plans.add(plan);
          return WifiWritePlan(
            params: plan.params,
            proof: plan.proof,
            send: () async => WifiWriteOutcome.confirmed,
          );
        });
        final refresh = _ThrowOnRefresh();
        final container = await load(networks,
            quickSetupOnLoad: true, wifiNotifier: () => refresh);
        final notifier = container.read(uspWifiSettingsProvider.notifier);
        const ap1Mode = 'Device.WiFi.AccessPoint.1.Security.ModeEnabled';
        const ap2Mode = 'Device.WiFi.AccessPoint.2.Security.ModeEnabled';

        // Save 1: WPA2 -> WPA3. It lands, the read-back fails, and the page
        // keeps what was written.
        notifier.updateQuickSetupField(
            isGuest: false, securityMode: 'WPA3-Personal');
        await notifier.save();
        refresh.failNext = true;
        await expectLater(notifier.readBackAfterRecovery(),
            throwsA(isA<SavedButUnconfirmedError>()));
        expect(refresh.failures, greaterThan(0),
            reason: 'the read-back must actually have failed');
        expect(plans.single.params[ap1Mode], 'WPA3-Personal',
            reason: 'premise: save 1 wrote WPA3');
        final original =
            container.read(uspWifiSettingsProvider).settings.original;
        expect(original.quickSetupMain!.securityMode, 'WPA3-Personal',
            reason: 'premise: what was written is the new baseline');
        expect([
          for (final n in original.networks)
            if (!n.isGuest) n.securityMode
        ], [
          'WPA2-Personal',
          'WPA2-Personal'
        ],
            reason: 'premise: the per-band rows still hold the modes read '
                'before save 1');

        // Save 2: only the password changes.
        notifier.updateQuickSetupField(isGuest: false, password: 'newpass123');
        await notifier.save();

        expect(plans, hasLength(2));
        final written = plans.last.params;
        expect(written[ap1Mode], 'WPA3-Personal',
            reason: 'save 2 must not undo save 1 on 2.4 GHz');
        expect(written[ap2Mode], 'WPA3-Personal',
            reason: 'save 2 must not undo save 1 on 5 GHz');
        container.dispose();
      });

      test('a band without an AccessPoint does not count as open', () async {
        // An SSID row with no AccessPoint reads its mode as '' — and Save
        // writes no AccessPoint for it.
        final networks = [
          ...WifiSettingsTestData.createNetworks(),
          WifiSettingsTestData.createNetworkUIModel(
            ssidInstancePath: 'Device.WiFi.SSID.9.',
            accessPointInstancePath: null,
            radioInstancePath: 'Device.WiFi.Radio.2.',
            ssid: 'Home',
            band: '5GHz',
            securityMode: '',
          ),
        ];
        final container = await load(networks, quickSetupOnLoad: true);

        expect(canSaveAfterSwitchingToWpa3(container), isTrue);
        container.dispose();
      });
    });

    // -----------------------------------------------------------------------
    // performSave
    // -----------------------------------------------------------------------

    test('save calls saveAdvanced when not in quick setup mode', () async {
      final networks = WifiSettingsTestData.createNetworks();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: null,
        guest: null,
        isQuickSetup: false,
      ));
      when(() => mockService.saveAdvanced(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenReturn(confirmedPlan());

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      notifier.updateNetworkField('Device.WiFi.SSID.1.', ssid: 'Changed');
      await notifier.save();

      verify(() => mockService.saveAdvanced(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).called(1);
      verifyNever(() => mockService.saveQuickSetup(
            original: any(named: 'original'),
            current: any(named: 'current'),
            status: any(named: 'status'),
          ));
      container.dispose();
    });

    test('save calls saveQuickSetup when in quick setup mode', () async {
      final networks = WifiSettingsTestData.createNetworks();
      final mainAggregate = WifiSettingsTestData.createQuickSetupAggregate();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: mainAggregate,
        guest: null,
        isQuickSetup: true,
      ));
      when(() => mockService.saveQuickSetup(
            original: any(named: 'original'),
            current: any(named: 'current'),
            status: any(named: 'status'),
          )).thenReturn(confirmedPlan());

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      notifier.updateQuickSetupField(
        isGuest: false,
        password: 'newpass1',
      );
      await notifier.save();

      verify(() => mockService.saveQuickSetup(
            original: any(named: 'original'),
            current: any(named: 'current'),
            status: any(named: 'status'),
          )).called(1);
      container.dispose();
    });

    // -----------------------------------------------------------------------
    // Guest / main SSID clash (#2058)
    // -----------------------------------------------------------------------

    group('guest/main SSID clash (#2058)', () {
      // createNetworks(): main 'Home' on SSID.1 (2.4 GHz) and SSID.2 (5 GHz),
      // guest 'Home-Guest' on SSID.3.
      Future<ProviderContainer> loaded({bool quickSetup = false}) async {
        when(() => mockService.buildWifiNetworks(
              ssids: any(named: 'ssids'),
              accessPoints: any(named: 'accessPoints'),
              radios: any(named: 'radios'),
            )).thenReturn(WifiSettingsTestData.createNetworks());
        when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
          main: quickSetup
              ? WifiSettingsTestData.createQuickSetupAggregate()
              : null,
          guest: quickSetup
              ? WifiSettingsTestData.createQuickSetupAggregate(
                  isGuest: true,
                  ssid: 'Home-Guest',
                  ssidInstancePaths: const ['Device.WiFi.SSID.3.'],
                  apInstancePaths: const ['Device.WiFi.AccessPoint.3.'],
                )
              : null,
          isQuickSetup: quickSetup,
        ));
        final container = createContainer();
        await Future.delayed(Duration.zero);
        await Future.delayed(Duration.zero);
        return container;
      }

      final isClash = isA<InvalidInputError>()
          .having((e) => e.field, 'field', errorGuestSSIDConflict);

      String ssidOf(ProviderContainer c, String path) => c
          .read(uspWifiSettingsProvider)
          .settings
          .current
          .networks
          .firstWhere((n) => n.ssidInstancePath == path)
          .ssid;

      test('the pre-save check reports the clash the pending edits would save',
          () async {
        final container = await loaded();
        final notifier = container.read(uspWifiSettingsProvider.notifier);
        expect(notifier.ssidConflictBeforeSave(), isNull);

        notifier.updateNetworkField('Device.WiFi.SSID.3.', ssid: 'Home');

        expect(notifier.ssidConflictBeforeSave(), isClash);
        container.dispose();
      });

      test(
          "a network's name is checked on top of the edits already pending, "
          'and changes none of them', () async {
        final container = await loaded();
        final notifier = container.read(uspWifiSettingsProvider.notifier);
        notifier.updateNetworkField('Device.WiFi.SSID.3.', ssid: 'Same');

        expect(notifier.networkSsidWouldClash('Device.WiFi.SSID.1.', 'Same'),
            isTrue,
            reason: 'the guest rename pending on the page holds that name');
        expect(notifier.networkSsidWouldClash('Device.WiFi.SSID.1.', 'Office'),
            isFalse);
        // The guest's old name is free once its rename is pending.
        expect(
            notifier.networkSsidWouldClash('Device.WiFi.SSID.1.', 'Home-Guest'),
            isFalse);
        expect(ssidOf(container, 'Device.WiFi.SSID.1.'), 'Home',
            reason: 'asking is not editing');
        container.dispose();
      });

      test("a Quick Setup group's name is checked on top of the pending edits",
          () async {
        final container = await loaded(quickSetup: true);
        final notifier = container.read(uspWifiSettingsProvider.notifier);
        expect(notifier.quickSetupSsidWouldClash(isGuest: true, ssid: 'Home'),
            isTrue);
        notifier.updateQuickSetupField(isGuest: false, ssid: 'Same');

        expect(notifier.quickSetupSsidWouldClash(isGuest: true, ssid: 'Same'),
            isTrue,
            reason: 'the main rename pending on the page holds that name');
        expect(notifier.quickSetupSsidWouldClash(isGuest: true, ssid: 'Home'),
            isFalse,
            reason: 'the main group gives up its old name');
        expect(
            container
                .read(uspWifiSettingsProvider)
                .settings
                .current
                .quickSetupGuest!
                .ssid,
            'Home-Guest',
            reason: 'asking is not editing');
        container.dispose();
      });

      test("a save the router refuses as a clash keeps the user's input",
          () async {
        final container = await loaded();
        when(() => mockService.saveAdvanced(
              original: any(named: 'original'),
              current: any(named: 'current'),
            )).thenReturn(WifiWritePlan(
          params: const {'Device.WiFi.SSID.3.SSID': 'Cafe'},
          send: () async =>
              throw const InvalidInputError(field: errorGuestSSIDConflict),
        ));
        final notifier = container.read(uspWifiSettingsProvider.notifier);
        notifier.updateNetworkField('Device.WiFi.SSID.3.', ssid: 'Cafe');

        await expectLater(notifier.save(), throwsA(isClash));

        expect(ssidOf(container, 'Device.WiFi.SSID.3.'), 'Cafe');
        expect(container.read(uspWifiSettingsProvider).isDirty, isTrue);
        container.dispose();
      });
    });

    // -----------------------------------------------------------------------
    // performSave — a lost reply is read back, not reported (#1499, CG#215)
    // -----------------------------------------------------------------------

    group('save when the reply is lost to the WiFi reload', () {
      Future<UspWifiSettingsNotifier> quickSetupNotifier(
          ProviderContainer container) async {
        await Future.delayed(Duration.zero);
        await Future.delayed(Duration.zero);
        final notifier = container.read(uspWifiSettingsProvider.notifier);
        notifier.updateQuickSetupField(isGuest: false, password: 'newpass1');
        return notifier;
      }

      setUp(() {
        when(() => mockService.buildWifiNetworks(
              ssids: any(named: 'ssids'),
              accessPoints: any(named: 'accessPoints'),
              radios: any(named: 'radios'),
            )).thenReturn(WifiSettingsTestData.createNetworks());
        when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
          main: WifiSettingsTestData.createQuickSetupAggregate(),
          guest: null,
          isQuickSetup: true,
        ));
        when(() => mockService.saveQuickSetup(
              original: any(named: 'original'),
              current: any(named: 'current'),
              status: any(named: 'status'),
            )).thenReturn(WifiWritePlan(
          params: _written,
          // A rename: its new SSID is what a read-back can confirm.
          proof: _written,
          send: () async => WifiWriteOutcome.unanswered,
        ));
      });

      test('succeeds once the router reads back what was written', () async {
        when(() => mockService.isApplied(any())).thenAnswer((_) async => true);
        final container = createContainer();
        final notifier = await quickSetupNotifier(container);

        await notifier.save();

        verify(() => mockService.isApplied(_written)).called(1);
        expect(
            container.read(uspWifiSettingsProvider).status.isSaving, isFalse);
        container.dispose();
      });

      // #1212 second review: the throttler keeps a completed GET for 5 s and
      // the read-back attempts are 3 s apart, so a cached empty table was
      // replayed on every other attempt instead of asking the router.
      test('each read-back attempt drops the GET cache first', () async {
        when(() => mockService.isApplied(any())).thenAnswer((_) async => true);
        final throttler = BridgeRequestThrottler(staggerDelay: Duration.zero);
        when(() => mockUsp.throttler).thenReturn(throttler);
        final container = createContainer();
        final settings = await quickSetupNotifier(container);
        await settings.save();

        var routerAsked = 0;
        Future<int> ask() => throttler.enqueue(
            cacheKey: 'usp:Device.WiFi.Radio.',
            action: () async => ++routerAsked);
        await ask();
        await ask();
        expect(routerAsked, 1, reason: 'the premise: the cache answers');

        await settings.readBackAfterRecovery();
        await ask();

        expect(routerAsked, 2, reason: 'the read-back dropped the cache');
        container.dispose();
      });

      test(
          'a confirmed write is NOT failed by the L1 refresh timing out after '
          'it (#1499: both SETs had succeeded; the 15 s throttler on the '
          'post-save refresh is what the user saw)', () async {
        when(() => mockService.isApplied(any())).thenAnswer((_) async => true);
        final notifier = _ThrowOnRefresh();
        final container = createContainer(wifiNotifier: () => notifier);
        final settings = await quickSetupNotifier(container);
        // From here on L1 fails, as it did while the radios reloaded.
        notifier.failNext = true;

        await expectLater(settings.save(), completes);
        expect(notifier.failures, 0,
            reason: 'nothing is read while the radios reload (#1212): the '
                'read-back runs after the recovery');

        // After the recovery, a read that still fails is reported as a write
        // that landed — not as a failed save.
        await expectLater(settings.readBackAfterRecovery(),
            throwsA(isA<SavedButUnconfirmedError>()));
        expect(notifier.failures, greaterThan(0),
            reason: 'the refresh must actually have failed, or this test '
                'proves nothing');
        expect(container.read(uspWifiSettingsProvider).status.error, isNull);
        container.dispose();
      });

      test('fails — never a false success — when it never reads back',
          () async {
        when(() => mockService.isApplied(any())).thenAnswer((_) async => false);
        final container = createContainer();
        final notifier = await quickSetupNotifier(container);

        await expectLater(notifier.save(), throwsA(isA<ServiceError>()));
        container.dispose();
      });

      group('router away — the browser rejoining a renamed network', () {
        // Bench 2026-10-07: the rename landed, every read-back for 60 s failed
        // because the browser was off the network, and the save reported
        // failure. The page save now hands over instead.
        setUp(() {
          when(() => mockService.isApplied(any())).thenAnswer(
              (_) async => throw const NetworkError(detail: 'Failed to fetch'));
        });

        test('save completes and leaves a pending confirmation', () async {
          final container = createContainer();
          final notifier = await quickSetupNotifier(container);

          await expectLater(notifier.save(), completes);

          expect(notifier.awaitsRouterRecovery, isTrue);
          container.dispose();
        });

        // #1212 review: the router did not take the rename, and the form
        // cannot be read either. Keeping what was written as the clean
        // baseline would show values the router does not hold.
        test(
            'not applied, and the form cannot be read ⇒ the edit stays '
            'pending against the last-read values', () async {
          final notifier = _ThrowOnRefresh();
          final container = createContainer(wifiNotifier: () => notifier);
          final settings = await quickSetupNotifier(container);
          final before =
              container.read(uspWifiSettingsProvider).settings.original;
          await settings.save();
          expect(settings.awaitsRouterRecovery, isTrue);
          when(() => mockService.isApplied(any()))
              .thenAnswer((_) async => false);
          notifier.failNext = true;

          await expectLater(
              settings.confirmAfterRecovery(), throwsA(isA<ServiceError>()));

          final state = container.read(uspWifiSettingsProvider);
          expect(state.settings.original, before);
          expect(state.isDirty, isTrue,
              reason: 'the refused rename is still the user\'s edit');
          container.dispose();
        });

        test('confirmAfterRecovery: read back once, applied ⇒ done', () async {
          final container = createContainer();
          final notifier = await quickSetupNotifier(container);
          await notifier.save();
          // The save's own polling read back many times; count only what the
          // recovery does.
          clearInteractions(mockService);
          when(() => mockService.isApplied(any()))
              .thenAnswer((_) async => true);

          await notifier.confirmAfterRecovery();

          verify(() => mockService.isApplied(_written)).called(1);
          expect(notifier.awaitsRouterRecovery, isFalse);
          container.dispose();
        });

        test(
            'confirmAfterRecovery reloads the form from the router — the save\'s '
            'own re-fetch ran while it was away and read the old cache',
            () async {
          final container = createContainer();
          final notifier = await quickSetupNotifier(container);
          await notifier.save();
          // What the router holds once it is back: the renamed network.
          final renamed = WifiSettingsTestData.createNetworks()
              .map((n) => n.copyWith(ssid: 'Changed'))
              .toList();
          when(() => mockService.buildWifiNetworks(
                ssids: any(named: 'ssids'),
                accessPoints: any(named: 'accessPoints'),
                radios: any(named: 'radios'),
              )).thenReturn(renamed);
          when(() => mockService.isApplied(any()))
              .thenAnswer((_) async => true);

          await notifier.confirmAfterRecovery();

          expect(
              container
                  .read(uspWifiSettingsProvider)
                  .settings
                  .original
                  .networks
                  .map((n) => n.ssid),
              everyElement('Changed'));
          container.dispose();
        });

        test(
            'confirmAfterRecovery: a failed read right after recovery is '
            'retried, not reported — the radios can still be settling',
            () async {
          final container = createContainer();
          final notifier = await quickSetupNotifier(container);
          await notifier.save();
          clearInteractions(mockService);
          var reads = 0;
          when(() => mockService.isApplied(any())).thenAnswer((_) async {
            // Two empty-table answers, then the renamed network.
            if (++reads <= 2) {
              throw const NetworkError(detail: 'no row for SSID.1');
            }
            return true;
          });

          await expectLater(notifier.confirmAfterRecovery(), completes);

          expect(reads, 3);
          container.dispose();
        });

        test(
            'confirmAfterRecovery: still unreadable after the retries ⇒ a '
            'failure', () async {
          final container = createContainer();
          final notifier = await quickSetupNotifier(container);
          await notifier.save();
          when(() => mockService.isApplied(any())).thenAnswer(
              (_) async => throw const NetworkError(detail: 'still away'));

          await expectLater(
              notifier.confirmAfterRecovery(), throwsA(isA<ServiceError>()));
          container.dispose();
        });

        test('confirmAfterRecovery: not applied ⇒ a failure, never a success',
            () async {
          final container = createContainer();
          final notifier = await quickSetupNotifier(container);
          await notifier.save();
          when(() => mockService.isApplied(any()))
              .thenAnswer((_) async => false);

          await expectLater(
              notifier.confirmAfterRecovery(), throwsA(isA<ServiceError>()));
          expect(notifier.awaitsRouterRecovery, isFalse,
              reason: 'answered either way — nothing is left pending');
          container.dispose();
        });

        test(
            'bench round 3, end to end, at the shipped timings: empty tables '
            'mid-reload, SET answers at 60.07 s, router away, then the read '
            'after recovery confirms — a success, not "Something went wrong"',
            () {
          fakeAsync((async) {
            // Bench 2026-10-07 12:28:58 (M60, 2.0.2, local, Quick Setup rename
            // + password). Every WiFi GET from 30 s on came back `{}`; the SET
            // returned unanswered at 60.07 s; the browser was off the network
            // until the user rejoined; recovery passed at ~118 s. The save
            // reported failure, and the form stayed dirty.
            final container = ProviderContainer(overrides: [
              uspWifiSettingsServiceProvider.overrideWithValue(mockService),
              uspMutationLockProvider.overrideWithValue(UspMutationLock()),
              uspClientProvider.overrideWithValue(mockUsp),
              uspAuthCoordinatorProvider.overrideWithValue(mockAuthCoordinator),
              wifiDataProvider.overrideWith(() =>
                  _FakeWifiDataNotifier(WifiSettingsTestData.createWifiData())),
            ]);
            container.listen(uspWifiSettingsProvider, (_, __) {});
            when(() => mockService.saveQuickSetup(
                  original: any(named: 'original'),
                  current: any(named: 'current'),
                  status: any(named: 'status'),
                )).thenReturn(WifiWritePlan(
              params: _written,
              proof: _written,
              send: () async {
                await Future<void>.delayed(const Duration(milliseconds: 60070));
                return WifiWriteOutcome.unanswered;
              },
            ));
            var routerBack = false;
            when(() => mockService.isApplied(any())).thenAnswer((_) async {
              if (!routerBack) {
                throw const NetworkError(detail: 'no row for SSID.1');
              }
              return true;
            });

            async.flushMicrotasks();
            final notifier = container.read(uspWifiSettingsProvider.notifier);
            async.elapse(Duration.zero);
            notifier.updateQuickSetupField(isGuest: false, ssid: 'Changed');

            Object? saveError;
            var saved = false;
            notifier.save().then((_) {
              saved = true;
            }, onError: (Object e) {
              saveError = e;
            });
            async.elapse(const Duration(seconds: 70));

            expect(saveError, isNull,
                reason: 'empty tables are the router not there yet, not a no');
            expect(saved, isTrue);
            expect(notifier.awaitsRouterRecovery, isTrue,
                reason: 'handed to recovery, to be read once the router is '
                    'back');

            routerBack = true;
            Object? confirmError;
            notifier.confirmAfterRecovery().then((_) {}, onError: (Object e) {
              confirmError = e;
            });
            async.elapse(const Duration(seconds: 5));

            expect(confirmError, isNull);
            expect(notifier.awaitsRouterRecovery, isFalse);
            container.dispose();
          });
        });

        test('confirmAfterRecovery with nothing pending does nothing',
            () async {
          final container = createContainer();
          await Future.delayed(Duration.zero);
          await Future.delayed(Duration.zero);

          await container
              .read(uspWifiSettingsProvider.notifier)
              .confirmAfterRecovery();

          verifyNever(() => mockService.isApplied(any()));
          container.dispose();
        });
      });
    });

    // -----------------------------------------------------------------------
    // Dashboard quick actions — same write-then-confirm as the page save
    // -----------------------------------------------------------------------

    group('dashboard quick actions', () {
      setUp(() {
        when(() => mockService.buildWifiNetworks(
              ssids: any(named: 'ssids'),
              accessPoints: any(named: 'accessPoints'),
              radios: any(named: 'radios'),
            )).thenReturn(WifiSettingsTestData.createNetworks());
        when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
          main: null,
          guest: null,
          isQuickSetup: false,
        ));
      });

      test('toggleSsidsByName: an unanswered toggle is read back, then done',
          () async {
        when(() => mockService.toggleSsidsByName(any(), any(), any(), any()))
            .thenReturn(WifiWritePlan(
          params: const {'Device.WiFi.SSID.1.Enable': false},
          proof: const {'Device.WiFi.SSID.1.Enable': false},
          count: 1,
          send: () async => WifiWriteOutcome.unanswered,
        ));
        when(() => mockService.isApplied(any())).thenAnswer((_) async => true);
        final container = createContainer();
        await Future.delayed(Duration.zero);

        await container
            .read(uspWifiSettingsProvider.notifier)
            .toggleSsidsByName('Home', false);

        verify(() => mockService
            .isApplied(const {'Device.WiFi.SSID.1.Enable': false})).called(1);
        container.dispose();
      });

      test('toggleSsidsByName: no matching SSID is still an InvalidInputError',
          () async {
        when(() => mockService.toggleSsidsByName(any(), any(), any(), any()))
            .thenReturn(WifiWritePlan(
          params: const {},
          count: 0,
          send: () async => WifiWriteOutcome.confirmed,
        ));
        final container = createContainer();
        await Future.delayed(Duration.zero);

        await expectLater(
          container
              .read(uspWifiSettingsProvider.notifier)
              .toggleSsidsByName('Nope', false),
          throwsA(isA<InvalidInputError>()),
        );
        container.dispose();
      });

      test(
          'updateRadioChannel: an unanswered write that never reads back fails',
          () async {
        when(() => mockService.updateRadioChannel(
              any(),
              channel: any(named: 'channel'),
              autoChannel: any(named: 'autoChannel'),
            )).thenReturn(WifiWritePlan(
          params: const {'Device.WiFi.Radio.1.Channel': 40},
          proof: const {'Device.WiFi.Radio.1.Channel': 40},
          send: () async => WifiWriteOutcome.unanswered,
        ));
        when(() => mockService.isApplied(any())).thenAnswer((_) async => false);
        final container = createContainer();
        await Future.delayed(Duration.zero);

        await expectLater(
          container.read(uspWifiSettingsProvider.notifier).updateRadioChannel(
              'Device.WiFi.Radio.1.',
              channel: 40,
              autoChannel: false),
          throwsA(isA<ServiceError>()),
        );
        container.dispose();
      });
    });

    // -----------------------------------------------------------------------
    // MLO status (#1692): what MLO needs is what these writes change — the
    // bands' SSID, password, security, and whether both are on — so each
    // write reads it again once settled, as it does wifiDataProvider.
    // -----------------------------------------------------------------------

    group('the MLO status is read again', () {
      setUp(() {
        when(() => mockService.buildWifiNetworks(
              ssids: any(named: 'ssids'),
              accessPoints: any(named: 'accessPoints'),
              radios: any(named: 'radios'),
            )).thenReturn(WifiSettingsTestData.createNetworks());
        when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
          main: null,
          guest: null,
          isQuickSetup: false,
        ));
      });

      Future<ProviderContainer> ready() async {
        final container = createContainer();
        addTearDown(container.dispose);
        await container.read(mloStatusProvider.future);
        await Future.delayed(Duration.zero);
        expect(mloStatusReads, 1);
        return container;
      }

      test('after a page save', () async {
        when(() => mockService.saveAdvanced(
              original: any(named: 'original'),
              current: any(named: 'current'),
            )).thenReturn(confirmedPlan());
        final container = await ready();
        final notifier = container.read(uspWifiSettingsProvider.notifier);

        notifier.updateNetworkField('Device.WiFi.SSID.1.', ssid: 'Changed');
        await notifier.save();
        await container.read(mloStatusProvider.future);
        expect(mloStatusReads, 1,
            reason: 'not while the radios reload (#1212)');

        await notifier.readBackAfterRecovery();
        await container.read(mloStatusProvider.future);

        expect(mloStatusReads, 2);
      });

      test('after a network toggle, even a failed one', () async {
        when(() => mockService.toggleSsidsByName(any(), any(), any(), any()))
            .thenReturn(WifiWritePlan(
          params: const {'Device.WiFi.SSID.1.Enable': false},
          proof: const {'Device.WiFi.SSID.1.Enable': false},
          send: () async => throw const InvalidInputError(detail: 'refused'),
        ));
        final container = await ready();

        await expectLater(
          container
              .read(uspWifiSettingsProvider.notifier)
              .toggleSsidsByName('Home', false),
          throwsA(isA<ServiceError>()),
        );
        await container.read(mloStatusProvider.future);

        expect(mloStatusReads, 2,
            reason: 'MLO needs both bands on; a toggle can change that');
      });

      test('after a channel change', () async {
        when(() => mockService.updateRadioChannel(
              any(),
              channel: any(named: 'channel'),
              autoChannel: any(named: 'autoChannel'),
            )).thenReturn(confirmedPlan());
        final container = await ready();

        await container
            .read(uspWifiSettingsProvider.notifier)
            .updateRadioChannel('Device.WiFi.Radio.1.',
                channel: 40, autoChannel: false);
        await container.read(mloStatusProvider.future);

        expect(mloStatusReads, 2);
      });
    });

    // -----------------------------------------------------------------------
    // isDirty / revert
    // -----------------------------------------------------------------------

    test('isDirty false initially, true after edit, false after revert',
        () async {
      final networks = WifiSettingsTestData.createNetworks();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: null,
        guest: null,
        isQuickSetup: false,
      ));

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      expect(notifier.isDirty(), isFalse);

      notifier.updateNetworkField('Device.WiFi.SSID.1.', ssid: 'Edited');
      expect(notifier.isDirty(), isTrue);

      notifier.revert();
      expect(notifier.isDirty(), isFalse);

      final state = container.read(uspWifiSettingsProvider);
      expect(state.settings.current.networks.first.ssid, 'Home');
      container.dispose();
    });

    // -----------------------------------------------------------------------
    // effectiveNetwork
    // -----------------------------------------------------------------------

    test('effectiveNetwork returns matching network from current settings',
        () async {
      final networks = WifiSettingsTestData.createNetworks();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: null,
        guest: null,
        isQuickSetup: false,
      ));

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      final n = notifier.effectiveNetwork('Device.WiFi.SSID.2.');

      expect(n, isNotNull);
      expect(n!.band, '5GHz');
      container.dispose();
    });

    test('effectiveNetwork returns null for unknown path', () async {
      final networks = WifiSettingsTestData.createNetworks();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: null,
        guest: null,
        isQuickSetup: false,
      ));

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      expect(notifier.effectiveNetwork('Device.WiFi.SSID.99.'), isNull);
      container.dispose();
    });

    // -----------------------------------------------------------------------
    // Error handling — performFetch
    // -----------------------------------------------------------------------

    test(
        'performFetch returns error status when wifiDataProvider throws ServiceError',
        () async {
      final container = ProviderContainer(
        overrides: [
          uspWifiSettingsServiceProvider.overrideWithValue(mockService),
          uspMutationLockProvider.overrideWithValue(UspMutationLock()),
          uspClientProvider.overrideWithValue(mockUsp),
          uspAuthCoordinatorProvider.overrideWithValue(mockAuthCoordinator),
          wifiDataProvider.overrideWith(() =>
              _ErrorWifiDataNotifier(const NetworkError(detail: 'timeout'))),
        ],
      );
      container.listen(uspWifiSettingsProvider, (_, __) {});
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final state = container.read(uspWifiSettingsProvider);
      expect(state.status.error, isA<NetworkError>());
      expect(state.settings.current.networks, isEmpty);
      container.dispose();
    });

    // -----------------------------------------------------------------------
    // Error handling — save
    // -----------------------------------------------------------------------

    test('save rethrows ServiceError from service', () async {
      final networks = WifiSettingsTestData.createNetworks();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: null,
        guest: null,
        isQuickSetup: false,
      ));
      when(() => mockService.saveAdvanced(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenReturn(WifiWritePlan(
        params: _written,
        send: () async => throw const NetworkError(detail: 'HTTP 504'),
      ));

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      notifier.updateNetworkField('Device.WiFi.SSID.1.', ssid: 'Changed');

      // Use await + expectLater so the finally block completes before dispose
      await expectLater(
        notifier.save(),
        throwsA(isA<NetworkError>()),
      );
      container.dispose();
    });

    test('save resets isSaving flag after ServiceError', () async {
      final networks = WifiSettingsTestData.createNetworks();
      when(() => mockService.buildWifiNetworks(
            ssids: any(named: 'ssids'),
            accessPoints: any(named: 'accessPoints'),
            radios: any(named: 'radios'),
          )).thenReturn(networks);
      when(() => mockService.buildQuickSetupNetworks(any())).thenReturn((
        main: null,
        guest: null,
        isQuickSetup: false,
      ));
      when(() => mockService.saveAdvanced(
            original: any(named: 'original'),
            current: any(named: 'current'),
          )).thenReturn(WifiWritePlan(
        params: _written,
        send: () async => throw const NetworkError(detail: 'HTTP 504'),
      ));

      final container = createContainer();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      final notifier = container.read(uspWifiSettingsProvider.notifier);
      notifier.updateNetworkField('Device.WiFi.SSID.1.', ssid: 'Changed');

      try {
        await notifier.save();
      } on ServiceError catch (_) {
        // expected
      }

      final state = container.read(uspWifiSettingsProvider);
      expect(state.status.isSaving, isFalse);
      container.dispose();
    });
  });
}

// ---------------------------------------------------------------------------
// Fake WifiDataNotifier that returns pre-built data without real USP calls
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// Fake WifiDataNotifier that returns pre-built data without real USP calls
// ---------------------------------------------------------------------------

class _FakeWifiDataNotifier extends AsyncNotifier<WifiData>
    implements WifiDataNotifier {
  final WifiData _data;
  _FakeWifiDataNotifier(this._data);

  @override
  Future<WifiData> build() async => _data;

  @override
  Future<void> refreshUtilization() async {}

  @override
  Future<void> refreshUtilizationOrThrow() async {}
}

/// Builds normally, then throws on the next build once [failNext] is set — the
/// post-save refresh hitting the 15 s throttler while the radios reload.
class _ThrowOnRefresh extends AsyncNotifier<WifiData>
    implements WifiDataNotifier {
  bool failNext = false;
  int failures = 0;

  @override
  Future<WifiData> build() async {
    if (failNext) {
      failures++;
      // What the throttler raises when its window runs out (#1831).
      throw const TimeoutError(detail: 'Throttler: request exceeded 15s');
    }
    return WifiSettingsTestData.createWifiData();
  }

  @override
  Future<void> refreshUtilization() async {}

  @override
  Future<void> refreshUtilizationOrThrow() async {}
}

// ---------------------------------------------------------------------------
// Fake WifiDataNotifier that throws ServiceError on build
// ---------------------------------------------------------------------------

class _ErrorWifiDataNotifier extends AsyncNotifier<WifiData>
    implements WifiDataNotifier {
  final ServiceError _error;
  _ErrorWifiDataNotifier(this._error);

  @override
  Future<WifiData> build() async => throw _error;

  @override
  Future<void> refreshUtilization() async {}

  @override
  Future<void> refreshUtilizationOrThrow() async {}
}
