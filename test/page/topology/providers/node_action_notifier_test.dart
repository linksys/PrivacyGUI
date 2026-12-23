import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/mode/app_mode_profile.dart';
import 'package:privacy_gui/core/mode/remote_mode_profile.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/page/_shared/models/backhaul_info.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';
import 'package:privacy_gui/page/topology/providers/node_action_notifier.dart';
import 'package:privacy_gui/page/topology/services/usp_node_action_service.dart';
import 'package:privacy_gui/page/topology/services/usp_node_removal_service.dart';

import '../../../mocks/test_data/devices_test_data.dart';

class MockUspNodeActionService extends Mock implements UspNodeActionService {}

class MockUspNodeRemovalService extends Mock implements UspNodeRemovalService {}

/// Counts every acquisition, so a test can tell one lock per node from one
/// lock around the whole sequence.
class CountingMutationLock extends UspMutationLock {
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
  const near = 'AA:BB:CC:DD:EE:0A';
  const far = 'AA:BB:CC:DD:EE:0B';

  late MockUspNodeActionService mockService;
  late MockUspNodeRemovalService mockRemoval;
  late CountingMutationLock lock;

  SlaveNode slave(String mac, String parent) => DevicesTestData.createWifiSlave(
        deviceId: mac,
        dataElementsId: mac,
        backhaul: BackhaulInfo(linkType: 'Wi-Fi', parentNodeId: parent),
      ).copyWith(actions: NodeAction.values.toSet());

  // The daisy chain #876's acceptance criteria name: controller → near → far.
  final chain = MeshNetwork(
    master: DevicesTestData.createMaster(),
    slaves: [slave(near, DevicesTestData.masterMac), slave(far, near)],
  );

  setUpAll(() => registerFallbackValue(NodeAction.reboot));

  setUp(() {
    mockService = MockUspNodeActionService();
    mockRemoval = MockUspNodeRemovalService();
    lock = CountingMutationLock();
    when(() => mockService.run(any(), any())).thenAnswer((_) async {});
    when(() => mockRemoval.removeHost(any())).thenAnswer((_) async {});
  });

  ProviderContainer container({List<Override> extra = const []}) {
    final c = ProviderContainer(overrides: [
      uspNodeActionServiceProvider.overrideWithValue(mockService),
      uspNodeRemovalServiceProvider.overrideWithValue(mockRemoval),
      nodeRemovalTimingsProvider.overrideWithValue(
          const NodeRemovalTimings(retryInterval: Duration.zero)),
      uspMutationLockProvider.overrideWithValue(lock),
      ...extra,
    ]);
    addTearDown(c.dispose);
    return c;
  }

  NodeActionPlan plan(NodeAction action, String deviceId) =>
      chain.nodeActionPlan(action, deviceId);

