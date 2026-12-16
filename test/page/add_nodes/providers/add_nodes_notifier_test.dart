import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_own_session.dart';
import 'package:privacy_gui/page/add_nodes/models/add_nodes_ui_models.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_notifier.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';
import 'package:privacy_gui/page/add_nodes/services/add_nodes_own_sessions_service.dart';
import 'package:privacy_gui/page/add_nodes/services/add_nodes_service.dart';
import 'package:privacy_gui/page/devices/providers/devices_data_provider.dart';

import '../../../mocks/provider_overrides/mock_add_nodes.dart';
import '../../../mocks/short_window_lock.dart';

class MockAddNodesService extends Mock implements AddNodesService {}

/// Records the refreshes the flow asks of the topology, and does nothing else.
class _RecordingDevicesDataNotifier extends DevicesDataNotifier {
  int refetches = 0;

  @override
  Future<DevicesData> build() async => DevicesData(
        meshNetwork: MeshNetwork(
          master: MasterNode(
            deviceId: 'GATEWAY',
            model: 'M60',
            manufacturer: 'Linksys',
            serialNumber: 'SN',
            softwareVersion: '2.0.3',
            connectedClients: [],
          ),
          slaves: [],
        ),
      );

  @override
  Future<void> refetch() async => refetches++;
}

const _alMac = 'aa:bb:cc:00:00:02';
const _alMacKey = 'AABBCC000002';

/// Sessions as the router reports them. Each is one read of the status object.
OnboardingSessionUIModel _session({
  OnboardingSessionStatus status = OnboardingSessionStatus.idle,
  OnboardingSessionResult result = OnboardingSessionResult.none,
  int session = 0,
  int devicesFound = 0,
  List<AddNodesNodeUIModel> nodes = const [],
}) =>
    OnboardingSessionUIModel(
      status: status,
      result: result,
      session: session,
      devicesFound: devicesFound,
      nodes: nodes,
    );

AddNodesNodeUIModel _node({
  OnboardingNodeStatus status = OnboardingNodeStatus.onboarded,
  String? alMac = _alMac,
}) =>
    AddNodesNodeUIModel(
      bleMacAddress: 'AA:BB:CC:00:00:01',
      status: status,
      modelNumber: 'M60',
      rssi: -40,
      alMacAddress: alMac,
    );

/// The [i]th of several distinct nodes, for sessions with more than one.
/// Its AL MAC's normalized key is [_keyN].
AddNodesNodeUIModel _nodeN(int i,
        {OnboardingNodeStatus status = OnboardingNodeStatus.onboarded}) =>
    AddNodesNodeUIModel(
      bleMacAddress: 'AA:BB:CC:00:01:0$i',
      status: status,
      modelNumber: 'M60',
      alMacAddress: 'aa:bb:cc:00:02:0$i',
    );

String _keyN(int i) => 'AABBCC00020$i';

/// Which page's flow a test drives. PnP's by default, the behaviour every test
/// before #2012 pins; the topology's group switches it.
AddNodesEntry _entry = AddNodesEntry.pnp;

AutoDisposeFamilyNotifierProvider<AddNodesNotifier, AddNodesState,
    AddNodesEntry> get _flow => addNodesProvider(_entry);

const _idle = OnboardingSessionUIModel(
  status: OnboardingSessionStatus.idle,
  result: OnboardingSessionResult.none,
  session: 0,
);

