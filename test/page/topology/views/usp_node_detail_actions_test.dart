import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/components/node_restart_dialog.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/models/node_restart_state.dart';
import 'package:privacy_gui/page/_shared/providers/node_restart_notifier.dart';
import 'package:privacy_gui/page/_shared/services/usp_mesh_contact_service.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/topology/models/node_reset_cleanup_state.dart';
import 'package:privacy_gui/page/topology/providers/node_action_notifier.dart';
import 'package:privacy_gui/page/topology/providers/node_reset_cleanup_notifier.dart';
import 'package:privacy_gui/page/topology/services/usp_node_action_service.dart';
import 'package:privacy_gui/page/topology/services/usp_node_removal_service.dart';
import 'package:privacy_gui/page/topology/views/usp_node_detail_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/provider_overrides/mock_common.dart';
import '../../../mocks/provider_overrides/mock_topology.dart';
import '../../../mocks/test_data/devices_test_data.dart';

class MockUspNodeActionService extends Mock implements UspNodeActionService {}

class MockUspNodeRemovalService extends Mock implements UspNodeRemovalService {}

class MockUspMeshContactService extends Mock implements UspMeshContactService {}

/// A cleanup that records what it was asked to start and holds a set state.
class _RecordingCleanup extends NodeResetCleanupNotifier {
  _RecordingCleanup(this._initial);

  final ResetCleanupState _initial;
  final started = <NodeActionPlan>[];

  @override
  ResetCleanupState build() => _initial;

  @override
  Future<void> start(NodeActionPlan plan) async => started.add(plan);
}

