import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/jnap/actions/better_action.dart';
import 'package:privacy_gui/core/jnap/actions/jnap_service_supported.dart';
import 'package:privacy_gui/core/jnap/providers/polling_provider.dart';
import 'package:privacy_gui/di.dart';
import 'package:privacy_gui/page/instant_topology/_instant_topology.dart';
import 'package:privacy_gui/page/instant_topology/views/model/node_instant_actions.dart';
import 'package:privacy_gui/page/instant_topology/views/widgets/node_action_menu.dart';
import 'package:privacy_gui/page/instant_topology/views/widgets/tree_node_item.dart';
import 'package:privacy_gui/page/nodes/providers/add_wired_nodes_provider.dart';
import 'package:privacy_gui/page/nodes/providers/add_wired_nodes_state.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/_index.dart';
import '../../../common/di.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/add_wired_nodes_notifier_mocks.dart';
import '../../../mocks/instant_topology_notifier_mocks.dart';
import '../../../mocks/polling_notifier_mocks.dart';
import '../../../test_data/topology_data.dart';

/// Add Nodes, which comes straight back having added one.
class _AddedOne extends StatefulWidget {
  const _AddedOne();

  @override
  State<_AddedOne> createState() => _AddedOneState();
}

class _AddedOneState extends State<_AddedOne> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => Navigator.of(context).pop(true));
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// A master with an online and an offline node under it, each with a MAC of
/// its own: the shared test topologies give every node the template's.
InstantTopologyState _topology() {
  final template =
      TopologyModel.fromMap(TopologyTestData.topologyModelJsonTemplate);
  final root = OnlineTopologyNode(
      data: const TopologyModel(isOnline: true, location: 'Internet'),
      children: []);
  final master = RouterTopologyNode(
    data: template.copyWith(macAddress: 'A4:83:E7:00:00:01'),
    children: [],
  )..parent = root;
  root.children.add(master);
  for (final (mac, location, isOnline) in [
    ('A4:83:E7:00:00:02', 'Kitchen', true),
    ('A4:83:E7:00:00:03', 'Basement', false),
  ]) {
    master.children.add(RouterTopologyNode(
      data: template.copyWith(
        deviceId: 'ROUTER-SLAVE-$location',
        location: location,
        isMaster: false,
        isOnline: isOnline,
        isWiredConnection: false,
        signalStrength: -44,
        macAddress: mac,
      ),
      children: [],
    )..parent = master);
  }
  return InstantTopologyState(root: root);
}