void main() {
  setUpAll(() => registerFallbackValue(const <String>[]));

  late MockAddNodesService service;
  late _RecordingDevicesDataNotifier devices;

  /// The tab's storage of the sessions it started (#2072), shared by every
  /// container of a test, as a reload shares the tab's.
  late MemoryAddNodesOwnSessionsStore tab;

  /// The app's other tabs (#2072): none follows anything unless a test says.
  late FakeAddNodesTabChannel tabs;

  setUp(() {
    service = MockAddNodesService();
    devices = _RecordingDevicesDataNotifier();
    tab = MemoryAddNodesOwnSessionsStore();
    tabs = FakeAddNodesTabChannel();
    when(() => service.stop()).thenAnswer((_) async {});
    // DataElements has no model for a joined node unless a test says so.
    when(() => service.fetchJoinedNodeModels(any()))
        .thenAnswer((_) async => const {});
  });

  /// What the tab holds for the session counted [session], or null.
  AddNodesOwnSession? kept(int session) {
    final raw = tab.value;
    if (raw == null) return null;
    for (final json in jsonDecode(raw) as List) {
      final own = AddNodesOwnSession.fromJson(json);
      if (own?.session == session) return own;
    }
    return null;
  }

  /// Puts [sessions] in the tab, as a page before a reload would have.
  void seed(List<AddNodesOwnSession> sessions) =>
      tab.value = jsonEncode([for (final s in sessions) s.toJson()]);

  /// A container whose waits are a millisecond, so a test runs the real loops
  /// without sitting through them.
  ProviderContainer createContainer({
    Duration perNodeLimit = const Duration(seconds: 2),
    Duration joinLimit = const Duration(milliseconds: 200),
    Duration scanLimit = const Duration(seconds: 2),
    Duration stopWaitLimit = const Duration(seconds: 2),
    UspMutationLock? lock,
    bool openPage = true,
  }) {
    final container = ProviderContainer(overrides: [
      addNodesServiceProvider.overrideWithValue(service),
      uspMutationLockProvider.overrideWithValue(lock ?? UspMutationLock()),
      addNodesTimingsProvider.overrideWithValue(AddNodesTimings(
        pollInterval: const Duration(milliseconds: 1),
        perNodeLimit: perNodeLimit,
        joinLimit: joinLimit,
        scanLimit: scanLimit,
        stopWaitLimit: stopWaitLimit,
      )),
      devicesDataProvider.overrideWith(() => devices),
      addNodesOwnSessionsStoreProvider.overrideWithValue(tab),
      addNodesTabChannelProvider.overrideWithValue(tabs),
    ]);
    // Keep the autoDispose notifier alive across awaits. A test that leaves the
    // page and opens it again in the same app listens itself instead.
    if (openPage) container.listen(_flow, (_, __) {});
    addTearDown(container.dispose);
    return container;
  }

  /// The session reads, one per call, the last one repeating.
  void feedSessions(List<OnboardingSessionUIModel> reads) {
    var i = 0;
    when(() => service.fetchSession()).thenAnswer((_) async {
      final read = reads[i < reads.length ? i : reads.length - 1];
      i++;
      return read;
    });
  }

  /// Waits until the flow reaches [phase] or the wait runs out.
  Future<AddNodesState> settleOn(
    ProviderContainer container,
    AddNodesPhase phase, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (container.read(_flow).phase != phase) {
      if (DateTime.now().isAfter(deadline)) {
        fail('the flow never reached ${phase.name}; it is '
            '${container.read(_flow).phase.name}');
      }
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    return container.read(_flow);
  }

  group('AddNodesNotifier - entry', () {
    test('an idle router that never ran a session is ready', () async {
      feedSessions([_idle]);
      final container = createContainer();

      expect(container.read(_flow).phase, AddNodesPhase.checking);
      await settleOn(container, AddNodesPhase.ready);
    });

    test('a finished session from earlier is ready, not busy', () async {
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.success,
            session: 900),
      ]);
      final container = createContainer();

      await settleOn(container, AddNodesPhase.ready);
    });

    test('a session someone else started is busy before anything is offered',
        () async {
      // The pairing button pressed on the controller.
      feedSessions([
        _session(
            status: OnboardingSessionStatus.scanning,
            result: OnboardingSessionResult.started,
            session: 900),
      ]);
      final container = createContainer();

      final state = await settleOn(container, AddNodesPhase.busy);
      expect(state.canStart, isFalse);
    });

    test('a router that cannot run a session is unavailable', () async {
      for (final result in [
        OnboardingSessionResult.backendUnavailable,
        OnboardingSessionResult.unsupportedRole,
      ]) {
        feedSessions([_session(result: result)]);
        final container = createContainer();

        await settleOn(container, AddNodesPhase.unavailable);
        container.dispose();
      }
    });

    test('a failed read on entry keeps the error to show', () async {
      when(() => service.fetchSession()).thenThrow(const ConnectivityError());
      final container = createContainer();

      final state = await settleOn(container, AddNodesPhase.loadFailed);
      expect(state.error, isA<ConnectivityError>());
    });

    test('recheck reads the router again', () async {
      feedSessions([
        _session(
            status: OnboardingSessionStatus.onboarding,
            result: OnboardingSessionResult.started,
            session: 900),
        _idle,
      ]);
      final container = createContainer();
      await settleOn(container, AddNodesPhase.busy);

      await container.read(_flow.notifier).recheck();

      expect(container.read(_flow).phase, AddNodesPhase.ready);
    });
  });

  group('AddNodesNotifier - start', () {
    Future<ProviderContainer> readyContainer({
      Duration perNodeLimit = const Duration(seconds: 2),
      Duration joinLimit = const Duration(milliseconds: 200),
      UspMutationLock? lock,
    }) async {
      feedSessions([_idle]);
      final container = createContainer(
          perNodeLimit: perNodeLimit, joinLimit: joinLimit, lock: lock);
      await settleOn(container, AddNodesPhase.ready);
      return container;
    }

    test('busy on Start() means another session got there first', () async {
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.busy);

      await container.read(_flow.notifier).start();

      expect(container.read(_flow).phase, AddNodesPhase.busy);
    });

    test('a router that refuses Start() is unavailable', () async {
      for (final refusal in [
        OnboardingStartResult.unsupportedRole,
        OnboardingStartResult.backendUnavailable,
      ]) {
        final container = await readyContainer();
        when(() => service.start()).thenAnswer((_) async => refusal);

        await container.read(_flow.notifier).start();

        expect(container.read(_flow).phase, AddNodesPhase.unavailable,
            reason: refusal.name);
        container.dispose();
      }
    });

    test('a failed Start() keeps the error and lets the user try again',
        () async {
      final container = await readyContainer();
      when(() => service.start()).thenThrow(const UnexpectedError());

      await container.read(_flow.notifier).start();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.failed);
      expect(state.error, isA<UnexpectedError>());
      expect(state.canStart, isTrue);
    });

    test('a Start() the mutation lock gives up on fails as a timeout',
        () async {
      // #1831: the lock raises its timeout as a `TimeoutError`, so this lands
      // on the `on ServiceError` arm with every other failure. The router may
      // have started a session, and no Stop() goes out for it: with no answer
      // it cannot be told from one the pairing button started.
      final container = await readyContainer(lock: ShortWindowLock());
      when(() => service.start())
          .thenAnswer((_) => Completer<OnboardingStartResult>().future);

      await container.read(_flow.notifier).start();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.failed);
      expect(state.error, isA<TimeoutError>(),
          reason: 'the view words a TimeoutError as "timed out"');
      expect(state.canStart, isTrue);
      verifyNever(() => service.stop());
    });

    test('a session is followed through its phases to a joined node', () async {
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      final phases = <AddNodesPhase>[];
      container.listen(_flow, (_, next) => phases.add(next.phase));
      feedSessions([
        _session(
            status: OnboardingSessionStatus.scanning,
            result: OnboardingSessionResult.started,
            session: 1450),
        _session(
            status: OnboardingSessionStatus.onboarding,
            result: OnboardingSessionResult.started,
            session: 1450,
            nodes: [_node(status: OnboardingNodeStatus.onboarding)]),
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.success,
            session: 1450,
            nodes: [_node()]),
      ]);
      // Listed with its parent on the second read, as a node is a few seconds
      // after the session ends.
      var joinReads = 0;
      when(() => service.fetchJoinedNodes(any()))
          .thenAnswer((_) async => ++joinReads < 2 ? <String>{} : {_alMacKey});

      await container.read(_flow.notifier).start();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.joined);
      expect(state.joinedNodeKeys, {_alMacKey});
      expect(state.sessionResult, OnboardingSessionResult.success);
      // The phases walked, in order. A join publishes new joinedNodeKeys in the
      // same joining phase (#1738), which the listener sees as a second entry.
      final walked = [
        for (var i = 0; i < phases.length; i++)
          if (i == 0 || phases[i] != phases[i - 1]) phases[i],
      ];
      expect(walked, [
        AddNodesPhase.starting,
        AddNodesPhase.searching,
        AddNodesPhase.onboarding,
        AddNodesPhase.joining,
        AddNodesPhase.joined,
      ]);
      verify(() => service.fetchJoinedNodes([_alMac])).called(2);
      expect(devices.refetches, 1,
          reason: 'a Hosts push can draw the new node as a client before it '
              'is in DataElements; the flow reads the topology again');
    });

    test('a session that found nothing says so', () async {
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.noDevicesFound,
            session: 1450),
      ]);

      await container.read(_flow.notifier).start();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.noNodesFound);
      expect(state.canStart, isTrue);
      verifyNever(() => service.fetchJoinedNodes(any()));
    });

    test('a session that failed with no node to wait for is failed', () async {
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.failed,
            session: 1450,
            nodes: [
              _node(status: OnboardingNodeStatus.failedConnect, alMac: null)
            ]),
      ]);

      await container.read(_flow.notifier).start();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.failed);
      expect(state.sessionResult, OnboardingSessionResult.failed);
      expect(state.error, isNull);
      verifyNever(() => service.fetchJoinedNodes(any()));
    });

    test('a node the session timed out on is still waited for', () async {
      // The firmware corrects a late joiner to onboarded, and DataElements can
      // list it first.
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.timedOut,
            session: 1450,
            nodes: [_node(status: OnboardingNodeStatus.failedWps)]),
      ]);
      when(() => service.fetchJoinedNodes(any()))
          .thenAnswer((_) async => {_alMacKey});

      await container.read(_flow.notifier).start();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.joined);
      expect(state.sessionResult, OnboardingSessionResult.timedOut);
    });

    test('a node that never appears is failed once the wait runs out',
        () async {
      final container =
          await readyContainer(joinLimit: const Duration(milliseconds: 30));
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.success,
            session: 1450,
            nodes: [_node()]),
      ]);
      when(() => service.fetchJoinedNodes(any()))
          .thenAnswer((_) async => <String>{});

      await container.read(_flow.notifier).start();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.failed);
      expect(state.sessionResult, OnboardingSessionResult.success,
          reason: 'the page can then say the node may still come online, '
              'rather than that adding it failed');
      expect(devices.refetches, 0);
    });

    test('onboarded with no AL MAC takes the session at its word', () async {
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.success,
            session: 1450,
            nodes: [_node(alMac: null)]),
      ]);

      await container.read(_flow.notifier).start();

      expect(container.read(_flow).phase, AddNodesPhase.joined);
      verifyNever(() => service.fetchJoinedNodes(any()));
      expect(devices.refetches, 1);
    });

    test('a node seen once stays joined when a later read misses it', () async {
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      const second = 'aa:bb:cc:00:00:04';
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.success,
            session: 1450,
            nodes: [
              _node(),
              const AddNodesNodeUIModel(
                bleMacAddress: 'AA:BB:CC:00:00:03',
                status: OnboardingNodeStatus.onboarded,
                alMacAddress: second,
              ),
            ]),
      ]);
      // The first node shows, drops out while re-associating, and the second
      // shows after it.
      final reads = <Set<String>>[
        {_alMacKey},
        <String>{},
        {'AABBCC000004'},
      ];
      var i = 0;
      when(() => service.fetchJoinedNodes(any()))
          .thenAnswer((_) async => reads[i < reads.length ? i++ : 2]);

      await container.read(_flow.notifier).start();

      expect(container.read(_flow).joinedNodeKeys, {_alMacKey, 'AABBCC000004'});
    });

    test('a read that fails mid-session is read again', () async {
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      var reads = 0;
      when(() => service.fetchSession()).thenAnswer((_) async {
        reads++;
        if (reads == 1) throw const NetworkError();
        return _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.noDevicesFound,
            session: 1450);
      });

      await container.read(_flow.notifier).start();

      expect(container.read(_flow).phase, AddNodesPhase.noNodesFound);
    });

    // usp-codegen 0.19.0: a row missing a required leaf fails the whole read
    // with 9998, which the service maps to InvalidInputError. Firmware that
    // drops a leaf drops it on every read, so these pin what a *persistent* one
    // does to each of the three reads. The notifier never looks inside the
    // error, so one value stands for either model's: BleOnboarding's node rows
    // or DataElementsNetwork's child rows.
    const missingLeaf = InvalidInputError(
        code: 9998, detail: 'Required fields missing from response');

    test('a missing leaf on entry shows the read as failed', () async {
      // The same path as any failed entry read (see "a failed read on entry
      // keeps the error to show"): the entry read handles every ServiceError
      // alike. Kept to record that a 9998 lands there too, with its code.
      when(() => service.fetchSession()).thenThrow(missingLeaf);
      final container = createContainer();

      final state = await settleOn(container, AddNodesPhase.loadFailed);

      expect(state.error, missingLeaf);
    });

    test('a missing leaf while following keeps reading until the limit',
        () async {
      final container =
          await readyContainer(perNodeLimit: const Duration(milliseconds: 30));
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      when(() => service.fetchSession()).thenThrow(missingLeaf);
      // Count only the reads that follow the session, not the one on entry.
      clearInteractions(service);

      await container.read(_flow.notifier).start();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.failed);
      expect(state.error, isNull,
          reason:
              'the read error is retried as transient, and the page ends on '
              'the session limit with each node\'s outcome, not on an error '
              '(#1738)');
      expect(verify(() => service.fetchSession()).callCount, greaterThan(1),
          reason: 'it read again rather than failing on the first error');
      verify(() => service.stop()).called(1);
    });

    test(
        'a missing leaf while waiting for the node keeps reading until the '
        'join limit', () async {
      final container =
          await readyContainer(joinLimit: const Duration(milliseconds: 30));
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.success,
            session: 1450,
            nodes: [_node()]),
      ]);
      when(() => service.fetchJoinedNodes(any())).thenThrow(missingLeaf);

      await container.read(_flow.notifier).start();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.failed);
      expect(state.error, isNull,
          reason: 'the page shows troubleshooting steps, not the read error');
      // Without this the test cannot tell "read again until the limit" from
      // "gave up on the first error": both end failed, with no error.
      expect(verify(() => service.fetchJoinedNodes(any())).callCount,
          greaterThan(1),
          reason: 'it read again rather than failing on the first error');
    });

    test('a session that partly succeeded waits for its onboarded node',
        () async {
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.partial,
            session: 1450,
            nodes: [
              _node(),
              _node(status: OnboardingNodeStatus.failedConnect, alMac: null),
            ]),
      ]);
      when(() => service.fetchJoinedNodes(any()))
          .thenAnswer((_) async => {_alMacKey});

      await container.read(_flow.notifier).start();

      final state = container.read(_flow);
      // One joined and one failed to connect: some, not all (#1738).
      expect(state.phase, AddNodesPhase.partial);
      expect(state.sessionResult, OnboardingSessionResult.partial);
      // Only the node that reached the backhaul is waited for; the one the
      // controller never connected to has no AL MAC to look for.
      verify(() => service.fetchJoinedNodes([_alMac])).called(1);
    });

    test('a session that partly succeeded with no AL MAC takes its word',
        () async {
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.partial,
            session: 1450,
            nodes: [
              _node(alMac: null),
              _node(status: OnboardingNodeStatus.failedConnect, alMac: null),
            ]),
      ]);

      await container.read(_flow.notifier).start();

      // Onboarded on the session's word, the other failed to connect.
      expect(container.read(_flow).phase, AddNodesPhase.partial);
      verifyNever(() => service.fetchJoinedNodes(any()));
      expect(devices.refetches, 1);
    });

    test('each node that joins refreshes the topology, not the last one only',
        () async {
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      const second = 'aa:bb:cc:00:00:04';
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.success,
            session: 1450,
            nodes: [
              _node(),
              const AddNodesNodeUIModel(
                bleMacAddress: 'AA:BB:CC:00:00:03',
                status: OnboardingNodeStatus.onboarded,
                alMacAddress: second,
              ),
            ]),
      ]);
      // The first node is listed straight away, the second never within the
      // wait. The phase stays joining throughout (#1738), and leaving disposes
      // the flow before the second can arrive.
      when(() => service.fetchJoinedNodes(any()))
          .thenAnswer((_) async => {_alMacKey});

      unawaited(container.read(_flow.notifier).start());
      await settleOn(container, AddNodesPhase.joining);
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (container.read(_flow).joinedNodeKeys.isEmpty) {
        if (DateTime.now().isAfter(deadline)) fail('no node ever joined');
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }

      expect(container.read(_flow).phase, AddNodesPhase.joining);
      expect(devices.refetches, 1,
          reason: 'refreshed on the first join, while the page still waits');
    });

    test('a second node that joins later refreshes the topology again',
        () async {
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      const second = 'aa:bb:cc:00:00:04';
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.success,
            session: 1450,
            nodes: [
              _node(),
              const AddNodesNodeUIModel(
                bleMacAddress: 'AA:BB:CC:00:00:03',
                status: OnboardingNodeStatus.onboarded,
                alMacAddress: second,
              ),
            ]),
      ]);
      final reads = <Set<String>>[
        {_alMacKey},
        {_alMacKey},
        {_alMacKey, 'AABBCC000004'},
      ];
      var i = 0;
      when(() => service.fetchJoinedNodes(any()))
          .thenAnswer((_) async => reads[i < reads.length ? i++ : 2]);

      await container.read(_flow.notifier).start();

      expect(container.read(_flow).joinedNodeKeys, {_alMacKey, 'AABBCC000004'});
      expect(devices.refetches, 2,
          reason: 'one per join; a read that adds nobody refreshes nothing');
    });

    test('a session counter that moves means someone else took over', () async {
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.scanning,
            result: OnboardingSessionResult.started,
            session: 1450),
        // The pairing button, pressed after ours ended and a new one began.
        _session(
            status: OnboardingSessionStatus.scanning,
            result: OnboardingSessionResult.started,
            session: 1600),
      ]);

      await container.read(_flow.notifier).start();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.failed);
      expect(state.sessionResult, isNull);
      verifyNever(() => service.stop());
    });

    test('a session stopped elsewhere is cancelled', () async {
      final container = await readyContainer();
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.scanning,
            result: OnboardingSessionResult.started,
            session: 1450),
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.cancelled,
            session: 1450),
      ]);

      await container.read(_flow.notifier).start();

      expect(container.read(_flow).phase, AddNodesPhase.cancelled);
    });

    test('a session that never ends is stopped at the limit', () async {
      final container =
          await readyContainer(perNodeLimit: const Duration(milliseconds: 30));
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.onboarding,
            result: OnboardingSessionResult.started,
            session: 1450),
      ]);

      await container.read(_flow.notifier).start();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.failed);
      expect(state.error, isNull,
          reason: 'the outcomes say what happened; "timed out" no longer does '
              '(#1738)');
      verify(() => service.stop()).called(1);
      expect(kept(1450)!.stopped, isTrue,
          reason: 'a page opened while it winds down knows it (#2072)');
    });

    group('the session limit, per node found (#1738)', () {
      test(
          'grows with the nodes found, so three nodes are not cut off at one '
          'node\'s limit', () async {
        // 40 ms per node: three found makes 120 ms. The session ends at about
        // 60 ms, past one node's limit and inside three's.
        final container = await readyContainer(
            perNodeLimit: const Duration(milliseconds: 40));
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        final onboarding = _session(
            status: OnboardingSessionStatus.onboarding,
            result: OnboardingSessionResult.started,
            session: 1450,
            nodes: [
              _nodeN(1, status: OnboardingNodeStatus.onboarding),
              _nodeN(2, status: OnboardingNodeStatus.pending),
              _nodeN(3, status: OnboardingNodeStatus.pending),
            ]);
        final ended = clock.now().add(const Duration(milliseconds: 60));
        when(() => service.fetchSession()).thenAnswer((_) async =>
            clock.now().isBefore(ended)
                ? onboarding
                : _session(
                    status: OnboardingSessionStatus.complete,
                    result: OnboardingSessionResult.success,
                    session: 1450,
                    nodes: [_nodeN(1), _nodeN(2), _nodeN(3)]));
        when(() => service.fetchJoinedNodes(any()))
            .thenAnswer((_) async => {_keyN(1), _keyN(2), _keyN(3)});

        await container.read(_flow.notifier).start();

        expect(container.read(_flow).phase, AddNodesPhase.joined);
        verifyNever(() => service.stop());
      });

      test(
          'at the limit, stops the session and waits for the nodes that may '
          'still join, rather than failing them all', () async {
        final container = await readyContainer(
            perNodeLimit: const Duration(milliseconds: 30));
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        // Never ends on its own: one onboarded, one still onboarding, one not
        // reached.
        feedSessions([
          _session(
              status: OnboardingSessionStatus.onboarding,
              result: OnboardingSessionResult.started,
              session: 1450,
              nodes: [
                _nodeN(1),
                _nodeN(2, status: OnboardingNodeStatus.onboarding),
                _nodeN(3, status: OnboardingNodeStatus.pending),
              ]),
        ]);
        when(() => service.fetchJoinedNodes(any()))
            .thenAnswer((_) async => {_keyN(1)});

        await container.read(_flow.notifier).start();

        final state = container.read(_flow);
        verify(() => service.stop()).called(1);
        expect(state.phase, AddNodesPhase.partial,
            reason: 'the onboarded node joined, so not all of them failed');
        expect(state.nodes.map(state.outcomeFor).toList(), [
          AddNodesNodeOutcome.added,
          AddNodesNodeOutcome.failed,
          AddNodesNodeOutcome.notTried,
        ]);
        expect(state.interruptedNodes, {_nodeN(2).bleMacAddress});
      });

      test(
          'a node stopped at the limit stays failed, whatever the router '
          'writes after Stop()', () async {
        final container = await readyContainer(
            perNodeLimit: const Duration(milliseconds: 30));
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        feedSessions([
          _session(
              status: OnboardingSessionStatus.onboarding,
              result: OnboardingSessionResult.started,
              session: 1450,
              nodes: [_nodeN(1, status: OnboardingNodeStatus.onboarding)]),
        ]);
        when(() => service.fetchJoinedNodes(any()))
            .thenAnswer((_) async => <String>{});

        await container.read(_flow.notifier).start();

        final state = container.read(_flow);
        expect(state.phase, AddNodesPhase.failed);
        expect(
            state.outcomeFor(state.nodes.single), AddNodesNodeOutcome.failed);
        verifyNever(() => service.fetchJoinedNodes(any()));
      });
    });

    group('the result, by every node\'s outcome (#1738)', () {
      Future<AddNodesState> endWith(List<AddNodesNodeUIModel> nodes,
          {Set<String> listed = const {},
          OnboardingSessionResult result =
              OnboardingSessionResult.partial}) async {
        final container = await readyContainer();
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        feedSessions([
          _session(
              status: OnboardingSessionStatus.complete,
              result: result,
              session: 1450,
              nodes: nodes),
        ]);
        when(() => service.fetchJoinedNodes(any()))
            .thenAnswer((_) async => listed);
        await container.read(_flow.notifier).start();
        return container.read(_flow);
      }

      test('all added is joined', () async {
        final state = await endWith([_nodeN(1), _nodeN(2)],
            listed: {_keyN(1), _keyN(2)},
            result: OnboardingSessionResult.success);
        expect(state.phase, AddNodesPhase.joined);
      });

      test('some added and one never reached is partial: it can be tried again',
          () async {
        final state = await endWith(
            [_nodeN(1), _nodeN(2, status: OnboardingNodeStatus.pending)],
            listed: {_keyN(1)});
        expect(state.phase, AddNodesPhase.partial);
        expect(state.canStart, isTrue);
      });

      test('none added is failed, with each node\'s reason on it', () async {
        final state = await endWith([
          _nodeN(1, status: OnboardingNodeStatus.failedConnect),
          _nodeN(2, status: OnboardingNodeStatus.failedWps),
        ], result: OnboardingSessionResult.failed);
        expect(state.phase, AddNodesPhase.failed);
        expect(state.error, isNull);
        expect(state.nodes.map(state.outcomeFor),
            everyElement(AddNodesNodeOutcome.failed));
      });

      test('stays joining through the wait, so the result is shown once',
          () async {
        final container =
            await readyContainer(joinLimit: const Duration(milliseconds: 200));
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        feedSessions([
          _session(
              status: OnboardingSessionStatus.complete,
              result: OnboardingSessionResult.success,
              session: 1450,
              nodes: [_nodeN(1), _nodeN(2)]),
        ]);
        // The first appears at once, the second only on the fourth read.
        var reads = 0;
        when(() => service.fetchJoinedNodes(any())).thenAnswer(
            (_) async => ++reads < 4 ? {_keyN(1)} : {_keyN(1), _keyN(2)});
        final phases = <AddNodesPhase>[];
        container.listen(_flow, (_, next) => phases.add(next.phase));

        await container.read(_flow.notifier).start();

        expect(phases.where((p) => p == AddNodesPhase.joined), hasLength(1),
            reason: 'one result, published once at the end');
        expect(phases.last, AddNodesPhase.joined);
        expect(phases.indexOf(AddNodesPhase.joined),
            greaterThan(phases.lastIndexOf(AddNodesPhase.joining)),
            reason: 'never joined before the wait was over');
      });
    });

    test('start does nothing while a session is running', () async {
      final container = await readyContainer();
      final gate = Completer<OnboardingStartResult>();
      when(() => service.start()).thenAnswer((_) => gate.future);

      unawaited(container.read(_flow.notifier).start());
      await Future<void>.delayed(Duration.zero);
      await container.read(_flow.notifier).start();

      verify(() => service.start()).called(1);
      gate.complete(OnboardingStartResult.busy);
    });

    test('no service to start with is failed, not thrown', () async {
      feedSessions([_idle]);
      // Defensive, to match the entry read: in the app this does not happen.
      // The service provider reads the USP client once and keeps it, and the
      // entry read has already built it by the time Start can be pressed. The
      // override below rebuilds it on demand, which only a test can do.
      final available = StateProvider<bool>((ref) => true);
      final container = ProviderContainer(overrides: [
        addNodesServiceProvider.overrideWith((ref) {
          if (!ref.watch(available)) throw const ServiceNotInitializedError();
          return service;
        }),
        uspMutationLockProvider.overrideWithValue(UspMutationLock()),
      ]);
      addTearDown(container.dispose);
      container.listen(_flow, (_, __) {});
      await settleOn(container, AddNodesPhase.ready);
      container.read(available.notifier).state = false;

      await container.read(_flow.notifier).start();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.failed);
      expect(state.error, isA<ServiceNotInitializedError>());
      verifyNever(() => service.start());
    });

    // #2120: a row shows its node's model once known, and the motion draws
    // the first model the session learnt.
    group('models (#2120)', () {
      AddNodesNodeUIModel nodeAt(
        String last, {
        required OnboardingNodeStatus status,
        String? model,
      }) =>
          AddNodesNodeUIModel(
            bleMacAddress: 'AA:BB:CC:00:00:$last',
            status: status,
            modelNumber: model,
            alMacAddress: 'aa:bb:cc:00:10:$last',
          );
      String keyAt(String last) => 'AABBCC0010$last';

      test('a model once read is kept when the router rewrites its table',
          () async {
        final container = await readyContainer();
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        final models = <String?>[];
        container.listen(_flow, (_, next) {
          if (next.nodes.isNotEmpty) models.add(next.nodes.single.modelNumber);
        });
        feedSessions([
          _session(
              status: OnboardingSessionStatus.onboarding,
              result: OnboardingSessionResult.started,
              session: 1450,
              nodes: [nodeAt('01', status: OnboardingNodeStatus.onboarding)]),
          _session(
              status: OnboardingSessionStatus.onboarding,
              result: OnboardingSessionResult.started,
              session: 1450,
              nodes: [
                nodeAt('01',
                    status: OnboardingNodeStatus.onboarding, model: 'M62'),
              ]),
          // The table cleared and rewritten: the row is back without it.
          _session(
              status: OnboardingSessionStatus.onboarding,
              result: OnboardingSessionResult.started,
              session: 1450,
              nodes: [nodeAt('01', status: OnboardingNodeStatus.onboarding)]),
          _session(
              status: OnboardingSessionStatus.complete,
              result: OnboardingSessionResult.success,
              session: 1450,
              nodes: [nodeAt('01', status: OnboardingNodeStatus.onboarded)]),
        ]);
        when(() => service.fetchJoinedNodes(any()))
            .thenAnswer((_) async => {keyAt('01')});

        await container.read(_flow.notifier).start();

        expect(models.first, isNull, reason: 'not read yet');
        final since = models.indexOf('M62');
        expect(since, isNonNegative, reason: '$models');
        expect(models.sublist(since), everyElement('M62'),
            reason: 'kept from the read on: $models');
        expect(container.read(_flow).phase, AddNodesPhase.joined);
        verifyNever(() => service.fetchJoinedNodeModels(any()));
      });

      test('the motion draws the first model learnt, and keeps it', () async {
        final container = await readyContainer();
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        final sceneModels = <String?>[];
        container.listen(_flow, (_, next) => sceneModels.add(next.sceneModel));
        feedSessions([
          _session(
              status: OnboardingSessionStatus.onboarding,
              result: OnboardingSessionResult.started,
              session: 1450,
              nodes: [
                nodeAt('01', status: OnboardingNodeStatus.onboarding),
                nodeAt('03', status: OnboardingNodeStatus.pending),
              ]),
          // The first node fails before its model is read; the second's is.
          _session(
              status: OnboardingSessionStatus.onboarding,
              result: OnboardingSessionResult.started,
              session: 1450,
              nodes: [
                nodeAt('01', status: OnboardingNodeStatus.failedConnect),
                nodeAt('03',
                    status: OnboardingNodeStatus.onboarding, model: 'M61'),
              ]),
          // A later model, of the same node or another, changes nothing.
          _session(
              status: OnboardingSessionStatus.complete,
              result: OnboardingSessionResult.success,
              session: 1450,
              nodes: [
                nodeAt('01',
                    status: OnboardingNodeStatus.failedConnect, model: 'M62'),
                nodeAt('03',
                    status: OnboardingNodeStatus.onboarded, model: 'M61'),
              ]),
        ]);
        when(() => service.fetchJoinedNodes(any()))
            .thenAnswer((_) async => {keyAt('03')});

        await container.read(_flow.notifier).start();

        final first = sceneModels.indexWhere((m) => m != null);
        expect(sceneModels.take(first), everyElement(isNull));
        expect(sceneModels.sublist(first), everyElement('M61'),
            reason: '$sceneModels');
      });

      test('a model first read as the session ends is the motion\'s too',
          () async {
        final container = await readyContainer();
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        feedSessions([
          _session(
              status: OnboardingSessionStatus.onboarding,
              result: OnboardingSessionResult.started,
              session: 1450,
              nodes: [nodeAt('01', status: OnboardingNodeStatus.onboarding)]),
          // The read that ends the session is the first with a model.
          _session(
              status: OnboardingSessionStatus.complete,
              result: OnboardingSessionResult.success,
              session: 1450,
              nodes: [
                nodeAt('01',
                    status: OnboardingNodeStatus.onboarded, model: 'M62'),
              ]),
        ]);
        when(() => service.fetchJoinedNodes(any()))
            .thenAnswer((_) async => <String>{});

        unawaited(container.read(_flow.notifier).start());
        await settleOn(container, AddNodesPhase.joining);

        expect(container.read(_flow).nodes.single.modelNumber, 'M62');
        expect(container.read(_flow).sceneModel, 'M62');
      });

      test('a node that joined with no model takes the one DataElements lists',
          () async {
        final container = await readyContainer();
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        feedSessions([
          _session(
              status: OnboardingSessionStatus.complete,
              result: OnboardingSessionResult.success,
              session: 1450,
              nodes: [nodeAt('01', status: OnboardingNodeStatus.onboarded)]),
        ]);
        when(() => service.fetchJoinedNodes(any()))
            .thenAnswer((_) async => {keyAt('01')});
        when(() => service.fetchJoinedNodeModels(any()))
            .thenAnswer((_) async => {keyAt('01'): 'M62-US'});

        await container.read(_flow.notifier).start();

        final state = container.read(_flow);
        expect(state.phase, AddNodesPhase.joined);
        expect(state.nodes.single.joinedModel, 'M62-US');
        expect(state.nodes.single.imageModel, 'M62-US');
        expect(state.nodes.single.modelNumber, isNull,
            reason: 'the image takes it, the title does not');
        expect(state.sceneModel, 'M62-US');
        verify(() => service.fetchJoinedNodeModels(['aa:bb:cc:00:10:01']))
            .called(1);
      });

      test('a failed read of the models leaves the rows as they were',
          () async {
        final container = await readyContainer();
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        feedSessions([
          _session(
              status: OnboardingSessionStatus.complete,
              result: OnboardingSessionResult.success,
              session: 1450,
              nodes: [nodeAt('01', status: OnboardingNodeStatus.onboarded)]),
        ]);
        when(() => service.fetchJoinedNodes(any()))
            .thenAnswer((_) async => {keyAt('01')});
        when(() => service.fetchJoinedNodeModels(any()))
            .thenThrow(const NetworkError());

        await container.read(_flow.notifier).start();

        final state = container.read(_flow);
        expect(state.phase, AddNodesPhase.joined,
            reason: 'only the image depends on it');
        expect(state.nodes.single.imageModel, isNull);
      });

      test('the DataElements fill leaves a scene model already learnt',
          () async {
        final container = await readyContainer();
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        feedSessions([
          _session(
              status: OnboardingSessionStatus.complete,
              result: OnboardingSessionResult.success,
              session: 1450,
              nodes: [
                nodeAt('01',
                    status: OnboardingNodeStatus.onboarded, model: 'M61'),
                nodeAt('03', status: OnboardingNodeStatus.onboarded),
              ]),
        ]);
        when(() => service.fetchJoinedNodes(any()))
            .thenAnswer((_) async => {keyAt('01'), keyAt('03')});
        when(() => service.fetchJoinedNodeModels(any()))
            .thenAnswer((_) async => {keyAt('03'): 'M62-US'});

        await container.read(_flow.notifier).start();

        final state = container.read(_flow);
        expect(state.nodes[1].joinedModel, 'M62-US');
        expect(state.sceneModel, 'M61', reason: 'the first one learnt stays');
      });

      test('a model is kept whatever case the router spells the MAC in',
          () async {
        final container = await readyContainer();
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        AddNodesNodeUIModel spelt(String mac, {String? model}) =>
            AddNodesNodeUIModel(
              bleMacAddress: mac,
              status: OnboardingNodeStatus.onboarding,
              modelNumber: model,
            );
        final models = <String?>[];
        container.listen(_flow, (_, next) {
          if (next.nodes.isNotEmpty) models.add(next.nodes.single.modelNumber);
        });
        feedSessions([
          _session(
              status: OnboardingSessionStatus.onboarding,
              result: OnboardingSessionResult.started,
              session: 1450,
              nodes: [spelt('aa:bb:cc:00:00:61', model: 'M62')]),
          _session(
              status: OnboardingSessionStatus.onboarding,
              result: OnboardingSessionResult.started,
              session: 1450,
              nodes: [spelt('AA:BB:CC:00:00:61')]),
          _session(
              status: OnboardingSessionStatus.complete,
              result: OnboardingSessionResult.failed,
              session: 1450,
              nodes: [spelt('AA:BB:CC:00:00:61')]),
        ]);

        await container.read(_flow.notifier).start();

        expect(models.skip(1), everyElement('M62'), reason: '$models');
      });

      test('rows with no BLE MAC do not share a model', () async {
        final container = await readyContainer();
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        feedSessions([
          _session(
              status: OnboardingSessionStatus.onboarding,
              result: OnboardingSessionResult.started,
              session: 1450,
              nodes: const [
                AddNodesNodeUIModel(
                    bleMacAddress: '',
                    status: OnboardingNodeStatus.onboarding,
                    modelNumber: 'LN12'),
                AddNodesNodeUIModel(
                    bleMacAddress: '', status: OnboardingNodeStatus.pending),
              ]),
        ]);

        unawaited(container.read(_flow.notifier).start());
        await settleOn(container, AddNodesPhase.onboarding);

        expect(container.read(_flow).nodes.map((n) => n.modelNumber),
            ['LN12', null]);
      });
    });
  });

  group('AddNodesNotifier - stop', () {
    group('before Start() has answered', () {
      /// A flow in [AddNodesPhase.starting], its `Start()` held until [answer].
      Future<(ProviderContainer, Completer<OnboardingStartResult>)>
          startingContainer() async {
        feedSessions([
          _idle,
          _session(
              status: OnboardingSessionStatus.scanning,
              result: OnboardingSessionResult.started,
              session: 1450),
        ]);
        final container = createContainer();
        await settleOn(container, AddNodesPhase.ready);
        final answer = Completer<OnboardingStartResult>();
        when(() => service.start()).thenAnswer((_) => answer.future);
        unawaited(container.read(_flow.notifier).start());
        await settleOn(container, AddNodesPhase.starting);
        return (container, answer);
      }

      test('leaving then Busy stops nothing', () async {
        final (container, answer) = await startingContainer();

        container.dispose();
        answer.complete(OnboardingStartResult.busy);
        await Future<void>.delayed(const Duration(milliseconds: 5));

        verifyNever(() => service.stop());
      });

      test('leaving then Started stops the session', () async {
        final (container, answer) = await startingContainer();

        container.dispose();
        answer.complete(OnboardingStartResult.started);
        await Future<void>.delayed(const Duration(milliseconds: 5));

        verify(() => service.stop()).called(1);
      });

      test('leaving while Start() waits for the lock sends nothing', () async {
        feedSessions([_idle]);
        final lock = UspMutationLock();
        final container = ProviderContainer(overrides: [
          addNodesServiceProvider.overrideWithValue(service),
          uspMutationLockProvider.overrideWithValue(lock),
          addNodesTimingsProvider.overrideWithValue(
              const AddNodesTimings(pollInterval: Duration(milliseconds: 1))),
          devicesDataProvider.overrideWith(() => devices),
        ]);
        addTearDown(container.dispose);
        container.listen(_flow, (_, __) {});
        await settleOn(container, AddNodesPhase.ready);
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        // Another write holds the lock, so Start() queues behind it.
        final otherWrite = Completer<void>();
        unawaited(lock.withLock(() => otherWrite.future));

        unawaited(container.read(_flow.notifier).start());
        await settleOn(container, AddNodesPhase.starting);
        container.dispose();
        otherWrite.complete();
        await Future<void>.delayed(const Duration(milliseconds: 5));

        verifyNever(() => service.start());
        verifyNever(() => service.stop());
      });
    });

    test('leaving while the new node joins sends no stop', () async {
      feedSessions([
        _idle,
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.success,
            session: 1450,
            nodes: [_node()]),
      ]);
      final container = createContainer(joinLimit: const Duration(seconds: 2));
      await settleOn(container, AddNodesPhase.ready);
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      when(() => service.fetchJoinedNodes(any()))
          .thenAnswer((_) async => <String>{});
      unawaited(container.read(_flow.notifier).start());
      await settleOn(container, AddNodesPhase.joining);

      container.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      verifyNever(() => service.stop());
    });

    test('leaving after another session took over ours sends no stop',
        () async {
      // The one that matters: the running session is the other one.
      feedSessions([
        _idle,
        _session(
            status: OnboardingSessionStatus.scanning,
            result: OnboardingSessionResult.started,
            session: 1450),
        _session(
            status: OnboardingSessionStatus.scanning,
            result: OnboardingSessionResult.started,
            session: 1600),
      ]);
      final container = createContainer();
      await settleOn(container, AddNodesPhase.ready);
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      await container.read(_flow.notifier).start();
      expect(container.read(_flow).phase, AddNodesPhase.failed);

      container.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      verifyNever(() => service.stop());
    });

    test('leaving after a session stopped elsewhere sends no stop', () async {
      feedSessions([
        _idle,
        _session(
            status: OnboardingSessionStatus.scanning,
            result: OnboardingSessionResult.started,
            session: 1450),
        _session(
            status: OnboardingSessionStatus.idle,
            result: OnboardingSessionResult.cancelled,
            session: 1450),
      ]);
      final container = createContainer();
      await settleOn(container, AddNodesPhase.ready);
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      await container.read(_flow.notifier).start();
      expect(container.read(_flow).phase, AddNodesPhase.cancelled);

      container.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      verifyNever(() => service.stop());
    });

    test('leaving the page mid-session stops it', () async {
      feedSessions([
        _idle,
        _session(
            status: OnboardingSessionStatus.onboarding,
            result: OnboardingSessionResult.started,
            session: 1450),
      ]);
      final container = createContainer();
      await settleOn(container, AddNodesPhase.ready);
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      unawaited(container.read(_flow.notifier).start());
      await settleOn(container, AddNodesPhase.onboarding);

      container.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      verify(() => service.stop()).called(1);
    });

    test('leaving the page after the session ended sends no stop', () async {
      feedSessions([_idle]);
      final container = createContainer();
      await settleOn(container, AddNodesPhase.ready);

      container.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      verifyNever(() => service.stop());
    });

    test('a failed stop is logged, not thrown', () async {
      feedSessions([
        _idle,
        _session(
            status: OnboardingSessionStatus.scanning,
            result: OnboardingSessionResult.started,
            session: 1450),
      ]);
      final container = createContainer();
      await settleOn(container, AddNodesPhase.ready);
      when(() => service.start())
          .thenAnswer((_) async => OnboardingStartResult.started);
      when(() => service.stop()).thenThrow(const UnexpectedError());
      unawaited(container.read(_flow.notifier).start());
      await settleOn(container, AddNodesPhase.searching);

      container.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      verify(() => service.stop()).called(1);
    });
  });

  group('AddNodesNotifier - topology (#2012)', () {
    setUp(() => _entry = AddNodesEntry.topology);
    tearDown(() => _entry = AddNodesEntry.pnp);

    const nearMac = 'AA:BB:CC:00:00:11';
    const farMac = 'AA:BB:CC:00:00:13';
    const near = AddNodesNodeUIModel(
        bleMacAddress: nearMac,
        status: OnboardingNodeStatus.pending,
        rssi: -28);
    const far = AddNodesNodeUIModel(
        bleMacAddress: farMac, status: OnboardingNodeStatus.pending, rssi: -63);
    const unread = AddNodesNodeUIModel(
        bleMacAddress: 'AA:BB:CC:00:00:15',
        status: OnboardingNodeStatus.pending);
    // A row of an earlier scan, still in the table while this one runs.
    const stale = AddNodesNodeUIModel(
        bleMacAddress: 'AA:BB:CC:00:00:99',
        status: OnboardingNodeStatus.onboarded,
        alMacAddress: 'aa:bb:cc:00:00:9a');

    const scanSession = 2001;
    final scanning = _session(
        status: OnboardingSessionStatus.scanning,
        result: OnboardingSessionResult.started,
        session: scanSession,
        nodes: const [stale]);
    OnboardingSessionUIModel scanned(List<AddNodesNodeUIModel> nodes,
            {OnboardingSessionResult result =
                OnboardingSessionResult.scanned}) =>
        _session(
            status: OnboardingSessionStatus.complete,
            result: result,
            session: scanSession,
            nodes: nodes);

    Future<ProviderContainer> readyContainer({
      Duration scanLimit = const Duration(seconds: 2),
      Duration perNodeLimit = const Duration(seconds: 2),
    }) async {
      feedSessions([_idle]);
      final container =
          createContainer(scanLimit: scanLimit, perNodeLimit: perNodeLimit);
      await settleOn(container, AddNodesPhase.ready);
      return container;
    }

    Future<ProviderContainer> pickingContainer({
      Duration perNodeLimit = const Duration(seconds: 2),
    }) async {
      final container = await readyContainer(perNodeLimit: perNodeLimit);
      when(() => service.scan())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        scanning,
        scanned(const [far, unread, near])
      ]);
      await container.read(_flow.notifier).scan();
      return container;
    }

    test('start() sends nothing on the topology', () async {
      final container = await readyContainer();

      await container.read(_flow.notifier).start();

      verifyNever(() => service.start());
      verifyNever(() => service.startSelected(any()));
      expect(container.read(_flow).phase, AddNodesPhase.ready);
    });

    test(
        'a scan lists its nodes strongest first, none checked, and onboards '
        'none', () async {
      final container = await pickingContainer();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.picking);
      expect(state.nodes, const [near, far, unread],
          reason: 'by RSSI, a node with no reading last');
      expect(state.selected, isEmpty);
      verifyNever(() => service.start());
      verifyNever(() => service.startSelected(any()));
    });

    test('rows read before the scan completed are not shown', () async {
      final container = await readyContainer();
      when(() => service.scan())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([scanning]);

      unawaited(container.read(_flow.notifier).scan());
      final state = await settleOn(container, AddNodesPhase.scanning);

      expect(state.nodes, isEmpty, reason: 'the table is the last scan\'s');
    });

    test('a scan that found nothing is no nodes found', () async {
      for (final ended in [
        scanned(const []),
        scanned(const [], result: OnboardingSessionResult.noDevicesFound),
      ]) {
        final container = await readyContainer();
        when(() => service.scan())
            .thenAnswer((_) async => OnboardingStartResult.started);
        feedSessions([scanning, ended]);

        await container.read(_flow.notifier).scan();

        expect(container.read(_flow).phase, AddNodesPhase.noNodesFound);
        container.dispose();
      }
    });

    test('a scan that ends in an error fails', () async {
      final container = await readyContainer();
      when(() => service.scan())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions(
          [scanning, scanned(const [], result: OnboardingSessionResult.error)]);

      await container.read(_flow.notifier).scan();

      expect(container.read(_flow).phase, AddNodesPhase.failed);
    });

    test('Busy on Scan() is busy, and stops nothing', () async {
      final container = await readyContainer();
      when(() => service.scan())
          .thenAnswer((_) async => OnboardingStartResult.busy);

      await container.read(_flow.notifier).scan();

      expect(container.read(_flow).phase, AddNodesPhase.busy);
      verifyNever(() => service.stop());
    });

    test('a scan someone else took over is busy, and stops nothing', () async {
      final container = await readyContainer();
      when(() => service.scan())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        scanning,
        _session(
            status: OnboardingSessionStatus.scanning,
            result: OnboardingSessionResult.started,
            session: scanSession + 1),
      ]);

      await container.read(_flow.notifier).scan();

      expect(container.read(_flow).phase, AddNodesPhase.busy);
      verifyNever(() => service.stop());
    });

    test('a scan past its limit is stopped and fails', () async {
      final container =
          await readyContainer(scanLimit: const Duration(milliseconds: 20));
      when(() => service.scan())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([scanning]);

      await container.read(_flow.notifier).scan();

      expect(container.read(_flow).phase, AddNodesPhase.failed);
      verify(() => service.stop()).called(1);
    });

    test('leaving mid-scan stops it', () async {
      final container = await readyContainer();
      when(() => service.scan())
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([scanning]);
      unawaited(container.read(_flow.notifier).scan());
      await settleOn(container, AddNodesPhase.scanning);

      container.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      verify(() => service.stop()).called(1);
    });

    test('leaving the list stops nothing: no session runs', () async {
      final container = await pickingContainer();

      container.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      verifyNever(() => service.stop());
    });

    test('Search again scans again and replaces the list', () async {
      final container = await pickingContainer();
      container.read(_flow.notifier).toggle(nearMac);
      feedSessions([
        scanning,
        scanned(const [far])
      ]);

      await container.read(_flow.notifier).scan();

      final state = container.read(_flow);
      expect(state.nodes, const [far]);
      expect(state.selected, isEmpty);
      verify(() => service.scan()).called(2);
    });

    test('nodes are checked and unchecked, and Add needs one', () async {
      final container = await pickingContainer();
      final notifier = container.read(_flow.notifier);
      expect(container.read(_flow).canAdd, isFalse);

      notifier.toggle(nearMac);
      notifier.toggle(farMac);
      notifier.toggle(farMac);

      expect(container.read(_flow).selected, {nearMac});
      expect(container.read(_flow).canAdd, isTrue);
    });

    test('Add with nothing checked sends nothing', () async {
      final container = await pickingContainer();

      await container.read(_flow.notifier).addSelected();

      verifyNever(() => service.startSelected(any()));
      verifyNever(() => service.start());
      expect(container.read(_flow).phase, AddNodesPhase.picking);
    });

    test('Add sends exactly the checked nodes and reports only them', () async {
      final container = await pickingContainer();
      container.read(_flow.notifier).toggle(nearMac);
      when(() => service.startSelected(any()))
          .thenAnswer((_) async => OnboardingStartResult.started);
      const target = AddNodesNodeUIModel(
          bleMacAddress: nearMac,
          status: OnboardingNodeStatus.onboarded,
          alMacAddress: _alMac);
      const other = AddNodesNodeUIModel(
          bleMacAddress: farMac, status: OnboardingNodeStatus.notTargeted);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.onboarding,
            result: OnboardingSessionResult.started,
            session: scanSession + 1,
            nodes: const [other, stale, target]),
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.success,
            session: scanSession + 1,
            nodes: const [other, stale, target]),
      ]);
      when(() => service.fetchJoinedNodes(any()))
          .thenAnswer((_) async => {_alMacKey});

      await container.read(_flow.notifier).addSelected();

      final sent = verify(() => service.startSelected(captureAny()))
          .captured
          .single as Iterable<String>;
      expect(sent.toSet(), {nearMac});
      verifyNever(() => service.start());
      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.joined);
      expect(state.nodes, const [target],
          reason: 'neither the NotTargeted row nor an earlier session\'s '
              'is this flow\'s');
    });

    test('while adding, the checked nodes are kept for the screen', () async {
      final container = await pickingContainer();
      container.read(_flow.notifier).toggle(nearMac);
      when(() => service.startSelected(any()))
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.scanning,
            result: OnboardingSessionResult.started,
            session: scanSession + 1),
      ]);

      unawaited(container.read(_flow.notifier).addSelected());
      final state = await settleOn(container, AddNodesPhase.searching);

      expect(state.selected, {nearMac},
          reason: 'the screen says it is searching for the nodes you chose');
    });

    test('while onboarding, the progress counts every checked node (#2075)',
        () async {
      final container = await pickingContainer();
      container.read(_flow.notifier)
        ..toggle(nearMac)
        ..toggle(farMac);
      when(() => service.startSelected(any()))
          .thenAnswer((_) async => OnboardingStartResult.started);
      // The router has listed a row for the first node only.
      feedSessions([
        _session(
            status: OnboardingSessionStatus.onboarding,
            result: OnboardingSessionResult.started,
            session: scanSession + 1,
            nodes: const [
              AddNodesNodeUIModel(
                  bleMacAddress: nearMac,
                  status: OnboardingNodeStatus.onboarding),
            ]),
      ]);

      unawaited(container.read(_flow.notifier).addSelected());
      final state = await settleOn(container, AddNodesPhase.onboarding);

      expect(state.nodeProgress, (current: 1, total: 2),
          reason: 'a checked node with no row yet is still one to add');
    });

    test('an onboarded node of a session someone else took over is looked for',
        () async {
      final container = await pickingContainer();
      container.read(_flow.notifier).toggle(nearMac);
      when(() => service.startSelected(any()))
          .thenAnswer((_) async => OnboardingStartResult.started);
      const onboarded = AddNodesNodeUIModel(
          bleMacAddress: nearMac,
          status: OnboardingNodeStatus.onboarded,
          alMacAddress: _alMac);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.onboarding,
            result: OnboardingSessionResult.started,
            session: scanSession + 1,
            nodes: const [onboarded]),
        _session(
            status: OnboardingSessionStatus.scanning,
            result: OnboardingSessionResult.started,
            session: scanSession + 2),
      ]);
      when(() => service.fetchJoinedNodes(any()))
          .thenAnswer((_) async => {_alMacKey});

      await container.read(_flow.notifier).addSelected();

      expect(container.read(_flow).phase, AddNodesPhase.joined);
      verifyNever(() => service.stop());
    });

    test('a checked node the router no longer finds fails, saying so',
        () async {
      final container = await pickingContainer();
      container.read(_flow.notifier).toggle(nearMac);
      when(() => service.startSelected(any()))
          .thenAnswer((_) async => OnboardingStartResult.started);
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.targetNotFound,
            session: scanSession + 1),
      ]);

      await container.read(_flow.notifier).addSelected();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.failed);
      expect(state.sessionResult, OnboardingSessionResult.targetNotFound);
      // The router writes no row for a MAC it did not find; the node is still
      // on the result, by the MAC the user checked.
      expect(state.nodes.map((n) => n.bleMacAddress), [nearMac]);
      expect(state.nodes.map(state.outcomeFor), [AddNodesNodeOutcome.notTried]);
    });

    test(
        'a checked node the router has no row for is reported not tried, so '
        'the others joining is partial, not all added', () async {
      final container = await pickingContainer();
      container.read(_flow.notifier)
        ..toggle(nearMac)
        ..toggle(farMac);
      when(() => service.startSelected(any()))
          .thenAnswer((_) async => OnboardingStartResult.started);
      const target = AddNodesNodeUIModel(
          bleMacAddress: nearMac,
          status: OnboardingNodeStatus.onboarded,
          alMacAddress: _alMac);
      const other = AddNodesNodeUIModel(
          bleMacAddress: 'AA:BB:CC:00:00:15',
          status: OnboardingNodeStatus.notTargeted);
      // Start's own scan no longer found the far node, so it has no row.
      feedSessions([
        _session(
            status: OnboardingSessionStatus.complete,
            result: OnboardingSessionResult.success,
            session: scanSession + 1,
            nodes: const [other, target]),
      ]);
      when(() => service.fetchJoinedNodes(any()))
          .thenAnswer((_) async => {_alMacKey});

      await container.read(_flow.notifier).addSelected();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.partial);
      expect(state.nodes.map((n) => n.bleMacAddress), [nearMac, farMac]);
      expect(state.nodes.map(state.outcomeFor), [
        AddNodesNodeOutcome.added,
        AddNodesNodeOutcome.notTried,
      ]);
    });

    test(
        'a targeted session\'s limit is the nodes it was asked for, not the '
        'rows of the units it left alone', () async {
      // 30 ms per node: one checked node makes 30 ms. Counting the table's
      // three rows would make 90 ms, past the session's own end at 60 ms.
      final container = await pickingContainer(
          perNodeLimit: const Duration(milliseconds: 30));
      container.read(_flow.notifier).toggle(nearMac);
      when(() => service.startSelected(any()))
          .thenAnswer((_) async => OnboardingStartResult.started);
      const others = [
        AddNodesNodeUIModel(
            bleMacAddress: farMac, status: OnboardingNodeStatus.notTargeted),
        AddNodesNodeUIModel(
            bleMacAddress: 'AA:BB:CC:00:00:15',
            status: OnboardingNodeStatus.notTargeted),
      ];
      final ended = clock.now().add(const Duration(milliseconds: 60));
      when(() => service.fetchSession()).thenAnswer((_) async =>
          clock.now().isBefore(ended)
              ? _session(
                  status: OnboardingSessionStatus.onboarding,
                  result: OnboardingSessionResult.started,
                  session: scanSession + 1,
                  devicesFound: 3,
                  nodes: const [
                      AddNodesNodeUIModel(
                          bleMacAddress: nearMac,
                          status: OnboardingNodeStatus.onboarding),
                      ...others,
                    ])
              : _session(
                  status: OnboardingSessionStatus.complete,
                  result: OnboardingSessionResult.success,
                  session: scanSession + 1,
                  devicesFound: 3,
                  nodes: const [
                      AddNodesNodeUIModel(
                          bleMacAddress: nearMac,
                          status: OnboardingNodeStatus.onboarded,
                          alMacAddress: _alMac),
                      ...others,
                    ]));
      when(() => service.fetchJoinedNodes(any()))
          .thenAnswer((_) async => {_alMacKey});

      await container.read(_flow.notifier).addSelected();

      verify(() => service.stop()).called(1);
      final state = container.read(_flow);
      expect(state.interruptedNodes, {nearMac});
      expect(state.phase, AddNodesPhase.failed);
    });

    test('Busy on Start(MACAddresses) is busy, and stops nothing', () async {
      final container = await pickingContainer();
      container.read(_flow.notifier).toggle(nearMac);
      when(() => service.startSelected(any()))
          .thenAnswer((_) async => OnboardingStartResult.busy);

      await container.read(_flow.notifier).addSelected();

      expect(container.read(_flow).phase, AddNodesPhase.busy);
      verifyNever(() => service.stop());
    });

    test('Search again that finds a session running is busy, and stops nothing',
        () async {
      final container = await pickingContainer();
      when(() => service.scan())
          .thenAnswer((_) async => OnboardingStartResult.busy);

      await container.read(_flow.notifier).scan();

      expect(container.read(_flow).phase, AddNodesPhase.busy);
      verifyNever(() => service.stop());
    });

    test('a router that cannot scan is unavailable, and stops nothing',
        () async {
      for (final verdict in const [
        OnboardingStartResult.unsupportedRole,
        OnboardingStartResult.backendUnavailable,
      ]) {
        final container = await readyContainer();
        when(() => service.scan()).thenAnswer((_) async => verdict);

        await container.read(_flow.notifier).scan();

        expect(container.read(_flow).phase, AddNodesPhase.unavailable,
            reason: '$verdict');
      }
      verifyNever(() => service.stop());
    });

    test('a Scan() with no answer fails, and stops nothing', () async {
      final container = await readyContainer();
      when(() => service.scan())
          .thenAnswer((_) async => throw const UnexpectedError());

      await container.read(_flow.notifier).scan();

      final state = container.read(_flow);
      expect(state.phase, AddNodesPhase.failed);
      expect(state.error, isA<UnexpectedError>());
      verifyNever(() => service.stop());
    });

    test('leaving while Scan() is on its way stops the scan once it starts',
        () async {
      final container = await readyContainer();
      final answer = Completer<OnboardingStartResult>();
      when(() => service.scan()).thenAnswer((_) => answer.future);
      unawaited(container.read(_flow.notifier).scan());
      await settleOn(container, AddNodesPhase.starting);

      container.dispose();
      answer.complete(OnboardingStartResult.started);
      await Future<void>.delayed(const Duration(milliseconds: 5));

      verify(() => service.stop()).called(1);
    });

    test('PnP neither scans nor sends a list', () async {
      _entry = AddNodesEntry.pnp;
      final container = await readyContainer();

      await container.read(_flow.notifier).scan();
      container.read(_flow.notifier).toggle(nearMac);
      await container.read(_flow.notifier).addSelected();

      verifyNever(() => service.scan());
      verifyNever(() => service.startSelected(any()));
      expect(container.read(_flow).phase, AddNodesPhase.ready);
    });
  });

  group("AddNodesNotifier - the tab's own session on opening (#2072)", () {
    const own = 900;
    const nearMac = 'AA:BB:CC:00:00:11';
    const farMac = 'AA:BB:CC:00:00:13';

    OnboardingSessionUIModel running({
      int session = own,
      OnboardingSessionStatus status = OnboardingSessionStatus.onboarding,
      OnboardingSessionResult result = OnboardingSessionResult.started,
      List<AddNodesNodeUIModel> nodes = const [],
    }) =>
        _session(
            status: status, result: result, session: session, nodes: nodes);

    // What a stopped session reads while it winds down, and once it has.
    final windingDown = running(
        status: OnboardingSessionStatus.scanning,
        result: OnboardingSessionResult.cancelled);
    final wound = _session(
        status: OnboardingSessionStatus.complete,
        result: OnboardingSessionResult.cancelled,
        session: own);

    AddNodesOwnSession ours({
      bool stopped = false,
      bool isScan = false,
      Set<String>? targets,
      DateTime? at,
    }) =>
        AddNodesOwnSession(
          session: own,
          isScan: isScan,
          targets: targets,
          stopped: stopped,
          recordedAt: at ?? clock.now(),
        );

    /// Reads that answer from [answers] in turn, the last one repeating; a
    /// null answer is a failed read.
    void feedReads(List<OnboardingSessionUIModel?> answers) {
      var i = 0;
      when(() => service.fetchSession()).thenAnswer((_) async {
        final answer = answers[i < answers.length ? i : answers.length - 1];
        i++;
        if (answer == null) throw const ConnectivityError();
        return answer;
      });
    }

    group('one this tab stopped', () {
      test('shows stopping, not busy, and is ready once it has ended',
          () async {
        seed([ours(stopped: true)]);
        feedSessions([windingDown, windingDown, wound]);
        final container = createContainer();

        final stopping = await settleOn(container, AddNodesPhase.stopping);
        expect(stopping.isRunning, isFalse,
            reason: 'no Cancel, and leaving asks nothing (#2071)');
        expect(stopping.canStart, isFalse);
        await settleOn(container, AddNodesPhase.ready);
        verifyNever(() => service.stop());
      });

      test('a read that fails while it winds down is read again', () async {
        seed([ours(stopped: true)]);
        feedReads([windingDown, null, null, wound]);
        final container = createContainer();

        await settleOn(container, AddNodesPhase.ready);
      });

      test('a session that replaces it is busy, as anyone else\'s', () async {
        seed([ours(stopped: true)]);
        feedSessions([windingDown, running(session: own + 1)]);
        final container = createContainer();

        await settleOn(container, AddNodesPhase.busy);
      });

      test('one still running past the wait is busy', () async {
        seed([ours(stopped: true)]);
        feedSessions([windingDown]);
        final container =
            createContainer(stopWaitLimit: const Duration(milliseconds: 20));

        await settleOn(container, AddNodesPhase.stopping);
        await settleOn(container, AddNodesPhase.busy);
      });

      test('leaving while it winds down sends nothing', () async {
        seed([ours(stopped: true)]);
        feedSessions([windingDown]);
        final container = createContainer();
        await settleOn(container, AddNodesPhase.stopping);

        container.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 5));

        verifyNever(() => service.stop());
      });
    });

    group('one this tab never stopped', () {
      test('is followed again: its phase and nodes, and nothing is started',
          () async {
        seed([ours()]);
        feedSessions([
          running(nodes: [_node(status: OnboardingNodeStatus.onboarding)])
        ]);
        final container = createContainer();

        final state = await settleOn(container, AddNodesPhase.onboarding);
        expect(state.nodes, [_node(status: OnboardingNodeStatus.onboarding)]);
        expect(state.isRunning, isTrue, reason: 'Cancel is offered');
        verifyNever(() => service.start());
      });

      test('leaving it stops it, as Cancel does', () async {
        seed([ours()]);
        feedSessions([running()]);
        final container = createContainer();
        await settleOn(container, AddNodesPhase.onboarding);

        container.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 5));

        verify(() => service.stop()).called(1);
        expect(kept(own)!.stopped, isTrue);
      });

      test('is followed to its end, as a session the page started', () async {
        seed([ours()]);
        feedSessions([
          running(nodes: [_node(status: OnboardingNodeStatus.onboarding)]),
          _session(
              status: OnboardingSessionStatus.complete,
              result: OnboardingSessionResult.success,
              session: own,
              nodes: [_node()]),
        ]);
        when(() => service.fetchJoinedNodes(any()))
            .thenAnswer((_) async => {_alMacKey});
        final container = createContainer();

        await settleOn(container, AddNodesPhase.joined);
      });

      test('its limit counts from when it is followed again', () async {
        // Remembered fifty minutes ago, far past a 60 ms limit: one counted
        // from then would stop the session on the first read.
        seed([ours(at: clock.now().subtract(const Duration(minutes: 50)))]);
        feedSessions([running()]);
        final container =
            createContainer(perNodeLimit: const Duration(milliseconds: 60));

        await settleOn(container, AddNodesPhase.onboarding);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(container.read(_flow).phase, AddNodesPhase.onboarding);
        verifyNever(() => service.stop());

        await settleOn(container, AddNodesPhase.failed);
        verify(() => service.stop()).called(1);
        expect(kept(own)!.stopped, isTrue);
      });

      test('shows a running phase before its first read lands', () async {
        // The entry read, then reads that fail: the page has not read the
        // session's phase yet.
        seed([ours()]);
        feedReads([running(), null]);
        final container = createContainer();

        final state = await settleOn(container, AddNodesPhase.starting);
        expect(state.isRunning, isTrue,
            reason: 'Cancel is offered, and leaving asks as for any session '
                'the page runs (#2071)');
      });

      group('on the topology', () {
        setUp(() => _entry = AddNodesEntry.topology);
        tearDown(() => _entry = AddNodesEntry.pnp);

        test('a Start(MACAddresses) lists exactly the nodes it named',
            () async {
          seed([
            ours(targets: {nearMac})
          ]);
          const target = AddNodesNodeUIModel(
              bleMacAddress: nearMac, status: OnboardingNodeStatus.onboarding);
          const other = AddNodesNodeUIModel(
              bleMacAddress: farMac, status: OnboardingNodeStatus.notTargeted);
          feedSessions([
            running(nodes: const [other, target])
          ]);
          final container = createContainer();

          final state = await settleOn(container, AddNodesPhase.onboarding);
          expect(state.nodes, const [target]);
          expect(state.selected, {nearMac},
              reason: 'what the screen says it is adding, and counts');
          expect(state.nodeProgress, (current: 1, total: 1));
        });

        test('a Scan() ends at its list, as one the page started', () async {
          seed([ours(isScan: true)]);
          const near = AddNodesNodeUIModel(
              bleMacAddress: nearMac,
              status: OnboardingNodeStatus.pending,
              rssi: -28);
          feedSessions([
            running(status: OnboardingSessionStatus.scanning),
            _session(
                status: OnboardingSessionStatus.complete,
                result: OnboardingSessionResult.scanned,
                session: own,
                nodes: const [near]),
          ]);
          final container = createContainer();

          final state = await settleOn(container, AddNodesPhase.picking);
          expect(state.nodes, const [near]);
          verifyNever(() => service.scan());
        });
      });
    });

    test("someone else's session is busy, with one of ours remembered",
        () async {
      seed([ours()]);
      feedSessions([running(session: own + 1)]);
      final container = createContainer();

      await settleOn(container, AddNodesPhase.busy);
    });

    test('ours that ended while the page was away opens at ready', () async {
      for (final stopped in [false, true]) {
        seed([ours(stopped: stopped)]);
        feedSessions([wound]);
        final container = createContainer();

        await settleOn(container, AddNodesPhase.ready);
        container.dispose();
      }
    });

    group('another tab of the app', () {
      test(
          'following our session, makes it busy here, and leaving stops '
          'nothing', () async {
        // A tab the browser duplicated, holding a copy of the original's.
        seed([ours()]);
        tabs.followedElsewhere.add(own);
        feedSessions([running()]);
        final container = createContainer();

        await settleOn(container, AddNodesPhase.busy);
        container.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 5));

        verifyNever(() => service.stop());
        expect(tabs.answering, isEmpty, reason: 'it follows nothing');
      });

      test('is answered while a session followed again is followed', () async {
        seed([ours()]);
        feedSessions([running()]);
        final container = createContainer();
        await settleOn(container, AddNodesPhase.onboarding);

        expect(tabs.answering, [own]);

        container.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 5));
        expect(tabs.answering, isEmpty, reason: 'stopped, so no longer ours');
      });

      test(
          'is answered from the first read of a session the page started, '
          'until it ends', () async {
        feedSessions([
          _idle,
          running(nodes: [_node(status: OnboardingNodeStatus.onboarding)]),
          running(nodes: [_node(status: OnboardingNodeStatus.onboarding)]),
          _session(
              status: OnboardingSessionStatus.complete,
              result: OnboardingSessionResult.success,
              session: own,
              nodes: [_node()]),
        ]);
        when(() => service.fetchJoinedNodes(any()))
            .thenAnswer((_) async => {_alMacKey});
        final container = createContainer();
        await settleOn(container, AddNodesPhase.ready);
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        expect(tabs.answering, isEmpty);

        unawaited(container.read(_flow.notifier).start());
        await settleOn(container, AddNodesPhase.onboarding);
        expect(tabs.answering, [own]);

        await settleOn(container, AddNodesPhase.joined);
        expect(tabs.answering, isEmpty,
            reason: 'the session is over: nothing left to take over');
      });
    });

    test("PnP calls our own Scan() busy: it has nothing to pick with",
        () async {
      // The topology's scan, still running when PnP's page opens.
      seed([ours(isScan: true)]);
      feedSessions([running(status: OnboardingSessionStatus.scanning)]);
      final container = createContainer();

      await settleOn(container, AddNodesPhase.busy);
      container.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      verifyNever(() => service.stop());
    });

    group('what the tab remembers', () {
      test('a Start() it follows, and a stop on leaving that succeeded',
          () async {
        feedSessions([_idle, running()]);
        final container = createContainer();
        await settleOn(container, AddNodesPhase.ready);
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        unawaited(container.read(_flow.notifier).start());
        await settleOn(container, AddNodesPhase.onboarding);

        expect(kept(own), isNotNull);
        expect(kept(own)!.stopped, isFalse);
        expect(kept(own)!.isScan, isFalse);

        container.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 5));

        expect(kept(own)!.stopped, isTrue);
      });

      test('a stop that failed is not noted, so the page follows it again',
          () async {
        feedSessions([_idle, running()]);
        final container = createContainer();
        await settleOn(container, AddNodesPhase.ready);
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        when(() => service.stop()).thenThrow(const UnexpectedError());
        unawaited(container.read(_flow.notifier).start());
        await settleOn(container, AddNodesPhase.onboarding);
        container.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 5));

        expect(kept(own)!.stopped, isFalse);

        // The page opened again, in the same tab.
        feedSessions([running()]);
        final again = createContainer();
        await settleOn(again, AddNodesPhase.onboarding);
      });

      test('a session nobody followed — stopped as Start() answered — is ours',
          () async {
        feedSessions([_idle, running()]);
        final container = createContainer();
        await settleOn(container, AddNodesPhase.ready);
        final answer = Completer<OnboardingStartResult>();
        when(() => service.start()).thenAnswer((_) => answer.future);
        unawaited(container.read(_flow.notifier).start());
        await settleOn(container, AddNodesPhase.starting);

        container.dispose();
        answer.complete(OnboardingStartResult.started);
        await Future<void>.delayed(const Duration(milliseconds: 5));

        verify(() => service.stop()).called(1);
        expect(kept(own)!.stopped, isTrue);
      });

      test(
          'a session left before its first read landed is stopped at once, '
          'then read, and known as ours', () async {
        // The entry read; then the read after Start() hangs; the next one
        // answers.
        final calls = <String>[];
        var reads = 0;
        when(() => service.fetchSession()).thenAnswer((_) {
          reads++;
          if (reads == 1) return Future.value(_idle);
          if (reads == 2) return Completer<OnboardingSessionUIModel>().future;
          calls.add('read');
          return Future.value(running());
        });
        when(() => service.stop()).thenAnswer((_) async => calls.add('stop'));
        final container = createContainer();
        await settleOn(container, AddNodesPhase.ready);
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        unawaited(container.read(_flow.notifier).start());
        await settleOn(container, AddNodesPhase.starting);
        await Future<void>.delayed(const Duration(milliseconds: 5));

        container.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 5));

        expect(calls, ['stop', 'read'],
            reason: 'the stop is not held up by the read');
        expect(kept(own)!.stopped, isTrue);
      });

      test(
          'a stop queued behind another write is noted only once the lock is '
          'the run\'s, so a reload before then follows the session', () async {
        final lock = UspMutationLock();
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        feedSessions([_idle, running()]);
        final container = createContainer(lock: lock, openPage: false);
        final page = container.listen(_flow, (_, __) {});
        await settleOn(container, AddNodesPhase.ready);
        unawaited(container.read(_flow.notifier).start());
        await settleOn(container, AddNodesPhase.onboarding);
        final otherWrite = Completer<void>();
        unawaited(lock.withLock(() => otherWrite.future));

        page.close();
        await Future<void>.delayed(const Duration(milliseconds: 5));
        verifyNever(() => service.stop());
        expect(kept(own)!.stopped, isFalse,
            reason: 'nothing sent yet: a reload now loses the stop');

        otherWrite.complete();
        await Future<void>.delayed(const Duration(milliseconds: 5));
        verify(() => service.stop()).called(1);
        expect(kept(own)!.stopped, isTrue);
      });

      test(
          'a stop is noted as it is sent: the page opened while it waits shows '
          'stopping, and follows the session again if the stop fails',
          () async {
        // One app, as in production: the page is left and opened again in the
        // same container, which keeps what the tab remembers.
        final stop = Completer<void>();
        when(() => service.stop()).thenAnswer((_) => stop.future);
        when(() => service.start())
            .thenAnswer((_) async => OnboardingStartResult.started);
        feedSessions([_idle, running()]);
        final container = createContainer(openPage: false);
        var page = container.listen(_flow, (_, __) {});
        await settleOn(container, AddNodesPhase.ready);
        unawaited(container.read(_flow.notifier).start());
        await settleOn(container, AddNodesPhase.onboarding);

        page.close();
        await Future<void>.delayed(const Duration(milliseconds: 5));
        verify(() => service.stop()).called(1);
        expect(kept(own)!.stopped, isTrue,
            reason: 'noted before the router has answered');

        page = container.listen(_flow, (_, __) {});
        await settleOn(container, AddNodesPhase.stopping);

        stop.completeError(const UnexpectedError());
        await settleOn(container, AddNodesPhase.onboarding);
        expect(kept(own)!.stopped, isFalse);
        page.close();
      });

      test('…and is stopped all the same when its counter cannot be read',
          () async {
        feedReads([_idle, null]);
        final container = createContainer();
        await settleOn(container, AddNodesPhase.ready);
        final answer = Completer<OnboardingStartResult>();
        when(() => service.start()).thenAnswer((_) => answer.future);
        unawaited(container.read(_flow.notifier).start());
        await settleOn(container, AddNodesPhase.starting);

        container.dispose();
        answer.complete(OnboardingStartResult.started);
        await Future<void>.delayed(const Duration(milliseconds: 5));

        verify(() => service.stop()).called(1);
        expect(tab.value, isNull, reason: 'nothing known to remember');
      });

      group('on the topology', () {
        setUp(() => _entry = AddNodesEntry.topology);
        tearDown(() => _entry = AddNodesEntry.pnp);

        test('a Scan() as a scan, and a Start(MACAddresses) with its nodes',
            () async {
          const scanSession = 2001;
          const near = AddNodesNodeUIModel(
              bleMacAddress: nearMac,
              status: OnboardingNodeStatus.pending,
              rssi: -28);
          feedSessions([_idle]);
          final container = createContainer();
          await settleOn(container, AddNodesPhase.ready);
          when(() => service.scan())
              .thenAnswer((_) async => OnboardingStartResult.started);
          feedSessions([
            running(
                session: scanSession, status: OnboardingSessionStatus.scanning),
            _session(
                status: OnboardingSessionStatus.complete,
                result: OnboardingSessionResult.scanned,
                session: scanSession,
                nodes: const [near]),
          ]);
          await container.read(_flow.notifier).scan();
          expect(kept(scanSession)!.isScan, isTrue);

          container.read(_flow.notifier).toggle(nearMac);
          when(() => service.startSelected(any()))
              .thenAnswer((_) async => OnboardingStartResult.started);
          feedSessions([running()]);
          unawaited(container.read(_flow.notifier).addSelected());
          await settleOn(container, AddNodesPhase.onboarding);

          expect(kept(own)!.isScan, isFalse);
          expect(kept(own)!.targets, {nearMac});
        });
      });
    });
  });
}
