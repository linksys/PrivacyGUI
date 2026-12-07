import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:privacy_gui/core/jnap/access/access_policy.dart';
import 'package:privacy_gui/core/jnap/actions/better_action.dart';
import 'package:privacy_gui/page/nodes/_nodes.dart';
import 'package:privacy_gui/page/nodes/providers/add_nodes_provider.dart';
import 'package:privacy_gui/page/nodes/providers/add_nodes_state.dart';
import 'package:privacy_gui/page/nodes/views/add_nodes_view.dart';
import 'package:privacy_gui/page/nodes/views/blink_node_light_widget.dart';
import 'package:privacy_gui/route/route_model.dart';

import '../../../common/config.dart';
import '../../../common/di.dart';
import '../../../common/test_responsive_widget.dart';
import '../../../common/testable_router.dart';
import '../../../constitution/semantics_identifier.dart';
import '../../../mocks/add_nodes_notifier_mocks.dart';
import '../../../mocks/node_detail_notifier_mocks.dart';
import '../../../test_data/node_details_data.dart';

// E2E tests locate the controls of Add Nodes, of the blink button and of the
// node pages by these (constitution 11.2).
void main() {
  mockDependencyRegister();
  late MockNodeDetailNotifier nodeDetail;

  setUp(() {
    initBetterActions();
    nodeDetail = MockNodeDetailNotifier();
    when(nodeDetail.build())
        .thenReturn(NodeDetailState.fromMap(nodeDetailsCherry7TestState));
  });

  Future<void> pump(WidgetTester tester, Widget child,
      {List<Override> overrides = const [], LinksysRouteConfig? config}) async {
    await tester.setScreenSize(device1440w.copyWith(height: 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testableSingleRoute(
      locale: const Locale('en'),
      config: config,
      overrides: [
        ...overrides,
        nodeDetailProvider.overrideWith(() => nodeDetail),
        accessPolicyProvider.overrideWithValue(AccessPolicy.full),
      ],
      child: child,
    ));
    await tester.pumpAndSettle();
  }

  Map<String, String?> problemsOf(WidgetTester tester, List<String> ids) =>
      {for (final id in ids) id: identifierProblem(tester, id)};

  Future<void> tapId(WidgetTester tester, String id) async {
    await tester.tap(find.bySemanticsIdentifier(id));
    await tester.pumpAndSettle();
  }

  /// A browser's click on a link in a text is a semantics tap on the link's
  /// node, which AppStyledText puts under the text's.
  Future<void> tapLinkIn(WidgetTester tester, String id) async {
    tester.semantics.tap(find.semantics
        .descendant(
          of: find.semantics.byPredicate((node) => node.identifier == id),
          matching: find.semantics.byAction(SemanticsAction.tap),
        )
        .first);
    await tester.pumpAndSettle();
  }

  group('add nodes', () {
    Future<void> pumpAddNodes(WidgetTester tester, AddNodesState state) {
      final addNodes = MockAddNodesNotifier();
      when(addNodes.build()).thenReturn(state);
      return pump(
        tester,
        const AddNodesView(),
        config:
            LinksysRouteConfig(column: ColumnGrid(column: 6, centered: true)),
        overrides: [addNodesProvider.overrideWith(() => addNodes)],
      );
    }

    testWidgets('the intro, and its light colors dialog', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpAddNodes(tester, const AddNodesState());

      final intro = problemsOf(tester, [
        'add-nodes-light-different-color',
        'add-nodes-start',
      ]);
      await tapId(tester, 'add-nodes-light-different-color');
      final dialog = problemsOf(tester, [
        'add-nodes-light-different-color-close',
      ]);
      await tapId(tester, 'add-nodes-light-different-color-close');
      final closed = find.byType(AlertDialog).evaluate().isEmpty;
      // Before any expect: flutter_test checks for a live handle before
      // tear-down runs.
      semantics.dispose();

      expect(intro.values, everyElement(isNull), reason: '$intro');
      expect(dialog.values, everyElement(isNull), reason: '$dialog');
      expect(closed, isTrue);
    });

    testWidgets('the results, and the no nodes found dialog', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpAddNodes(
          tester, const AddNodesState(onboardingProceed: true, addedNodes: []));

      final results = problemsOf(tester, [
        'add-nodes-refresh',
        'add-nodes-troubleshoot',
        'add-nodes-start',
        'add-nodes-done',
      ]);
      await tapLinkIn(tester, 'add-nodes-troubleshoot');
      final dialog = problemsOf(tester, [
        'add-nodes-no-nodes-found',
        'add-nodes-no-nodes-found-action',
        'add-nodes-no-nodes-found-light-different-color',
      ]);
      semantics.dispose();

      expect(results.values, everyElement(isNull), reason: '$results');
      expect(dialog.values, everyElement(isNull), reason: '$dialog');
    });
  });

  testWidgets('blink keeps one identifier while it counts down',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const Scaffold(body: BlinkNodeLightWidget(max: 2)));

    final before = identifierProblem(tester, 'node-blink-light');
    await tester.tap(find.bySemanticsIdentifier('node-blink-light'));
    // One frame for the tap, one for the countdown that the started blink
    // shows.
    await tester.pump();
    await tester.pump();
    final blinking = identifierProblem(tester, 'node-blink-light');
    final counting = find
        .textContaining('Blinking', findRichText: true)
        .evaluate()
        .isNotEmpty;
    // Let the countdown end inside the test.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    semantics.dispose();

    expect(before, isNull);
    expect(blinking, isNull);
    expect(counting, isTrue, reason: 'the countdown shows in its place');
  });

  // No route leads to these pages, but their controls get identifiers all the
  // same (constitution 11.2).
  testWidgets('the pages no route leads to', (tester) async {
    final semantics = tester.ensureSemantics();
    final problems = <String, String?>{};
    for (final (page, ids) in [
      (
        const ChangeNodeNameView(),
        ['node-change-name', 'node-change-name-save']
      ),
      (const NodeNameEditView(), ['node-name-edit', 'node-name-edit-save']),
    ]) {
      await pump(tester, page);
      problems.addAll(problemsOf(tester, ids));
    }
    semantics.dispose();

    expect(problems.values, everyElement(isNull), reason: '$problems');
  });
}
