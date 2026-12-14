import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/node_blink_provider.dart';
import 'package:privacy_gui/page/node_light/providers/node_blink_state.dart';
import 'package:privacy_gui/page/node_light/services/usp_node_light_service.dart';

import '../../../mocks/test_data/node_light_test_data.dart';

class MockUspNodeLightService extends Mock implements UspNodeLightService {}

class MockUspMutationLock extends Mock implements UspMutationLock {}

void main() {
  final nodeA = NodeLightTestData.target(
      NodeLightTestData.agentMac, NodeLightTestData.agentDataElements);
  final nodeB = NodeLightTestData.target(NodeLightTestData.secondAgentMac,
      NodeLightTestData.secondAgentDataElements);

  late MockUspNodeLightService service;
  late ProviderContainer container;

  setUpAll(() => registerFallbackValue(const NodeLightTarget()));

  setUp(() {
    service = MockUspNodeLightService();
    when(() => service.setBlink(any(), on: any(named: 'on')))
        .thenAnswer((_) async {});
    container = ProviderContainer(overrides: [
      uspNodeLightServiceProvider.overrideWithValue(service),
    ]);
  });

  tearDown(() => container.dispose());

  NodeBlinkNotifier notifier() => container.read(nodeBlinkProvider.notifier);
  NodeBlinkState state() => container.read(nodeBlinkProvider);

  group('start', () {
    test('blinks the node and counts 20 s down to idle', () {
      fakeAsync((async) {
        notifier().start(nodeA);
        async.flushMicrotasks();

        verify(() => service.setBlink(nodeA, on: true)).called(1);
        expect(state().isBlinking(nodeA), isTrue);
        expect(state().secondsLeft, 20);

        async.elapse(const Duration(seconds: 5));
        expect(state().secondsLeft, 15);

        async.elapse(const Duration(seconds: 15));
        expect(state().isBlinking(nodeA), isFalse);
        expect(state(), const NodeBlinkState());
      });
    });

    test('again while it blinks restarts the 20 s', () {
      fakeAsync((async) {
        notifier().start(nodeA);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 12));
        expect(state().secondsLeft, 8);

        notifier().start(nodeA);
        async.flushMicrotasks();

        verify(() => service.setBlink(nodeA, on: true)).called(2);
        verifyNever(() => service.setBlink(nodeA, on: false));
        expect(state().secondsLeft, 20);

        async.elapse(const Duration(seconds: 19));
        expect(state().secondsLeft, 1);
      });
    });

    test('a fault starts no countdown and is rethrown', () async {
      when(() => service.setBlink(nodeA, on: true)).thenThrow(
          const UspCompleteFailureError(summary: 'refused', failures: []));

      await expectLater(
          notifier().start(nodeA), throwsA(isA<UspCompleteFailureError>()));

      expect(state(), const NodeBlinkState());
    });

    test('starting node B stops the blink on node A first', () {
      fakeAsync((async) {
        notifier().start(nodeA);
        async.flushMicrotasks();

        notifier().start(nodeB);
        async.flushMicrotasks();

        verifyInOrder([
          () => service.setBlink(nodeA, on: true),
          () => service.setBlink(nodeA, on: false),
          () => service.setBlink(nodeB, on: true),
        ]);
        expect(state().isBlinking(nodeA), isFalse);
        expect(state().isBlinking(nodeB), isTrue);
        expect(state().secondsLeft, 20);
      });
    });

    test('node B still starts when stopping node A fails', () {
      fakeAsync((async) {
        notifier().start(nodeA);
        async.flushMicrotasks();
        when(() => service.setBlink(nodeA, on: false))
            .thenThrow(const NetworkError());

        notifier().start(nodeB);
        async.flushMicrotasks();

        verify(() => service.setBlink(nodeB, on: true)).called(1);
        expect(state().isBlinking(nodeB), isTrue);
      });
    });

    test('when stopping A and starting B both fail, A keeps its countdown', () {
      fakeAsync((async) {
        notifier().start(nodeA);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 4));
        when(() => service.setBlink(nodeA, on: false))
            .thenThrow(const NetworkError());
        when(() => service.setBlink(nodeB, on: true))
            .thenThrow(const NetworkError());

        Object? thrown;
        notifier().start(nodeB).catchError((Object e) => thrown = e);
        async.flushMicrotasks();

        expect(thrown, isA<NetworkError>());
        expect(state().isBlinking(nodeA), isTrue);
        expect(state().secondsLeft, 16);
        expect(state().isBusy, isFalse);
      });
    });

    test('a node that rejoined on a new DataElements instance is the same node',
        () {
      fakeAsync((async) {
        notifier().start(nodeA);
        async.flushMicrotasks();

        final rejoined =
            NodeLightTestData.target(NodeLightTestData.agentMac, 7);
        expect(state().isBlinking(rejoined), isTrue);

        notifier().start(rejoined);
        async.flushMicrotasks();

        // A restart, not a stop of "another" node first
        verifyNever(() => service.setBlink(any(), on: false));
        expect(state().secondsLeft, 20);
      });
    });

    test('an error that is not a ServiceError ends the write', () async {
      when(() => service.setBlink(nodeA, on: true))
          .thenThrow(StateError('a bug of ours'));

      await expectLater(
          notifier().start(nodeA), throwsA(isA<UnexpectedError>()));

      expect(state().isBusy, isFalse);
      // The next start is not ignored
      when(() => service.setBlink(nodeA, on: true)).thenAnswer((_) async {});
      await notifier().start(nodeA);
      expect(state().isBlinking(nodeA), isTrue);
    });

    test('a node whose countdown ended is not stopped again', () {
      fakeAsync((async) {
        notifier().start(nodeA);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 20));

        notifier().start(nodeB);
        async.flushMicrotasks();

        verifyNever(() => service.setBlink(nodeA, on: false));
      });
    });

    test('is ignored while another write is in flight', () {
      fakeAsync((async) {
        final answer = Completer<void>();
        when(() => service.setBlink(nodeA, on: true))
            .thenAnswer((_) => answer.future);

        notifier().start(nodeA);
        async.flushMicrotasks();
        expect(state().pending, nodeA);
        expect(state().stopping, isFalse);
        expect(state().isBusy, isTrue);

        notifier().start(nodeB);
        async.flushMicrotasks();
        verifyNever(() => service.setBlink(nodeB, on: true));

        answer.complete();
        async.flushMicrotasks();
        expect(state().isBusy, isFalse);
        expect(state().isBlinking(nodeA), isTrue);
      });
    });

    test('each write takes the mutation lock', () async {
      final lock = MockUspMutationLock();
      when(() => lock.withLock<void>(any())).thenAnswer(
          (i) => (i.positionalArguments.first as Future<void> Function())());
      final locked = ProviderContainer(overrides: [
        uspNodeLightServiceProvider.overrideWithValue(service),
        uspMutationLockProvider.overrideWithValue(lock),
      ]);
      addTearDown(locked.dispose);

      await locked.read(nodeBlinkProvider.notifier).start(nodeA);
      await locked.read(nodeBlinkProvider.notifier).stop(nodeA);

      verify(() => lock.withLock<void>(any())).called(2);
    });
  });

  group('stop', () {
    test('stops the blink and ends the countdown at once', () {
      fakeAsync((async) {
        notifier().start(nodeA);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 3));

        notifier().stop(nodeA);
        async.flushMicrotasks();

        verify(() => service.setBlink(nodeA, on: false)).called(1);
        expect(state(), const NodeBlinkState());

        // The old ticker is gone
        async.elapse(const Duration(seconds: 5));
        expect(state(), const NodeBlinkState());
      });
    });

    test('marks the write in flight as a stop', () {
      fakeAsync((async) {
        notifier().start(nodeA);
        async.flushMicrotasks();
        final answer = Completer<void>();
        when(() => service.setBlink(nodeA, on: false))
            .thenAnswer((_) => answer.future);

        notifier().stop(nodeA);
        async.flushMicrotasks();

        expect(state().pending, nodeA);
        expect(state().stopping, isTrue);
        answer.complete();
        async.flushMicrotasks();
      });
    });

    test('an error that is not a ServiceError ends the stop', () {
      fakeAsync((async) {
        notifier().start(nodeA);
        async.flushMicrotasks();
        when(() => service.setBlink(nodeA, on: false))
            .thenThrow(StateError('a bug of ours'));

        Object? thrown;
        notifier().stop(nodeA).catchError((Object e) => thrown = e);
        async.flushMicrotasks();

        expect(thrown, isA<UnexpectedError>());
        expect(state().isBusy, isFalse);
        expect(state().isBlinking(nodeA), isTrue);
      });
    });

    test('a failed stop keeps the countdown and is rethrown', () {
      fakeAsync((async) {
        notifier().start(nodeA);
        async.flushMicrotasks();
        when(() => service.setBlink(nodeA, on: false))
            .thenThrow(const NetworkError());

        Object? thrown;
        notifier().stop(nodeA).catchError((Object e) => thrown = e);
        async.flushMicrotasks();

        expect(thrown, isA<NetworkError>());
        expect(state().isBlinking(nodeA), isTrue);
        expect(state().isBusy, isFalse);

        async.elapse(const Duration(seconds: 20));
        expect(state().isBlinking(nodeA), isFalse);
      });
    });
  });
}
