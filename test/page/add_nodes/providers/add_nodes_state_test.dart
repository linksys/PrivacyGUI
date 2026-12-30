import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_ui_models.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';

void main() {
  group('AddNodesState - phases', () {
    test('starts out checking, with nothing found', () {
      const state = AddNodesState();

      expect(state.phase, AddNodesPhase.checking);
      expect(state.nodes, isEmpty);
      expect(state.joinedNodeKeys, isEmpty);
      expect(state.sessionResult, isNull);
      expect(state.error, isNull);
    });

    test('is running only while a session this flow started is in progress',
        () {
      const running = {
        AddNodesPhase.starting,
        // A scan is a session too, one Cancel stops (#2012).
        AddNodesPhase.scanning,
        AddNodesPhase.searching,
        AddNodesPhase.onboarding,
      };
      for (final phase in AddNodesPhase.values) {
        expect(AddNodesState(phase: phase).isRunning, running.contains(phase),
            reason: phase.name);
      }
    });

    test('can start on entry and after a session that left a node out', () {
      const startable = {
        AddNodesPhase.ready,
        AddNodesPhase.noNodesFound,
        AddNodesPhase.failed,
        // Some joined and some did not: Try again is for the rest (#1738).
        AddNodesPhase.partial,
        // The page offers Try again after a stop, so start() must take it.
        AddNodesPhase.cancelled,
      };
      for (final phase in AddNodesPhase.values) {
        expect(AddNodesState(phase: phase).canStart, startable.contains(phase),
            reason: phase.name);
      }
    });

    test('is running a session, waiting on DataElements, or settled (#1738)',
        () {
      const stages = {
        AddNodesPhase.starting: AddNodesStage.running,
        AddNodesPhase.scanning: AddNodesStage.running,
        AddNodesPhase.searching: AddNodesStage.running,
        AddNodesPhase.onboarding: AddNodesStage.running,
        AddNodesPhase.joining: AddNodesStage.awaiting,
      };
      for (final phase in AddNodesPhase.values) {
        expect(AddNodesState(phase: phase).stage,
            stages[phase] ?? AddNodesStage.settled,
            reason: phase.name);
      }
    });
  });

  group('AddNodesState - picking (#2012)', () {
    const near = 'AA:BB:CC:00:00:11';
    const far = 'AA:BB:CC:00:00:13';

    test('can scan on entry, after no nodes found, and from the list', () {
      const scannable = {
        AddNodesPhase.ready,
        AddNodesPhase.noNodesFound,
        AddNodesPhase.picking,
      };
      for (final phase in AddNodesPhase.values) {
        expect(AddNodesState(phase: phase).canScan, scannable.contains(phase),
            reason: phase.name);
      }
    });

    test('can add only while picking and with a node checked', () {
      expect(const AddNodesState(phase: AddNodesPhase.picking).canAdd, isFalse,
          reason: 'nothing checked');
      expect(
          const AddNodesState(phase: AddNodesPhase.picking, selected: {near})
              .canAdd,
          isTrue);
      expect(
          const AddNodesState(phase: AddNodesPhase.ready, selected: {near})
              .canAdd,
          isFalse);
    });

    test('a node can be checked and unchecked only while picking', () {
      const picking =
          AddNodesState(phase: AddNodesPhase.picking, selected: {near});
      expect(picking.canToggle(near), isTrue);
      expect(picking.canToggle(far), isTrue);
      expect(const AddNodesState(phase: AddNodesPhase.joined).canToggle(near),
          isFalse);
    });

    test('once 28 are checked a 29th cannot be, but one can be unchecked', () {
      final checked = {
        for (var i = 0; i < 28; i++)
          'AA:BB:CC:00:00:${i.toRadixString(16).padLeft(2, '0')}',
      };
      final full =
          AddNodesState(phase: AddNodesPhase.picking, selected: checked);

      expect(full.canAdd, isTrue);
      expect(full.canToggle('AA:BB:CC:00:01:00'), isFalse);
      expect(full.canToggle(checked.first), isTrue);
    });

    test('the selection takes part in equality', () {
      expect(
        const AddNodesState(phase: AddNodesPhase.picking, selected: {near}),
        isNot(const AddNodesState(phase: AddNodesPhase.picking)),
      );
    });
  });

  group('AddNodesState - outcomeFor (#1738)', () {
    const node = AddNodesNodeUIModel(
      bleMacAddress: 'AA:BB:CC:00:00:01',
      status: OnboardingNodeStatus.onboarded,
      alMacAddress: 'aa:bb:cc:00:00:02',
    );

    test('reads the node\'s join from joinedNodeKeys, normalized', () {
      const state = AddNodesState(
        phase: AddNodesPhase.joining,
        joinedNodeKeys: {'AABBCC000002'},
      );
      expect(state.outcomeFor(node), AddNodesNodeOutcome.added);
    });

    test('reads its stage from the phase', () {
      expect(const AddNodesState(phase: AddNodesPhase.joining).outcomeFor(node),
          AddNodesNodeOutcome.waitingOnline);
      expect(const AddNodesState(phase: AddNodesPhase.failed).outcomeFor(node),
          AddNodesNodeOutcome.failed);
    });

    test('holds a node the flow stopped at its limit failed', () {
      const state = AddNodesState(
        phase: AddNodesPhase.joining,
        interruptedNodes: {'AA:BB:CC:00:00:01'},
      );
      expect(state.outcomeFor(node), AddNodesNodeOutcome.failed);
    });

    test('compares the interrupted set by value, and copyWith keeps it', () {
      const a = AddNodesState(interruptedNodes: {'X'});
      expect(a, const AddNodesState(interruptedNodes: {'X'}));
      expect(a, isNot(const AddNodesState()));
      expect(a.copyWith(phase: AddNodesPhase.failed).interruptedNodes, {'X'});
    });
  });

  group('AddNodesState - nodeProgress (#2075)', () {
    AddNodesNodeUIModel row(int i, OnboardingNodeStatus status) =>
        AddNodesNodeUIModel(
            bleMacAddress: 'AA:BB:CC:00:03:0$i', status: status);
    const a = 'AA:BB:CC:00:03:01';
    const b = 'AA:BB:CC:00:03:02';
    const c = 'AA:BB:CC:00:03:03';

    ({int current, int total})? progress(
      List<OnboardingNodeStatus> statuses, {
      Set<String> selected = const {},
      AddNodesPhase phase = AddNodesPhase.onboarding,
    }) =>
        AddNodesState(
          phase: phase,
          nodes: [
            for (final (i, status) in statuses.indexed) row(i + 1, status),
          ],
          selected: selected,
        ).nodeProgress;

    test('is shown only while onboarding', () {
      for (final phase in AddNodesPhase.values) {
        if (phase == AddNodesPhase.onboarding) continue;
        expect(
          progress(
            [OnboardingNodeStatus.onboarded, OnboardingNodeStatus.onboarding],
            selected: {a, b},
            phase: phase,
          ),
          isNull,
          reason: phase.name,
        );
      }
    });

    test('counts the nodes the router has started on, one at a time', () {
      expect(
        progress(
            [OnboardingNodeStatus.connecting, OnboardingNodeStatus.pending],
            selected: {a, b}),
        (current: 1, total: 2),
      );
      expect(
        progress(
            [OnboardingNodeStatus.onboarded, OnboardingNodeStatus.connecting],
            selected: {a, b}),
        (current: 2, total: 2),
      );
    });

    test('never reads node 0, before the first row leaves Pending', () {
      expect(
        progress([OnboardingNodeStatus.pending, OnboardingNodeStatus.pending],
            selected: {a, b}),
        (current: 1, total: 2),
      );
    });

    test('does not move back when a node is retried', () {
      // Each attempt starts by setting the row to Connecting, and the row can
      // read FailedWPS or LostConnection between attempts.
      for (final between in [
        OnboardingNodeStatus.failedWps,
        OnboardingNodeStatus.lostConnection,
        OnboardingNodeStatus.connecting,
      ]) {
        expect(
          progress([between, OnboardingNodeStatus.pending], selected: {a, b}),
          (current: 1, total: 2),
          reason: between.name,
        );
        // The second node retried, with the first already handed over.
        expect(
          progress([OnboardingNodeStatus.onboarded, between], selected: {a, b}),
          (current: 2, total: 2),
          reason: 'second node, ${between.name}',
        );
      }
    });

    test('moves forward past a step a read missed', () {
      // Node 1 Onboarding, then straight to node 1 Onboarded and node 2
      // Onboarding, with node 2's Connecting never read.
      expect(
        progress(
            [OnboardingNodeStatus.onboarded, OnboardingNodeStatus.onboarding],
            selected: {a, b}),
        (current: 2, total: 2),
      );
    });

    test('counts nodes onboarded in parallel once each', () {
      expect(
        progress([
          OnboardingNodeStatus.onboarding,
          OnboardingNodeStatus.onboarding,
          OnboardingNodeStatus.pending,
        ], selected: {
          a,
          b,
          c
        }),
        (current: 2, total: 3),
      );
    });

    test('counts a checked node the router listed no row for in the total', () {
      expect(
        progress(
            [OnboardingNodeStatus.onboarding, OnboardingNodeStatus.pending],
            selected: {a, b, c}),
        (current: 1, total: 3),
      );
    });

    test('with nothing checked (PnP), counts the rows listed so far', () {
      expect(
        progress(
            [OnboardingNodeStatus.onboarded, OnboardingNodeStatus.onboarding]),
        (current: 2, total: 2),
      );
      // The router scans again after its last node and lists one more.
      expect(
        progress([
          OnboardingNodeStatus.onboarded,
          OnboardingNodeStatus.onboarded,
          OnboardingNodeStatus.pending,
        ]),
        (current: 2, total: 3),
      );
    });

    test('is not shown with no node to count', () {
      expect(progress(const []), isNull);
    });

    test('never reads past its total', () {
      expect(
        progress(
            [OnboardingNodeStatus.onboarded, OnboardingNodeStatus.onboarding],
            selected: {a}),
        (current: 1, total: 1),
      );
    });
  });

  group('AddNodesState - stopCounts (#2071)', () {
    AddNodesNodeUIModel node(int i, OnboardingNodeStatus status,
            {bool withAlMac = true}) =>
        AddNodesNodeUIModel(
          bleMacAddress: 'AA:BB:CC:00:01:0$i',
          status: status,
          alMacAddress: withAlMac ? 'aa:bb:cc:00:02:0$i' : null,
        );

    ({int added, int mayComeOnline}) counts(OnboardingNodeStatus status,
            {bool withAlMac = true, bool joined = false}) =>
        AddNodesState(
          phase: AddNodesPhase.onboarding,
          nodes: [node(1, status, withAlMac: withAlMac)],
          joinedNodeKeys: joined ? const {'AABBCC000201'} : const {},
        ).stopCounts;

    const none = (added: 0, mayComeOnline: 0);
    const stays = (added: 1, mayComeOnline: 0);
    const may = (added: 0, mayComeOnline: 1);

    // While the session runs, for a node with an AL MAC that DataElements does
    // not list yet. Every status, so a status added to the enum fails here
    // until it is placed.
    const table = <OnboardingNodeStatus, ({int added, int mayComeOnline})>{
      // Adding…, but cancelled before the onboard command goes out.
      OnboardingNodeStatus.connecting: none,
      // Adding…, and the onboard command may be out already.
      OnboardingNodeStatus.onboarding: may,
      // Waiting to come online…
      OnboardingNodeStatus.onboarded: may,
      OnboardingNodeStatus.failedWps: may,
      OnboardingNodeStatus.lostConnection: may,
      // Not tried yet, and Couldn't add.
      OnboardingNodeStatus.pending: none,
      OnboardingNodeStatus.notTargeted: none,
      OnboardingNodeStatus.cancelled: none,
      OnboardingNodeStatus.failedConnect: none,
      OnboardingNodeStatus.failedRegistrar: none,
      OnboardingNodeStatus.unknown: none,
    };

    test('the table names every status', () {
      expect(table.keys.toSet(), OnboardingNodeStatus.values.toSet());
    });

    for (final row in table.entries) {
      test('${row.key.name} counts as $row', () {
        expect(counts(row.key), row.value);
      });
    }

    test('a node DataElements lists stays, whatever its row says', () {
      for (final status in OnboardingNodeStatus.values) {
        expect(counts(status, joined: true), stays, reason: status.name);
      }
    });

    test('onboarded with no AL MAC stays, as its row reads Added', () {
      expect(counts(OnboardingNodeStatus.onboarded, withAlMac: false), stays);
    });

    test('counts each row once, by its own outcome', () {
      final state = AddNodesState(
        phase: AddNodesPhase.onboarding,
        nodes: [
          node(1, OnboardingNodeStatus.onboarded, withAlMac: false),
          node(2, OnboardingNodeStatus.onboarded),
          node(3, OnboardingNodeStatus.failedWps),
          node(4, OnboardingNodeStatus.onboarding),
          node(5, OnboardingNodeStatus.pending),
        ],
      );
      expect(state.stopCounts, (added: 1, mayComeOnline: 3));
    });
  });

  group('AddNodesState - copyWith', () {
    const node = AddNodesNodeUIModel(
      bleMacAddress: 'AA:BB:CC:00:00:01',
      status: OnboardingNodeStatus.onboarded,
    );
    const full = AddNodesState(
      phase: AddNodesPhase.joined,
      nodes: [node],
      joinedNodeKeys: {'AABBCC000002'},
      sessionResult: OnboardingSessionResult.success,
      error: NetworkError(),
    );

    test('keeps every field it is not given', () {
      expect(full.copyWith(), full);
      final drawn = full.copyWith(sceneModel: 'M62');
      expect(drawn.copyWith(phase: AddNodesPhase.failed).sceneModel, 'M62',
          reason: 'the scene model stays to the session end (#2120)');
    });

    test('tells states apart by the scene model too (#2120)', () {
      expect(full.copyWith(sceneModel: 'M62'), isNot(full));
    });

    test('replaces the fields it is given', () {
      final next = full.copyWith(
        phase: AddNodesPhase.failed,
        sessionResult: OnboardingSessionResult.timedOut,
      );

      expect(next.phase, AddNodesPhase.failed);
      expect(next.sessionResult, OnboardingSessionResult.timedOut);
      expect(next.nodes, [node]);
    });

    test('clears the session result and the error on request', () {
      final next = full.copyWith(clearSessionResult: true, clearError: true);

      expect(next.sessionResult, isNull);
      expect(next.error, isNull);
      expect(next.phase, AddNodesPhase.joined);
    });

    test('compares by value', () {
      expect(
        const AddNodesState(phase: AddNodesPhase.ready),
        const AddNodesState(phase: AddNodesPhase.ready),
      );
      expect(
        const AddNodesState(phase: AddNodesPhase.ready),
        isNot(const AddNodesState(phase: AddNodesPhase.busy)),
      );
    });
  });
}
