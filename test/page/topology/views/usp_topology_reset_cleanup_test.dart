import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/topology/helpers/topology_node_menu.dart';
import 'package:privacy_gui/page/topology/models/node_reset_cleanup_state.dart';
import 'package:privacy_gui/page/topology/providers/node_reset_cleanup_notifier.dart';
import 'package:privacy_gui/page/topology/services/usp_node_action_service.dart';
import 'package:privacy_gui/page/topology/views/usp_topology_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/provider_overrides/mock_add_nodes.dart';
import '../../../mocks/provider_overrides/mock_common.dart';
import '../../../mocks/provider_overrides/mock_topology.dart';
import '../../../mocks/test_data/devices_test_data.dart';
import '../../../mocks/test_data/scenes/topology_scene_data.dart'
    as topology_scene;
import '../../../util/settle.dart';

class MockUspNodeActionService extends Mock implements UspNodeActionService {}

/// A cleanup that records what it was asked to start and holds a set state.
class _RecordingCleanup extends NodeResetCleanupNotifier {
  _RecordingCleanup(this._initial);

  final ResetCleanupState _initial;
  final started = <NodeActionPlan>[];

  @override
  ResetCleanupState build() => _initial;

  @override
  Future<void> start(NodeActionPlan plan) async {
    started.add(plan);
    state = ResetCleanupState(
      phase: ResetCleanupPhase.resetting,
      nodes: [
        for (final n in plan.targets)
          ResetCleanupNode(
            deviceId: n.deviceId,
            name: n.displayName,
            wiring: ResetCleanupWiring.wireless,
            status: ResetCleanupNodeStatus.pending,
          ),
      ],
    );
  }
}

