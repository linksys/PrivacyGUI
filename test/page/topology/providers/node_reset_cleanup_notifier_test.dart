import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';
import 'package:privacy_gui/page/topology/models/node_reset_cleanup_state.dart';
import 'package:privacy_gui/page/topology/providers/node_action_notifier.dart';
import 'package:privacy_gui/page/topology/providers/node_reset_cleanup_notifier.dart';
import 'package:privacy_gui/page/topology/services/usp_node_removal_service.dart';

import '../../../mocks/test_data/devices_test_data.dart';

class MockUspNodeRemovalService extends Mock implements UspNodeRemovalService {}

/// The run, scripted: each target is sent in turn unless [failAt] names the
/// node whose call fails, with [failure].
class _ScriptedNodeActions extends NodeActionNotifier {
  _ScriptedNodeActions({this.failAt, this.failure, this.throwBare = false});

  final String? failAt;
  final ServiceError? failure;

  /// [failAt]'s call throws an error that is not a ServiceError, which
  /// nothing on today's paths does.
  final bool throwBare;
  final sent = <String>[];

  @override
  Future<List<String>> run(
    NodeAction action,
    NodeActionPlan plan, {
    NodeCallObserver? onSending,
    NodeCallObserver? onSent,
  }) async {
    for (final node in plan.targets) {
      onSending?.call(node.deviceId);
      // A call takes a beat, as a real Operate does.
      await Future<void>.delayed(const Duration(seconds: 1));
      if (node.deviceId == failAt) {
        if (throwBare) throw StateError('unexpected');
        throw NodeActionFailure(
          cause: failure!,
          failedNodeId: node.deviceId,
          sentNodeIds: List.unmodifiable(sent),
        );
      }
      sent.add(node.deviceId);
      onSent?.call(node.deviceId);
    }
    return sent;
  }
}

/// The devices, counting the refetches the cleanup asks for.
class _CountingDevices extends DevicesDataNotifier {
  int refetches = 0;

  @override
  Future<DevicesData> build() async => DevicesData(
      meshNetwork: MeshNetwork(master: DevicesTestData.createMaster()));

  @override
  Future<void> refetch() async => refetches++;
}

class _Connection extends AppConnectionStateNotifier {
  @override
  AppConnectionState build() => AppConnectionState.authenticated;

  void logOut() => state = AppConnectionState.loggedOut;
}

class _CountingLock extends UspMutationLock {
  int acquisitions = 0;

  @override
  Future<T> withLock<T>(
    Future<T> Function() action, {
    Duration timeout = UspMutationLock.defaultTimeout,
  }) {
    acquisitions++;
    return super.withLock(action, timeout: timeout);
  }
}