  group('NodeActionNotifier - run', () {
    test('a node with nothing behind it gets one call', () async {
      final c = container();

      final sent = await c
          .read(nodeActionProvider.notifier)
          .run(NodeAction.reboot, plan(NodeAction.reboot, far));

      expect(sent, [far]);
      verify(() => mockService.run(NodeAction.reboot, far)).called(1);
    });

    test('the nodes behind the target go first, one lock each', () async {
      final c = container();
      final order = <String>[];
      when(() => mockService.run(any(), any())).thenAnswer((inv) async {
        order.add(inv.positionalArguments[1] as String);
      });

      await c
          .read(nodeActionProvider.notifier)
          .run(NodeAction.factoryReset, plan(NodeAction.factoryReset, near));

      expect(order, [far, near]);
      expect(lock.acquisitions, 2);
    });

    test('stops at the first refusal and says which nodes were sent', () async {
      final c = container();
      const refusal = ResourceNotFoundError(code: 7016);
      when(() => mockService.run(any(), near)).thenThrow(refusal);

      await expectLater(
        c
            .read(nodeActionProvider.notifier)
            .run(NodeAction.reboot, plan(NodeAction.reboot, near)),
        throwsA(isA<NodeActionFailure>()
            .having((e) => e.failedNodeId, 'failedNodeId', near)
            .having((e) => e.sentNodeIds, 'sentNodeIds', [far]).having(
                (e) => e.cause, 'cause', refusal)),
      );
    });

    test('the first refusal stops the nodes after it', () async {
      final c = container();
      when(() => mockService.run(any(), far)).thenThrow(const TimeoutError());

      await expectLater(
        c
            .read(nodeActionProvider.notifier)
            .run(NodeAction.reboot, plan(NodeAction.reboot, near)),
        throwsA(isA<NodeActionFailure>()
            .having((e) => e.failedNodeId, 'failedNodeId', far)
            .having((e) => e.sentNodeIds, 'sentNodeIds', isEmpty)),
      );
      verifyNever(() => mockService.run(any(), near));
    });

    // A timeout inside the lock leaves it as a TimeoutError (#1831); a bare
    // TimeoutException would skip the page's error handling altogether.
    test('a lock timeout is reported like any other failure', () async {
      final c = container();
      when(() => mockService.run(any(), far))
          .thenThrow(TimeoutException('USP mutation timed out after 30s'));

      await expectLater(
        c
            .read(nodeActionProvider.notifier)
            .run(NodeAction.reboot, plan(NodeAction.reboot, far)),
        throwsA(isA<NodeActionFailure>()
            .having((e) => e.failedNodeId, 'failedNodeId', far)
            .having((e) => e.cause, 'cause', isA<TimeoutError>())),
      );
    });

    test('an empty plan is not found and sends nothing', () async {
      final c = container();

      await expectLater(
        c.read(nodeActionProvider.notifier).run(
              NodeAction.reboot,
              chain.nodeActionPlan(NodeAction.reboot, 'AA:BB:CC:DD:EE:FF'),
            ),
        throwsA(isA<ResourceNotFoundError>()),
      );
      verifyNever(() => mockService.run(any(), any()));
    });

    // The plan the user confirmed is the plan that is sent: a topology that
    // refreshes between the dialog and the tap must not change the nodes.
    test('sends exactly the nodes the plan lists', () async {
      final c = container();
      final order = <String>[];
      when(() => mockService.run(any(), any())).thenAnswer((inv) async {
        order.add(inv.positionalArguments[1] as String);
      });
      final confirmed = NodeActionPlan(
        targets: [slave(far, near)],
        skipped: const [],
        mayMissNodes: false,
      );

      await c
          .read(nodeActionProvider.notifier)
          .run(NodeAction.reboot, confirmed);

      expect(order, [far]);
    });
  });

  // Decided 2026-10-20: a node's reboot and factory reset leave the
  // controller's admin credential alone, so the Remote Assistance session
  // survives both. The controller's own factory reset stays refused
  // (usp_admin_notifier_test.dart).
  group('NodeActionNotifier - Remote Assistance', () {
    ProviderContainer remote() => container(extra: [
          appModeProfileProvider.overrideWithValue(const RemoteModeProfile()),
        ]);

    test('a node reboot is not refused', () async {
      final c = remote();

      await c
          .read(nodeActionProvider.notifier)
          .run(NodeAction.reboot, plan(NodeAction.reboot, far));

      verify(() => mockService.run(NodeAction.reboot, far)).called(1);
    });

    test('a node factory reset is not refused', () async {
      final c = remote();

      await c
          .read(nodeActionProvider.notifier)
          .run(NodeAction.factoryReset, plan(NodeAction.factoryReset, far));

      verify(() => mockService.run(NodeAction.factoryReset, far)).called(1);
    });
  });

