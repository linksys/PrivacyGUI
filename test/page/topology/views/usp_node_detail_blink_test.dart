import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/models/usp_operation_result.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';
import 'package:privacy_gui/page/node_light/services/usp_node_light_service.dart';
import 'package:privacy_gui/page/node_light/views/node_blink_control.dart';
import 'package:privacy_gui/page/topology/views/components/node_actions_card.dart';
import 'package:privacy_gui/page/topology/views/usp_node_detail_view.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/provider_overrides/mock_common.dart';
import '../../../mocks/provider_overrides/mock_node_light.dart';
import '../../../mocks/provider_overrides/mock_topology.dart';
import '../../../mocks/test_data/devices_test_data.dart';

class MockUspNodeLightService extends Mock implements UspNodeLightService {}

/// The node detail page's blink action (#1899): offered exactly where the
/// router lists the node's `Identified_LED` row, with the countdown and Stop.
void main() {
  const router = DevicesTestData.masterMac;
  const agentMac = 'AA:BB:CC:DD:EE:0A';
  const bareAgentMac = 'AA:BB:CC:DD:EE:0B';

  late MockUspNodeLightService service;
  late FixedNodeLightDataNotifier lights;

  SlaveNode agent(String mac, String name,
          {Set<NodeAction> actions = const {}}) =>
      DevicesTestData.createWifiSlave(
        deviceId: mac,
        dataElementsId: mac,
        friendlyName: name,
        backhaul: const BackhaulInfo(
            linkType: 'Wi-Fi', parentNodeId: DevicesTestData.masterMac),
      ).copyWith(actions: actions);

  final network = MeshNetwork(
    master: DevicesTestData.createMaster(),
    slaves: [
      agent(agentMac, 'Hallway'),
      agent(bareAgentMac, 'Garage'),
    ],
  );

  /// The router and the first agent have rows; the second agent has none.
  final withRows = NodeLightsUIModel(identifyLights: const [
    LedRowKey(kind: LedRowKind.identify, alMac: router),
    LedRowKey(kind: LedRowKind.identify, alMac: agentMac),
  ]);

  setUpAll(() {
    registerFallbackValue(const NodeLightTarget());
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
    when(() => service.setBlink(any(), on: any(named: 'on')))
        .thenAnswer((_) async {});
  });

  Future<void> open(WidgetTester tester,
      {required String deviceId, NodeLightsUIModel? model}) async {
    tester.view.physicalSize = const Size(1280, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    lights = FixedNodeLightDataNotifier(model ?? withRows);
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
    // The node card's image keeps loading, so pumpAndSettle never settles.
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder button(String hook) =>
      find.byWidgetPredicate((w) => w is AppButton && w.identifier == hook);

  Future<void> tap(WidgetTester tester, String hook) async {
    await tester.ensureVisible(button(hook));
    await tester.tap(button(hook));
    await tester.pump();
    await tester.pump();
  }

  group('placement (REQ-9a)', () {
    testWidgets('an agent with a row offers Blink', (tester) async {
      await open(tester, deviceId: agentMac);

      expect(button('node-detail-blink'), findsOneWidget);
    });

    testWidgets('the router with a row offers Blink beside its actions',
        (tester) async {
      await open(tester, deviceId: router);

      expect(button('node-detail-blink'), findsOneWidget);
      expect(button('node-detail-reboot'), findsOneWidget);
    });

    testWidgets('an agent without a row and no action has no actions card',
        (tester) async {
      await open(tester, deviceId: bareAgentMac);

      expect(button('node-detail-blink'), findsNothing);
      expect(find.byType(NodeBlinkControl), findsNothing);
      expect(find.byType(NodeActionsCard), findsNothing);
    });

    testWidgets('a router without Device.LEDs offers no Blink anywhere',
        (tester) async {
      await open(tester,
          deviceId: router, model: const NodeLightsUIModel.unsupported());

      expect(button('node-detail-blink'), findsNothing);
      expect(button('node-detail-reboot'), findsOneWidget);
    });
  });

  testWidgets('opening the page reads the node lights again', (tester) async {
    await open(tester, deviceId: agentMac);

    expect(lights.refreshes, 1);
  });

  group('blink', () {
    testWidgets('Blink sends the start and shows the countdown with Stop',
        (tester) async {
      await open(tester, deviceId: agentMac);

      await tap(tester, 'node-detail-blink');

      verify(() => service.setBlink(const NodeLightTarget(alMac: agentMac),
          on: true)).called(1);
      expect(find.text('Blinking… 20 s'), findsOneWidget);
      expect(button('node-detail-blink-stop'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Blinking… 19 s'), findsOneWidget);

      await tester.pump(const Duration(seconds: 19));
      expect(find.textContaining('Blinking…'), findsNothing);
      expect(button('node-detail-blink-stop'), findsNothing);
    });

    testWidgets('Stop sends the stop and ends the countdown', (tester) async {
      await open(tester, deviceId: agentMac);
      await tap(tester, 'node-detail-blink');

      await tap(tester, 'node-detail-blink-stop');

      verify(() => service.setBlink(const NodeLightTarget(alMac: agentMac),
          on: false)).called(1);
      expect(find.textContaining('Blinking…'), findsNothing);
    });

    testWidgets('a node the router cannot reach says so, with no countdown',
        (tester) async {
      when(() => service.setBlink(any(), on: true)).thenThrow(
        const UspCompleteFailureError(summary: 'refused', failures: [
          UspErrorDetail(
            requestedPath: 'Device.LEDs.LED.3.Enable',
            errorCode: 9007,
            errorMessage: 'Invalid value',
          ),
        ]),
      );
      await open(tester, deviceId: agentMac);

      await tap(tester, 'node-detail-blink');
      await tester.pump(const Duration(milliseconds: 300));

      expect(
          find.text(
              'Hallway could not be reached, so its light did not blink.'),
          findsOneWidget);
      expect(find.textContaining('Blinking…'), findsNothing);
    });

    testWidgets('any other failure names the node and the reason',
        (tester) async {
      when(() => service.setBlink(any(), on: true))
          .thenThrow(const NetworkError());
      await open(tester, deviceId: agentMac);

      await tap(tester, 'node-detail-blink');
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('Hallway: '), findsOneWidget);
      expect(find.textContaining('Blinking…'), findsNothing);
    });
  });
}
