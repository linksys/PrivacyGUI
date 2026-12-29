import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/components/session/session_exit_actions.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/_shared/components/node_restart_dialog.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_restart_state.dart';
import 'package:privacy_gui/page/_shared/providers/node_restart_notifier.dart';
import 'package:privacy_gui/page/_shared/services/usp_mesh_contact_service.dart';
import 'package:privacy_gui/page/admin/models/network_action_models.dart';
import 'package:privacy_gui/page/admin/providers/usp_admin_notifier.dart';
import 'package:privacy_gui/page/admin/providers/usp_admin_state.dart';
import 'package:privacy_gui/page/admin/views/router_restart_actions.dart';
import 'package:privacy_gui/page/admin/views/usp_admin_view.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/provider_overrides/mock_admin.dart';
import '../../../mocks/provider_overrides/mock_common.dart';
import '../../../mocks/provider_overrides/mock_topology.dart';
import '../../../mocks/test_data/devices_test_data.dart';

class MockUspMeshContactService extends Mock implements UspMeshContactService {}

/// The router's own Reboot / Factory Reset: the confirmation, from the
/// Administration page (#876), and the wait that follows (#1777).
///
/// Both act on the whole network, so the copy says so when the router has
/// nodes, keeps the single-router copy when it has none, and says so too when
/// the devices are not read yet: an unknown mesh is not treated as no mesh on a
/// destructive action.
///
/// The wait depends on how the router took the command. `Device.Reboot()` goes
/// down soon after its reply, so the countdown starts there. A whole-network
/// command replies at once and the controller goes last, so the probe is held
/// until the network status says when.
void main() {
  setUpAll(() {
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

  Future<void> openAdmin(WidgetTester tester, Override devices) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...commonOverrides(),
        ...adminPageOverrides(),
        devices,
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
              name: 'admin_host',
              builder: (context, state) => const UspAdminView(),
            ),
          ],
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// The devices as the dashboard leaves them: read once, kept for the
  /// session (an L1 provider). The Administration page itself does not read
  /// them.
  Future<void> readDevices(WidgetTester tester) async {
    final container =
        ProviderScope.containerOf(tester.element(find.byType(UspAdminView)));
    await container.read(devicesDataProvider.future);
    await tester.pump();
  }

  Future<void> tapButton(WidgetTester tester, String identifier) async {
    await tester.tap(find.byWidgetPredicate(
        (w) => w is AppButton && w.identifier == identifier));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Override devicesOf(MeshNetwork network) => devicesDataProvider.overrideWith(
      () => FixedDevicesDataNotifierForTopology(
          DevicesData(meshNetwork: network)));

  final singleRouter = MeshNetwork(master: DevicesTestData.createMaster());
  final withNode = MeshNetwork(
    master: DevicesTestData.createMaster(),
    slaves: [
      DevicesTestData.createWifiSlave(
          dataElementsId: DevicesTestData.slaveMac1),
    ],
  );
  // #1443: an offline extender is listed but is not in the mesh.
  final withOfflineNodeOnly = MeshNetwork(
    master: DevicesTestData.createMaster(),
    slaves: [DevicesTestData.createOfflineSlave()],
  );

  group('Administration - the router\'s confirmation (#876)', () {
    testWidgets('a single router keeps the single-router copy', (tester) async {
      await openAdmin(tester, devicesOf(singleRouter));
      await readDevices(tester);

      await tapButton(tester, 'admin-reboot');

      expect(find.text('Reboot Router'), findsOneWidget);
      expect(find.textContaining('The router will restart.'), findsOneWidget);
    });

    testWidgets('a router with nodes says the whole mesh goes', (tester) async {
      await openAdmin(tester, devicesOf(withNode));
      await readDevices(tester);

      await tapButton(tester, 'admin-factory-reset');

      expect(find.text('Reset Parent and all its child/s to Factory Default'),
          findsOneWidget);
    });

    testWidgets('a router whose only node is offline keeps the single copy',
        (tester) async {
      await openAdmin(tester, devicesOf(withOfflineNodeOnly));
      await readDevices(tester);

      await tapButton(tester, 'admin-factory-reset');

      expect(find.text('Reset Parent and all its child/s to Factory Default'),
          findsNothing);
      expect(find.text('Reset to Factory Default'), findsOneWidget);
    });

    // The Administration page needs no devices to offer its buttons, so they
    // can be pressed before the devices are read.
    testWidgets('devices not read yet: the whole mesh copy, not the single one',
        (tester) async {
      await openAdmin(
          tester, devicesDataProvider.overrideWith(_LoadingDevicesData.new));

      await tapButton(tester, 'admin-reboot');

      expect(find.text('Reboot Parent and all its child/s'), findsOneWidget);
      expect(find.text('Reboot Router'), findsNothing);
    });
  });

  group('the wait for the router (#1777)', () {
    /// One button per flow, without the Administration page around them: the
    /// page overrides the admin notifier itself, and these tests script it.
    Future<void> openHost(
      WidgetTester tester, {
      required _ScriptedAdminNotifier admin,
      required _ScriptedConnection connection,
      Override? devices,
      List<Override> extra = const [],
    }) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          ...commonOverrides(),
          devices ?? devicesOf(singleRouter),
          uspAdminProvider.overrideWith(() => admin),
          appConnectionStateProvider.overrideWith(() => connection),
          ...extra,
        ],
        // A router, because the confirmation closes itself with `context.pop`.
        child: MaterialApp.router(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: ThemeJsonConfig.defaultConfig().createLightTheme(),
          routerConfig: GoRouter(
            initialLocation: '/',
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => Scaffold(
                  body: Consumer(
                    builder: (context, ref, _) => Column(children: [
                      AppButton.primary(
                        label: 'Reboot',
                        identifier: 'host-reboot',
                        onTap: () => confirmAndRebootRouter(context, ref),
                      ),
                      AppButton.primary(
                        label: 'Factory Reset',
                        identifier: 'host-factory-reset',
                        onTap: () => confirmAndFactoryResetRouter(context, ref),
                      ),
                    ]),
                  ),
                ),
              ),
            ],
          ),
        ),
      ));
      await tester.pump();
    }

    /// Presses [identifier], confirms, and lets the flow run for [seconds] —
    /// past the scripted wait, and short of a snack bar's 4 s on screen.
    Future<void> runFlow(WidgetTester tester, String identifier,
        {int seconds = 3}) async {
      await tapButton(tester, identifier);
      await tapButton(tester, 'admin-confirm-action-confirm');
      for (var i = 0; i < seconds; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
    }

    testWidgets(
        'Device.Reboot(): the countdown starts at the reply, with no network '
        'status read', (tester) async {
      final admin = _ScriptedAdminNotifier(RouterRestartStart.router);
      final connection = _ScriptedConnection(waits: false);
      await openHost(tester, admin: admin, connection: connection);

      await runFlow(tester, 'host-reboot');

      expect(admin.calls, ['reboot']);
      expect(
          connection.entered.single.trigger, RecoveryTrigger.operationalReboot);
      expect(connection.entered.single.cooldown, const Duration(seconds: 60));
      expect(connection.calls, isEmpty);
    });

    // #2007: the service answers `router` for a Device.FactoryReset() the
    // router took and for one it did not answer, so both reach this screen.
    // The health-only probe ends the session once the router is back
    // (app_connection_state_provider_test.dart, the operationalFactoryReset
    // arm of ProbeResult.recovered).
    testWidgets(
        'Device.FactoryReset(): the reset screen at once, with a health-only '
        'probe and no error', (tester) async {
      final admin = _ScriptedAdminNotifier(RouterRestartStart.router);
      final connection = _ScriptedConnection();
      await openHost(tester, admin: admin, connection: connection);

      await runFlow(tester, 'host-factory-reset', seconds: 1);

      expect(admin.calls, ['factoryReset']);
      final entered = connection.entered.single;
      expect(entered.trigger, RecoveryTrigger.operationalFactoryReset);
      expect(entered.cooldown, const Duration(seconds: 90));
      expect(entered.healthOnly, isTrue);
      expect(connection.current, AppConnectionState.waitingForRecovery);
      expect(find.text('Factory reset in progress'), findsOneWidget);
      expect(find.text('The operation timed out. Please try again.'),
          findsNothing);
    });

    testWidgets(
        'RebootAll: the probe is held until the controller goes, then counts '
        'down from there', (tester) async {
      final admin = _ScriptedAdminNotifier(RouterRestartStart.network,
          outcome: NetworkActionOutcome.controllerGoingDown);
      final connection = _ScriptedConnection();
      await openHost(tester, admin: admin, connection: connection);

      await runFlow(tester, 'host-reboot');

      expect(admin.calls, ['reboot', 'awaitNetworkAction']);
      expect(connection.entered.single.cooldown,
          UspAdminNotifier.networkActionLimit + const Duration(seconds: 60),
          reason: 'entered at the reply, with the cooldown as a ceiling');
      expect(connection.calls, ['restartCooldown 60s']);
      expect(find.text('Router reboot complete'), findsOneWidget);
    });

    testWidgets(
        'RebootAll: a status that cannot be read counts down from there too',
        (tester) async {
      final admin = _ScriptedAdminNotifier(RouterRestartStart.network,
          outcome: NetworkActionOutcome.unreachable);
      final connection = _ScriptedConnection();
      await openHost(tester, admin: admin, connection: connection);

      await runFlow(tester, 'host-reboot');

      expect(connection.calls, ['restartCooldown 60s']);
    });

    // The controller is still up, so the wait ends as a recovered one, not
    // through the probe: a factory reset's probe reads a router that answers
    // as one that was reset, and ends the session (pinned in
    // app_connection_state_provider_test.dart, `leaveWaiting`).
    for (final (identifier, label) in [
      ('host-reboot', 'RebootAll'),
      ('host-factory-reset', 'FactoryResetAll'),
    ]) {
      testWidgets(
          '$label: Failed leaves recovery with the session, and says the '
          'router refused', (tester) async {
        final admin = _ScriptedAdminNotifier(RouterRestartStart.network,
            outcome: NetworkActionOutcome.failed);
        final connection = _ScriptedConnection();
        await openHost(tester, admin: admin, connection: connection);

        await runFlow(tester, identifier);

        expect(connection.calls, ['leaveWaiting']);
        expect(find.textContaining('The router refused this command'),
            findsOneWidget);
        expect(find.text('Router reboot complete'), findsNothing);
      });
    }

    testWidgets(
        'RebootAll: not settled by the limit leaves recovery and claims '
        'nothing', (tester) async {
      final admin = _ScriptedAdminNotifier(RouterRestartStart.network,
          outcome: NetworkActionOutcome.timedOut);
      final connection = _ScriptedConnection();
      await openHost(tester, admin: admin, connection: connection);

      await runFlow(tester, 'host-reboot');

      expect(connection.calls, ['leaveWaiting']);
      expect(find.text('Router reboot complete'), findsNothing);
      expect(
          find.textContaining('The router refused this command'), findsNothing);
    });

    // Not settled is not "will not go down". Back in an ordinary session, a
    // reset that lands later would leave the natural recovery retrying a
    // credential the reset wiped, for good; the ceiling's health-only probe
    // ends the wait instead.
    testWidgets(
        'FactoryResetAll: not settled by the limit stays waiting for the '
        'ceiling', (tester) async {
      final admin = _ScriptedAdminNotifier(RouterRestartStart.network,
          outcome: NetworkActionOutcome.timedOut);
      final connection = _ScriptedConnection();
      await openHost(tester, admin: admin, connection: connection);

      await runFlow(tester, 'host-factory-reset');

      expect(connection.calls, isEmpty);
      expect(connection.current, AppConnectionState.waitingForRecovery);
    });

    testWidgets(
        'FactoryResetAll: the same hold, with the reset\'s cooldown and a '
        'health-only probe', (tester) async {
      final admin = _ScriptedAdminNotifier(RouterRestartStart.network,
          outcome: NetworkActionOutcome.controllerGoingDown);
      final connection = _ScriptedConnection();
      await openHost(tester, admin: admin, connection: connection);

      await runFlow(tester, 'host-factory-reset');

      expect(admin.calls, ['factoryReset', 'awaitNetworkAction']);
      final entered = connection.entered.single;
      expect(entered.trigger, RecoveryTrigger.operationalFactoryReset);
      expect(entered.cooldown,
          UspAdminNotifier.networkActionLimit + const Duration(seconds: 90));
      expect(entered.healthOnly, isTrue);
      expect(connection.calls, ['restartCooldown 90s']);
    });

    testWidgets(
        'a whole-network action already running says so, and waits for '
        'nothing', (tester) async {
      final admin = _ScriptedAdminNotifier(RouterRestartStart.alreadyRunning);
      final connection = _ScriptedConnection();
      await openHost(tester, admin: admin, connection: connection);

      await runFlow(tester, 'host-reboot');

      expect(admin.calls, ['reboot']);
      expect(connection.entered, isEmpty);
      expect(
          find.text('Your network is already restarting or resetting. '
              'Wait for it to finish.'),
          findsOneWidget);
    });

    // #2021: a reboot is followed node by node once DataElements has listed
    // the nodes and their last contacts could be read before the command.
    group('following the nodes (#2021)', () {
      const router = DevicesTestData.masterMac;
      const node = DevicesTestData.slaveMac1;
      final before = DateTime.utc(2026, 12, 24, 7, 0, 55);
      final back = before.add(const Duration(minutes: 3));

      final listedMesh = MeshNetwork(
        master: DevicesTestData.createMaster(dataElementsId: router),
        slaves: [
          DevicesTestData.createWifiSlave(
              dataElementsId: node, friendlyName: 'Hallway'),
        ],
        nodesKnown: true,
      );

      late MockUspMeshContactService contacts;
      late Map<String, DateTime?> listed;

      setUp(() {
        contacts = MockUspMeshContactService();
        listed = {router: before, node: before};
        when(() => contacts.lastContacts()).thenAnswer(
            (_) async => (controllerId: router, lastContacts: {...listed}));
      });

      List<Override> follow() => [
            uspMeshContactServiceProvider.overrideWithValue(contacts),
            nodeRestartTimingsProvider.overrideWithValue(
              const NodeRestartTimings(
                pollInterval: Duration(seconds: 1),
                limit: Duration(seconds: 20),
              ),
            ),
          ];

      /// The dialog's exit, and the frame after it that removes its route.
      Future<void> closeOut(WidgetTester tester) async {
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(seconds: 1));
      }

      Finder closeButton() => find.byWidgetPredicate(
          (w) => w is AppButton && w.identifier == 'node-restart-close');

      NodeRestartState trackerOf(WidgetTester tester) =>
          ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
              .read(nodeRestartProvider);

      testWidgets(
          'RebootAll: every node listed restarting, the way out of the '
          'session while the router is away, and the dialog closes once every '
          'node is back', (tester) async {
        final admin = _ScriptedAdminNotifier(RouterRestartStart.network,
            outcome: NetworkActionOutcome.controllerGoingDown,
            networkActionDelay: const Duration(seconds: 5));
        final connection = _ScriptedConnection();
        await openHost(tester,
            admin: admin,
            connection: connection,
            devices: devicesOf(listedMesh),
            extra: follow());

        await runFlow(tester, 'host-reboot', seconds: 2);

        expect(find.text('Router is rebooting'), findsOneWidget);
        expect(find.byType(NodeRestartRow), findsNWidgets(2));
        expect(find.text('Hallway'), findsOneWidget);
        expect(find.text('Restarting'), findsNWidgets(2));
        expect(find.byType(ReturnToLoginAction), findsOneWidget);
        expect(closeButton(), findsNothing);
        verify(() => contacts.lastContacts()).called(1);

        // The controller is back: the scripted recovery ends at the cooldown.
        await tester.pump(const Duration(seconds: 4));
        listed[router] = back;
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Back'), findsOneWidget);
        expect(closeButton(), findsOneWidget);
        expect(find.byType(ReturnToLoginAction), findsNothing);
        expect(find.text('Router reboot complete'), findsNothing,
            reason: 'the node is not back yet');

        listed[node] = back;
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(NodeRestartDialog), findsNothing);
        expect(find.text('Router reboot complete'), findsOneWidget);
        expect(trackerOf(tester).phase, NodeRestartPhase.idle);
      });

      testWidgets(
          'RebootAll: a node not back by the limit stays named until Close, '
          'and nothing claims the reboot complete', (tester) async {
        final admin = _ScriptedAdminNotifier(RouterRestartStart.network);
        final connection = _ScriptedConnection();
        await openHost(tester,
            admin: admin,
            connection: connection,
            devices: devicesOf(listedMesh),
            extra: follow());

        await runFlow(tester, 'host-reboot');
        listed[router] = back;
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(seconds: 1));
        }

        expect(find.text('Not back yet'), findsOneWidget);
        expect(find.byType(AppLoader), findsNothing);
        expect(find.textContaining('Not every node came back in time'),
            findsOneWidget);

        await tester.tap(closeButton());
        await closeOut(tester);
        expect(find.byType(NodeRestartDialog), findsNothing);
        expect(find.text('Router reboot complete'), findsNothing);
      });

      testWidgets(
          'RebootAll: Failed took nothing down, so the dialog goes and the '
          'router\'s refusal is said', (tester) async {
        final admin = _ScriptedAdminNotifier(RouterRestartStart.network,
            outcome: NetworkActionOutcome.failed);
        final connection = _ScriptedConnection();
        await openHost(tester,
            admin: admin,
            connection: connection,
            devices: devicesOf(listedMesh),
            extra: follow());

        await runFlow(tester, 'host-reboot');

        expect(connection.calls, ['leaveWaiting']);
        expect(find.byType(NodeRestartDialog), findsNothing);
        expect(find.textContaining('The router refused this command'),
            findsOneWidget);
        expect(trackerOf(tester).phase, NodeRestartPhase.idle);
      });

      testWidgets(
          'Device.Reboot(): recovery entered at the reply with the usual '
          'countdown, and the nodes followed', (tester) async {
        final admin = _ScriptedAdminNotifier(RouterRestartStart.router);
        final connection = _ScriptedConnection();
        await openHost(tester,
            admin: admin,
            connection: connection,
            devices: devicesOf(listedMesh),
            extra: follow());

        await runFlow(tester, 'host-reboot');

        expect(connection.entered.single.trigger,
            RecoveryTrigger.operationalReboot);
        expect(connection.entered.single.cooldown, const Duration(seconds: 60));
        expect(find.byType(NodeRestartDialog), findsOneWidget);
        expect(trackerOf(tester).phase, NodeRestartPhase.running);
        // Still waiting for the router: the way out, not Close.
        expect(closeButton(), findsNothing);
        expect(find.byType(ReturnToLoginAction), findsOneWidget);

        // Ends the follow-up, as a logout would, so no read is left pending.
        ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
            .read(nodeRestartProvider.notifier)
            .dismiss();
        await closeOut(tester);
        expect(find.byType(NodeRestartDialog), findsNothing);
      });

      testWidgets(
          'a last contact that cannot be read keeps the recovery dialog of '
          'before', (tester) async {
        when(() => contacts.lastContacts())
            .thenThrow(const ConnectivityError(detail: 'down'));
        final admin = _ScriptedAdminNotifier(RouterRestartStart.network);
        final connection = _ScriptedConnection();
        await openHost(tester,
            admin: admin,
            connection: connection,
            devices: devicesOf(listedMesh),
            extra: follow());

        await runFlow(tester, 'host-reboot');

        expect(admin.calls, ['reboot', 'awaitNetworkAction']);
        expect(find.byType(NodeRestartDialog), findsNothing);
        expect(find.text('Router reboot complete'), findsOneWidget);
      });

      testWidgets('devices with no nodes listed yet are not followed',
          (tester) async {
        final admin = _ScriptedAdminNotifier(RouterRestartStart.network);
        final connection = _ScriptedConnection();
        await openHost(tester,
            admin: admin, connection: connection, extra: follow());

        await runFlow(tester, 'host-reboot');

        verifyNever(() => contacts.lastContacts());
        expect(find.byType(NodeRestartDialog), findsNothing);
      });

      // The nodes never went down, so their last contacts move on as usual:
      // following on would read every one of them back.
      for (final outcome in [
        NetworkActionOutcome.timedOut,
        NetworkActionOutcome.abandoned,
      ]) {
        testWidgets(
            'RebootAll: ${outcome.name} saw nothing go down, so nothing is '
            'followed and no row reads back', (tester) async {
          final admin = _ScriptedAdminNotifier(RouterRestartStart.network,
              outcome: outcome);
          final connection = _ScriptedConnection();
          await openHost(tester,
              admin: admin,
              connection: connection,
              devices: devicesOf(listedMesh),
              extra: follow());
          listed[router] = back;
          listed[node] = back;

          await runFlow(tester, 'host-reboot');
          await closeOut(tester);

          expect(find.byType(NodeRestartDialog), findsNothing);
          expect(find.text('Back'), findsNothing);
          expect(find.text('Router reboot complete'), findsNothing);
          expect(trackerOf(tester).phase, NodeRestartPhase.idle);
        });
      }

      // `showRecoveryDialog` answers a mode whose path does not go down with
      // the success message and nothing else; nothing then sees the router go.
      testWidgets(
          'Device.Reboot(): a mode that needs no wait is not followed, as the '
          'recovery dialog does not wait either', (tester) async {
        final admin = _ScriptedAdminNotifier(RouterRestartStart.router);
        final connection = _ScriptedConnection(waits: false);
        await openHost(tester,
            admin: admin,
            connection: connection,
            devices: devicesOf(listedMesh),
            extra: follow());

        await runFlow(tester, 'host-reboot');

        expect(find.byType(NodeRestartDialog), findsNothing);
        expect(find.text('Router reboot complete'), findsOneWidget);
        expect(trackerOf(tester).phase, NodeRestartPhase.idle);
      });

      testWidgets('a reboot that could not be sent ends the follow-up',
          (tester) async {
        final admin = _ScriptedAdminNotifier(RouterRestartStart.network,
            rebootError: const ConnectivityError(detail: 'down'));
        final connection = _ScriptedConnection();
        await openHost(tester,
            admin: admin,
            connection: connection,
            devices: devicesOf(listedMesh),
            extra: follow());

        await runFlow(tester, 'host-reboot');

        verify(() => contacts.lastContacts()).called(1);
        expect(find.byType(NodeRestartDialog), findsNothing);
        expect(trackerOf(tester).phase, NodeRestartPhase.idle);
      });

      testWidgets('a whole-network action already running ends the follow-up',
          (tester) async {
        final admin = _ScriptedAdminNotifier(RouterRestartStart.alreadyRunning);
        final connection = _ScriptedConnection();
        await openHost(tester,
            admin: admin,
            connection: connection,
            devices: devicesOf(listedMesh),
            extra: follow());

        await runFlow(tester, 'host-reboot');

        expect(find.byType(NodeRestartDialog), findsNothing);
        expect(trackerOf(tester).phase, NodeRestartPhase.idle);
      });

      testWidgets('a factory reset is not followed', (tester) async {
        final admin = _ScriptedAdminNotifier(RouterRestartStart.network);
        final connection = _ScriptedConnection();
        await openHost(tester,
            admin: admin,
            connection: connection,
            devices: devicesOf(listedMesh),
            extra: follow());

        await runFlow(tester, 'host-factory-reset');

        verifyNever(() => contacts.lastContacts());
        expect(find.byType(NodeRestartDialog), findsNothing);
      });
    });
  });
}