  // #2117: the record of an offline node, removed from the controller.
  group('NodeActionNotifier - remove', () {
    final offline = DevicesTestData.createOfflineSlave(deviceId: far);

    test('removes the node by its MAC, under one lock', () async {
      final c = container();

      await c.read(nodeActionProvider.notifier).remove(offline);

      verify(() => mockRemoval.removeHost(far)).called(1);
      expect(lock.acquisitions, 1);
    });

    test('passes a refusal on with its code', () async {
      final c = container();
      when(() => mockRemoval.removeHost(any())).thenThrow(
          const UspCompleteFailureError(
              code: 7002, summary: 'in the mesh', failures: []));

      await expectLater(
        c.read(nodeActionProvider.notifier).remove(offline),
        throwsA(
            isA<UspCompleteFailureError>().having((e) => e.code, 'code', 7002)),
      );
    });

    UspCompleteFailureError refusal(int code) => UspCompleteFailureError(
        code: code, summary: 'refused', failures: const []);

    // #2117: the router could not read the mesh state or finish the removal.
    test('retries a 7022, and stops at the first success', () async {
      final c = container();
      var calls = 0;
      when(() => mockRemoval.removeHost(any())).thenAnswer((_) async {
        if (++calls == 1) throw refusal(7022);
      });

      await c.read(nodeActionProvider.notifier).remove(offline);

      expect(calls, 2);
      expect(lock.acquisitions, 2, reason: 'one lock per try');
    });

    test('gives up after three tries and throws the last 7022', () async {
      final c = container();
      when(() => mockRemoval.removeHost(any())).thenThrow(refusal(7022));

      await expectLater(
        c.read(nodeActionProvider.notifier).remove(offline),
        throwsA(
            isA<UspCompleteFailureError>().having((e) => e.code, 'code', 7022)),
      );
      verify(() => mockRemoval.removeHost(far)).called(3);
    });

    // The node is back in the mesh; waiting a few seconds does not undo it.
    test('does not retry a 7002', () async {
      final c = container();
      when(() => mockRemoval.removeHost(any())).thenThrow(refusal(7002));

      await expectLater(
        c.read(nodeActionProvider.notifier).remove(offline),
        throwsA(isA<UspCompleteFailureError>()),
      );
      verify(() => mockRemoval.removeHost(far)).called(1);
    });

    test('does not retry a refusal with no code', () async {
      final c = container();
      when(() => mockRemoval.removeHost(any())).thenThrow(
          const UspCompleteFailureError(summary: 'Status', failures: []));

      await expectLater(
        c.read(nodeActionProvider.notifier).remove(offline),
        throwsA(isA<UspCompleteFailureError>()),
      );
      verify(() => mockRemoval.removeHost(far)).called(1);
    });

    // Not a seam: it deletes a record and restarts nothing.
    test('is not refused in Remote Assistance', () async {
      final c = container(extra: [
        appModeProfileProvider.overrideWithValue(const RemoteModeProfile()),
      ]);

      await c.read(nodeActionProvider.notifier).remove(offline);

      verify(() => mockRemoval.removeHost(far)).called(1);
    });
  });

  // #2117: the reset cleanup follows each node's call.
  group('NodeActionNotifier - run callbacks', () {
    test('says as each node is sent and as each returns, in order', () async {
      final c = container();
      final events = <String>[];

      await c.read(nodeActionProvider.notifier).run(
            NodeAction.factoryReset,
            plan(NodeAction.factoryReset, near),
            onSending: (id) => events.add('sending $id'),
            onSent: (id) => events.add('sent $id'),
          );

      expect(
          events, ['sending $far', 'sent $far', 'sending $near', 'sent $near']);
    });

    test('a failed call is sending without sent', () async {
      final c = container();
      when(() => mockService.run(any(), near)).thenThrow(const TimeoutError());
      final events = <String>[];

      await expectLater(
        c.read(nodeActionProvider.notifier).run(
              NodeAction.factoryReset,
              plan(NodeAction.factoryReset, near),
              onSending: (id) => events.add('sending $id'),
              onSent: (id) => events.add('sent $id'),
            ),
        throwsA(isA<NodeActionFailure>()),
      );
      expect(events, ['sending $far', 'sent $far', 'sending $near']);
    });
  });
}
