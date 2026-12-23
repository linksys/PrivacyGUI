import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/rendering.dart'
    show DebugSemanticsDumpOrder, RenderParagraph, SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/components/composed/app_node_list_card.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_ui_models.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_notifier.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';
import 'package:privacy_gui/page/add_nodes/views/add_nodes_view.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/add_nodes/views/components/add_nodes_phase_content.dart';
import 'package:privacy_gui/page/add_nodes/views/components/add_nodes_waiting_layout.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_device_image.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_join_scene.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_spec.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_scan_rings.dart';
import 'package:privacy_gui/page/devices/views/components/usp_signal_strength_indicator.dart';
import 'package:privacy_gui/page/instant_setup/views/pnp_add_nodes_view.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../layout_gate/families/page_surface_family.dart';
import '../../../mocks/provider_overrides/mock_add_nodes.dart';
import '../../../mocks/test_data/scenes/add_nodes_scene_data.dart';

/// Counts the actions the page asks of the flow.
class _RecordingAddNodesNotifier extends FixedAddNodesNotifier {
  int starts = 0;
  int scans = 0;
  int adds = 0;
  int rechecks = 0;
  final toggled = <String>[];

  _RecordingAddNodesNotifier(super.state);

  @override
  Future<void> start() async => starts++;

  @override
  Future<void> scan() async => scans++;

  @override
  Future<void> addSelected() async => adds++;

  @override
  void toggle(String bleMacAddress) => toggled.add(bleMacAddress);

  @override
  Future<void> recheck() async => rechecks++;

  /// Moves the page to [next], as the flow would.
  void show(AddNodesState next) => state = next;
}

/// The onboarding screen's "Node n of N" (#2075), in English.
final _progressLine = RegExp(r'^Node \d+ of \d+$');