/// A devices read that never returns.
class _LoadingDevicesData extends DevicesDataNotifier {
  @override
  Future<DevicesData> build() => Completer<DevicesData>().future;
}

/// Answers the restart with [start] and the wait with [outcome], and records
/// which of the two the flow asked for. Never finishes loading: the flow reads
/// none of its state.
class _ScriptedAdminNotifier extends UspAdminNotifier {
  _ScriptedAdminNotifier(this.start,
      {this.outcome = NetworkActionOutcome.controllerGoingDown,
      this.networkActionDelay = UspAdminNotifier.networkActionPollInterval,
      this.rebootError});

  final RouterRestartStart start;
  final NetworkActionOutcome outcome;

  /// How long the wait takes to settle: by default one poll interval, as on
  /// a router.
  final Duration networkActionDelay;

  /// What [reboot] fails with, after a beat as a real call would; null for
  /// a reboot the router takes.
  final Object? rebootError;
  final calls = <String>[];

  @override
  Future<UspAdminState> build() => Completer<UspAdminState>().future;

  @override
  Future<RouterRestartStart> reboot() async {
    calls.add('reboot');
    if (rebootError case final error?) {
      // A beat, so the spinner is listening before the failure lands.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      throw error;
    }
    return start;
  }

  @override
  Future<RouterRestartStart> factoryReset() async {
    calls.add('factoryReset');
    return start;
  }