/// What an agent's Reboot and Factory Reset ask and send (#876), on the
/// daisy chain the ticket's acceptance criteria name: controller, near agent,
/// far agent.
void main() {
  const near = 'AA:BB:CC:DD:EE:0A';
  const far = 'AA:BB:CC:DD:EE:0B';

  late MockUspNodeActionService mockService;
  late MockUspNodeRemovalService mockRemoval;
  late _RecordingCleanup cleanup;
  var cleanupState = const ResetCleanupState();

  SlaveNode agent(String mac, String? parent, String name,
          {Set<NodeAction> actions = const {
            NodeAction.reboot,
            NodeAction.factoryReset,
          }}) =>
      DevicesTestData.createWifiSlave(
        deviceId: mac,
        dataElementsId: mac,
        friendlyName: name,
        backhaul: BackhaulInfo(linkType: 'Wi-Fi', parentNodeId: parent),
      ).copyWith(actions: actions);

  MeshNetwork chain({
    String? farParent = near,
    Set<NodeAction> farActions = const {
      NodeAction.reboot,
      NodeAction.factoryReset,
    },
  }) =>
      MeshNetwork(
        master: DevicesTestData.createMaster(),
        slaves: [
          agent(near, DevicesTestData.masterMac, 'Hallway'),
          agent(far, farParent, 'Garage', actions: farActions),
        ],
      );

  /// Fails after a beat, as a real Operate does: `doSomethingWithSpinner`
  /// listens to the task ~100 ms in, so a stub that fails at once is reported
  /// as unhandled — a property of the stub, not of the page (same note in
  /// usp_administration_view_test.dart).
  void failsLater(String deviceId, ServiceError error) {
    when(() => mockService.run(any(), deviceId)).thenAnswer((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      throw error;
    });
  }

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
    mockRemoval = MockUspNodeRemovalService();
    cleanupState = const ResetCleanupState();
    when(() => mockService.run(any(), any())).thenAnswer((_) async {});
    when(() => mockRemoval.removeHost(any())).thenAnswer((_) async {});
  });

  /// The page alone at `/detail`, with the topology's route name at `/` as a
  /// stand-in page, so a test can see the page leave for the topology.
  Future<void> open(WidgetTester tester, MeshNetwork network,
      {required String deviceId, List<Override> extra = const []}) async {
    tester.view.physicalSize = const Size(1280, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      initialLocation: '/detail',
      routes: [
        LinksysRoute(
          path: '/',
          name: RouteNamed.uspTopology,
          // A Scaffold, as the topology has: a snackbar shown as the page
          // leaves moves on to it.
          builder: (context, state) =>
              const Scaffold(body: Text('topology-stand-in')),
        ),
        LinksysRoute(
          path: '/detail',
          name: 'test_root',
          builder: (context, state) => UspNodeDetailView(deviceId: deviceId),
        ),
        LinksysRoute(
          path: '/cleanup',
          name: RouteNamed.nodeResetCleanup,
          builder: (context, state) => const Text('cleanup-page'),
        ),
      ],
    );
    cleanup = _RecordingCleanup(cleanupState);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...commonOverrides(),
        devicesDataProvider.overrideWith(() =>
            FixedDevicesDataNotifierForTopology(
                DevicesData(meshNetwork: network))),
        uspNodeActionServiceProvider.overrideWithValue(mockService),
        uspNodeRemovalServiceProvider.overrideWithValue(mockRemoval),
        nodeResetCleanupProvider.overrideWith(() => cleanup),
        // The notifier's retries of a 7022, a beat apart instead of 5 s.
        nodeRemovalTimingsProvider.overrideWithValue(const NodeRemovalTimings(
            retryInterval: Duration(milliseconds: 50))),
        uspMutationLockProvider.overrideWithValue(UspMutationLock()),
        ...extra,
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeJsonConfig.defaultConfig().createLightTheme(),
        routerConfig: router,
      ),
    ));
    // The node card's image keeps loading, so pumpAndSettle never settles.
    await tester.pump(const Duration(milliseconds: 300));
  }

  // By the button's own identifier rather than through the semantics tree:
  // the confirmation's buttons are not in it while the dialog route animates
  // in, and the identifiers' reach into semantics is the identifier suite's
  // to assert.
  Future<void> tapAction(WidgetTester tester, String hook) async {
    await tester.tap(
        find.byWidgetPredicate((w) => w is AppButton && w.identifier == hook));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> confirmReboot(WidgetTester tester) async {
    await tapAction(tester, 'node-detail-reboot');
    await tapAction(tester, 'admin-confirm-action-confirm');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  group('UspNodeDetailView - agent node actions (#876)', () {
    testWidgets('the confirmation names every node that goes down, far first',
        (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, chain(), deviceId: near);

      await tapAction(tester, 'node-detail-reboot');

      expect(find.text('Reboot the node and all its child/s'), findsOneWidget);
      expect(
        find.textContaining('the farthest first: Garage, Hallway.'),
        findsOneWidget,
      );
      expect(
          find.textContaining('did not report how they connect'), findsNothing);
      verifyNever(() => mockService.run(any(), any()));
      handle.dispose();
    });

    testWidgets('a node with nothing behind it is confirmed on its own',
        (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, chain(), deviceId: far);

      await tapAction(tester, 'node-detail-factory-reset');

      expect(find.text('Reset to Factory Default'), findsOneWidget);
      expect(
        find.textContaining('Garage returns to factory settings'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('warns when a node may be behind this one unlisted',
        (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, chain(farParent: null), deviceId: near);

      await tapAction(tester, 'node-detail-reboot');

      expect(find.textContaining('did not report how they connect'),
          findsOneWidget);
      handle.dispose();
    });

    testWidgets('confirming sends far then near', (tester) async {
      final handle = tester.ensureSemantics();
      final order = <String>[];
      when(() => mockService.run(any(), any())).thenAnswer((inv) async {
        order.add(inv.positionalArguments[1] as String);
      });
      await open(tester, chain(), deviceId: near);

      await tapAction(tester, 'node-detail-reboot');
      await tapAction(tester, 'admin-confirm-action-confirm');
      await tester.pump(const Duration(milliseconds: 300));

      expect(order, [far, near]);
      handle.dispose();
    });

    // A node behind the target that does not run the command goes down
    // with it but is not sent it: sent first, it would refuse and stop the
    // run before the target got the command (FWDEV#202, third-party agents).
    testWidgets('a node behind that cannot run it is named and not sent',
        (tester) async {
      final handle = tester.ensureSemantics();
      final order = <String>[];
      when(() => mockService.run(any(), any())).thenAnswer((inv) async {
        order.add(inv.positionalArguments[1] as String);
      });
      await open(tester, chain(farActions: const {}), deviceId: near);

      await tapAction(tester, 'node-detail-reboot');
      expect(find.text('Reboot Unit'), findsOneWidget);
      expect(
        find.textContaining('are not sent it, but they lose their '
            'connection while the nodes they connect through are down: '
            'Garage.'),
        findsOneWidget,
      );
      await tapAction(tester, 'admin-confirm-action-confirm');
      await tester.pump(const Duration(milliseconds: 300));

      expect(order, [near]);
      handle.dispose();
    });

    // FWDEV#202: a 7022 is not final. linksys-mesh-sync sends the command once
    // more within 20 s, inside the 25 s cap, and a command that reached the
    // agent still runs when its confirm is lost. So the message may not say
    // the node is unchanged, and may not invite an immediate second command.
    testWidgets('an unconfirmed command says the node may still act',
        (tester) async {
      final handle = tester.ensureSemantics();
      failsLater(
        far,
        const UspCompleteFailureError(
            summary: 'refused', failures: [], code: 7022),
      );
      await open(tester, chain(), deviceId: far);

      await confirmReboot(tester);

      expect(
        find.textContaining(
            'Garage did not confirm the command. It may '
            'still act on it',
            findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('try again in a moment', findRichText: true),
          findsNothing);
      handle.dispose();
    });

    // A timeout stops the app waiting, not the command: the Operate may
    // already be out and the agent acting on it, so it reads like a 7022 and
    // not like the app-wide "try again".
    testWidgets('a timeout says the node may still act', (tester) async {
      final handle = tester.ensureSemantics();
      failsLater(far, const TimeoutError());
      await open(tester, chain(), deviceId: far);

      await confirmReboot(tester);

      expect(
        find.textContaining(
            'Garage did not confirm the command. It may still '
            'act on it',
            findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('Please try again', findRichText: true),
          findsNothing);
      handle.dispose();
    });

    // 7003: the controller could not call linksys-mesh-sync, so nothing was
    // sent and a retry is safe. 7002: the row was the controller's own. Both
    // are the router refusing, and named so (#876 item 6), not the generic
    // "something went wrong".
    for (final code in [7003, 7002]) {
      testWidgets('a $code refusal says the router refused it', (tester) async {
        final handle = tester.ensureSemantics();
        failsLater(
          far,
          UspCompleteFailureError(summary: 'refused', failures: [], code: code),
        );
        await open(tester, chain(), deviceId: far);

        await confirmReboot(tester);

        expect(
          find.textContaining('Garage: The router refused this command.',
              findRichText: true),
          findsOneWidget,
        );
        expect(find.textContaining('Something went wrong', findRichText: true),
            findsNothing);
        handle.dispose();
      });
    }

    testWidgets('a node that left says so and names the nodes already sent',
        (tester) async {
      final handle = tester.ensureSemantics();
      failsLater(near, const ResourceNotFoundError(code: 7016));
      await open(tester, chain(), deviceId: near);

      await confirmReboot(tester);

      expect(
        find.textContaining('Hallway is no longer in your network.',
            findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Already sent to: Garage.', findRichText: true),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  // The router's page runs the Administration page's own flow (decided
  // 2026-10-22), so these read the confirmation it shows. With nodes
  // attached Device.Reboot() takes them down first (FWDEV#202), and the copy
  // says so; on a single router it is the copy the flow always had.
  // #2021: an agent's reboot is followed node by node, in the restart
  // dialog, once the nodes' last contacts could be read before the commands.
  group('UspNodeDetailView - following a reboot (#2021)', () {
    final before = DateTime.utc(2026, 12, 24, 7, 18, 35);
    final back = before.add(const Duration(minutes: 5));

    late MockUspMeshContactService contacts;
    late Map<String, DateTime?> listed;

    setUp(() {
      contacts = MockUspMeshContactService();
      listed = {DevicesTestData.masterMac: before, near: before, far: before};
      when(() => contacts.lastContacts()).thenAnswer((_) async => (
            controllerId: DevicesTestData.masterMac,
            lastContacts: {...listed},
          ));
    });

    List<Override> follow() => [
          uspMeshContactServiceProvider.overrideWithValue(contacts),
          nodeRestartTimingsProvider.overrideWithValue(
            const NodeRestartTimings(
              pollInterval: Duration(seconds: 1),
              limit: Duration(seconds: 30),
            ),
          ),
        ];

    Finder closeButton() => find.byWidgetPredicate(
        (w) => w is AppButton && w.identifier == 'node-restart-close');

    Future<void> seconds(WidgetTester tester, int n) async {
      for (var i = 0; i < n; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
    }

    testWidgets(
        'lists every node the reboot takes down, and once each is back says '
        'so and leaves for the topology', (tester) async {
      await open(tester, chain(), deviceId: near, extra: follow());

      await confirmReboot(tester);

      expect(find.byType(NodeRestartDialog), findsOneWidget);
      expect(find.text('Restarting 2 nodes'), findsOneWidget);
      expect(find.byType(NodeRestartRow), findsNWidgets(2));
      expect(find.text('Restarting'), findsNWidgets(2));
      // Connected throughout: Close is offered at once.
      expect(closeButton(), findsOneWidget);
      expect(find.text('Restarting. It can take a few minutes to come back.'),
          findsNothing);

      listed[far] = back;
      await seconds(tester, 2);
      expect(find.text('Back'), findsOneWidget);
      expect(find.text('topology-stand-in'), findsNothing,
          reason: 'the page stays under the dialog');

      listed[near] = back;
      await seconds(tester, 3);
      expect(find.byType(NodeRestartDialog), findsNothing);
      expect(find.text('Every node is back.'), findsOneWidget);
      expect(find.text('topology-stand-in'), findsOneWidget);
    });

    testWidgets(
        'Close ends the follow-up, claims nothing, and leaves for the topology',
        (tester) async {
      await open(tester, chain(), deviceId: near, extra: follow());

      await confirmReboot(tester);
      await tester.tap(closeButton());
      await seconds(tester, 2);

      expect(find.byType(NodeRestartDialog), findsNothing);
      expect(find.text('Every node is back.'), findsNothing);
      expect(find.text('topology-stand-in'), findsOneWidget);

      clearInteractions(contacts);
      await seconds(tester, 3);
      verifyNever(() => contacts.lastContacts());
    });

    testWidgets(
        'a last contact that cannot be read keeps the snackbar of before',
        (tester) async {
      when(() => contacts.lastContacts())
          .thenThrow(const ConnectivityError(detail: 'down'));
      await open(tester, chain(), deviceId: near, extra: follow());

      await confirmReboot(tester);

      expect(find.byType(NodeRestartDialog), findsNothing);
      expect(find.text('Restarting. It can take a few minutes to come back.'),
          findsOneWidget);
    });

    testWidgets('a reboot that stopped partway is not followed',
        (tester) async {
      failsLater(
        near,
        const UspCompleteFailureError(
            summary: 'refused', failures: [], code: 7003),
      );
      await open(tester, chain(), deviceId: near, extra: follow());

      await confirmReboot(tester);

      expect(find.byType(NodeRestartDialog), findsNothing);
      expect(
          ProviderScope.containerOf(
                  tester.element(find.byType(UspNodeDetailView)))
              .read(nodeRestartProvider)
              .phase,
          NodeRestartPhase.idle);
      clearInteractions(contacts);
      await seconds(tester, 3);
      verifyNever(() => contacts.lastContacts());
    });

    testWidgets(
        'with a node maybe behind that no read lists, every node listed back '
        'does not claim every node', (tester) async {
      await open(tester, chain(farParent: null),
          deviceId: near, extra: follow());

      await confirmReboot(tester);
      expect(find.byType(NodeRestartRow), findsOneWidget);
      listed[near] = back;
      await seconds(tester, 3);

      expect(find.byType(NodeRestartDialog), findsNothing);
      expect(find.text('Every node is back.'), findsNothing);
    });

    testWidgets('a failure that is not a ServiceError ends the follow-up',
        (tester) async {
      when(() => mockService.run(any(), any())).thenAnswer((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        throw StateError('unexpected');
      });
      await open(tester, chain(), deviceId: near, extra: follow());

      await confirmReboot(tester);

      verify(() => contacts.lastContacts()).called(1);
      expect(find.byType(NodeRestartDialog), findsNothing);
      expect(
          ProviderScope.containerOf(
                  tester.element(find.byType(UspNodeDetailView)))
              .read(nodeRestartProvider)
              .phase,
          NodeRestartPhase.idle);
    });

    testWidgets('a factory reset is not followed', (tester) async {
      await open(tester, chain(), deviceId: near, extra: follow());

      await tapAction(tester, 'node-detail-factory-reset');
      await tapAction(tester, 'admin-confirm-action-confirm');
      await seconds(tester, 1);

      verifyNever(() => contacts.lastContacts());
      expect(find.byType(NodeRestartDialog), findsNothing);
    });
  });

  group('UspNodeDetailView - router actions (#876)', () {
    Future<void> openRouter(WidgetTester tester, MeshNetwork network) =>
        open(tester, network, deviceId: DevicesTestData.masterMac);

    final singleRouter = MeshNetwork(master: DevicesTestData.createMaster());

    testWidgets('a single router keeps the single-router reboot copy',
        (tester) async {
      final handle = tester.ensureSemantics();
      await openRouter(tester, singleRouter);

      await tapAction(tester, 'node-detail-reboot');

      expect(find.text('Reboot Router'), findsOneWidget);
      expect(find.textContaining('The router will restart.'), findsOneWidget);
      await tapAction(tester, 'admin-confirm-action-cancel');
      verifyNever(() => mockService.run(any(), any()));
      handle.dispose();
    });

    testWidgets('a router with nodes says the whole mesh restarts',
        (tester) async {
      final handle = tester.ensureSemantics();
      await openRouter(tester, chain());

      await tapAction(tester, 'node-detail-reboot');

      expect(find.text('Reboot Parent and all its child/s'), findsOneWidget);
      expect(find.textContaining('every node in your mesh restart'),
          findsOneWidget);
      await tapAction(tester, 'admin-confirm-action-cancel');
      handle.dispose();
    });

    testWidgets('a router with nodes says the whole mesh is reset',
        (tester) async {
      final handle = tester.ensureSemantics();
      await openRouter(tester, chain());

      await tapAction(tester, 'node-detail-factory-reset');

      expect(find.text('Reset Parent and all its child/s to Factory Default'),
          findsOneWidget);
      expect(find.textContaining('every node in your mesh return to factory'),
          findsOneWidget);
      await tapAction(tester, 'admin-confirm-action-cancel');
      handle.dispose();
    });
  });

  // #2117: an offline node whose row is inactive offers the removal of its
  // record, with 1.x's confirmation.
  group('UspNodeDetailView - Remove node (#2117)', () {
    const attic = 'AA:BB:CC:DD:EE:0C';

    MeshNetwork withOffline({bool hostRowActive = false}) => MeshNetwork(
          master: DevicesTestData.createMaster(),
          slaves: [
            agent(near, DevicesTestData.masterMac, 'Hallway'),
            DevicesTestData.createOfflineSlave(
              deviceId: attic,
              friendlyName: 'Attic',
              hostRowActive: hostRowActive,
            ),
          ],
        );

    Finder button(String hook) =>
        find.byWidgetPredicate((w) => w is AppButton && w.identifier == hook);

    void removalFailsLater(ServiceError error) {
      when(() => mockRemoval.removeHost(any())).thenAnswer((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        throw error;
      });
    }

    Future<void> confirmRemove(WidgetTester tester) async {
      await tapAction(tester, 'node-detail-remove');
      await tapAction(tester, 'admin-confirm-action-confirm');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('an offline node offers Remove node and no node command',
        (tester) async {
      await open(tester, withOffline(), deviceId: attic);

      expect(button('node-detail-remove'), findsOneWidget);
      expect(button('node-detail-reboot'), findsNothing);
      expect(button('node-detail-factory-reset'), findsNothing);
    });

    // The row is still active in the ~40 s after the node's last contact,
    // and while it is back on the LAN but not yet in DataElements.
    testWidgets('an offline node whose row is active offers no Remove node',
        (tester) async {
      await open(tester, withOffline(hostRowActive: true), deviceId: attic);

      // The page is there, offline duration and all, without the button.
      expect(find.text('Attic'), findsWidgets);
      expect(find.text('Node Detail'), findsOneWidget);
      expect(button('node-detail-remove'), findsNothing);
    });

    testWidgets('an online agent offers no Remove node', (tester) async {
      await open(tester, withOffline(), deviceId: near);

      expect(button('node-detail-reboot'), findsOneWidget);
      expect(button('node-detail-remove'), findsNothing);
    });

    testWidgets('asks first, and Cancel sends nothing', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, withOffline(), deviceId: attic);

      await tapAction(tester, 'node-detail-remove');

      expect(
        find.text(
            'Are you sure you want to remove Attic from your mesh network?'),
        findsOneWidget,
      );
      await tapAction(tester, 'admin-confirm-action-cancel');
      verifyNever(() => mockRemoval.removeHost(any()));
      handle.dispose();
    });

    testWidgets('confirming removes the node by its MAC and says so',
        (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, withOffline(), deviceId: attic);

      await confirmRemove(tester);

      verify(() => mockRemoval.removeHost(attic)).called(1);
      expect(find.textContaining('Node removed', findRichText: true),
          findsOneWidget);
      handle.dispose();
    });

    // The removed node is no longer listed, which would empty this page.
    testWidgets('a removal returns to the topology', (tester) async {
      // Answers after a beat, as a real Operate does. An answer that lands
      // before the spinner's first frame leaves the spinner the route on top
      // when the page leaves, and the leave closes it instead: a property of
      // the stub and of pumping in large steps (see `failsLater`), not of the
      // page, whose spinner is up a frame after the tap.
      when(() => mockRemoval.removeHost(any())).thenAnswer(
          (_) => Future<void>.delayed(const Duration(milliseconds: 200)));
      await open(tester, withOffline(), deviceId: attic);
      expect(find.text('topology-stand-in'), findsNothing);

      await tapAction(tester, 'node-detail-remove');
      await tester.tap(find.byWidgetPredicate((w) =>
          w is AppButton && w.identifier == 'admin-confirm-action-confirm'));
      // Frame by frame, as a running app builds them, so the spinner is up
      // before the answer arrives.
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }

      expect(find.text('topology-stand-in'), findsOneWidget);
    });

    testWidgets('a failed removal stays on the page', (tester) async {
      removalFailsLater(const UspCompleteFailureError(
          summary: 'refused', failures: [], code: 7002));
      await open(tester, withOffline(), deviceId: attic);

      await confirmRemove(tester);

      expect(find.text('topology-stand-in'), findsNothing);
      expect(button('node-detail-remove'), findsOneWidget);
    });

    testWidgets('a 7002 says the node is back and was not removed',
        (tester) async {
      final handle = tester.ensureSemantics();
      removalFailsLater(const UspCompleteFailureError(
          summary: 'refused', failures: [], code: 7002));
      await open(tester, withOffline(), deviceId: attic);

      await confirmRemove(tester);

      expect(
        find.textContaining(
            'Attic is back on your network, so it was not removed.',
            findRichText: true),
        findsOneWidget,
      );
      handle.dispose();
    });

    // A 7022 once the notifier's retries are spent.
    for (final code in [7022]) {
      testWidgets('a refusal with code $code says to try again in a moment',
          (tester) async {
        final handle = tester.ensureSemantics();
        removalFailsLater(UspCompleteFailureError(
            summary: 'refused', failures: [], code: code));
        await open(tester, withOffline(), deviceId: attic);

        await confirmRemove(tester);
        // The two retries, 50 ms apart in this suite.
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 300));

        expect(
          find.textContaining(
              'Attic could not be removed. Try again in a moment.',
              findRichText: true),
          findsOneWidget,
        );
        handle.dispose();
      });
    }

    // 7004 fails the same way on every try, so it must not invite one, and
    // neither does a Status the definition does not name (a refusal with no
    // code); a lost connection keeps its own message. All name the node.
    for (final (label, error) in <(String, ServiceError)>[
      (
        '7004',
        const UspCompleteFailureError(
            summary: 'refused', failures: [], code: 7004)
      ),
      (
        'an unknown Status',
        const UspCompleteFailureError(summary: 'Status', failures: [])
      ),
      ('a lost connection', const ConnectivityError()),
    ]) {
      testWidgets('$label keeps its usual message, not the retry sentence',
          (tester) async {
        final handle = tester.ensureSemantics();
        removalFailsLater(error);
        await open(tester, withOffline(), deviceId: attic);

        await confirmRemove(tester);

        expect(
            find.textContaining('Attic: ', findRichText: true), findsOneWidget);
        expect(find.textContaining('Try again in a moment', findRichText: true),
            findsNothing);
        handle.dispose();
      });
    }

    // Whatever is not a ServiceError still ends in a message, as in the node
    // commands' flow, rather than a closed spinner and nothing else.
    testWidgets('a failure that is not a ServiceError still says so',
        (tester) async {
      final handle = tester.ensureSemantics();
      when(() => mockRemoval.removeHost(any())).thenAnswer((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        throw StateError('not a ServiceError');
      });
      await open(tester, withOffline(), deviceId: attic);

      await confirmRemove(tester);

      expect(find.textContaining('Node removed', findRichText: true),
          findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  });

  // #2117: an agent's Factory Reset starts the reset cleanup, and node
  // actions wait while one runs.
  group('UspNodeDetailView - reset cleanup (#2117)', () {
    Finder button(String hook) =>
        find.byWidgetPredicate((w) => w is AppButton && w.identifier == hook);

    testWidgets(
        'Factory Reset starts the cleanup and opens its page, and '
        'leaving that page goes on to the topology', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, chain(), deviceId: near);

      await tapAction(tester, 'node-detail-factory-reset');
      await tapAction(tester, 'admin-confirm-action-confirm');
      // The cleanup's page all the way in.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(
          cleanup.started.single.targets.map((n) => n.deviceId), [far, near]);
      expect(find.text('cleanup-page'), findsOneWidget);
      verifyNever(() => mockService.run(any(), any()));

      GoRouter.of(tester.element(find.text('cleanup-page'))).pop();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('topology-stand-in'), findsOneWidget,
          reason: 'the reset node leaves the detail page empty');
      handle.dispose();
    });

    testWidgets('while a cleanup runs, the node actions are disabled',
        (tester) async {
      cleanupState = const ResetCleanupState(phase: ResetCleanupPhase.waiting);
      await open(tester, chain(), deviceId: near);

      for (final hook in ['node-detail-reboot', 'node-detail-factory-reset']) {
        expect(tester.widget<AppButton>(button(hook)).onTap, isNull,
            reason: hook);
      }
    });

    testWidgets('with no cleanup, they are enabled', (tester) async {
      await open(tester, chain(), deviceId: near);

      expect(tester.widget<AppButton>(button('node-detail-reboot')).onTap,
          isNotNull);
    });
  });
}