/// The topology and the cleanup after a node Factory Reset (#2117): the reset
/// starts the cleanup and opens its page; while it runs the topology says so,
/// shows the nodes it resets as resetting, and holds every node action.
void main() {
  const near = 'AA:BB:CC:DD:EE:0A';
  const far = 'AA:BB:CC:DD:EE:0B';

  late MockUspNodeActionService mockService;

  SlaveNode agent(String mac, String parent, String name) =>
      DevicesTestData.createWifiSlave(
        deviceId: mac,
        dataElementsId: mac,
        friendlyName: name,
        hostName: name,
        backhaul: BackhaulInfo(linkType: 'Wi-Fi', parentNodeId: parent),
      ).copyWith(actions: NodeAction.values.toSet());

  final chain = MeshNetwork(
    master: DevicesTestData.createMaster(),
    slaves: [
      agent(near, DevicesTestData.masterMac, 'Hallway'),
      agent(far, near, 'Garage'),
    ],
  );

  ResetCleanupState running() => const ResetCleanupState(
        phase: ResetCleanupPhase.waiting,
        nodes: [
          ResetCleanupNode(
              deviceId: far,
              name: 'Garage',
              wiring: ResetCleanupWiring.wireless,
              status: ResetCleanupNodeStatus.leaving),
        ],
      );

  setUpAll(() {
    registerFallbackValue(NodeAction.reboot);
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
    mockService = MockUspNodeActionService();
    when(() => mockService.run(any(), any())).thenAnswer((_) async {});
  });

  Future<_RecordingCleanup> pumpTopology(
    WidgetTester tester, {
    ResetCleanupState cleanupState = const ResetCleanupState(),
  }) async {
    tester.view.physicalSize = const Size(480, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final cleanup = _RecordingCleanup(cleanupState);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...commonOverrides(),
        ...topologyViewOverrides(
          devicesData: DevicesData(meshNetwork: chain),
          systemInfoData: topology_scene.testSystemInfoData,
        ),
        uspNodeActionServiceProvider.overrideWithValue(mockService),
        uspMutationLockProvider.overrideWithValue(UspMutationLock()),
        nodeResetCleanupProvider.overrideWith(() => cleanup),
        // The router not updating, so an enabled Add nodes opens its page.
        addNodesFwupReading(),
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeJsonConfig.defaultConfig().createLightTheme(),
        routerConfig: GoRouter(
          initialLocation: '/',
          routes: [
            LinksysRoute(
              path: '/',
              name: RouteNamed.uspTopology,
              builder: (context, state) => const UspTopologyView(),
              routes: [
                LinksysRoute(
                  path: 'cleanup',
                  name: RouteNamed.nodeResetCleanup,
                  builder: (context, state) => const Text('cleanup-page'),
                ),
                LinksysRoute(
                  path: 'add-nodes',
                  name: RouteNamed.addNodes,
                  builder: (context, state) => const Text('add-nodes-page'),
                ),
              ],
            ),
          ],
        ),
      ),
    ));
    await settleIgnoringAnimations(tester);
    return cleanup;
  }

  /// Opens the menu on the row that shows [name]: the menu button level with
  /// the name, since the kit's tree row puts them side by side.
  Future<void> openMenuOf(WidgetTester tester, String name) async {
    final nameY = tester.getCenter(find.text(name)).dy;
    final buttons = find.byIcon(Icons.more_vert).evaluate().toList()
      ..sort((a, b) => (tester.getCenter(find.byWidget(a.widget)).dy - nameY)
          .abs()
          .compareTo(
              (tester.getCenter(find.byWidget(b.widget)).dy - nameY).abs()));
    await tester.tap(find.byWidget(buttons.first.widget));
    await settleIgnoringAnimations(tester);
  }

  Future<void> tapButton(WidgetTester tester, String identifier) async {
    await tester.tap(find.byWidgetPredicate(
        (w) => w is AppButton && w.identifier == identifier));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets(
      'Factory Reset on an agent starts the cleanup with the confirmed plan '
      'and opens its page', (tester) async {
    final handle = tester.ensureSemantics();
    final cleanup = await pumpTopology(tester);

    await openMenuOf(tester, 'Hallway');
    await tester.tap(find.text('Factory Reset'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(cleanup.started, isEmpty, reason: 'nothing before the confirm');

    await tapButton(tester, 'admin-confirm-action-confirm');
    await tester.pump(const Duration(milliseconds: 300));

    expect(cleanup.started.single.targets.map((n) => n.deviceId), [far, near]);
    expect(find.text('cleanup-page'), findsOneWidget);
    verifyNever(() => mockService.run(any(), any()));
    handle.dispose();
  });

  testWidgets('Reboot on an agent still runs the command itself',
      (tester) async {
    final handle = tester.ensureSemantics();
    final cleanup = await pumpTopology(tester);

    await openMenuOf(tester, 'Hallway');
    await tester.tap(find.text('Reboot'));
    await tester.pump(const Duration(milliseconds: 300));
    await tapButton(tester, 'admin-confirm-action-confirm');
    await tester.pump(const Duration(milliseconds: 300));

    expect(cleanup.started, isEmpty);
    verify(() => mockService.run(NodeAction.reboot, far)).called(1);
    handle.dispose();
  });

  testWidgets('entered while a cleanup runs, its page comes back',
      (tester) async {
    await pumpTopology(tester, cleanupState: running());

    expect(find.text('cleanup-page'), findsOneWidget);
  });

  group('back on the topology while it runs', () {
    Future<void> backToTopology(WidgetTester tester) async {
      GoRouter.of(tester.element(find.text('cleanup-page'))).pop();
      await settleIgnoringAnimations(tester);
    }

    testWidgets('a banner says so, and opens its page again', (tester) async {
      await pumpTopology(tester, cleanupState: running());
      await backToTopology(tester);

      expect(find.text('Resetting and removing 1 node…'), findsOneWidget);
      await tapButton(tester, 'topology-reset-cleanup-view');
      expect(find.text('cleanup-page'), findsOneWidget);
    });

    testWidgets('the node it resets reads resetting', (tester) async {
      await pumpTopology(tester, cleanupState: running());
      await backToTopology(tester);

      expect(find.textContaining('Resetting…'), findsWidgets);
    });

    testWidgets('every node action is held, Add nodes included',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTopology(tester, cleanupState: running());
      await backToTopology(tester);

      Finder confirm() => find.byWidgetPredicate((w) =>
          w is AppButton && w.identifier == 'admin-confirm-action-confirm');
      await openMenuOf(tester, 'Hallway');
      await tester.tap(find.text('Reboot'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(confirm(), findsNothing,
          reason: 'a disabled item opens no confirmation');
      verifyNever(() => mockService.run(any(), any()));

      await tester.tapAt(const Offset(5, 5));
      await settleIgnoringAnimations(tester);
      await openMenuOf(tester, 'Linksys-Router');
      expect(find.bySemanticsIdentifier(kTopologyNodeAddNodesIdentifier),
          findsOneWidget);
      await tester.tap(find.text('Add nodes'));
      await settleIgnoringAnimations(tester);
      expect(find.text('add-nodes-page'), findsNothing,
          reason: 'a disabled Add nodes opens nothing');
      handle.dispose();
    });

    // The positive control for the test above: with no cleanup, the same
    // taps open the confirmation and the add-nodes page.
    testWidgets('with no cleanup, the same items open', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTopology(tester);

      await openMenuOf(tester, 'Linksys-Router');
      await tester.tap(find.text('Add nodes'));
      await settleIgnoringAnimations(tester);
      expect(find.text('add-nodes-page'), findsOneWidget);
      handle.dispose();
    });
  });

  testWidgets('a result not yet seen is named on the banner', (tester) async {
    await pumpTopology(
      tester,
      cleanupState: running().copyWith(phase: ResetCleanupPhase.done),
    );
    GoRouter.of(tester.element(find.text('cleanup-page'))).pop();
    await settleIgnoringAnimations(tester);

    expect(
        find.text('Resetting and removing nodes has finished'), findsOneWidget);
  });
}