  @override
  Future<NetworkActionOutcome> awaitNetworkAction() async {
    calls.add('awaitNetworkAction');
    await Future<void>.delayed(networkActionDelay);
    return outcome;
  }
}

/// Records what the flow asks of recovery. With [waits] it enters the waiting
/// state, and the first call that ends the hold stands in for the router
/// coming back; without, it declines, so `showRecoveryDialog` shows nothing
/// and nothing has to end it.
class _ScriptedConnection extends AppConnectionStateNotifier {
  _ScriptedConnection({this.waits = true});

  final bool waits;
  final entered = <RecoveryContext>[];
  final calls = <String>[];

  AppConnectionState get current => state;

  @override
  AppConnectionState build() => AppConnectionState.authenticated;

  @override
  bool enterWaiting({required RecoveryContext context}) {
    entered.add(context);
    if (!waits) return false;
    state = AppConnectionState.waitingForRecovery;
    return true;
  }

  @override
  void restartCooldown(Duration cooldown) {
    calls.add('restartCooldown ${cooldown.inSeconds}s');
    state = AppConnectionState.authenticated;
  }

  // Recorded rather than left to the real notifier, so a flow that starts
  // probing where it should not shows up in [calls].
  @override
  void startProbingNow() {
    calls.add('startProbingNow');
    state = AppConnectionState.authenticated;
  }

  @override
  void leaveWaiting() {
    calls.add('leaveWaiting');
    state = AppConnectionState.authenticated;
  }
}