void main() {
  late _RecordingAddNodesNotifier notifier;

  /// Pumps the real page in [state], through the host the layout gate uses.
  Future<void> pump(
    WidgetTester tester,
    AddNodesState state, {
    Size size = const Size(480, 1400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    notifier = _RecordingAddNodesNotifier(state);
    await tester.pumpWidget(pageSurfaceHost(
      view: const AddNodesView(),
      locale: const Locale('en'),
      overrides: [addNodesProvider.overrideWith(() => notifier)],
      // Where Done and Cancel lead when there is no page to pop back to.
      extraRoutes: [
        LinksysRoute(
          path: RoutePath.uspTopology,
          name: RouteNamed.uspTopology,
          builder: (context, state) =>
              const Scaffold(body: Text('topology page')),
        ),
      ],
    ));
    // Not pumpAndSettle: the waiting phases spin for ever.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Finder byId(String id) => find.bySemanticsIdentifier(id);

  /// The beat the join scene is playing; fails when there is no scene.
  AddNodesMotion sceneBeat(WidgetTester tester) =>
      tester.widget<AddNodesJoinScene>(find.byType(AddNodesJoinScene)).beat;

  /// How solid the scene's node is: faded until the controller finds it.
  double sceneNodeOpacity(WidgetTester tester) =>
      tester.widget<Opacity>(find.byKey(AddNodesJoinScene.nodeKey)).opacity;

  /// Lets a dialog open or close. Not pumpAndSettle: the light guide's pulsing
  /// dots animate for as long as it is open (#2022).
  Future<void> settleDialog(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> tapButton(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(AppButton, label));
    await tester.pump();
  }

  group('AddNodesView - phases', () {
    testWidgets('ready offers the guidance and Search, which scans',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesReadyState);

      expect(byId('add-nodes'), findsOneWidget);
      expect(byId('add-nodes-phase-ready'), findsOneWidget);
      expect(byId('add-nodes-start'), findsOneWidget);
      // AppStyledText renders spans, which only a RichText search sees. A 2.0
      // node ready to add pulses blue, and one with a cable in turns white
      // (#2022).
      expect(
          find.textContaining(
              'Plug the node into power only, with no Ethernet cable, and '
              'wait for its light to pulse blue.',
              findRichText: true),
          findsOneWidget);
      expect(
          find.textContaining('solid blue', findRichText: true), findsNothing);

      await tapButton(tester, 'Search');
      expect(notifier.scans, 1);
      expect(notifier.starts, 0,
          reason: 'the topology never onboards without a list (#2012)');
      handle.dispose();
    });

    testWidgets('searching sends out scan rings, and Cancel leaves',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesSearchingState);

      expect(byId('add-nodes-phase-searching'), findsOneWidget);
      expect(find.byType(AddNodesScanRings), findsOneWidget);
      expect(find.byType(AppLoader), findsNothing);
      expect(find.text('Searching for nodes…'), findsOneWidget);
      expect(find.textContaining(_progressLine), findsNothing,
          reason: 'no node is being added yet (#2075)');
      expect(find.byType(AppNodeListCard), findsNothing,
          reason: 'nothing found yet, so no list');
      expect(byId('add-nodes-start'), findsNothing);

      await tapButton(tester, 'Cancel');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('topology page'), findsOneWidget,
          reason: 'with nothing to pop back to, the topology is where it goes');
      handle.dispose();
    });

    testWidgets('onboarding lists each node found with its outcome',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesOnboardingState);

      expect(byId('add-nodes-phase-onboarding'), findsOneWidget);
      expect(sceneBeat(tester), AddNodesMotion.handingOver);
      expect(find.byType(AppNodeListCard), findsNWidgets(2));
      expect(find.text('Adding…'), findsOneWidget,
          reason: 'the node being added');
      expect(find.text('Not tried yet'), findsOneWidget,
          reason: 'the node queued behind it');
      expect(find.text('Node 1 of 2'), findsOneWidget,
          reason: 'which node, under the title (#2075)');
      expect(byId('add-nodes-cancel'), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
        'onboarding the second node says so, and the first waits to come '
        'online (#2075)', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesSecondNodeState);

      expect(find.text('Adding nodes…'), findsOneWidget);
      expect(find.text('Node 2 of 3'), findsOneWidget);
      expect(find.text('Waiting to come online…'), findsOneWidget,
          reason: 'the first node, handed over');
      expect(find.text('Adding…'), findsOneWidget,
          reason: 'the second node, the one the router is working on');
      expect(find.text('Not tried yet'), findsOneWidget,
          reason: 'the third node, queued');
      handle.dispose();
    });

    for (final status in [
      OnboardingNodeStatus.onboarded,
      OnboardingNodeStatus.failedWps,
      OnboardingNodeStatus.lostConnection,
    ]) {
      testWidgets(
          '${status.name} reads waiting to come online while the session runs '
          '(#2075)', (tester) async {
        // The router can still correct FailedWPS and LostConnection to a
        // join, so they wait as an onboarded node does.
        await pump(
          tester,
          AddNodesState(
            phase: AddNodesPhase.onboarding,
            nodes: [
              AddNodesNodeUIModel(
                bleMacAddress: 'AA:BB:CC:00:04:01',
                status: status,
                alMacAddress: 'aa:bb:cc:00:04:02',
              ),
              const AddNodesNodeUIModel(
                bleMacAddress: 'AA:BB:CC:00:04:03',
                status: OnboardingNodeStatus.connecting,
              ),
            ],
          ),
        );

        expect(find.text('Waiting to come online…'), findsOneWidget);
        expect(find.text('Adding…'), findsOneWidget,
            reason: 'a node reading Connecting is being added');
      });
    }

    testWidgets('joining lists each node and offers nothing to press',
        (tester) async {
      // The session is over by then: no Stop() to send, and no result yet.
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesJoiningState);

      expect(byId('add-nodes-phase-joining'), findsOneWidget);
      expect(sceneBeat(tester), AddNodesMotion.arriving);
      expect(find.text('Waiting for the node to come online…'), findsOneWidget,
          reason: 'singular: of the two rows only one is still waited for, so '
              'the added row is not counted');
      expect(find.text('Added'), findsOneWidget);
      expect(find.text('Waiting to come online…'), findsOneWidget,
          reason: 'the row reads as the title does (#2077)');
      expect(find.text('Adding…'), findsNothing,
          reason: 'the router adds nothing once the session is over');
      expect(find.textContaining(_progressLine), findsNothing,
          reason: 'the session is over, so no node is being added (#2075)');
      expect(find.byType(AppButton), findsNothing);
      handle.dispose();
    });

    testWidgets('busy says so and offers Check again, not Start',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesBusyState);

      expect(byId('add-nodes-phase-busy'), findsOneWidget);
      expect(find.text('A node is already being added'), findsOneWidget);
      expect(byId('add-nodes-start'), findsNothing);

      await tapButton(tester, 'Check again');
      expect(notifier.rechecks, 1);
      handle.dispose();
    });

    testWidgets(
        'stopping says the router is finishing up, offers Done, and no Cancel '
        '(#2072)', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesStoppingState);

      expect(byId('add-nodes-phase-stopping'), findsOneWidget);
      expect(find.text('Stopping…'), findsOneWidget);
      expect(
          find.text(
              'Your router is finishing up. You can add nodes again in a moment.'),
          findsOneWidget);
      expect(find.byType(AppLoader), findsOneWidget,
          reason: 'a wait, with no scene: nothing is being added');
      expect(byId('add-nodes-done'), findsOneWidget);
      expect(byId('add-nodes-cancel'), findsNothing,
          reason: 'there is nothing left to stop');
      expect(byId('add-nodes-recheck'), findsNothing,
          reason: 'it reads the router again by itself');
      expect(byId('add-nodes-start'), findsNothing);
      handle.dispose();
    });

    testWidgets('unavailable says so and offers Check again', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const AddNodesState(phase: AddNodesPhase.unavailable));

      expect(byId('add-nodes-phase-unavailable'), findsOneWidget);
      expect(
          find.text("Adding nodes isn't available right now"), findsOneWidget);
      expect(byId('add-nodes-recheck'), findsOneWidget);
      expect(byId('add-nodes-start'), findsNothing);
      handle.dispose();
    });

    testWidgets('a failed entry read shows the error and offers Check again',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
          tester,
          const AddNodesState(
              phase: AddNodesPhase.loadFailed, error: NetworkError()));

      expect(byId('add-nodes-phase-loadFailed'), findsOneWidget);
      expect(find.textContaining('Network error'), findsOneWidget);
      expect(byId('add-nodes-recheck'), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
        'no nodes found lists what to check and offers Check again, '
        'which scans again', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesNoNodesFoundState);

      expect(byId('add-nodes-phase-noNodesFound'), findsOneWidget);
      expect(find.text('No nodes found'), findsOneWidget);
      expect(find.text("Let's check a few things"), findsOneWidget);
      expect(find.byType(AppBulletList), findsOneWidget);
      expect(
          find.text("Make sure the nodes you're adding are powered on, with a "
              'pulsing blue light and no Ethernet cable plugged in.'),
          findsOneWidget);
      expect(find.text('Try again'), findsNothing);

      await tapButton(tester, 'Check again');
      expect(notifier.scans, 1);
      handle.dispose();
    });

    testWidgets('joined lists the nodes and says where to put them',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesJoinedState);

      expect(byId('add-nodes-phase-joined'), findsOneWidget);
      expect(find.text('Node added'), findsOneWidget);
      expect(find.text('Added'), findsOneWidget,
          reason: 'in words, not only the check mark');
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.text('Go ahead and move your nodes'), findsOneWidget);
      expect(find.text("Let's try again"), findsNothing);
      expect(byId('add-nodes-done'), findsOneWidget);
      expect(byId('add-nodes-start'), findsNothing);
      handle.dispose();
    });

    testWidgets(
        'partial lists every node found and the checklist, ends with Done '
        'only, and says not where to put them', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesPartialState);

      expect(byId('add-nodes-phase-partial'), findsOneWidget);
      expect(find.text('Some nodes were added'), findsOneWidget);
      expect(find.byType(AppNodeListCard), findsNWidgets(4));
      expect(find.text('Added'), findsOneWidget);
      expect(find.text("Couldn't add"), findsNWidgets(2),
          reason: 'the one out of WPS time and the one never reached over BLE');
      expect(find.text('Not tried yet'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.text("Let's try again"), findsOneWidget);
      expect(find.text("Let's check a few things"), findsNothing,
          reason: "No nodes found's checklist assumes none was found");
      expect(find.text('Go ahead and move your nodes'), findsNothing);
      expect(byId('add-nodes-done'), findsOneWidget);
      expect(byId('add-nodes-start'), findsNothing,
          reason: 'trying again is starting over (#2012)');
      handle.dispose();
    });

    testWidgets('failed lists the nodes found with their outcome',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesFailedWaitingState);

      expect(byId('add-nodes-phase-failed'), findsOneWidget);
      expect(find.text("Couldn't add a node"), findsOneWidget);
      expect(find.text("Couldn't add"), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.text("Let's try again"), findsOneWidget);
      expect(
          find.text('Unplug those nodes, plug them back in, and wait for the '
              'pulsing blue light.'),
          findsOneWidget);
      expect(find.text("Let's check a few things"), findsNothing);
      expect(byId('add-nodes-start'), findsNothing);
      expect(byId('add-nodes-done'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('failed with more than one row reads plural (#2077)',
        (tester) async {
      await pump(
        tester,
        addNodesFailedWaitingState.copyWith(nodes: const [
          AddNodesNodeUIModel(
            bleMacAddress: 'AA:BB:CC:00:00:03',
            status: OnboardingNodeStatus.failedWps,
          ),
          AddNodesNodeUIModel(
            bleMacAddress: 'AA:BB:CC:00:00:05',
            status: OnboardingNodeStatus.failedConnect,
          ),
        ]),
      );

      expect(find.text("Couldn't add the nodes"), findsOneWidget);
      expect(find.text("Couldn't add a node"), findsNothing);
    });

    testWidgets(
        'waiting to come online reads plural for more than one row waited '
        'for (#2077)', (tester) async {
      await pump(
        tester,
        addNodesWaitingOnlineState,
      );

      // Three rows, one of them added: two are waited for.
      expect(find.text('Added'), findsOneWidget);
      expect(find.text('Waiting to come online…'), findsNWidgets(2));
      expect(
          find.text('Waiting for the nodes to come online…'), findsOneWidget);
      expect(find.text('Waiting for the node to come online…'), findsNothing);
    });

    testWidgets(
        'failed with no node found checks the lights and range, '
        'not the nodes to move', (tester) async {
      // The limit ran out while scanning: nothing was found to move closer.
      final handle = tester.ensureSemantics();
      await pump(tester, const AddNodesState(phase: AddNodesPhase.failed));

      expect(find.text("Couldn't add a node"), findsOneWidget);
      expect(find.byType(AppNodeListCard), findsNothing);
      expect(find.text("Let's check a few things"), findsOneWidget);
      expect(byId('add-nodes-light-guide'), findsOneWidget,
          reason:
              'the checklist asks about the light, so it links to the guide '
              '(#2022)');
      expect(find.text("Let's try again"), findsNothing);
      expect(byId('add-nodes-start'), findsNothing);
      handle.dispose();
    });

    testWidgets('a failed request shows its error, not the checklist',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
          tester,
          const AddNodesState(
              phase: AddNodesPhase.failed, error: TimeoutError()));

      expect(find.textContaining('timed out'), findsOneWidget);
      expect(find.text("Let's try again"), findsNothing);
      handle.dispose();
    });

    testWidgets('cancelled ends with Done only', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const AddNodesState(phase: AddNodesPhase.cancelled));

      expect(byId('add-nodes-phase-cancelled'), findsOneWidget);
      expect(byId('add-nodes-start'), findsNothing);
      expect(byId('add-nodes-done'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a checked node the router no longer found says so',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
          tester,
          const AddNodesState(
              phase: AddNodesPhase.failed,
              sessionResult: OnboardingSessionResult.targetNotFound));

      expect(
          find.textContaining("A node you chose wasn't found"), findsOneWidget);
      handle.dispose();
    });
  });

  // The page scrolls itself rather than through AppPageView, whose wrapper
  // sizes the content to the window's height: the page always scrolled by the
  // top bar and the header, and each phase sat low by half of that.
  group('AddNodesView - layout', () {
    ScrollableState pageScroll(WidgetTester tester, String phaseId) =>
        tester.state<ScrollableState>(find
            .ancestor(of: byId(phaseId), matching: find.byType(Scrollable))
            .first);

    testWidgets('a phase that fits does not scroll, and is centred',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesPickingState, size: const Size(1280, 900));

      final scroll = pageScroll(tester, 'add-nodes-phase-picking');
      expect(scroll.position.maxScrollExtent, 0,
          reason: 'nothing below the fold to scroll to');

      final viewport = tester.getRect(find.byWidget(scroll.widget));
      final top = tester.getTopLeft(find.text('Choose the nodes to add')).dy;
      final bottom = tester.getBottomLeft(byId('add-nodes-add-selected')).dy;
      expect((top + bottom) / 2, closeTo(viewport.center.dy, 8),
          reason: 'content $top..$bottom in viewport $viewport');
      handle.dispose();
    });

    testWidgets('a phase taller than the screen still scrolls', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesPickingState, size: const Size(360, 480));

      expect(
          pageScroll(tester, 'add-nodes-phase-picking')
              .position
              .maxScrollExtent,
          greaterThan(0));
      handle.dispose();
    });

    testWidgets("PnP's page centres a phase that fits too", (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      notifier = _RecordingAddNodesNotifier(addNodesReadyState);
      await tester.pumpWidget(pageSurfaceHost(
        view: const PnpAddNodesView(),
        locale: const Locale('en'),
        overrides: [addNodesProvider.overrideWith(() => notifier)],
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final scroll = pageScroll(tester, 'add-nodes-phase-ready');
      expect(scroll.position.maxScrollExtent, 0,
          reason: 'nothing below the fold to scroll to');

      final viewport = tester.getRect(find.byWidget(scroll.widget));
      final top = tester.getTopLeft(find.text('Add nodes')).dy;
      final bottom = tester.getBottomLeft(byId('add-nodes-start')).dy;
      expect((top + bottom) / 2, closeTo(viewport.center.dy, 8),
          reason: 'content $top..$bottom in viewport $viewport');
      handle.dispose();
    });
  });

  // #2119: the waiting screens on a wide window and a narrow one, and what
  // holds still while the flow runs.
  group('AddNodesView - waiting layout (#2119)', () {
    final l = lookupAppLocalizations(const Locale('en'));
    // Content 880 wide, past the switch; and 537, short of it.
    const wide = Size(1280, 900);
    const narrow = Size(601, 900);
    const settle =
        Duration(milliseconds: AddNodesTransitionSpec.durationMs + 50);

    const chosen = {'AA:BB:CC:00:00:31', 'AA:BB:CC:00:00:33'};
    AddNodesNodeUIModel row(String last, OnboardingNodeStatus status) =>
        AddNodesNodeUIModel(
            bleMacAddress: 'AA:BB:CC:00:00:$last', status: status, rssi: -50);

    /// Pumps [view] in [state] at [size], every fade-through finished.
    Future<void> pumpView(
      WidgetTester tester,
      AddNodesState state, {
      Widget view = const AddNodesView(),
      Size size = wide,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      notifier = _RecordingAddNodesNotifier(state);
      await tester.pumpWidget(pageSurfaceHost(
        view: view,
        locale: const Locale('en'),
        overrides: [addNodesProvider.overrideWith(() => notifier)],
      ));
      await tester.pump();
      await tester.pump(settle);
    }

    Future<void> show(WidgetTester tester, AddNodesState next) async {
      notifier.show(next);
      await tester.pump();
      await tester.pump(settle);
    }

    AddNodesWaitingFrame frame(WidgetTester tester) =>
        tester.widget<AddNodesWaitingFrame>(find.byType(AddNodesWaitingFrame));

    /// The motion on show: the scene, the rings or the spinner.
    Rect motion(WidgetTester tester) {
      for (final type in [AddNodesJoinScene, AddNodesScanRings, AppLoader]) {
        final found = find.byType(type);
        if (found.evaluate().isNotEmpty) return tester.getRect(found.first);
      }
      fail('no motion on show');
    }

    Rect firstRow(WidgetTester tester) =>
        tester.getRect(find.byType(AppNodeListCard).first);

    testWidgets('a wide window lists the rows beside the motion',
        (tester) async {
      await pumpView(tester, addNodesSecondNodeState);

      expect(frame(tester).twoColumns, isTrue);
      final scene = motion(tester);
      final rowRect = firstRow(tester);
      final title = tester.getRect(find.text(l.addNodesAddingNodes));
      expect(rowRect.left, greaterThan(scene.right),
          reason: 'beside the motion: $rowRect, $scene');
      expect(rowRect.top, lessThan(title.top),
          reason: 'level with the motion, not under the words');
      final router = tester.getRect(find
          .descendant(
              of: find.byType(AddNodesJoinScene), matching: find.byType(Image))
          .first);
      expect(rowRect.top, closeTo(router.top, 1),
          reason: 'the first row starts level with the routers');
      // One group, centred: the page's middle falls between the two columns.
      expect(scene.right, lessThan(wide.width / 2));
      expect(rowRect.left, greaterThan(wide.width / 2));
    });

    testWidgets('the rows start level with the router in the rings too',
        (tester) async {
      // PnP's search: the rings, round one router, before the scene.
      await pumpView(
        tester,
        AddNodesState(
            phase: AddNodesPhase.searching,
            nodes: [row('41', OnboardingNodeStatus.pending)]),
        view: const PnpAddNodesView(),
      );
      final router = tester.getRect(find
          .descendant(
              of: find.byType(AddNodesScanRings), matching: find.byType(Image))
          .first);
      expect(firstRow(tester).top, closeTo(router.top, 1));
    });

    testWidgets('below the switch width the rows are under the words',
        (tester) async {
      await pumpView(tester, addNodesSecondNodeState, size: narrow);

      expect(frame(tester).twoColumns, isFalse);
      final scene = motion(tester);
      final rowRect = firstRow(tester);
      final title = tester.getRect(find.text(l.addNodesAddingNodes));
      expect(rowRect.top, greaterThan(title.bottom));
      expect(rowRect.center.dx, closeTo(scene.center.dx, 1));
    });

    testWidgets('a screen of no session is one column on a wide window',
        (tester) async {
      for (final state in [
        const AddNodesState(phase: AddNodesPhase.checking),
        addNodesScanningState,
        addNodesStoppingState,
      ]) {
        await pumpView(tester, state);
        expect(frame(tester).twoColumns, isFalse, reason: '${state.phase}');
        expect(motion(tester).center.dx, closeTo(wide.width / 2, 1),
            reason: '${state.phase} is centred');
      }
    });

    testWidgets('a session keeps the rows column before its first row',
        (tester) async {
      await pumpView(tester,
          const AddNodesState(phase: AddNodesPhase.starting, selected: chosen));

      expect(find.byType(AppNodeListCard), findsNothing);
      expect(frame(tester).twoColumns, isTrue);
      expect(motion(tester).right, lessThan(wide.width / 2),
          reason: 'where it stays once the rows come');
    });

    for (final (name, size) in [('wide', wide), ('narrow', narrow)]) {
      testWidgets('$name: nothing moves from one waiting screen to the next',
          (tester) async {
        final pending = [
          row('31', OnboardingNodeStatus.pending),
          row('33', OnboardingNodeStatus.pending),
        ];
        await pumpView(
            tester,
            const AddNodesState(
                phase: AddNodesPhase.starting, selected: chosen),
            size: size);
        final scene = motion(tester);
        final titleTop =
            tester.getTopLeft(find.text(l.addNodesSearchingChosenNodes)).dy;

        await show(
            tester,
            AddNodesState(
                phase: AddNodesPhase.searching,
                selected: chosen,
                nodes: pending));
        expect(motion(tester), scene, reason: 'searching');
        expect(tester.getTopLeft(find.text(l.addNodesSearchingChosenNodes)).dy,
            titleTop);
        final rowRect = firstRow(tester);

        await show(
            tester,
            AddNodesState(
              phase: AddNodesPhase.onboarding,
              selected: chosen,
              nodes: [
                row('31', OnboardingNodeStatus.onboarding),
                row('33', OnboardingNodeStatus.pending),
              ],
            ));
        expect(motion(tester), scene, reason: 'onboarding');
        expect(
            tester.getTopLeft(find.text(l.addNodesAddingNodes)).dy, titleTop);
        expect(firstRow(tester), rowRect);

        await show(
            tester,
            AddNodesState(
              phase: AddNodesPhase.joining,
              selected: chosen,
              nodes: [
                row('31', OnboardingNodeStatus.onboarded),
                row('33', OnboardingNodeStatus.onboarded),
              ],
            ));
        expect(motion(tester), scene, reason: 'joining, the session over');
        // Singular or plural by the rows still awaited.
        final waitingTitle = find.byWidgetPredicate((w) =>
            w is Text &&
            {l.addNodesWaitingOnlineTitle(1), l.addNodesWaitingOnlineTitle(2)}
                .contains(w.data));
        expect(tester.getTopLeft(waitingTitle).dy, titleTop);
        expect(firstRow(tester), rowRect);
      });

      testWidgets('$name: a row arriving moves nothing', (tester) async {
        // PnP's session lists its nodes as it finds them.
        await pumpView(
          tester,
          AddNodesState(
              phase: AddNodesPhase.searching,
              nodes: [row('41', OnboardingNodeStatus.pending)]),
          view: const PnpAddNodesView(),
          size: size,
        );
        final rings = motion(tester);
        final rowRect = firstRow(tester);

        for (final count in [2, 3, 4]) {
          await show(
              tester,
              AddNodesState(phase: AddNodesPhase.searching, nodes: [
                for (var i = 0; i < count; i++)
                  row('${41 + 2 * i}', OnboardingNodeStatus.pending),
              ]));
          expect(find.byType(AppNodeListCard), findsNWidgets(count));
          expect(motion(tester), rings, reason: '$count rows');
          expect(firstRow(tester), rowRect, reason: '$count rows');
        }
      });
    }

    for (final (entry, view, state) in [
      ('Topology', const AddNodesView() as Widget, addNodesSixRowsState),
      ('PnP', const PnpAddNodesView() as Widget, addNodesPnpSixRowsState),
    ]) {
      testWidgets('$entry: six rows scroll on their own, and the page does not',
          (tester) async {
        // Tall enough for the motion's column, too short for six rows.
        const short = Size(1280, 640);
        await pumpView(tester, state, view: view, size: short);
        expect(frame(tester).twoColumns, isTrue);

        final rows = tester.state<ScrollableState>(find.descendant(
            of: find.byType(AddNodesWaitingFrame),
            matching: find.byType(Scrollable)));
        expect(rows.position.maxScrollExtent, greaterThan(0),
            reason: 'more rows than the window holds');
        final page = tester.state<ScrollableState>(find
            .ancestor(
                of: find.byType(AddNodesWaitingFrame),
                matching: find.byType(Scrollable))
            .first);
        expect(page.position.maxScrollExtent, 0, reason: 'the page fits');

        final cancel = find.widgetWithText(AppButton, 'Cancel').hitTestable();
        expect(cancel, findsOneWidget, reason: 'in view and tappable');
        final scene = motion(tester);

        await tester.drag(
            find.byType(AppNodeListCard).first, const Offset(0, -600));
        await tester.pump();
        final last = tester.getRect(find.text('AA:BB:CC:00:00:29'));
        expect(last.bottom, lessThanOrEqualTo(short.height),
            reason: 'the last row scrolls into view');
        expect(motion(tester), scene, reason: 'the motion stays');
        expect(cancel, findsOneWidget);
      });
    }

    testWidgets('a reserved title or button is no second one', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpView(tester, addNodesSecondNodeState);

      expect(find.text(l.addNodesAddingNodes), findsOneWidget);
      expect(find.text(l.addNodesWaitingOnlineTitle(2)), findsNothing);
      expect(find.byType(AppButton), findsOneWidget);
      expect(byId('add-nodes-cancel'), findsOneWidget);

      await show(tester, addNodesWaitingOnlineState);
      expect(find.byType(AppButton), findsNothing,
          reason: 'nothing to press while nodes come online');
      expect(byId('add-nodes-cancel'), findsNothing);
      handle.dispose();
    });

    // Finders skip the reserve, so it takes the keyboard to show it is not
    // there: every stop Tab makes is one a pointer could reach too, and a
    // reserve takes no pointer.
    testWidgets('Tab never reaches a reserved button', (tester) async {
      for (final state in [
        addNodesSecondNodeState,
        addNodesWaitingOnlineState
      ]) {
        await pumpView(tester, state);
        for (var i = 0; i < 8; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          final focused = FocusManager.instance.primaryFocus;
          final context = focused?.context;
          if (focused == null || context == null || focused is FocusScopeNode) {
            continue;
          }
          expect(
              find
                  .byElementPredicate((e) => identical(e, context),
                      skipOffstage: false)
                  .hitTestable(),
              findsOneWidget,
              reason: '${state.phase}: Tab $i is on ${focused.debugLabel}, '
                  'which no pointer reaches');
        }
      }
    });

    testWidgets('a screen reader reads the title before the rows',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpView(tester, addNodesSixRowsState);

      List<SemanticsNode> inOrder(SemanticsNode node) => [
            node,
            for (final child in node.debugListChildrenInOrder(
                DebugSemanticsDumpOrder.traversalOrder))
              ...inOrder(child),
          ];
      final labels =
          inOrder(tester.getSemantics(find.byType(AddNodesWaitingFrame)))
              .map((n) => n.label)
              .toList();
      final title = labels.indexWhere((t) => t.contains(l.addNodesAddingNodes));
      final rowLabel =
          labels.indexWhere((t) => t.contains('AA:BB:CC:00:00:21'));
      expect(title, isNonNegative, reason: '$labels');
      expect(rowLabel, greaterThan(title), reason: '$labels');
      handle.dispose();
    });

    testWidgets('right to left, the motion is on the right', (tester) async {
      tester.view.physicalSize = wide;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      notifier = _RecordingAddNodesNotifier(addNodesSecondNodeState);
      await tester.pumpWidget(pageSurfaceHost(
        view: const AddNodesView(),
        locale: const Locale('ar'),
        overrides: [addNodesProvider.overrideWith(() => notifier)],
      ));
      await tester.pump();
      await tester.pump(settle);

      expect(frame(tester).twoColumns, isTrue);
      expect(motion(tester).left, greaterThan(wide.width / 2));
      expect(firstRow(tester).right, lessThan(wide.width / 2));
    });

    testWidgets('narrow: a new viewport size, or text scale, centres it again',
        (tester) async {
      await pumpView(tester, addNodesSecondNodeState, size: narrow);
      final column = tester.getRect(find.byType(AddNodesWaitingFrame));
      double middle() {
        final top = motion(tester).top;
        final bottom =
            tester.getBottomLeft(find.widgetWithText(AppButton, 'Cancel')).dy;
        return (top + bottom) / 2;
      }

      expect(middle(), closeTo(column.center.dy, 40),
          reason: 'centred as it first appears');

      tester.view.physicalSize = const Size(601, 1300);
      await tester.pump();
      final taller = tester.getRect(find.byType(AddNodesWaitingFrame));
      expect(middle(), closeTo(taller.center.dy, 40),
          reason: 'centred again in the taller viewport');

      final before = motion(tester).top;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();
      expect(motion(tester).top, lessThan(before),
          reason: 'taller words: placed again, higher up');
    });

    // One column to two is a new screen, so it fades through as one rather
    // than the frame swapping its layout in place. The host has animations
    // off, so the fade itself is instant here; what proves it is that the
    // frame is a new one.
    testWidgets('reading the router, then its session, is a new screen',
        (tester) async {
      await pumpView(
          tester, const AddNodesState(phase: AddNodesPhase.checking));
      expect(frame(tester).twoColumns, isFalse);
      final reading = tester.renderObject(find.byType(AddNodesWaitingFrame));

      await show(tester, addNodesSecondNodeState);
      expect(frame(tester).twoColumns, isTrue);
      expect(tester.renderObject(find.byType(AddNodesWaitingFrame)),
          isNot(same(reading)));

      // And within a session, the same one: nothing is rebuilt to move.
      final session = tester.renderObject(find.byType(AddNodesWaitingFrame));
      await show(tester, addNodesWaitingOnlineState);
      expect(tester.renderObject(find.byType(AddNodesWaitingFrame)),
          same(session));
    });

    group('the switch width', () {
      /// The bare content at [width], with nothing around it.
      Future<void> pumpAt(
          WidgetTester tester, double width, AddNodesState state,
          {Locale locale = const Locale('en')}) async {
        tester.view.physicalSize = const Size(1400, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(pageSurfaceHost(
          view: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: AddNodesPhaseContent(
                  state: state,
                  entry: AddNodesEntry.topology,
                  viewportHeight: 900,
                  onStart: () {},
                  onRecheck: () {},
                  onDone: () {},
                ),
              ),
            ),
          ),
          locale: locale,
        ));
        await tester.pump();
        await tester.pump(settle);
      }

      testWidgets('two columns from it, one below it', (tester) async {
        const at = AddNodesWaitingLayoutSpec.twoColumnMinWidth;
        await pumpAt(tester, at, addNodesSecondNodeState);
        expect(frame(tester).twoColumns, isTrue);
        await pumpAt(tester, at - 1, addNodesSecondNodeState);
        expect(frame(tester).twoColumns, isFalse);
      });

      testWidgets('two columns hold still through an ending', (tester) async {
        tester.view.physicalSize = const Size(1400, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final flow = ValueNotifier(AddNodesState(
          phase: AddNodesPhase.onboarding,
          selected: chosen,
          nodes: [
            row('31', OnboardingNodeStatus.onboarding),
            row('33', OnboardingNodeStatus.pending),
          ],
        ));
        addTearDown(flow.dispose);
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(pageSurfaceHost(
          view: Scaffold(
            body: Builder(
              builder: (context) => MediaQuery(
                // The host turns animations off; an ending plays only with
                // them on.
                data: MediaQuery.of(context).copyWith(disableAnimations: false),
                child: Center(
                  child: SizedBox(
                    width: 1000,
                    child: ValueListenableBuilder<AddNodesState>(
                      valueListenable: flow,
                      builder: (context, state, _) => AddNodesPhaseContent(
                        state: state,
                        entry: AddNodesEntry.topology,
                        viewportHeight: 900,
                        onStart: () {},
                        onRecheck: () {},
                        onDone: () {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          locale: const Locale('en'),
        ));
        await tester.pump();
        await tester.pump(settle);
        final scene = motion(tester);
        final rowRect = firstRow(tester);

        flow.value = AddNodesState(
          phase: AddNodesPhase.joined,
          selected: chosen,
          nodes: [
            row('31', OnboardingNodeStatus.onboarded),
            row('33', OnboardingNodeStatus.onboarded),
          ],
        );
        await tester.pump();
        for (var ms = 0; ms < AddNodesJoinSceneSpec.holdMs - 100; ms += 100) {
          await tester.pump(const Duration(milliseconds: 100));
          expect(byId('add-nodes-phase-onboarding'), findsOneWidget,
              reason: 'the ending is held on the screen it ends, at $ms ms');
          expect(frame(tester).twoColumns, isTrue);
          expect(motion(tester), scene, reason: 'at $ms ms');
          expect(firstRow(tester), rowRect, reason: 'at $ms ms');
        }
        await tester
            .pump(const Duration(milliseconds: AddNodesJoinSceneSpec.holdMs));
        await tester.pump(settle);
        expect(byId('add-nodes-phase-joined'), findsOneWidget);
        handle.dispose();
      });

      // The narrowest two columns get, where a long word would overflow
      // first. The page sweep's widths do not land here.
      testWidgets('two columns at it fit in every shipped locale',
          (tester) async {
        for (final locale in AppLocalizations.supportedLocales) {
          for (final state in [
            addNodesSixRowsState,
            addNodesWaitingOnlineState
          ]) {
            await pumpAt(
                tester, AddNodesWaitingLayoutSpec.twoColumnMinWidth, state,
                locale: locale);
            expect(frame(tester).twoColumns, isTrue);
            expect(tester.takeException(), isNull,
                reason: '$locale, ${state.phase}');
          }
        }
      });
    });
  });

  // What the waiting screens animate, and how the scene's ending hands over to
  // the result screen. Pumped as the bare content under a notifier the test
  // drives, so each change of phase is one the widget sees as a change.
  group('AddNodesPhaseContent - waiting motion', () {
    late ValueNotifier<AddNodesState> flow;

    Future<void> pumpFlow(
      WidgetTester tester,
      AddNodesState first, {
      bool animationsOff = false,
      VoidCallback? onDone,
    }) async {
      tester.view.physicalSize = const Size(480, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      flow = ValueNotifier(first);
      addTearDown(flow.dispose);
      await tester.pumpWidget(pageSurfaceHost(
        view: Scaffold(
          body: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(disableAnimations: animationsOff),
              child: ValueListenableBuilder<AddNodesState>(
                valueListenable: flow,
                builder: (context, state, _) => AddNodesPhaseContent(
                  state: state,
                  entry: AddNodesEntry.topology,
                  onStart: () {},
                  onRecheck: () {},
                  onDone: onDone ?? () {},
                ),
              ),
            ),
          ),
        ),
        locale: const Locale('en'),
      ));
      await tester.pump();
    }

    Future<void> moveTo(WidgetTester tester, AddNodesState next) async {
      flow.value = next;
      await tester.pump();
    }

    /// Past a fade-through, with a frame to spare.
    const fadeThrough =
        Duration(milliseconds: AddNodesTransitionSpec.durationMs + 50);
    const hold = Duration(milliseconds: AddNodesJoinSceneSpec.holdMs);

    const picked = {'AA:BB:CC:00:00:01'};
    const nodes = [
      AddNodesNodeUIModel(
        bleMacAddress: 'AA:BB:CC:00:00:01',
        status: OnboardingNodeStatus.onboarded,
        modelNumber: 'M60',
        alMacAddress: 'aa:bb:cc:00:00:02',
      ),
    ];

    testWidgets('adding the picked nodes starts at finding, the node faded',
        (tester) async {
      await pumpFlow(tester,
          const AddNodesState(phase: AddNodesPhase.starting, selected: picked));

      expect(sceneBeat(tester), AddNodesMotion.finding);
      expect(find.byType(AddNodesScanRings), findsNothing);
      expect(sceneNodeOpacity(tester), AddNodesJoinSceneSpec.ghostOpacity);
    });

    testWidgets('onboarding is the contact: the node turns solid as it starts',
        (tester) async {
      await pumpFlow(
          tester,
          const AddNodesState(
              phase: AddNodesPhase.searching, selected: picked));
      final scene = tester.state(find.byType(AddNodesJoinScene));

      await moveTo(
          tester,
          const AddNodesState(
              phase: AddNodesPhase.onboarding, selected: picked, nodes: nodes));
      expect(tester.state(find.byType(AddNodesJoinScene)), same(scene),
          reason: 'one scene across the beats, so the change plays');
      expect(sceneBeat(tester), AddNodesMotion.handingOver);
      expect(sceneNodeOpacity(tester), AddNodesJoinSceneSpec.ghostOpacity,
          reason: 'not yet in contact');

      await tester.pump(
          const Duration(milliseconds: AddNodesJoinSceneSpec.contactMs ~/ 2));
      expect(
          sceneNodeOpacity(tester),
          allOf(
              greaterThan(AddNodesJoinSceneSpec.ghostOpacity), lessThan(1.0)));

      await tester
          .pump(const Duration(milliseconds: AddNodesJoinSceneSpec.contactMs));
      expect(sceneNodeOpacity(tester), 1.0);
    });

    for (final (phase, ending) in [
      (AddNodesPhase.joined, AddNodesMotion.added),
      (AddNodesPhase.partial, AddNodesMotion.someAdded),
      (AddNodesPhase.failed, AddNodesMotion.noneAdded),
    ]) {
      testWidgets('${phase.name} plays its ending, then shows the result',
          (tester) async {
        final handle = tester.ensureSemantics();
        await pumpFlow(tester,
            const AddNodesState(phase: AddNodesPhase.joining, nodes: nodes));

        await moveTo(tester, AddNodesState(phase: phase, nodes: nodes));
        expect(byId('add-nodes-phase-joining'), findsOneWidget,
            reason: 'the waiting screen stays for the ending');
        expect(sceneBeat(tester), ending);
        expect(
            find.text('Waiting for the node to come online…'), findsOneWidget,
            reason: 'with the words of the screen it ends');

        await tester.pump(hold - const Duration(milliseconds: 100));
        expect(byId('add-nodes-phase-joining'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(fadeThrough);
        expect(byId('add-nodes-phase-${phase.name}'), findsOneWidget);
        expect(byId('add-nodes-phase-joining'), findsNothing);
        expect(find.byType(AddNodesJoinScene), findsNothing);
        handle.dispose();
      });
    }

    testWidgets('a session that fails mid-handover ends the scene too',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpFlow(
          tester,
          const AddNodesState(
              phase: AddNodesPhase.onboarding, selected: picked, nodes: nodes));
      expect(find.textContaining(_progressLine), findsOneWidget);

      await moveTo(tester, const AddNodesState(phase: AddNodesPhase.failed));
      expect(byId('add-nodes-phase-onboarding'), findsOneWidget);
      expect(sceneBeat(tester), AddNodesMotion.noneAdded);
      expect(find.textContaining(_progressLine), findsOneWidget,
          reason: 'held with the title, as the words of the screen it ends '
              '(#2075)');

      expect(find.byType(AppButton), findsNothing,
          reason: 'a result is not a running flow, so no Cancel: there is no '
              'session left to stop');

      await tester.pump(hold);
      await tester.pump(fadeThrough);
      expect(byId('add-nodes-phase-failed'), findsOneWidget);
      expect(find.textContaining(_progressLine), findsNothing,
          reason: 'the result screen has no progress line');
      handle.dispose();
    });

    testWidgets(
        'nothing below the motion moves when the rings become the scene',
        (tester) async {
      // PnP's every run: the rings (260 tall) to the scene (170). The motion's
      // box is the rings' height on both, so nothing below it moves (#2119).
      await pumpFlow(tester, addNodesSearchingState);
      final cancel = find.widgetWithText(AppButton, 'Cancel');
      final start = tester.getTopLeft(cancel).dy;

      await moveTo(
          tester, const AddNodesState(phase: AddNodesPhase.onboarding));
      for (var ms = 0; ms < 1200; ms += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getTopLeft(cancel).dy, start, reason: 'at $ms ms');
      }
    });

    testWidgets('a result after the scan rings shows at once', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpFlow(tester, addNodesSearchingState);

      await moveTo(tester, const AddNodesState(phase: AddNodesPhase.failed));
      await tester.pump(fadeThrough);
      expect(byId('add-nodes-phase-failed'), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
        'with animations off, nothing moves and the result shows at once',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpFlow(
        tester,
        const AddNodesState(phase: AddNodesPhase.searching, selected: picked),
        animationsOff: true,
      );
      expect(tester.hasRunningAnimations, isFalse);

      await moveTo(
          tester,
          const AddNodesState(
              phase: AddNodesPhase.onboarding, selected: picked, nodes: nodes));
      expect(sceneNodeOpacity(tester), 1.0,
          reason: 'the contact has already happened');
      expect(tester.hasRunningAnimations, isFalse);

      await moveTo(tester,
          const AddNodesState(phase: AddNodesPhase.joined, nodes: nodes));
      expect(byId('add-nodes-phase-joined'), findsOneWidget,
          reason: 'no ending to watch, so nothing stands before the result');
      expect(find.byType(AddNodesJoinScene), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      handle.dispose();
    });

    testWidgets('the screen fading out takes no taps and has no identifiers',
        (tester) async {
      final handle = tester.ensureSemantics();
      var done = 0;
      await pumpFlow(
        tester,
        const AddNodesState(phase: AddNodesPhase.failed, nodes: nodes),
        onDone: () => done++,
      );
      expect(byId('add-nodes-done'), findsOneWidget);

      // Try again: a new run starts while the result screen fades out.
      await moveTo(tester, const AddNodesState(phase: AddNodesPhase.starting));
      await tester.pump(const Duration(milliseconds: 60));
      final leaving = find.text('Done');
      expect(leaving, findsOneWidget,
          reason: 'still on screen, part way through its fade');

      await tester.tap(leaving, warnIfMissed: false);
      await tester.pump();
      expect(done, 0, reason: 'a Done fading out does not leave the page');
      // The semantics tree, which screen readers and E2E read: the widget
      // finder would still match the excluded screen's own Semantics.
      SemanticsFinder inTree(String id) =>
          find.semantics.byPredicate((node) => node.identifier == id);
      expect(inTree('add-nodes-phase-failed'), findsNothing);
      expect(inTree('add-nodes-done'), findsNothing);
      await tester.pump(fadeThrough);
      expect(inTree('add-nodes-phase-starting'), findsOne,
          reason: 'the new screen answers once it has faded in');
      handle.dispose();
    });
  });

  // #2120: each row and the motion's node show the node's model.
  group('AddNodesView - model images (#2120)', () {
    /// The first row titled [title].
    AppNodeListCard rowOf(WidgetTester tester, String title) =>
        tester.widget<AppNodeListCard>(find
            .ancestor(
                of: find.text(title), matching: find.byType(AppNodeListCard))
            .first);

    testWidgets('a row is grey until its model is known, then in colour',
        (tester) async {
      // Adding the second of three: the first and second have their models,
      // the queued third has none yet.
      await pump(tester, addNodesSecondNodeState);

      final known = rowOf(tester, 'M60');
      expect(known.leadingColorFilter, isNull);
      final unknown = rowOf(tester, 'AA:BB:CC:00:00:07');
      expect(unknown.leadingColorFilter, AddNodesRouterArt.unknownModelFilter);
      expect(find.byType(ColorFiltered), findsOneWidget,
          reason: 'only the row with no model');
    });

    testWidgets('every row shows the standard image, model or not',
        (tester) async {
      await pump(tester, addNodesSecondNodeState);

      final standard = addNodesRouterArt(modelNumber: '').row;
      for (final card
          in tester.widgetList<AppNodeListCard>(find.byType(AppNodeListCard))) {
        expect(card.leading, standard, reason: card.title);
      }
    });

    testWidgets('an added row is in colour, model or not', (tester) async {
      // Taken at the session's word: onboarded with no AL MAC, and no model
      // read either.
      await pump(
          tester,
          const AddNodesState(phase: AddNodesPhase.joined, nodes: [
            AddNodesNodeUIModel(
              bleMacAddress: 'AA:BB:CC:00:00:41',
              status: OnboardingNodeStatus.onboarded,
            ),
          ]));

      expect(find.text('Added'), findsOneWidget);
      expect(rowOf(tester, 'AA:BB:CC:00:00:41').leadingColorFilter, isNull);
    });

    testWidgets("DataElements' model picks the image, and leaves the title",
        (tester) async {
      await pump(
          tester,
          const AddNodesState(phase: AddNodesPhase.joining, nodes: [
            AddNodesNodeUIModel(
              bleMacAddress: 'AA:BB:CC:00:00:43',
              status: OnboardingNodeStatus.onboarded,
              alMacAddress: 'aa:bb:cc:00:00:44',
              joinedModel: 'MR7350',
            ),
          ]));

      final row = rowOf(tester, 'AA:BB:CC:00:00:43');
      expect(find.text('MR7350'), findsNothing, reason: 'the title is the MAC');
      expect(row.leading, addNodesRouterArt(modelNumber: 'MR7350').row);
      expect(row.leadingColorFilter, isNull);
    });

    AddNodesJoinScene scene(WidgetTester tester) =>
        tester.widget<AddNodesJoinScene>(find.byType(AddNodesJoinScene));

    testWidgets("the motion draws its node as the session's first model",
        (tester) async {
      await pump(
          tester, addNodesSecondNodeState.copyWith(sceneModel: 'MR7350'));

      expect(scene(tester).node, addNodesRouterArt(modelNumber: 'MR7350'));
      expect(scene(tester).node, isNot(addNodesRouterArt(modelNumber: '')),
          reason: 'a model with a picture of its own, so the test can tell');
    });

    testWidgets('before any model is learnt, the node is of no known model',
        (tester) async {
      await pump(tester, addNodesSecondNodeState);

      expect(scene(tester).node, addNodesRouterArt(modelNumber: ''));
    });
  });

  group('AddNodesView - picking (#2012)', () {
    testWidgets('scanning sends out scan rings, and Cancel leaves',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesScanningState);

      expect(byId('add-nodes-phase-scanning'), findsOneWidget);
      expect(find.byType(AddNodesScanRings), findsOneWidget);
      expect(find.text('Searching for nodes…'), findsOneWidget);

      await tapButton(tester, 'Cancel');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('topology page'), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
        'the list shows each MAC, strongest first, with the order explained, none checked',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesPickingState);

      expect(byId('add-nodes-phase-picking'), findsOneWidget);
      expect(find.text('Choose the nodes to add'), findsOneWidget);
      // Top to bottom, as drawn.
      final tops = [
        for (final mac in [
          'AA:BB:CC:00:00:11',
          'AA:BB:CC:00:00:13',
          'AA:BB:CC:00:00:15',
        ])
          tester.getTopLeft(find.text(mac)).dy,
      ];
      expect(tops[0] < tops[1] && tops[1] < tops[2], isTrue,
          reason: 'strongest first, the one with no reading last: $tops');
      // The order is explained in words, since no row shows its signal
      // (#2118).
      expect(
          find.textContaining('From top to bottom, nodes are listed from '
              'strongest signal to weakest'),
          findsOneWidget);
      expect(
          tester
              .widgetList<AppCheckbox>(find.byType(AppCheckbox))
              .every((box) => !box.value),
          isTrue);
      handle.dispose();
    });

    testWidgets('each row is keyed on its MAC', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesPickingState);

      expect(byId('add-nodes-pick-aabbcc000011'), findsOneWidget);
      expect(byId('add-nodes-pick-aabbcc000015'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('with nothing checked Add does nothing', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesPickingState);

      await tester.tap(byId('add-nodes-add-selected'));
      await tester.pump();

      expect(notifier.adds, 0);
      handle.dispose();
    });

    testWidgets('tapping a row checks its node', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesPickingState);

      await tester.tap(find.text('AA:BB:CC:00:00:13'));
      await tester.pump();

      expect(notifier.toggled, ['AA:BB:CC:00:00:13']);
      handle.dispose();
    });

    testWidgets('tapping the box itself checks its node', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesPickingState);

      // The box draws the state; the row behind it takes the tap. Boxes are
      // in row order, strongest first.
      await tester.tap(find.byType(AppCheckbox).at(1));
      await tester.pump();

      expect(notifier.toggled, ['AA:BB:CC:00:00:13']);
      handle.dispose();
    });

    // The user matches the MAC with the unit's label, and the last pairs are
    // the ones that tell units apart: a MAC cut short makes the list useless.
    testWidgets('every MAC is shown whole', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesPickingState);

      for (final mac in [
        'AA:BB:CC:00:00:11',
        'AA:BB:CC:00:00:13',
        'AA:BB:CC:00:00:15',
      ]) {
        expect(
          tester
              .renderObject<RenderParagraph>(find.text(mac))
              .didExceedMaxLines,
          isFalse,
          reason: '$mac is cut short',
        );
      }
      handle.dispose();
    });

    // A BLE reading says how near a node is and nothing about its link, so a
    // row shows it as bars only: no level written, and no Wi-Fi icon (#2118).
    testWidgets('a row shows its signal as bars, and no level', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesPickingState);

      // Asserted on what a row holds rather than on a list of levels and
      // icons, so a label or icon of any kind, in any locale, makes it fail.
      final rows = find.byType(AppCard);
      expect(rows, findsNWidgets(3));
      final bars = <String, int?>{};
      for (final row in rows.evaluate()) {
        Finder inRow(Finder matching) =>
            find.descendant(of: find.byWidget(row.widget), matching: matching);
        final texts = inRow(find.byType(Text))
            .evaluate()
            .map((e) =>
                (e.widget as Text).data ??
                (e.widget as Text).textSpan?.toPlainText())
            .toList();
        expect(texts, hasLength(1), reason: 'the MAC only: $texts');
        final mac = texts.single!;
        expect(mac, matches(RegExp(r'^([0-9A-F]{2}:){5}[0-9A-F]{2}$')));

        final icons = inRow(find.byType(Icon)).evaluate().toSet();
        final checkboxIcons = find
            .descendant(
                of: inRow(find.byType(AppCheckbox)),
                matching: find.byType(Icon))
            .evaluate()
            .toSet();
        expect(icons.difference(checkboxIcons), isEmpty,
            reason: 'no icon but the checkbox\'s in $mac');

        final indicator = inRow(find.byType(UspSignalStrengthIndicator));
        bars[mac] = indicator.evaluate().isEmpty
            ? null
            : tester.widget<UspSignalStrengthIndicator>(indicator).rssi;
      }
      // The bars Device Detail uses, by each node's own reading; none for a
      // node with no reading.
      expect(bars, {
        'AA:BB:CC:00:00:11': -28,
        'AA:BB:CC:00:00:13': -74,
        'AA:BB:CC:00:00:15': null,
      });
      for (final bar in tester.widgetList<UspSignalStrengthIndicator>(
          find.byType(UspSignalStrengthIndicator))) {
        expect(bar.showLabel, isFalse, reason: 'bars only, no dBm');
      }
      handle.dispose();
    });

    // The card's content is hidden from a screen reader, so the row's label is
    // all it says: without one the MAC would go unsaid.
    testWidgets('a screen reader hears each MAC, and only the MAC',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesPickingState);

      for (final mac in [
        'AA:BB:CC:00:00:11',
        'AA:BB:CC:00:00:13',
        'AA:BB:CC:00:00:15',
      ]) {
        expect(find.bySemanticsLabel(mac), findsOneWidget, reason: mac);
      }
      handle.dispose();
    });

    testWidgets('Add says how many are checked and adds them', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesPickingCheckedState);

      await tapButton(tester, 'Add 1 node');

      expect(notifier.adds, 1);
      expect(notifier.starts, 0);
      handle.dispose();
    });

    testWidgets('Search again scans again', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesPickingState);

      await tapButton(tester, 'Search again');

      expect(notifier.scans, 1);
      handle.dispose();
    });

    testWidgets(
        'while adding the chosen nodes, the screen says it is searching for '
        'them', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesSearchingChosenState);

      expect(find.text('Searching for the nodes you chose…'), findsOneWidget);
      expect(find.text('Searching for nodes…'), findsNothing);
      handle.dispose();
    });
  });

  // Cancel only leaves (#2071): the route's `onExit` is what asks before a
  // running session is stopped, so the button asks nothing of its own, or a
  // Cancel would be asked twice. Pumped as the bare content with Done counted,
  // so leaving is a count; the question through the real routes is
  // `test/route/add_nodes_leave_question_test.dart`'s.
  group('AddNodesPhaseContent - cancel', () {
    late int leaves;

    Future<void> pumpContent(WidgetTester tester, AddNodesState state) async {
      tester.view.physicalSize = const Size(480, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      leaves = 0;
      await tester.pumpWidget(pageSurfaceHost(
        view: Scaffold(
          body: AddNodesPhaseContent(
            state: state,
            entry: AddNodesEntry.topology,
            onStart: () {},
            onRecheck: () {},
            onDone: () => leaves++,
          ),
        ),
        locale: const Locale('en'),
      ));
      await tester.pump();
    }

    for (final entry in {
      'with a node being handed the network': addNodesOnboardingState,
      'with a node handed over': addNodesSecondNodeState,
    }.entries) {
      testWidgets('${entry.key}, leaves at once and asks nothing itself',
          (tester) async {
        await pumpContent(tester, entry.value);

        await tester.tap(find.widgetWithText(AppButton, 'Cancel'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Stop adding nodes?'), findsNothing);
        expect(leaves, 1,
            reason: 'back to the step or topology that opened it');
      });
    }
  });

  group('AddNodesView - light guide (#2022)', () {
    testWidgets('the intro links to the light guide, which the link opens',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesReadyState);

      expect(byId('add-nodes-light-guide'), findsOneWidget);
      expect(byId('add-nodes-light-guide-dialog'), findsNothing);

      await tester.tap(byId('add-nodes-light-guide'));
      await settleDialog(tester);
      expect(byId('add-nodes-light-guide-dialog'), findsOneWidget);
      handle.dispose();
    });

    /// Opens the guide from the intro.
    Future<void> openGuide(WidgetTester tester) async {
      await pump(tester, addNodesReadyState);
      await tester.tap(byId('add-nodes-light-guide'));
      await settleDialog(tester);
    }

    testWidgets(
        'the guide lists every 2.0 light, in order, each with what it means '
        'and what to do', (tester) async {
      final handle = tester.ensureSemantics();
      await openGuide(tester);

      // The guide content from #2022, in the order it shows them. Each light
      // says its pattern in words, so it reads without colour (REQ-9e).
      const lights = [
        (
          'Off',
          'No power, or the light is switched off (night mode). Check that '
              'the node is plugged in.'
        ),
        (
          'Blue: steady for a few seconds after plugging in, then pulsing',
          'Starting up, or ready to add. Wait for the light to pulse, then '
              'search. If no node is found, wait a minute and search again.'
        ),
        (
          'White, pulsing',
          'Busy: being added, applying a Wi-Fi change, identifying itself, or '
              'running a test. Wait for it to finish.'
        ),
        (
          'White, steady',
          'Connected to the internet. On your router, or on a node that is '
              'already added, everything is set up and working. On a node you '
              'are about to add, it means an Ethernet cable is plugged in: '
              "unplug the cable, then unplug the node's power and plug it back "
              'in.'
        ),
        (
          'Yellow, pulsing',
          "Adding the node didn't work. Move it closer to the router and try "
              'again.'
        ),
        // Since FWDEV#313 a node that was added without a problem is steady
        // red too while the router has no internet, so this row points at the
        // router and never ends in a factory reset (#2133).
        (
          'Red, steady',
          'No internet. A node is steady red too while your router has no '
              'internet, even right after it is added. After a restart, a node '
              'is steady red for a short time until it connects. If your '
              "router's light is red, check the modem and its cable. If only "
              'the node stays red, unplug its power and plug it back in. The '
              'light is also steady red while the reset button is held.'
        ),
        (
          'Red, pulsing',
          'Lost its connection to the router. Move it closer to the router. On '
              'a node you are adding, it is still set up for another network, '
              'so factory reset it.'
        ),
        (
          'Green or yellow, steady',
          "The result of pressing the node's test button: green means all "
              'good, yellow means something to check. Nothing to do for adding '
              'a node.'
        ),
      ];

      var previousTop = double.negativeInfinity;
      for (final (label, description) in lights) {
        expect(find.text(label), findsOneWidget, reason: label);
        expect(find.text(description), findsOneWidget, reason: label);
        final top = tester.getTopLeft(find.text(label)).dy;
        expect(top, greaterThan(previousTop), reason: '$label is out of order');
        expect(tester.getTopLeft(find.text(description)).dy, greaterThan(top),
            reason: "$label's description sits under it");
        previousTop = top;
      }
      handle.dispose();
    });

    testWidgets(
        'beside each light is a dot in its colour, pulsing where the light '
        'pulses, as 1.x showed a picture of each', (tester) async {
      final handle = tester.ensureSemantics();
      await openGuide(tester);

      // The colours of 1.x's node-light pictures (ui_kit's node_light_*.svg);
      // green, which they lack, is ui_kit's success green.
      const off = Color(0xFF74777F),
          blue = Color(0xFF005BC1),
          white = Color(0xFFFFFFFF),
          yellow = Color(0xFFF9BD22),
          red = Color(0xFFBA1A1A),
          green = Color(0xFF39843C);
      const pulse = BreathDotAnimation.pulse, none = BreathDotAnimation.none;
      const expected = {
        'Off': [(off, none)],
        'Blue: steady for a few seconds after plugging in, then pulsing': [
          (blue, pulse)
        ],
        'White, pulsing': [(white, pulse)],
        'White, steady': [(white, none)],
        'Yellow, pulsing': [(yellow, pulse)],
        'Red, steady': [(red, none)],
        'Red, pulsing': [(red, pulse)],
        'Green or yellow, steady': [(green, none), (yellow, none)],
      };

      final dots = tester.widgetList<AppBreathDot>(find.byType(AppBreathDot));
      expect(dots.length, 9, reason: 'one dot per colour a light shows');
      for (final MapEntry(key: label, value: want) in expected.entries) {
        final labelBox = tester.getRect(find.text(label));
        // The dots on the label's row: starting left of it, on its first line.
        final row = find.byWidgetPredicate((w) {
          if (w is! AppBreathDot) return false;
          final r = tester.getRect(find.byWidget(w));
          return r.right <= labelBox.left &&
              r.top < labelBox.top + labelBox.height &&
              r.bottom > labelBox.top;
        });
        final got = tester
            .widgetList<AppBreathDot>(row)
            .map((d) => (d.color, d.animation))
            .toList();
        expect(got, want, reason: label);
      }
      handle.dispose();
    });

    testWidgets(
        'each dot is drawn over an unlit light, so a pulsing dot dims as the '
        'light does and does not fade into the page', (tester) async {
      // White pulsing at its dimmest is 40% white: over a light page that is
      // the page, and the dot looks steady. Over the unlit grey it is grey.
      final handle = tester.ensureSemantics();
      await openGuide(tester);

      const unlit = Color(0xFF74777F);
      final dots = find.byType(AppBreathDot);
      expect(dots, findsNWidgets(9));
      for (final dot in dots.evaluate()) {
        final dotFinder = find.byWidget(dot.widget);
        final backing = find.ancestor(
          of: dotFinder,
          matching: find.byWidgetPredicate((w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).shape == BoxShape.circle &&
              (w.decoration as BoxDecoration).color == unlit),
        );
        expect(backing, findsOneWidget,
            reason: '${(dot.widget as AppBreathDot).color} has no unlit light');
        expect(tester.getSize(backing), tester.getSize(dotFinder),
            reason: 'the unlit light is the size of the dot');
      }
      handle.dispose();
    });

    testWidgets('the guide ends with how to factory reset a node',
        (tester) async {
      final handle = tester.ensureSemantics();
      await openGuide(tester);

      const steps = [
        "Press and hold the node's reset button for 10 seconds. The light is "
            'steady red while you hold it.',
        'Let go. The node restarts: the light is steady blue for a few '
            'seconds, then pulses blue when it is ready to add.',
      ];
      final title = find.text('To factory reset a node');
      expect(title, findsOneWidget);
      expect(
          tester.getTopLeft(title).dy,
          greaterThan(
              tester.getTopLeft(find.text('Green or yellow, steady')).dy),
          reason: 'the steps come after every light');
      var previousTop = tester.getTopLeft(title).dy;
      for (final step in steps) {
        expect(find.text(step), findsOneWidget);
        final top = tester.getTopLeft(find.text(step)).dy;
        expect(top, greaterThan(previousTop), reason: 'steps are in order');
        previousTop = top;
      }
      handle.dispose();
    });

    testWidgets('Close closes the guide and leaves the intro as it was',
        (tester) async {
      final handle = tester.ensureSemantics();
      await openGuide(tester);

      await tester.tap(byId('add-nodes-light-guide-close'));
      await settleDialog(tester);
      expect(byId('add-nodes-light-guide-dialog'), findsNothing);
      expect(byId('add-nodes-phase-ready'), findsOneWidget);
      expect(notifier.scans, 0, reason: 'reading the guide starts nothing');
      handle.dispose();
    });

    testWidgets('no nodes found links to the light guide too', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, addNodesNoNodesFoundState);

      await tester.tap(byId('add-nodes-light-guide'));
      await settleDialog(tester);
      expect(byId('add-nodes-light-guide-dialog'), findsOneWidget);
      handle.dispose();
    });
  });

  // PnP's flow is unchanged by #2012: it onboards every node in range, and its
  // screens with an outcome keep Try again.
  group('AddNodesPhaseContent - PnP keeps its buttons (#2012)', () {
    late int starts;

    Future<void> pumpPnp(WidgetTester tester, AddNodesState state) async {
      tester.view.physicalSize = const Size(480, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      starts = 0;
      await tester.pumpWidget(pageSurfaceHost(
        view: Scaffold(
          body: AddNodesPhaseContent(
            state: state,
            entry: AddNodesEntry.pnp,
            onStart: () => starts++,
            onRecheck: () {},
            onDone: () {},
          ),
        ),
        locale: const Locale('en'),
      ));
      await tester.pump();
    }

    testWidgets(
        'onboarding says which node, counting the rows listed so far '
        '(#2075)', (tester) async {
      await pumpPnp(tester, addNodesPnpSecondNodeState);

      expect(find.text('Node 2 of 3'), findsOneWidget);
      expect(find.text('Waiting to come online…'), findsOneWidget);
      expect(find.text('Adding…'), findsOneWidget);
    });

    testWidgets('stopping offers Done, the way out with no back arrow (#2072)',
        (tester) async {
      await pumpPnp(tester, addNodesStoppingState);

      expect(find.widgetWithText(AppButton, 'Done'), findsOneWidget);
    });

    testWidgets('ready offers Start', (tester) async {
      await pumpPnp(tester, addNodesReadyState);

      await tester.tap(find.widgetWithText(AppButton, 'Start'));
      expect(starts, 1);
    });

    for (final entry in {
      'ready': addNodesReadyState,
      'no nodes found': addNodesNoNodesFoundState,
    }.entries) {
      testWidgets(
          '${entry.key} links to the light guide, as the topology does '
          '(#2022)', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpPnp(tester, entry.value);

        await tester.tap(byId('add-nodes-light-guide'));
        await settleDialog(tester);
        expect(byId('add-nodes-light-guide-dialog'), findsOneWidget);
        handle.dispose();
      });
    }

    for (final entry in {
      'no nodes found': addNodesNoNodesFoundState,
      'partial': addNodesPartialState,
      'failed': addNodesFailedWaitingState,
      'cancelled': const AddNodesState(phase: AddNodesPhase.cancelled),
    }.entries) {
      testWidgets('${entry.key} offers Try again', (tester) async {
        await pumpPnp(tester, entry.value);

        await tester.tap(find.widgetWithText(AppButton, 'Try again'));
        expect(starts, 1);
      });
    }
  });
}
