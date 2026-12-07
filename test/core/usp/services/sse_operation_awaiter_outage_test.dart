// #2049 — a diagnostic when the network between the browser and the router
// misbehaves: a late Operate response, the stream down, an outage longer than
// the diagnostic's own timeout.
//
// Same harness as `sse_operation_awaiter_reconcile_test.dart` — a real
// `SseManager` over a mocked bridge, the stream fed by a `StreamController`.
// Under `fakeAsync` where the behaviour is measured in tens of seconds; in real
// time where a reconnect is involved, because a reconnect cancels the old
// stream's subscription, whose future completes in the root zone, so under the
// fake clock the new stream never opens.

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/services/sse_manager.dart';
import 'package:privacy_gui/core/usp/services/sse_operation_awaiter.dart';
import 'package:privacy_gui/core/usp/services/usp_bridge_client.dart';

import '../helpers.dart';
import '../mocks.dart';

const _ping = 'Device.IP.Diagnostics.IPPing()';

/// The `oper_complete` of a ping the router finished, under [commandKey].
Map<String, dynamic> _operComplete(String commandKey) => {
      'command_name': 'IPPing()',
      'command_key': commandKey,
      'output_args': {'Status': 'Complete', 'SuccessCount': '4'},
    };

SseEvent _pingComplete(String commandKey) => notificationEvent(
      subscriptionId: 'any',
      type: 'OperationComplete',
      operComplete: _operComplete(commandKey),
    );

/// That ping as a row of Guardian's `results` store.
List<Object?> _stored(String commandKey) => [
      {'oper_complete': _operComplete(commandKey)},
    ];

/// What a diagnostic answered, recorded without awaiting it.
class _Outcome {
  OperateResult? result;
  Object? error;
  late final Future<void> settled;

  _Outcome(Future<OperateResult> diagnostic) {
    settled = diagnostic.then<void>((r) {
      result = r;
    }, onError: (Object e) {
      error = e;
    });
  }
}

