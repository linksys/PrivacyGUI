import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';
import 'package:privacy_gui/page/node_light/services/usp_node_light_service.dart';
import 'package:privacy_gui/page/node_light/views/night_mode_card.dart';
import 'package:privacy_gui/page/node_light/views/night_mode_dialog.dart';
import 'package:privacy_gui/page/topology/views/usp_node_detail_view.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/provider_overrides/mock_common.dart';
import '../../../mocks/provider_overrides/mock_node_light.dart';
import '../../../mocks/provider_overrides/mock_topology.dart';
import '../../../mocks/test_data/devices_test_data.dart';
import '../../../mocks/test_data/node_light_test_data.dart';

class MockUspNodeLightService extends Mock implements UspNodeLightService {}

/// The network-wide light setting on the router's node detail page (#1900).
void main() {
  const router = DevicesTestData.masterMac;
  const agentMac = 'AA:BB:CC:DD:EE:0A';

  late MockUspNodeLightService service;
  late FixedNodeLightDataNotifier lights;

  final network = MeshNetwork(
    master: DevicesTestData.createMaster(),
    slaves: [
      DevicesTestData.createWifiSlave(
        deviceId: agentMac,
        dataElementsId: agentMac,
        friendlyName: 'Hallway',
        backhaul: const BackhaulInfo(
            linkType: 'Wi-Fi', parentNodeId: DevicesTestData.masterMac),
      ),
    ],
  );

  NodeLightsUIModel withNightMode(
          bool enabled, List<({bool dark, int hours})> schedule) =>
      NodeLightsUIModel(
        identifyLights: const [],
        nightMode: NightModeLightUIModel(enabled: enabled, ranges: [
          for (final r in schedule)
            NightModeRangeUIModel(
                isDark: r.dark, durationMs: r.hours * 3600000),
        ]),
      );

  final scheduled = withNightMode(true, NodeLightTestData.defaultSchedule);
  final alwaysOn = withNightMode(false, NodeLightTestData.defaultSchedule);
  final twoWindows = withNightMode(true, const [
    (dark: true, hours: 2),
    (dark: false, hours: 10),
    (dark: true, hours: 2),
    (dark: false, hours: 10),
  ]);

  setUpAll(() {
    registerFallbackValue(const NightModeSetting.off());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/package_info'),
      (call) async => call.method == 'getAll'
          ? <String, dynamic>{
              'appName': 'PrivacyGUI',
              'packageName': 'com.linksys.privacygui',
              'version': '0.0.0',
              'buildNumber': '0',
            }
          : null,
    );
  });

  setUp(() {
    service = MockUspNodeLightService();
    when(() => service.saveNightMode(any())).thenAnswer((_) async {});
  });

  Future<void> open(WidgetTester tester,
      {String deviceId = router,
      required NodeLightsUIModel model,
      ServiceError? refreshError}) async {
    tester.view.physicalSize = const Size(1280, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    lights = FixedNodeLightDataNotifier(model, refreshError: refreshError);
    final goRouter = GoRouter(
      initialLocation: '/',
      routes: [
        LinksysRoute(
          path: '/',
          name: 'test_root',
          builder: (context, state) => UspNodeDetailView(deviceId: deviceId),
        ),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...commonOverrides(),
        devicesDataProvider.overrideWith(() =>
            FixedDevicesDataNotifierForTopology(
                DevicesData(meshNetwork: network))),
        nodeLightDataProvider.overrideWith(() => lights),
        uspNodeLightServiceProvider.overrideWithValue(service),
        uspMutationLockProvider.overrideWithValue(UspMutationLock()),
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeJsonConfig.defaultConfig().createLightTheme(),
        routerConfig: goRouter,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder button(String hook) =>
      find.byWidgetPredicate((w) => w is AppButton && w.identifier == hook);

  AppButton buttonWidget(WidgetTester tester, String hook) =>
      tester.widget<AppButton>(button(hook));

  Future<void> openDialog(WidgetTester tester) async {
    await tester.ensureVisible(button('node-light-change'));
    await tester.tap(button('node-light-change'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> choose(WidgetTester tester, String hook) async {
    await tester.tap(find.bySemanticsIdentifier(hook));
    await tester.pump();
  }

  Future<void> pickHour(WidgetTester tester, String hook, int hour) async {
    final dropdown = tester.widget<AppDropdown<int>>(find.byWidgetPredicate(
        (w) => w is AppDropdown<int> && w.identifier == hook));
    dropdown.onChanged!(hour);
    await tester.pump();
  }

  group('the card', () {
    testWidgets('the router shows night mode and its hours', (tester) async {
      await open(tester, model: scheduled);

      expect(find.byType(NightModeCard), findsOneWidget);
      expect(find.text('Night mode'), findsOneWidget);
      expect(find.text('Off from 8:00 PM to 8:00 AM'), findsOneWidget);
      expect(
          find.text('Applies to every node in your network.'), findsOneWidget);
    });

    testWidgets('night mode off reads Always on', (tester) async {
      await open(tester, model: alwaysOn);

      expect(find.text('Always on'), findsOneWidget);
    });

    testWidgets('a schedule that is not one window says so', (tester) async {
      await open(tester, model: twoWindows);

      expect(find.text('Night mode'), findsOneWidget);
      expect(find.textContaining('set somewhere else'), findsOneWidget);
    });

    testWidgets('an agent has no card', (tester) async {
      await open(tester, deviceId: agentMac, model: scheduled);

      expect(find.byType(NightModeCard), findsNothing);
    });

    testWidgets('a router without a night mode row has no card',
        (tester) async {
      await open(tester, model: const NodeLightsUIModel(identifyLights: []));

      expect(find.byType(NightModeCard), findsNothing);
    });

    testWidgets('a router without Device.LEDs has no card', (tester) async {
      await open(tester, model: const NodeLightsUIModel.unsupported());

      expect(find.byType(NightModeCard), findsNothing);
    });
  });

  group('the dialog', () {
    testWidgets('opens on what the router holds, with nothing to save',
        (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, model: scheduled);

      await openDialog(tester);

      expect(find.byType(NightModeDialog), findsOneWidget);
      expect(buttonWidget(tester, 'node-light-save').onTap, isNull);
      final offAt = tester.widget<AppDropdown<int>>(find.byWidgetPredicate(
          (w) => w is AppDropdown<int> && w.identifier == 'node-light-off-at'));
      expect(offAt.value, 20);
      handle.dispose();
    });

    testWidgets('Always on saves night mode off and closes', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, model: scheduled);
      await openDialog(tester);

      await choose(tester, 'node-light-always-on');
      await tester.tap(button('node-light-save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      verify(() => service.saveNightMode(const NightModeSetting.on()))
          .called(1);
      expect(find.byType(NightModeDialog), findsNothing);
      expect(find.text('Changes saved'), findsOneWidget);
      expect(lights.refreshes, greaterThanOrEqualTo(2),
          reason: 'once on open, once after the save');
      handle.dispose();
    });

    testWidgets('new hours save the window', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, model: scheduled);
      await openDialog(tester);

      await pickHour(tester, 'node-light-off-at', 1);
      await pickHour(tester, 'node-light-on-at', 6);
      await tester.tap(button('node-light-save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      verify(() => service.saveNightMode(
          const NightModeSetting.scheduled(NightModeWindow(1, 6)))).called(1);
      handle.dispose();
    });

    testWidgets('switching from Always on starts from the stored hours',
        (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, model: alwaysOn);
      await openDialog(tester);

      await choose(tester, 'node-light-night-mode');

      final onAt = tester.widget<AppDropdown<int>>(find.byWidgetPredicate(
          (w) => w is AppDropdown<int> && w.identifier == 'node-light-on-at'));
      expect(onAt.value, 8);
      expect(buttonWidget(tester, 'node-light-save').onTap, isNotNull);
      handle.dispose();
    });

    testWidgets('the same hour twice is refused before anything is sent',
        (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, model: scheduled);
      await openDialog(tester);

      await pickHour(tester, 'node-light-on-at', 20);

      expect(find.text('Choose a different time.'), findsOneWidget);
      expect(buttonWidget(tester, 'node-light-save').onTap, isNull);
      handle.dispose();
    });

    testWidgets('a schedule that is not one window can be replaced at once',
        (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, model: twoWindows);
      await openDialog(tester);

      expect(
          find.descendant(
              of: find.byType(NightModeDialog),
              matching: find.textContaining('set somewhere else')),
          findsOneWidget);
      await tester.tap(button('node-light-save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      verify(() => service.saveNightMode(
              const NightModeSetting.scheduled(NightModeWindow.byDefault)))
          .called(1);
      handle.dispose();
    });

    testWidgets('a save that stopped part-way stays open and says so',
        (tester) async {
      final handle = tester.ensureSemantics();
      when(() => service.saveNightMode(any()))
          .thenThrow(const SavePartlyAppliedError(NetworkError()));
      await open(tester, model: scheduled);
      await openDialog(tester);

      await choose(tester, 'node-light-always-off');
      await tester.tap(button('node-light-save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(NightModeDialog), findsOneWidget);
      expect(find.textContaining('Some of your changes were already applied'),
          findsOneWidget);
      // What the router holds, read again, under the error
      final inDialog = find.descendant(
          of: find.byType(NightModeDialog),
          matching: find.text('Now on your router:'));
      expect(inDialog, findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(NightModeDialog),
              matching: find.text('Off from 8:00 PM to 8:00 AM')),
          findsOneWidget);
      expect(lights.refreshes, greaterThanOrEqualTo(2),
          reason: 'the page behind shows what the router holds');
      // Save again retries
      expect(buttonWidget(tester, 'node-light-save').onTap, isNotNull);
      handle.dispose();
    });

    testWidgets('after a save that stopped part-way, the opening choice saves',
        (tester) async {
      final handle = tester.ensureSemantics();
      when(() => service.saveNightMode(any()))
          .thenThrow(const SavePartlyAppliedError(NetworkError()));
      await open(tester, model: scheduled);
      await openDialog(tester);
      await pickHour(tester, 'node-light-off-at', 22);
      await tester.tap(button('node-light-save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The router may now be off: putting the opening hours back must save
      when(() => service.saveNightMode(any())).thenAnswer((_) async {});
      await pickHour(tester, 'node-light-off-at', 20);
      expect(buttonWidget(tester, 'node-light-save').onTap, isNotNull);
      await tester.tap(button('node-light-save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      verify(() => service.saveNightMode(
          const NightModeSetting.scheduled(NightModeWindow(20, 8)))).called(1);
      expect(find.byType(NightModeDialog), findsNothing);
      handle.dispose();
    });

    testWidgets('a save that landed but was not read back closes and says so',
        (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, model: scheduled, refreshError: const NetworkError());
      await openDialog(tester);

      await choose(tester, 'node-light-always-on');
      await tester.tap(button('node-light-save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(NightModeDialog), findsNothing);
      expect(find.text('Changes saved'), findsNothing);
      final l = await AppLocalizations.delegate.load(const Locale('en'));
      expect(find.text(l.errorSavedButUnconfirmed), findsOneWidget);
      handle.dispose();
    });
  });
}
