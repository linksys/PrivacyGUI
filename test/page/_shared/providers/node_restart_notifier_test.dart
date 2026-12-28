import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/_shared/models/node_restart_state.dart';
import 'package:privacy_gui/page/_shared/providers/node_restart_notifier.dart';
import 'package:privacy_gui/page/_shared/services/usp_mesh_contact_service.dart';

import '../../../mocks/test_data/devices_test_data.dart';

class MockUspMeshContactService extends Mock implements UspMeshContactService {}

class _Connection extends AppConnectionStateNotifier {
  @override
  AppConnectionState build() => AppConnectionState.authenticated;

  void set(AppConnectionState value) => state = value;
}

void main() {
  const controller = DevicesTestData.masterMac;
  const agent = 'AA:BB:CC:DD:EE:0A';

  /// The router's clock as the reads report it.
  final before = DateTime.utc(2026, 12, 24, 7, 18, 36);

  late MockUspMeshContactService svc;

  /// What DataElements lists now, edited by a test as the nodes come back.
  late Map<String, DateTime?> contacts;

  final nodes = <NodeEntity>[
    DevicesTestData.createMaster(dataElementsId: controller),
    DevicesTestData.createWifiSlave(
        deviceId: agent, dataElementsId: agent, friendlyName: 'Hallway'),
  ];

  setUp(() {
    svc = MockUspMeshContactService();
    contacts = {controller: before, agent: before};
    when(() => svc.lastContacts()).thenAnswer(
        (_) async => (controllerId: controller, lastContacts: {...contacts}));
  });

  ({ProviderContainer container, _Connection connection}) setUpContainer() {
    final connection = _Connection();
    final c = ProviderContainer(overrides: [
      appConnectionStateProvider.overrideWith(() => connection),
      uspMeshContactServiceProvider.overrideWithValue(svc),
    ]);
    addTearDown(c.dispose);
    // Built, so its listener on the connection is in place.
    c.read(nodeRestartProvider);
    return (container: c, connection: connection);
  }

  NodeRestartNode nodeOf(ProviderContainer c, String id) =>
      c.read(nodeRestartProvider).nodes.firstWhere((n) => n.deviceId == id);

  group('prepare', () {
    test('reads each node\'s last contact and holds it, in the given order',
        () async {
      final (:container, connection: _) = setUpContainer();

      final followed =
          await container.read(nodeRestartProvider.notifier).prepare(nodes);

      expect(followed, isTrue);
      final state = container.read(nodeRestartProvider);
      expect(state.phase, NodeRestartPhase.prepared);
      expect(state.nodes.map((n) => n.deviceId), [controller, agent]);
      expect(state.nodes.map((n) => n.name).last, 'Hallway');
      expect(state.nodes.every((n) => n.contactBefore == before), isTrue);
      expect(
          state.nodes
              .every((n) => n.status == NodeRestartNodeStatus.restarting),
          isTrue);
    });

    test(
        'every node is held to the newest contact in the read, the router\'s '
        'time: a node out of touch at the read is not back on its next contact',
        () {
      fakeAsync((async) {
        // The agent's backhaul is down at the read: its own value is 28 s old.
        contacts[agent] = before.subtract(const Duration(seconds: 28));
        final (:container, connection: _) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        expect(nodeOf(container, agent).contactBefore, before);
        notifier.begin();

        // It reconnects before its reboot takes it down: a contact 30 s
        // after its own stale value, not after the router's time.
        contacts[agent] = before.add(const Duration(seconds: 2));
        async.elapse(const Duration(seconds: 5));
        expect(
            nodeOf(container, agent).status, NodeRestartNodeStatus.restarting);

        contacts[agent] = before.add(const Duration(seconds: 30));
        async.elapse(const Duration(seconds: 5));
        expect(nodeOf(container, agent).status, NodeRestartNodeStatus.back);
      });
    });

    test('matches a node by its DataElements ID, whatever its case', () async {
      final (:container, connection: _) = setUpContainer();

      final followed =
          await container.read(nodeRestartProvider.notifier).prepare([
        DevicesTestData.createWifiSlave(
            deviceId: 'gateway', dataElementsId: agent.toLowerCase()),
      ]);

      expect(followed, isTrue);
      expect(container.read(nodeRestartProvider).nodes.single.deviceId, agent);
    });

    test('a failed read is not followed, and leaves it idle', () async {
      when(() => svc.lastContacts())
          .thenThrow(const ConnectivityError(detail: 'down'));
      final (:container, connection: _) = setUpContainer();

      final followed =
          await container.read(nodeRestartProvider.notifier).prepare(nodes);

      expect(followed, isFalse);
      expect(container.read(nodeRestartProvider).phase, NodeRestartPhase.idle);
    });

    test('a node not listed is not followed: its return cannot be told',
        () async {
      contacts.remove(agent);
      final (:container, connection: _) = setUpContainer();

      expect(await container.read(nodeRestartProvider.notifier).prepare(nodes),
          isFalse);
      expect(container.read(nodeRestartProvider).phase, NodeRestartPhase.idle);
    });

    test('a node listed with no last contact is not followed either', () async {
      contacts[agent] = null;
      final (:container, connection: _) = setUpContainer();

      expect(await container.read(nodeRestartProvider.notifier).prepare(nodes),
          isFalse);
    });

    test(
        'an agent reboot, which does not follow the controller, still needs '
        'the controller\'s time in the read', () async {
      contacts[controller] = null;
      final (:container, connection: _) = setUpContainer();

      expect(
          await container
              .read(nodeRestartProvider.notifier)
              .prepare([nodes.last]),
          isFalse);
      expect(container.read(nodeRestartProvider).phase, NodeRestartPhase.idle);
    });

    test('a read that names no controller is not followed', () async {
      when(() => svc.lastContacts()).thenAnswer(
          (_) async => (controllerId: null, lastContacts: {...contacts}));
      final (:container, connection: _) = setUpContainer();

      expect(
          await container
              .read(nodeRestartProvider.notifier)
              .prepare([nodes.last]),
          isFalse);
    });

    test(
        'with the controller\'s time in the read, an agent alone is followed '
        'against it', () async {
      final routerNow = before.add(const Duration(seconds: 2));
      contacts[controller] = routerNow;
      final (:container, connection: _) = setUpContainer();

      expect(
          await container
              .read(nodeRestartProvider.notifier)
              .prepare([nodes.last]),
          isTrue);
      expect(container.read(nodeRestartProvider).nodes.single.contactBefore,
          routerNow);
    });

    test('no node is nothing to follow', () async {
      final (:container, connection: _) = setUpContainer();

      expect(await container.read(nodeRestartProvider.notifier).prepare([]),
          isFalse);
      verifyNever(() => svc.lastContacts());
    });
  });

  group('begin', () {
    test('does nothing unless prepared', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        container.read(nodeRestartProvider.notifier).begin();
        async.elapse(const Duration(minutes: 1));

        expect(
            container.read(nodeRestartProvider).phase, NodeRestartPhase.idle);
        verifyNever(() => svc.lastContacts());
      });
    });

    test('runs with a deadline 8 minutes from now', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        final start = clock.now();
        notifier.begin();
        async.flushMicrotasks();

        final state = container.read(nodeRestartProvider);
        expect(state.phase, NodeRestartPhase.running);
        expect(state.deadline!.difference(start), const Duration(minutes: 8));
      });
    });

    test(
        'a node is back once its last contact reads 30 s later than before '
        'the reboot, not sooner', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        notifier.begin();

        // Still reporting just after the command, as a node does for up to
        // 4 s: not a return.
        contacts[agent] = before.add(const Duration(seconds: 4));
        async.elapse(const Duration(seconds: 5));
        expect(
            nodeOf(container, agent).status, NodeRestartNodeStatus.restarting);

        contacts[agent] = before.add(const Duration(seconds: 29));
        async.elapse(const Duration(seconds: 5));
        expect(
            nodeOf(container, agent).status, NodeRestartNodeStatus.restarting);

        contacts[agent] = before.add(const Duration(seconds: 30));
        async.elapse(const Duration(seconds: 5));
        expect(nodeOf(container, agent).status, NodeRestartNodeStatus.back);
        expect(
            container.read(nodeRestartProvider).phase, NodeRestartPhase.running,
            reason: 'the controller is not back yet');
      });
    });

    test('a node DataElements does not list is not back', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        notifier.begin();

        contacts.remove(agent);
        async.elapse(const Duration(seconds: 5));
        expect(
            nodeOf(container, agent).status, NodeRestartNodeStatus.restarting);
      });
    });

    test('ends with every node back once the last one is', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        notifier.begin();

        contacts[controller] = before.add(const Duration(minutes: 2));
        async.elapse(const Duration(seconds: 5));
        expect(container.read(nodeRestartProvider).phase,
            NodeRestartPhase.running);

        contacts[agent] = before.add(const Duration(minutes: 5));
        async.elapse(const Duration(seconds: 5));
        final state = container.read(nodeRestartProvider);
        expect(state.phase, NodeRestartPhase.done);
        expect(state.allBack, isTrue);

        clearInteractions(svc);
        async.elapse(const Duration(minutes: 1));
        verifyNever(() => svc.lastContacts());
      });
    });

    test('at the limit, each node not back is not back, and the reads stop',
        () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        notifier.begin();

        contacts[controller] = before.add(const Duration(minutes: 2));
        async.elapse(const Duration(minutes: 7, seconds: 55));
        expect(container.read(nodeRestartProvider).phase,
            NodeRestartPhase.running);

        async.elapse(const Duration(seconds: 5));
        final state = container.read(nodeRestartProvider);
        expect(state.phase, NodeRestartPhase.done);
        expect(state.allBack, isFalse);
        expect(
            nodeOf(container, controller).status, NodeRestartNodeStatus.back);
        expect(nodeOf(container, agent).status, NodeRestartNodeStatus.notBack);

        clearInteractions(svc);
        async.elapse(const Duration(minutes: 1));
        verifyNever(() => svc.lastContacts());
      });
    });

    test(
        'the limit is not judged while the router is away: the first read '
        'once it is back judges, and a node back by then is back', () {
      fakeAsync((async) {
        final (:container, :connection) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        connection.set(AppConnectionState.waitingForRecovery);
        notifier.begin();

        async.elapse(const Duration(minutes: 9));
        final away = container.read(nodeRestartProvider);
        expect(away.phase, NodeRestartPhase.running);
        expect(away.restarting, hasLength(2));

        contacts[controller] = before.add(const Duration(minutes: 9));
        connection.set(AppConnectionState.authenticated);
        async.flushMicrotasks();
        final state = container.read(nodeRestartProvider);
        expect(state.phase, NodeRestartPhase.done);
        expect(
            nodeOf(container, controller).status, NodeRestartNodeStatus.back);
        expect(nodeOf(container, agent).status, NodeRestartNodeStatus.notBack);
      });
    });

    test('connected, a read that keeps failing still ends at the limit', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        when(() => svc.lastContacts())
            .thenThrow(const ConnectivityError(detail: 'down'));
        notifier.begin();

        async.elapse(const Duration(minutes: 8, seconds: 5));
        final state = container.read(nodeRestartProvider);
        expect(state.phase, NodeRestartPhase.done);
        expect(
            state.nodes.every((n) => n.status == NodeRestartNodeStatus.notBack),
            isTrue);
      });
    });

    test('reads nothing while the app waits for the router', () {
      fakeAsync((async) {
        final (:container, :connection) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        clearInteractions(svc);
        connection.set(AppConnectionState.waitingForRecovery);
        notifier.begin();

        async.elapse(const Duration(seconds: 90));
        verifyNever(() => svc.lastContacts());

        contacts[controller] = before.add(const Duration(seconds: 95));
        connection.set(AppConnectionState.authenticated);
        async.flushMicrotasks();
        verify(() => svc.lastContacts()).called(1);
        expect(
            nodeOf(container, controller).status, NodeRestartNodeStatus.back);
      });
    });

    test(
        'the app connected again reads at once, not at the next tick, and '
        'the ticks go on from there', () {
      fakeAsync((async) {
        final (:container, :connection) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        clearInteractions(svc);
        connection.set(AppConnectionState.waitingForRecovery);
        notifier.begin();
        // Two seconds into a tick: the next one is three seconds away.
        async.elapse(const Duration(seconds: 92));
        verifyNever(() => svc.lastContacts());

        contacts[controller] = before.add(const Duration(seconds: 92));
        connection.set(AppConnectionState.authenticated);
        async.flushMicrotasks();
        verify(() => svc.lastContacts()).called(1);
        expect(
            nodeOf(container, controller).status, NodeRestartNodeStatus.back);

        async.elapse(const Duration(seconds: 5));
        verify(() => svc.lastContacts()).called(1);
      });
    });

    test('a reconnect with nothing followed reads nothing', () {
      fakeAsync((async) {
        final (:container, :connection) = setUpContainer();
        connection.set(AppConnectionState.waitingForRecovery);
        connection.set(AppConnectionState.authenticated);
        async.elapse(const Duration(seconds: 10));

        expect(
            container.read(nodeRestartProvider).phase, NodeRestartPhase.idle);
        verifyNever(() => svc.lastContacts());
      });
    });

    test('a failed read is no answer, and is tried again', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        notifier.begin();

        when(() => svc.lastContacts())
            .thenThrow(const ConnectivityError(detail: 'down'));
        async.elapse(const Duration(seconds: 5));
        expect(container.read(nodeRestartProvider).restarting, hasLength(2));

        when(() => svc.lastContacts()).thenAnswer((_) async => (
              controllerId: controller,
              lastContacts: {
                controller: before.add(const Duration(minutes: 2)),
                agent: before.add(const Duration(minutes: 2)),
              },
            ));
        async.elapse(const Duration(seconds: 5));
        expect(container.read(nodeRestartProvider).allBack, isTrue);
      });
    });
  });

  group('ending early', () {
    test('dismiss goes back to idle and stops the reads', () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        notifier.begin();
        async.elapse(const Duration(seconds: 5));

        notifier.dismiss();
        clearInteractions(svc);
        contacts[controller] = before.add(const Duration(minutes: 2));
        contacts[agent] = before.add(const Duration(minutes: 2));
        async.elapse(const Duration(minutes: 1));

        expect(container.read(nodeRestartProvider), const NodeRestartState());
        verifyNever(() => svc.lastContacts());
      });
    });

    test(
        'a dismiss for a follow-up that was replaced leaves the newer one '
        'alone', () async {
      final (:container, connection: _) = setUpContainer();
      final notifier = container.read(nodeRestartProvider.notifier);
      await notifier.prepare(nodes);
      final first = notifier.followUp;
      await notifier.prepare([nodes.last]);

      notifier.dismiss(followUp: first);
      expect(
          container.read(nodeRestartProvider).phase, NodeRestartPhase.prepared);

      notifier.dismiss(followUp: notifier.followUp);
      expect(container.read(nodeRestartProvider).phase, NodeRestartPhase.idle);
    });

    test('the session ending goes back to idle and stops the reads', () {
      fakeAsync((async) {
        final (:container, :connection) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        notifier.begin();

        connection.set(AppConnectionState.loggedOut);
        async.flushMicrotasks();
        expect(
            container.read(nodeRestartProvider).phase, NodeRestartPhase.idle);

        clearInteractions(svc);
        async.elapse(const Duration(minutes: 1));
        verifyNever(() => svc.lastContacts());
      });
    });

    test('a second reboot replaces the one followed, which no longer publishes',
        () {
      fakeAsync((async) {
        final (:container, connection: _) = setUpContainer();
        final notifier = container.read(nodeRestartProvider.notifier);
        notifier.prepare(nodes);
        async.flushMicrotasks();
        notifier.begin();
        async.elapse(const Duration(seconds: 5));

        // The agent alone, its baseline read later.
        final later = before.add(const Duration(minutes: 1));
        contacts = {controller: later, agent: later};
        notifier.prepare([nodes.last]);
        async.flushMicrotasks();
        expect(container.read(nodeRestartProvider).nodes.single.contactBefore,
            later);

        // A read the first loop would have taken as the controller back.
        contacts[controller] = later.add(const Duration(minutes: 1));
        async.elapse(const Duration(seconds: 10));
        final state = container.read(nodeRestartProvider);
        expect(state.phase, NodeRestartPhase.prepared);
        expect(state.nodes.map((n) => n.deviceId), [agent]);
      });
    });
  });
}