void main() {
  late MockUspBridgeClient bridge;
  late MockUspClient usp;
  late StreamController<SseEvent> stream;
  // The key the awaiter mints, and so the one the router would echo.
  var nextKey = 'k';

  setUp(() {
    nextKey = 'k';
    bridge = MockUspBridgeClient();
    usp = MockUspClient();
    stream = StreamController<SseEvent>.broadcast();

    when(() => bridge.notifications()).thenAnswer((_) => stream.stream);
    when(() => bridge.subscribe(
          subscriptionId: any(named: 'subscriptionId'),
          path: any(named: 'path'),
          notifType: any(named: 'notifType'),
        )).thenAnswer((_) async => {});
    when(() => bridge.unsubscribe(subscriptionId: any(named: 'subscriptionId')))
        .thenAnswer((_) async => {});
    when(() => bridge.abortSse()).thenReturn(null);
    when(() => bridge.results(any())).thenAnswer((_) async => const []);

    when(() => usp.onSseSubscribe = any(that: anything)).thenReturn(null);
    when(() => usp.onTokenRefreshed = any(that: anything)).thenReturn(null);
    when(() => usp.operate(any(),
            args: any(named: 'args'), commandKey: any(named: 'commandKey')))
        .thenAnswer((_) async => {'commandKey': nextKey});
  });

  SseManager newManager() => SseManager(
        usp: usp,
        bridge: bridge,
        strategy: FakeSseOperationStrategy(bridge),
      );

  _Outcome ping(SseOperationAwaiter awaiter, Duration timeout) =>
      _Outcome(awaiter.execute(
        operateCommand: _ping,
        referencePath: 'Device.IP.Diagnostics.',
        timeout: timeout,
      ));

  /// A connected manager and its awaiter, built inside the fake zone so every
  /// timer they start runs on the fake clock.
  SseOperationAwaiter connectedFake(FakeAsync async) {
    final manager = newManager();
    final awaiter =
        SseOperationAwaiter(manager, usp, newCommandKey: () => nextKey);
    manager.connect();
    async.flushMicrotasks();
    stream.add(heartbeatEvent());
    async.flushMicrotasks();
    return awaiter;
  }

  group('with the stream down', () {
    test('a diagnostic still subscribes, never polls, and reads the store', () {
      fakeAsync((async) {
        // Never connected: the reconnect window before "Connection lost".
        final awaiter = SseOperationAwaiter(newManager(), usp,
            newCommandKey: () => nextKey);
        nextKey = 'down-key';
        when(() => bridge.results('down-key'))
            .thenAnswer((_) async => _stored('down-key'));

        final outcome = ping(awaiter, const Duration(seconds: 30));
        async.elapse(const Duration(seconds: 31));

        verify(() => bridge.subscribe(
              subscriptionId: any(named: 'subscriptionId'),
              path: 'Device.IP.Diagnostics.',
              notifType: 4,
            )).called(1);
        // `Device.IP.Diagnostics.IPPing.` does not exist on the router (7026),
        // so a poll for its DiagnosticsState could never succeed.
        verifyNever(() => usp.get(any()));
        expect(outcome.result?.commandKey, 'down-key');
      });
    });
  });

  group('a reconnect', () {
    Future<void> settle([int ms = 20]) =>
        Future<void>.delayed(Duration(milliseconds: ms));

    /// A connected manager and its awaiter, on the real clock.
    Future<(SseManager, SseOperationAwaiter)> connected() async {
      final manager = newManager();
      final awaiter =
          SseOperationAwaiter(manager, usp, newCommandKey: () => nextKey);
      addTearDown(() async {
        awaiter.dispose();
        await manager.dispose();
      });
      await manager.connect();
      stream.add(heartbeatEvent());
      await settle();
      nextKey = 'k';
      return (manager, awaiter);
    }

    Future<void> reconnect(SseManager manager) async {
      stream = StreamController<SseEvent>.broadcast();
      await manager.connect();
      stream.add(heartbeatEvent());
    }

    test('reads the store once the new stream delivers, not when it opens',
        () async {
      final (manager, awaiter) = await connected();
      ping(awaiter, const Duration(seconds: 5));
      await settle();

      // Opened, nothing delivered yet. During an outage every reconnect
      // attempt is this, and a read here fails with `Failed to fetch`.
      stream = StreamController<SseEvent>.broadcast();
      await manager.connect();
      await settle();
      verifyNever(() => bridge.results(any()));

      stream.add(heartbeatEvent());
      await settle();
      verify(() => bridge.results('k')).called(1);
    });

    test('that comes after the timeout still recovers the result', () async {
      final (manager, awaiter) = await connected();
      final outcome = ping(awaiter, const Duration(milliseconds: 100));
      await settle();

      // The network goes, and stays gone well past the diagnostic's timeout.
      await stream.close();
      await settle(500);
      verify(() => bridge.results('k')).called(1); // the read at the timeout
      expect(outcome.error, isNull, reason: 'an outage is not an answer');
      expect(outcome.result, isNull);

      // It comes back, and the router's result is in Guardian's store.
      when(() => bridge.results('k')).thenAnswer((_) async => _stored('k'));
      await reconnect(manager);
      await outcome.settled;

      expect(outcome.error, isNull);
      expect(outcome.result?.commandKey, 'k');
    });

    test('that never comes is given up when the session ends', () async {
      final (manager, awaiter) = await connected();
      final outcome = ping(awaiter, const Duration(milliseconds: 100));
      await settle();
      await stream.close();
      await settle(500);
      verify(() => bridge.results('k')).called(1); // the read at the timeout
      expect(outcome.error, isNull);

      // A logout, bridge mode or a LAN IP change ends the session with an
      // intentional disconnect. Under Remote Assistance the manager and this
      // awaiter outlive it, so nothing else would end the wait.
      await manager.disconnect();
      await outcome.settled
          .timeout(const Duration(seconds: 1), onTimeout: () {});
      expect(outcome.error, isA<TimeoutError>());
    });

    test('is not waited for after the session ended, until a stream connects',
        () async {
      final (manager, awaiter) = await connected();
      await manager.disconnect();

      // The stream is down and the store has nothing, the shape of an outage,
      // but the session is over: no reconnect is coming to read for it.
      final afterEnd = ping(awaiter, const Duration(milliseconds: 100));
      await settle(500);
      expect(afterEnd.error, isA<TimeoutError>());

      // The next session's stream connects, and an outage there is waited
      // out again.
      await reconnect(manager);
      await settle();
      final nextSession = ping(awaiter, const Duration(milliseconds: 100));
      await settle();
      await stream.close();
      await settle(500);
      expect(nextSession.error, isNull, reason: 'an outage is not an answer');
    });

    test('that never comes is given up when the awaiter is disposed', () async {
      final (_, awaiter) = await connected();
      final outcome = ping(awaiter, const Duration(milliseconds: 100));
      await settle();
      await stream.close();
      await settle(500);
      expect(outcome.error, isNull);

      // The provider rebuilt the awaiter; the old one's wait must not outlive it.
      awaiter.dispose();
      await outcome.settled;
      expect(outcome.error, isA<TimeoutError>());
    });

    test('is not waited for where there is no store to read', () async {
      // The local bridge serves no stored results: the read throws. Waiting
      // for a reconnect there would only delay the same timeout.
      final (_, awaiter) = await connected();
      when(() => bridge.results(any()))
          .thenThrow(StateError('this transport has no RemoteReads'));
      final outcome = ping(awaiter, const Duration(milliseconds: 100));
      await settle();
      await stream.close();
      await settle(500);

      expect(outcome.error, isA<TimeoutError>());
    });
  });

  group('a lost Operate response', () {
    test('still gets the result, read from the store under the key it sent',
        () {
      fakeAsync((async) {
        final awaiter = connectedFake(async);
        // The network drops right after Run Ping: the router has the Operate
        // and Guardian stores its result, but the response never arrives.
        when(() =>
            usp.operate(any(),
                args: any(named: 'args'),
                commandKey: any(named: 'commandKey'))).thenAnswer((_) async =>
            throw 'Transport error: HTTP error: TypeError: Failed to fetch');
        when(() => bridge.results(any())).thenAnswer(
            (inv) async => _stored(inv.positionalArguments.single as String));

        final outcome = ping(awaiter, const Duration(seconds: 30));
        async.elapse(const Duration(seconds: 31));

        final sent = verify(() => usp.operate(_ping,
                args: any(named: 'args'),
                commandKey: captureAny(named: 'commandKey'))).captured.single
            as String?;
        expect(sent, isNotNull);
        expect(outcome.error, isNull);
        expect(outcome.result?.commandKey, sent);
      });
    });
  });

  group('a late Operate response', () {
    test('is waited for rather than sent again, and its result arrives', () {
      fakeAsync((async) {
        final awaiter = connectedFake(async);
        final ack = Completer<Map<String, dynamic>>();
        when(() => usp.operate(any(),
                args: any(named: 'args'), commandKey: any(named: 'commandKey')))
            .thenAnswer((_) => ack.future);

        nextKey = 'late-key';
        final outcome = ping(awaiter, const Duration(seconds: 30));

        // Past the 15 s the response used to be given before a second
        // Operate went out — which ran the diagnostic on the router twice.
        async.elapse(const Duration(seconds: 20));
        stream.add(heartbeatEvent());
        ack.complete({'commandKey': 'late-key'});
        async.flushMicrotasks();
        stream.add(_pingComplete('late-key'));
        async.flushMicrotasks();

        expect(outcome.error, isNull);
        expect(outcome.result?.commandKey, 'late-key');
        verify(() => usp.operate(_ping,
            args: any(named: 'args'),
            commandKey: any(named: 'commandKey'))).called(1);
      });
    });

    test('that fails after the push arrived still answers with the push', () {
      fakeAsync((async) {
        final awaiter = connectedFake(async);
        final ack = Completer<Map<String, dynamic>>();
        when(() => usp.operate(any(),
                args: any(named: 'args'), commandKey: any(named: 'commandKey')))
            .thenAnswer((_) => ack.future);

        nextKey = 'pushed-key';
        final outcome = ping(awaiter, const Duration(seconds: 30));
        async.flushMicrotasks();
        // Matched by its key while the response is still out.
        stream.add(_pingComplete('pushed-key'));
        async.flushMicrotasks();
        ack.completeError(const NetworkError(detail: 'Failed to fetch'));
        async.flushMicrotasks();

        expect(outcome.error, isNull);
        expect(outcome.result?.commandKey, 'pushed-key');
      });
    });

    test('that never comes is waited out to the diagnostic\'s own timeout', () {
      fakeAsync((async) {
        final awaiter = connectedFake(async);
        when(() => usp.operate(any(),
                args: any(named: 'args'), commandKey: any(named: 'commandKey')))
            .thenAnswer((_) => Completer<Map<String, dynamic>>().future);

        // A traceroute's two minutes. The key is known without the response,
        // so the push can still arrive and the store can still be read.
        final outcome = ping(awaiter, const Duration(seconds: 120));

        // Heartbeats keep the stream connected, so the timeout is answered
        // rather than waited out as an outage.
        for (var i = 0; i < 3; i++) {
          async.elapse(const Duration(seconds: 30));
          stream.add(heartbeatEvent());
          async.flushMicrotasks();
        }
        expect(outcome.error, isNull);
        verifyNever(() => bridge.results(any()));

        async.elapse(const Duration(seconds: 31));
        verify(() => bridge.results('k')).called(1);
        expect(outcome.error, isA<TimeoutError>());
        verify(() => usp.operate(_ping,
            args: any(named: 'args'),
            commandKey: any(named: 'commandKey'))).called(1);
      });
    });
  });
}
