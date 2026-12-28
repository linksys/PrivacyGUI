import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/components/session/session_exit_actions.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/components/node_restart_dialog.dart';
import 'package:privacy_gui/page/_shared/helpers/node_restart_identifier.dart';
import 'package:privacy_gui/page/_shared/models/node_restart_state.dart';
import 'package:privacy_gui/page/_shared/providers/node_restart_notifier.dart';
import 'package:privacy_gui/theme/theme_json_config.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../../mocks/provider_overrides/mock_common.dart';

/// A follow-up whose state a test sets.
class _SetTracker extends NodeRestartNotifier {
  _SetTracker(this._initial);

  final NodeRestartState _initial;
  int dismissals = 0;

  /// The follow-up each dismiss named.
  final dismissedFollowUps = <int?>[];

  @override
  NodeRestartState build() => _initial;

  void set(NodeRestartState value) => state = value;

  @override
  void dismiss({int? followUp}) {
    dismissals++;
    dismissedFollowUps.add(followUp);
    state = const NodeRestartState();
  }
}

class _Connected extends AppConnectionStateNotifier {
  @override
  AppConnectionState build() => AppConnectionState.authenticated;
}

class _RouterAway extends AppConnectionStateNotifier {
  @override
  AppConnectionState build() => AppConnectionState.waitingForRecovery;
}

void main() {
  final before = DateTime.utc(2026, 12, 24, 7, 18, 35);

  NodeRestartNode node(String id, NodeRestartNodeStatus status) =>
      NodeRestartNode(
          deviceId: id,
          name: 'Node $id',
          contactBefore: before,
          status: status);

  final running = NodeRestartState(
    phase: NodeRestartPhase.running,
    nodes: [
      node('AA:BB:CC:DD:EE:01', NodeRestartNodeStatus.restarting),
      node('AA:BB:CC:DD:EE:02', NodeRestartNodeStatus.back),
    ],
  );

  /// A page with a button that shows the dialog, and the dialog's result once
  /// it has closed.
  Future<({_SetTracker tracker, List<bool> results})> open(
      WidgetTester tester, NodeRestartState initial,
      {bool routerAway = false}) async {
    final tracker = _SetTracker(initial);
    final results = <bool>[];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...commonOverrides(),
        nodeRestartProvider.overrideWith(() => tracker),
        appConnectionStateProvider
            .overrideWith(routerAway ? _RouterAway.new : _Connected.new),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeJsonConfig.defaultConfig().createLightTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(
                  await showNodeRestartDialog(context, title: 'Test title')),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return (tracker: tracker, results: results);
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  group('nodeRestartRowIdentifier', () {
    test('is the ID in lower case, with dashes for colons', () {
      expect(nodeRestartRowIdentifier('AA:BB:CC:DD:EE:0F'),
          'node-restart-row-aa-bb-cc-dd-ee-0f');
    });
  });

  group('the rows', () {
    testWidgets(
        'each node with its status: restarting has no mark, back a check',
        (tester) async {
      await open(tester, running);

      expect(find.text('Node AA:BB:CC:DD:EE:01'), findsOneWidget);
      expect(find.text('Restarting'), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsNothing);
      expect(find.byType(AppLoader), findsOneWidget);
      expect(find.textContaining('A node is back once it has rejoined'),
          findsOneWidget);
    });

    testWidgets(
        'once the limit ran out: not back is marked, the spinner goes, and '
        'the dialog stays', (tester) async {
      final (:tracker, :results) = await open(tester, running);

      tracker.set(running.copyWith(phase: NodeRestartPhase.done, nodes: [
        running.nodes.first.copyWith(status: NodeRestartNodeStatus.notBack),
        running.nodes.last,
      ]));
      await settle(tester);

      expect(find.text('Not back yet'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.byType(AppLoader), findsNothing);
      expect(find.textContaining('Not every node came back in time'),
          findsOneWidget);
      expect(find.byType(NodeRestartDialog), findsOneWidget);
      expect(results, isEmpty);
    });
  });

  group('the action', () {
    Finder close() => find.byWidgetPredicate(
        (w) => w is AppButton && w.identifier == 'node-restart-close');

    testWidgets('connected, Close', (tester) async {
      await open(tester, running);

      expect(close(), findsOneWidget);
      expect(find.byType(ReturnToLoginAction), findsNothing);
    });

    testWidgets(
        'with the router away, the way out of the session and no Close, even '
        'once the wait is over', (tester) async {
      final (:tracker, results: _) =
          await open(tester, running, routerAway: true);
      expect(find.byType(ReturnToLoginAction), findsOneWidget);
      expect(close(), findsNothing);

      tracker.set(running.copyWith(phase: NodeRestartPhase.done, nodes: [
        for (final n in running.nodes)
          n.copyWith(status: NodeRestartNodeStatus.notBack),
      ]));
      await settle(tester);

      expect(find.byType(NodeRestartDialog), findsOneWidget);
      expect(find.byType(ReturnToLoginAction), findsOneWidget);
      expect(close(), findsNothing);
      expect(
          find.textContaining('Not every node came back in time'), findsNothing,
          reason: 'the topology it points to cannot load with the router away');
    });
  });

  group('closing', () {
    testWidgets('every node back closes it, answering true', (tester) async {
      final (:tracker, :results) = await open(tester, running);

      tracker.set(running.copyWith(phase: NodeRestartPhase.done, nodes: [
        for (final n in running.nodes)
          n.copyWith(status: NodeRestartNodeStatus.back),
      ]));
      await settle(tester);

      expect(find.byType(NodeRestartDialog), findsNothing);
      expect(results, [true]);
    });

    testWidgets('Close ends the follow-up and answers false', (tester) async {
      final (:tracker, :results) = await open(tester, running);

      await tester.tap(find.byWidgetPredicate(
          (w) => w is AppButton && w.identifier == 'node-restart-close'));
      await settle(tester);

      expect(tracker.dismissals, greaterThanOrEqualTo(1));
      expect(find.byType(NodeRestartDialog), findsNothing);
      expect(results, [false]);
    });

    testWidgets('a follow-up already over when it is shown closes it at once',
        (tester) async {
      final (tracker: _, :results) =
          await open(tester, const NodeRestartState());
      await settle(tester);

      expect(find.byType(NodeRestartDialog), findsNothing);
      expect(results, [false]);
    });

    testWidgets(
        'with another dialog over it, it closes itself and leaves that one',
        (tester) async {
      final (:tracker, :results) = await open(tester, running);
      showDialog<void>(
        context: tester.element(find.byType(NodeRestartDialog)),
        builder: (_) => const AlertDialog(content: Text('on top')),
      );
      await settle(tester);

      tracker.set(const NodeRestartState());
      await settle(tester);

      expect(find.byType(NodeRestartDialog), findsNothing);
      expect(find.text('on top'), findsOneWidget);
      expect(results, [false]);
    });

    testWidgets('leaving it any other way ends the follow-up too',
        (tester) async {
      final (:tracker, results: _) = await open(tester, running);

      final followUp = tracker.followUp;
      Navigator.of(tester.element(find.byType(NodeRestartDialog))).pop();
      await settle(tester);

      expect(tracker.dismissals, 1);
      expect(tracker.dismissedFollowUps, [followUp],
          reason: 'its own follow-up only, never whichever is current');
    });
  });
}