// E2E tests locate the topology's controls by these (constitution 11.2,
// 11.3): each node's card and action menu by the node's MAC, never by its
// place in the tree.
void main() {
  group('topologyNodeIdentifier', () {
    final template =
        TopologyModel.fromMap(TopologyTestData.topologyModelJsonTemplate);

    test('keys a node by its MAC, in lower-case hex digits', () {
      expect(
        topologyNodeIdentifier(
            template.copyWith(macAddress: 'A4:83:E7:0B:1C:2D')),
        'topology-node-a483e70b1c2d',
      );
    });

    test('keys a node the router reports no MAC for by its ID', () {
      expect(
        topologyNodeIdentifier(template.copyWith(
            deviceId: 'ROUTER-SLAVE-DEVICEID-000001', macAddress: '')),
        'topology-node-router-slave-deviceid-000001',
      );
    });
  });

  group('nodeActionIdentifier', () {
    test('names reset as 2.x does, and the rest after the action', () {
      expect(nodeActionIdentifier(NodeInstantActions.reset),
          'topology-node-factory-reset');
      expect(nodeActionIdentifier(NodeInstantActions.pairWired),
          'topology-node-pair-wired');
    });

    test('is kebab case and tells every action apart', () {
      final ids = NodeInstantActions.values.map(nodeActionIdentifier);

      expect(ids, everyElement(matches(RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$'))));
      expect(ids.toSet(), hasLength(NodeInstantActions.values.length));
    });
  });

  late MockInstantTopologyNotifier topology;
  late MockPollingNotifier polling;
  late MockAddWiredNodesNotifier wiredNodes;
  mockDependencyRegister();
  final ServiceHelper serviceHelper = getIt.get<ServiceHelper>();

  setUp(() {
    topology = MockInstantTopologyNotifier();
    polling = MockPollingNotifier();
    wiredNodes = MockAddWiredNodesNotifier();
    initBetterActions();
    when(wiredNodes.build())
        .thenReturn(const AddWiredNodesState(isLoading: true));
    when(wiredNodes.startAutoOnboarding(any)).thenAnswer((_) async {});
    when(wiredNodes.forceStopAutoOnboarding()).thenAnswer((_) async {});
    when(topology.build()).thenReturn(_topology());
    when(serviceHelper.isSupportAutoOnboarding()).thenReturn(true);
    when(serviceHelper.isSupportLedBlinking()).thenReturn(true);
    when(serviceHelper.isSupportChildReboot()).thenReturn(true);
    when(serviceHelper.isSupportChildFactoryReset()).thenReturn(true);
  });

  tearDown(() => reset(serviceHelper));

  Future<void> pump(WidgetTester tester) async {
    // Tall enough for every node, so a tap on one hits it.
    await tester.setScreenSize(device1440w.copyWith(height: 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      overrides: [
        instantTopologyProvider.overrideWith(() => topology),
        pollingProvider.overrideWith(() => polling),
        addWiredNodesProvider.overrideWith(() => wiredNodes),
        accessPolicyProvider.overrideWithValue(AccessPolicy.full),
      ],
      child: const InstantTopologyView(),
      extraRoutes: [
        LinksysRoute(
          name: RouteNamed.addNodes,
          path: '/${RouteNamed.addNodes}',
          builder: (context, state) => const _AddedOne(),
        ),
      ],
    ));
    await tester.pumpAndSettle();
  }

  Map<String, String?> problemsOf(WidgetTester tester, List<String> ids) =>
      {for (final id in ids) id: identifierProblem(tester, id)};

  testWidgets('the refresh button, each node, and each online node\'s menu',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);

    final problems = problemsOf(tester, [
      'topology-refresh',
      'topology-node-a483e7000001',
      'topology-node-a483e7000001-actions',
      'topology-node-a483e7000002',
      'topology-node-a483e7000002-actions',
      'topology-node-a483e7000003',
    ]);
    // Before any expect: flutter_test checks for a live handle before
    // tear-down runs.
    semantics.dispose();

    expect(problems.values, everyElement(isNull), reason: '$problems');
  },
      // A desktop browser: the page offers its refresh button everywhere but
      // on Android and iOS, flutter_test's default.
      variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  // One menu is open at a time, so its items are not keyed by node.
  testWidgets('the items of a node\'s menu, and of its pair submenu',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);

    await tester
        .tap(find.bySemanticsIdentifier('topology-node-a483e7000001-actions'));
    await tester.pumpAndSettle();
    final menu = problemsOf(tester, [
      'topology-node-blink',
      'topology-node-reboot',
      'topology-node-pair',
      'topology-node-factory-reset',
    ]);
    await tester.tap(find.bySemanticsIdentifier('topology-node-pair'));
    await tester.pumpAndSettle();
    final submenu = problemsOf(tester, [
      'topology-node-pair-wired',
      'topology-node-pair-wireless',
    ]);
    semantics.dispose();

    expect(menu.values, everyElement(isNull), reason: '$menu');
    expect(submenu.values, everyElement(isNull), reason: '$submenu');
  });

  testWidgets('an item\'s identifier chooses it', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);

    await tester
        .tap(find.bySemanticsIdentifier('topology-node-a483e7000001-actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('topology-node-reboot'));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(find.text('Yes, Reboot All'), findsOneWidget);
  });

  // The page's dialogs build their own buttons, so the buttons are named
  // after the page, not after a dialogs.dart helper's roles.
  testWidgets('an offline node\'s dialog, and the remove dialog it leads to',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);

    // A pointer tap at the card's middle lands on its select-to-copy details,
    // which take it. A browser's click is a semantics tap instead, on the node
    // that holds the card's tap: AppCard puts it under the identifier's node.
    tester.semantics.tap(find.semantics
        .descendant(
          of: find.semantics.byPredicate(
              (node) => node.identifier == 'topology-node-a483e7000003'),
          matching: find.semantics.byAction(SemanticsAction.tap),
        )
        .first);
    await tester.pumpAndSettle();
    // The dialog shows a copy of the node's card, under the card's identifier
    // as well, so a test scopes to the dialog to find it.
    final offline = problemsOf(tester, [
      'topology-offline-node-remove',
      'topology-offline-node-close',
    ]);
    await tester
        .tap(find.bySemanticsIdentifier('topology-offline-node-remove'));
    await tester.pumpAndSettle();
    final remove = problemsOf(tester, [
      'topology-remove-node-cancel',
      'topology-remove-node-confirm',
    ]);
    await tester.tap(find.bySemanticsIdentifier('topology-remove-node-cancel'));
    await tester.pumpAndSettle();
    final closed = find.byType(AlertDialog).evaluate().isEmpty;
    semantics.dispose();

    expect(offline.values, everyElement(isNull), reason: '$offline');
    expect(remove.values, everyElement(isNull), reason: '$remove');
    expect(closed, isTrue);
  });

  testWidgets('the wired pairing dialog', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);

    await tester
        .tap(find.bySemanticsIdentifier('topology-node-a483e7000001-actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('topology-node-pair'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('topology-node-pair-wired'));
    // The pairing animation runs until pairing ends, so the dialog never
    // settles.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    final problems = problemsOf(tester, ['topology-pair-wired-done']);
    await tester.tap(find.bySemanticsIdentifier('topology-pair-wired-done'));
    await tester.pump(const Duration(seconds: 1));
    semantics.dispose();

    expect(problems.values, everyElement(isNull), reason: '$problems');
    verify(wiredNodes.forceStopAutoOnboarding()).called(1);
  });

  testWidgets('the dialog after a wireless node is added', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);

    await tester
        .tap(find.bySemanticsIdentifier('topology-node-a483e7000001-actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('topology-node-pair'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('topology-node-pair-wireless'));
    await tester.pumpAndSettle();
    final problems = problemsOf(tester, ['topology-move-child-nodes-close']);
    semantics.dispose();

    expect(problems.values, everyElement(isNull), reason: '$problems');
  });
}
