import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_scene.dart';
import 'package:privacy_gui/page/topology/models/node_reset_cleanup_state.dart';
import 'package:privacy_gui/page/topology/providers/node_reset_cleanup_notifier.dart';
import 'package:privacy_gui/page/topology/helpers/node_identifier.dart';
import 'package:privacy_gui/page/topology/views/node_reset_cleanup_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/provider_overrides/mock_common.dart';

/// A cleanup held at a given state, which a test moves on by hand.
class _FixedCleanup extends NodeResetCleanupNotifier {
  _FixedCleanup(this._initial);

  final ResetCleanupState _initial;
  int dismissed = 0;

  @override
  ResetCleanupState build() => _initial;

  @override
  void dismiss() {
    dismissed++;
    if (state.phase == ResetCleanupPhase.done) {
      state = const ResetCleanupState();
    }
  }
}

/// The page of the cleanup after a node Factory Reset (#2117).
void main() {
  const garage = 'AA:BB:CC:DD:EE:0B';
  const hallway = 'AA:BB:CC:DD:EE:0A';
  const shed = 'AA:BB:CC:DD:EE:0C';
  final now = DateTime.utc(2026, 12, 23, 9, 0, 0);

  ResetCleanupNode row(
    String id,
    String name,
    ResetCleanupNodeStatus status, {
    ResetCleanupWiring wiring = ResetCleanupWiring.wireless,
    ResetCleanupSkip? skip,
    DateTime? resetAt,
  }) =>
      ResetCleanupNode(
        deviceId: id,
        name: name,
        wiring: wiring,
        status: status,
        skip: skip,
        resetAt: resetAt,
      );

  final shedCannot = row(shed, 'Shed', ResetCleanupNodeStatus.notReset,
      skip: ResetCleanupSkip.cannotRun);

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

  /// The page pushed over a stand-in for the topology, so leaving shows it.
  Future<_FixedCleanup> open(
      WidgetTester tester, ResetCleanupState state) async {
    tester.view.physicalSize = const Size(1280, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final cleanup = _FixedCleanup(state);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        LinksysRoute(
          path: '/',
          name: RouteNamed.uspTopology,
          builder: (context, state) => const Text('topology-stand-in'),
          routes: [
            LinksysRoute(
              path: 'cleanup',
              name: RouteNamed.nodeResetCleanup,
              builder: (context, state) => const NodeResetCleanupView(),
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...commonOverrides(),
        nodeResetCleanupProvider.overrideWith(() => cleanup),
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeJsonConfig.defaultConfig().createLightTheme(),
        routerConfig: router,
      ),
    ));
    router.pushNamed(RouteNamed.nodeResetCleanup);
    // The scene loops for ever, so pumpAndSettle never settles.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return cleanup;
  }

  Finder button(String hook) =>
      find.byWidgetPredicate((w) => w is AppButton && w.identifier == hook);

  MeshSceneBeat beat(WidgetTester tester) =>
      tester.widget<MeshScene>(find.byType(MeshScene)).beat;

  testWidgets('resetting: which node is being reset, and each node\'s row',
      (tester) async {
    await open(
      tester,
      ResetCleanupState(phase: ResetCleanupPhase.resetting, nodes: [
        row(garage, 'Garage', ResetCleanupNodeStatus.resetting),
        row(hallway, 'Hallway', ResetCleanupNodeStatus.pending),
        shedCannot,
      ]),
    );

    expect(find.text('Resetting the nodes…'), findsOneWidget);
    expect(find.text('Node 1 of 2'), findsOneWidget,
        reason: 'the node that cannot take the command is not counted');
    expect(beat(tester), MeshSceneBeat.resetting);
    expect(find.text('Resetting…'), findsOneWidget);
    expect(find.text('Waiting to reset'), findsOneWidget);
    expect(find.textContaining('it does not support this command'),
        findsOneWidget);
    expect(button('node-reset-cleanup-done'), findsNothing,
        reason: 'nothing to finish while it runs');
    expect(find.bySemanticsIdentifier(nodeResetCleanupRowIdentifier(garage)),
        findsOneWidget);
  });

  testWidgets('one node reads as one, with no "1 of 1"', (tester) async {
    await open(
      tester,
      ResetCleanupState(phase: ResetCleanupPhase.resetting, nodes: [
        row(garage, 'Garage', ResetCleanupNodeStatus.resetting),
        shedCannot,
      ]),
    );

    expect(find.text('Resetting the node…'), findsOneWidget);
    expect(find.textContaining('of 1'), findsNothing);
  });

  testWidgets('waiting: a wired node is asked to unplug, counting down',
      (tester) async {
    await withClock(Clock.fixed(now), () async {
      await open(
        tester,
        ResetCleanupState(phase: ResetCleanupPhase.waiting, nodes: [
          row(garage, 'Garage', ResetCleanupNodeStatus.leaving,
              wiring: ResetCleanupWiring.wired,
              resetAt: now.subtract(const Duration(seconds: 18))),
          row(hallway, 'Hallway', ResetCleanupNodeStatus.leaving,
              wiring: ResetCleanupWiring.unknown,
              resetAt: now.subtract(const Duration(seconds: 5))),
        ]),
      );

      expect(
          find.text('Removing the nodes from your network…'), findsOneWidget);
      expect(beat(tester), MeshSceneBeat.leaving);
      expect(find.text('Unplug the cable that connects Garage to your network'),
          findsOneWidget);
      expect(find.text('42 s'), findsOneWidget);
      expect(
          find.text(
              'If Hallway is connected to your network by cable, unplug that cable'),
          findsOneWidget);
    });
  });

  testWidgets('once the minute is over with the cable in, it may rejoin',
      (tester) async {
    await withClock(Clock.fixed(now), () async {
      await open(
        tester,
        ResetCleanupState(phase: ResetCleanupPhase.waiting, nodes: [
          row(garage, 'Garage', ResetCleanupNodeStatus.leaving,
              wiring: ResetCleanupWiring.wired,
              resetAt: now.subtract(const Duration(seconds: 61))),
        ]),
      );

      expect(find.text('Unplug the cable that connects Garage to your network'),
          findsNothing);
      expect(
          find.text(
              'Garage is still connected and may join your network again'),
          findsOneWidget);
    });
  });

  testWidgets('done, all removed: Done dismisses it and returns',
      (tester) async {
    final cleanup = await open(
      tester,
      const ResetCleanupState(phase: ResetCleanupPhase.done, nodes: [
        ResetCleanupNode(
            deviceId: garage,
            name: 'Garage',
            wiring: ResetCleanupWiring.wireless,
            status: ResetCleanupNodeStatus.removed),
      ]),
    );

    expect(find.text('Node removed'), findsOneWidget,
        reason: 'one node reads as one');
    expect(beat(tester), MeshSceneBeat.removed);
    expect(find.text('Removed'), findsOneWidget);

    await tester.tap(button('node-reset-cleanup-done'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(cleanup.dismissed, greaterThanOrEqualTo(1));
    expect(find.text('topology-stand-in'), findsOneWidget);
  });

  testWidgets('done, not all removed: each node says how it ended',
      (tester) async {
    await open(
      tester,
      ResetCleanupState(
        phase: ResetCleanupPhase.done,
        mayMissNodes: true,
        nodes: [
          row(garage, 'Garage', ResetCleanupNodeStatus.removed),
          row(hallway, 'Hallway', ResetCleanupNodeStatus.stillInMesh),
          row('AA:BB:CC:DD:EE:0D', 'Office', ResetCleanupNodeStatus.notRemoved),
          row('AA:BB:CC:DD:EE:0E', 'Attic',
              ResetCleanupNodeStatus.notConfirmed),
          row('AA:BB:CC:DD:EE:0F', 'Porch', ResetCleanupNodeStatus.notReset,
              skip: ResetCleanupSkip.alreadyGone),
          shedCannot,
        ],
      ),
    );

    expect(find.text('Not every node was removed'), findsOneWidget);
    expect(beat(tester), MeshSceneBeat.notAllRemoved);
    expect(find.text('Reset, but still in your network'), findsOneWidget);
    expect(find.textContaining('You can remove it from the topology later'),
        findsOneWidget);
    expect(find.textContaining('was not confirmed'), findsOneWidget);
    expect(find.text('Not reset: it had already left your network'),
        findsOneWidget);
    expect(
        find.textContaining('did not report how it connects'), findsOneWidget);
  });

  testWidgets('leaving a running cleanup\'s page leaves it running',
      (tester) async {
    final cleanup = await open(
      tester,
      ResetCleanupState(phase: ResetCleanupPhase.waiting, nodes: [
        row(garage, 'Garage', ResetCleanupNodeStatus.leaving),
      ]),
    );

    GoRouter.of(tester.element(find.byType(NodeResetCleanupView))).pop();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('topology-stand-in'), findsOneWidget);
    // dismiss is asked, and declines a running cleanup.
    expect(cleanup.state.phase, ResetCleanupPhase.waiting);
  });

  testWidgets('leaving a result\'s page dismisses it', (tester) async {
    final cleanup = await open(
      tester,
      ResetCleanupState(phase: ResetCleanupPhase.done, nodes: [
        row(garage, 'Garage', ResetCleanupNodeStatus.removed),
      ]),
    );

    GoRouter.of(tester.element(find.byType(NodeResetCleanupView))).pop();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(cleanup.state.phase, ResetCleanupPhase.idle);
  });

  testWidgets('opened with no cleanup, it claims nothing and offers Done',
      (tester) async {
    await open(tester, const ResetCleanupState());

    expect(find.byType(MeshScene), findsNothing);
    expect(find.text('Nodes removed'), findsNothing);
    await tester.tap(button('node-reset-cleanup-done'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('topology-stand-in'), findsOneWidget);
  });
}