void main() {
  const controller = DevicesTestData.masterMac;
  const near = 'AA:BB:CC:DD:EE:0A';
  const far = 'AA:BB:CC:DD:EE:0B';
  const behind = 'AA:BB:CC:DD:EE:0C';

  late MockUspNodeRemovalService svc;
  late _CountingLock lock;

  /// The mesh DataElements lists, which a test edits as nodes leave.
  late Set<String> listed;

  /// The MACs with a Hosts row, and of those the ones whose row reads Active.
  late Set<String> hostRows;
  late Set<String> activeRows;

  SlaveNode agent(String mac, String parent, String name,
          {String linkType = 'Wi-Fi',
          Set<NodeAction> actions = const {NodeAction.factoryReset}}) =>
      DevicesTestData.createWifiSlave(
        deviceId: mac,
        dataElementsId: mac,
        friendlyName: name,
        backhaul: BackhaulInfo(linkType: linkType, parentNodeId: parent),
      ).copyWith(actions: actions);

  // controller → near (Wi-Fi) → far (Ethernet) → behind (cannot reset).
  MeshNetwork mesh({String farLink = 'Ethernet'}) => MeshNetwork(
        master: DevicesTestData.createMaster(),
        slaves: [
          agent(near, controller, 'Hallway'),
          agent(far, near, 'Garage', linkType: farLink),
          agent(behind, far, 'Shed', actions: const {}),
        ],
      );

  NodeActionPlan plan({String farLink = 'Ethernet'}) =>
      mesh(farLink: farLink).nodeActionPlan(NodeAction.factoryReset, near);

  setUp(() {
    svc = MockUspNodeRemovalService();
    lock = _CountingLock();
    listed = {controller, near, far, behind};
    hostRows = {near, far, behind};
    activeRows = {near, far, behind};
    when(() => svc.meshNodeIds()).thenAnswer((_) async => {...listed});
    when(() => svc.inactiveHosts(any())).thenAnswer((inv) async =>
        (inv.positionalArguments.single as Set<String>)
            .intersection(hostRows.difference(activeRows)));
    when(() => svc.removeHost(any())).thenAnswer((_) async {});
  });

  setUpAll(() => registerFallbackValue(<String>{}));

  late _CountingDevices devices;

  ({ProviderContainer container, _Connection connection}) setUpContainer(
      {_ScriptedNodeActions? actions}) {
    final connection = _Connection();
    devices = _CountingDevices();
    final c = ProviderContainer(overrides: [
      devicesDataProvider.overrideWith(() => devices),
      appConnectionStateProvider.overrideWith(() => connection),
      nodeActionProvider.overrideWith(() => actions ?? _ScriptedNodeActions()),
      uspNodeRemovalServiceProvider.overrideWithValue(svc),
      uspMutationLockProvider.overrideWithValue(lock),
    ]);
    addTearDown(c.dispose);
    // Built, so its listener on the connection is in place.
    c.read(nodeResetCleanupProvider);
    return (container: c, connection: connection);
  }

  ResetCleanupNode nodeOf(ProviderContainer c, String id) => c
      .read(nodeResetCleanupProvider)
      .nodes
      .firstWhere((n) => n.deviceId == id);

  group('NodeResetCleanupNotifier - the run', () {
    test('resets far then near, names the node behind as unable, then waits',
        () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        async.flushMicrotasks();

        final state = container.read(nodeResetCleanupProvider);
        expect(state.phase, ResetCleanupPhase.resetting);
        expect(state.nodes.map((n) => n.deviceId), [far, near, behind]);
        expect(nodeOf(container, far).status, ResetCleanupNodeStatus.resetting);
        expect(nodeOf(container, behind).skip, ResetCleanupSkip.cannotRun);

        async.elapse(const Duration(seconds: 2));
        expect(container.read(nodeResetCleanupProvider).phase,
            ResetCleanupPhase.waiting);
        expect(nodeOf(container, far).status, ResetCleanupNodeStatus.leaving);
        expect(nodeOf(container, near).status, ResetCleanupNodeStatus.leaving);
        expect(
            container.read(nodeResetCleanupProvider).isResetting(far), isTrue);
        expect(container.read(nodeResetCleanupProvider).isResetting(behind),
            isFalse);
      });
    });

    test('removes each node once DataElements stops listing it', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        async.elapse(const Duration(seconds: 10));
        verifyNever(() => svc.removeHost(any()));

        listed.remove(far);
        async.elapse(const Duration(seconds: 5));
        verify(() => svc.removeHost(far)).called(1);
        expect(nodeOf(container, far).status, ResetCleanupNodeStatus.removed);
        expect(nodeOf(container, near).status, ResetCleanupNodeStatus.leaving);

        listed.remove(near);
        async.elapse(const Duration(seconds: 5));
        final state = container.read(nodeResetCleanupProvider);
        expect(state.phase, ResetCleanupPhase.done);
        expect(state.allRemoved, isTrue);
        expect(lock.acquisitions, 2, reason: 'one lock per removal');
      });
    });

    test('a node still listed when the wait runs out is still in the mesh', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        listed.remove(far);
        async.elapse(const Duration(seconds: 179));
        expect(container.read(nodeResetCleanupProvider).phase,
            ResetCleanupPhase.waiting);

        async.elapse(const Duration(seconds: 10));
        final state = container.read(nodeResetCleanupProvider);
        expect(state.phase, ResetCleanupPhase.done);
        expect(nodeOf(container, far).status, ResetCleanupNodeStatus.removed);
        expect(
            nodeOf(container, near).status, ResetCleanupNodeStatus.stillInMesh);
        expect(state.allRemoved, isFalse);
      });
    });

    // FWDEV#202: a 7022 or a timeout may still reset the node.
    for (final cause in <ServiceError>[
      const UspCompleteFailureError(summary: 'x', failures: [], code: 7022),
      const TimeoutError(),
    ]) {
      test(
          'a call that fails with ${cause.runtimeType} ${cause.code} is waited '
          'on, and reads not confirmed if it stays', () {
        fakeAsync((async) {
          final (:container, connection: _) = setUpContainer(
              actions: _ScriptedNodeActions(failAt: near, failure: cause));
          container.read(nodeResetCleanupProvider.notifier).start(plan());
          async.elapse(const Duration(seconds: 3));

          final failed = nodeOf(container, near);
          expect(failed.status, ResetCleanupNodeStatus.leaving);
          expect(failed.unconfirmed, isTrue);
          expect(failed.resetAt, isNotNull,
              reason: 'its minute to unplug starts at the failed call');

          async.elapse(const Duration(seconds: 200));
          expect(nodeOf(container, near).status,
              ResetCleanupNodeStatus.notConfirmed);
        });
      });
    }

    test('a refused call is not waited on, and stops the run there', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer(
            actions: _ScriptedNodeActions(
                failAt: far,
                failure: const UspCompleteFailureError(
                    summary: 'x', failures: [], code: 7003)));
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        async.elapse(const Duration(seconds: 2));

        expect(nodeOf(container, far).skip, ResetCleanupSkip.refused);
        expect(nodeOf(container, near).skip, ResetCleanupSkip.notReached);
        final state = container.read(nodeResetCleanupProvider);
        expect(state.phase, ResetCleanupPhase.done,
            reason: 'nothing to wait for');
        verifyNever(() => svc.removeHost(any()));
      });
    });

    test('a node gone already (7016) is named so and not waited on', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer(
            actions: _ScriptedNodeActions(
                failAt: far, failure: const ResourceNotFoundError(code: 7016)));
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        async.elapse(const Duration(seconds: 2));

        expect(nodeOf(container, far).skip, ResetCleanupSkip.alreadyGone);
      });
    });
  });

  // Nothing in a lost connection says the command did not go out.
  group('NodeResetCleanupNotifier - a call that may have gone out', () {
    test('a lost connection is waited on, like a 7022', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer(
            actions: _ScriptedNodeActions(
                failAt: near, failure: const ConnectivityError()));
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        async.elapse(const Duration(seconds: 3));

        expect(nodeOf(container, near).status, ResetCleanupNodeStatus.leaving);
        expect(nodeOf(container, near).unconfirmed, isTrue);
      });
    });

    test('a target that was not reset means not all were removed', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer(
            actions: _ScriptedNodeActions(
                failAt: near,
                failure: const UspCompleteFailureError(
                    summary: 'x', failures: [], code: 7003)));
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        listed.remove(far);
        async.elapse(const Duration(seconds: 10));

        final state = container.read(nodeResetCleanupProvider);
        expect(state.phase, ResetCleanupPhase.done);
        expect(nodeOf(container, far).status, ResetCleanupNodeStatus.removed);
        expect(state.allRemoved, isFalse,
            reason: 'near, the picked node, was refused');
      });
    });
  });

  group('NodeResetCleanupNotifier - the removals', () {
    test('a refused removal is tried again next round', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        var tries = 0;
        when(() => svc.removeHost(far)).thenAnswer((_) async {
          if (++tries == 1) {
            throw const UspCompleteFailureError(
                summary: 'x', failures: [], code: 7002);
          }
        });
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        listed.remove(far);
        async.elapse(const Duration(seconds: 3));
        expect(nodeOf(container, far).status, ResetCleanupNodeStatus.removing);

        async.elapse(const Duration(seconds: 5));
        expect(tries, 2);
        expect(nodeOf(container, far).status, ResetCleanupNodeStatus.removed);
      });
    });

    test('a node that left but was never removed is not removed', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        when(() => svc.removeHost(far)).thenThrow(const UspCompleteFailureError(
            summary: 'x', failures: [], code: 7022));
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        listed.remove(far);
        async.elapse(const Duration(seconds: 200));

        expect(
            nodeOf(container, far).status, ResetCleanupNodeStatus.notRemoved);
      });
    });

    test('a node listed again after it left is back to waiting', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        when(() => svc.removeHost(far)).thenThrow(const UspCompleteFailureError(
            summary: 'x', failures: [], code: 7002));
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        listed.remove(far);
        async.elapse(const Duration(seconds: 3));
        expect(nodeOf(container, far).status, ResetCleanupNodeStatus.removing);

        listed.add(far);
        async.elapse(const Duration(seconds: 5));
        expect(nodeOf(container, far).status, ResetCleanupNodeStatus.leaving);
        async.elapse(const Duration(seconds: 200));
        expect(
            nodeOf(container, far).status, ResetCleanupNodeStatus.stillInMesh);
      });
    });

    // The MAC is the node's ID as this app built it: retrying changes nothing.
    test('a 7004 is not tried again', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        when(() => svc.removeHost(far)).thenThrow(const UspCompleteFailureError(
            summary: 'x', failures: [], code: 7004));
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        listed.remove(far);
        async.elapse(const Duration(seconds: 30));

        verify(() => svc.removeHost(far)).called(1);
        expect(
            nodeOf(container, far).status, ResetCleanupNodeStatus.notRemoved);
      });
    });

    // The controller's own row rules an empty list out on a mesh that answers.
    test('a read that lists nothing is no answer, not every node gone', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        listed.clear();
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        async.elapse(const Duration(seconds: 30));

        verifyNever(() => svc.removeHost(any()));
        expect(nodeOf(container, far).status, ResetCleanupNodeStatus.leaving);
      });
    });

    test('a failed read is tried again next round', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        var reads = 0;
        when(() => svc.meshNodeIds()).thenAnswer((_) async {
          if (++reads == 1) throw const ConnectivityError();
          return {controller, near};
        });
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        async.elapse(const Duration(seconds: 3));
        verifyNever(() => svc.removeHost(any()));

        async.elapse(const Duration(seconds: 5));
        verify(() => svc.removeHost(far)).called(1);
      });
    });
  });

  group('NodeResetCleanupNotifier - the cable', () {
    test(
        'a wired node asks for its cable from its own call, until its row '
        'goes inactive', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        async.elapse(const Duration(seconds: 1, milliseconds: 100));
        // far's call has returned; near's is still out.
        expect(nodeOf(container, far).asksForCable, isTrue);
        expect(nodeOf(container, near).asksForCable, isFalse,
            reason: 'a Wi-Fi node has nothing to unplug');

        activeRows.remove(far);
        async.elapse(const Duration(seconds: 6));
        expect(nodeOf(container, far).cableOut, isTrue);
        expect(nodeOf(container, far).asksForCable, isFalse);
      });
    });

    test('a node with no medium reported is asked too', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        container
            .read(nodeResetCleanupProvider.notifier)
            .start(plan(farLink: ''));
        async.elapse(const Duration(seconds: 3));

        expect(nodeOf(container, far).wiring, ResetCleanupWiring.unknown);
        expect(nodeOf(container, far).asksForCable, isTrue);
      });
    });

    test('a Hosts table with no row for the node keeps asking for the cable',
        () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        async.elapse(const Duration(seconds: 1, milliseconds: 100));
        expect(nodeOf(container, far).asksForCable, isTrue);

        // An empty or partial read: far has no row at all.
        hostRows.remove(far);
        activeRows.remove(far);
        async.elapse(const Duration(seconds: 11));
        expect(nodeOf(container, far).cableOut, isFalse,
            reason: 'no row says nothing about the cable');
        expect(nodeOf(container, far).asksForCable, isTrue);

        // Control: the row back, reading inactive, clears it.
        hostRows.add(far);
        async.elapse(const Duration(seconds: 5));
        expect(nodeOf(container, far).cableOut, isTrue);
      });
    });
  });

  group('NodeResetCleanupNotifier - its lifetime', () {
    test(
        'an error it does not expect ends it with each node\'s result, and '
        'still reaches the caller', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        Object? escaped;
        container
            .read(nodeResetCleanupProvider.notifier)
            .start(plan())
            .then((_) {}, onError: (Object e) {
          escaped = e;
        });
        async.elapse(const Duration(seconds: 3));
        expect(container.read(nodeResetCleanupProvider).phase,
            ResetCleanupPhase.waiting);

        // Not a ServiceError: nothing on today's paths throws one, which is
        // why it needs a test of its own.
        when(() => svc.meshNodeIds()).thenThrow(StateError('unexpected'));
        async.elapse(const Duration(seconds: 6));

        final state = container.read(nodeResetCleanupProvider);
        expect(state.phase, ResetCleanupPhase.done,
            reason: 'left running, every node action stays disabled');
        expect(state.isRunning, isFalse);
        expect(
            nodeOf(container, far).status, ResetCleanupNodeStatus.stillInMesh);
        expect(
            nodeOf(container, near).status, ResetCleanupNodeStatus.stillInMesh);
        expect(escaped, isA<StateError>());
        expect(devices.refetches, 1);
      });
    });

    test('an error during the run names the node being reset as not confirmed',
        () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer(
            actions: _ScriptedNodeActions(failAt: near, throwBare: true));
        container
            .read(nodeResetCleanupProvider.notifier)
            .start(plan())
            .then((_) {}, onError: (Object _) {});
        async.elapse(const Duration(seconds: 3));

        final state = container.read(nodeResetCleanupProvider);
        expect(state.phase, ResetCleanupPhase.done);
        expect(nodeOf(container, near).status,
            ResetCleanupNodeStatus.notConfirmed);
        expect(
            nodeOf(container, far).status, ResetCleanupNodeStatus.stillInMesh,
            reason: 'its call returned, so it ends as a wait that ran out');
      });
    });

    test(
        'a removal still in flight when the session ended does not write '
        'into the next cleanup', () {
      fakeAsync((async) {
        final (:container, :connection) = setUpContainer();
        final notifier = container.read(nodeResetCleanupProvider.notifier);
        notifier.start(plan());
        async.elapse(const Duration(seconds: 3));

        final inFlight = Completer<void>();
        when(() => svc.removeHost(far)).thenAnswer((_) => inFlight.future);
        listed.remove(far);
        async.elapse(const Duration(seconds: 5));
        verify(() => svc.removeHost(far)).called(1);

        connection.logOut();
        async.flushMicrotasks();
        listed.add(far);
        notifier.start(plan());
        async.elapse(const Duration(seconds: 1, milliseconds: 100));
        expect(nodeOf(container, far).status, ResetCleanupNodeStatus.leaving);

        // The old removal answers only now, in the new cleanup's run.
        inFlight.complete();
        async.flushMicrotasks();
        expect(nodeOf(container, far).status, ResetCleanupNodeStatus.leaving,
            reason: 'far is back in the mesh and waited on afresh');
      });
    });

    test('the session ending clears it and stops its waits', () {
      fakeAsync((async) {
        final (:container, :connection) = setUpContainer();
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        async.elapse(const Duration(seconds: 3));

        connection.logOut();
        async.flushMicrotasks();
        expect(container.read(nodeResetCleanupProvider),
            const ResetCleanupState());

        listed.remove(far);
        async.elapse(const Duration(seconds: 30));
        verifyNever(() => svc.removeHost(any()));
        expect(container.read(nodeResetCleanupProvider).phase,
            ResetCleanupPhase.idle);
      });
    });

    test('dismiss clears a result, not a running cleanup', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        final notifier = container.read(nodeResetCleanupProvider.notifier);
        notifier.start(plan());
        async.elapse(const Duration(seconds: 3));

        notifier.dismiss();
        expect(container.read(nodeResetCleanupProvider).isRunning, isTrue);

        async.elapse(const Duration(seconds: 200));
        expect(container.read(nodeResetCleanupProvider).phase,
            ResetCleanupPhase.done);
        notifier.dismiss();
        expect(container.read(nodeResetCleanupProvider).phase,
            ResetCleanupPhase.idle);
      });
    });

    test('it refetches the devices once it has ended, not before', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        container.read(nodeResetCleanupProvider.notifier).start(plan());
        listed.remove(far);
        async.elapse(const Duration(seconds: 10));
        expect(devices.refetches, 0);

        listed.remove(near);
        async.elapse(const Duration(seconds: 5));
        expect(container.read(nodeResetCleanupProvider).phase,
            ResetCleanupPhase.done);
        expect(devices.refetches, 1);
      });
    });

    // The user moved on to the next reset while the last result was unseen.
    test('a start over an unseen result replaces it', () {
      fakeAsync((async) {
        final actions = _ScriptedNodeActions();
        final (:container, connection: _) = setUpContainer(actions: actions);
        final notifier = container.read(nodeResetCleanupProvider.notifier);
        notifier.start(plan());
        async.elapse(const Duration(seconds: 200));
        expect(container.read(nodeResetCleanupProvider).phase,
            ResetCleanupPhase.done);

        notifier.start(mesh().nodeActionPlan(NodeAction.factoryReset, far));
        async.flushMicrotasks();

        final state = container.read(nodeResetCleanupProvider);
        expect(state.phase, ResetCleanupPhase.resetting);
        expect(state.nodes.first.deviceId, far);
        expect(state.nodes.first.status, ResetCleanupNodeStatus.resetting);
      });
    });

    test('a second start while one runs does nothing', () {
      fakeAsync((async) {
        final actions = _ScriptedNodeActions();
        final (:container, connection: _) = setUpContainer(actions: actions);
        final notifier = container.read(nodeResetCleanupProvider.notifier);
        notifier.start(plan());
        async.elapse(const Duration(milliseconds: 500));
        notifier.start(plan());
        async.elapse(const Duration(seconds: 3));

        expect(actions.sent, [far, near]);
      });
    });
  });
}
