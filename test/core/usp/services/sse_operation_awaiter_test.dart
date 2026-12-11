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

void main() {
  late MockUspBridgeClient mockBridge;
  late MockUspClient mockUsp;
  late SseManager manager;
  late SseOperationAwaiter awaiter;
  late StreamController<SseEvent> streamController;
  // The key the awaiter mints, and so the one the router would echo.
  var nextKey = 'test-key-123';

  setUp(() {
    nextKey = 'test-key-123';
    mockBridge = MockUspBridgeClient();
    mockUsp = MockUspClient();
    streamController = StreamController<SseEvent>();

    when(() => mockBridge.notifications())
        .thenAnswer((_) => streamController.stream);
    when(() => mockBridge.subscribe(
          subscriptionId: any(named: 'subscriptionId'),
          path: any(named: 'path'),
          notifType: any(named: 'notifType'),
        )).thenAnswer((_) async => {});
    when(() => mockBridge.unsubscribe(
          subscriptionId: any(named: 'subscriptionId'),
        )).thenAnswer((_) async => {});
    when(() => mockBridge.abortSse()).thenReturn(null);

    when(() => mockUsp.onSseSubscribe = any(that: anything)).thenReturn(null);
    when(() => mockUsp.onTokenRefreshed = any(that: anything)).thenReturn(null);
    when(() => mockUsp.operate(any(),
            args: any(named: 'args'), commandKey: any(named: 'commandKey')))
        .thenAnswer((_) async => {'commandKey': 'test-key-123'});

    manager = SseManager(
      usp: mockUsp,
      bridge: mockBridge,
      strategy: FakeSseOperationStrategy(mockBridge),
    );
    awaiter = SseOperationAwaiter(manager, mockUsp,
        hasStore: false, newCommandKey: () => nextKey);
  });

  tearDown(() async {
    // Release the held pair so the next test starts with none.
    await awaiter.tearDownSharedSessionNow();
    if (!streamController.isClosed) {
      streamController.close();
    }
    await manager.dispose();
  });

  /// Helper: connect the manager and transition to connected state.
  Future<void> connectManager() async {
    await manager.connect();
    streamController.add(heartbeatEvent());
    await Future.delayed(const Duration(milliseconds: 50));
  }

  // ---------------------------------------------------------------------------
  // execute — SSE path
  // ---------------------------------------------------------------------------
  group('execute — SSE path', () {
    test('subscribes OperationComplete and fires operate', () async {
      await connectManager();

      // Start execute in background — it will wait for SSE result
      final future = awaiter.execute(
        operateCommand: 'Device.IP.Diagnostics.IPPing()',
        referencePath: 'Device.IP.Diagnostics.IPPing()',
        args: {'Host': '8.8.8.8'},
        timeout: const Duration(seconds: 5),
      );

      await Future.delayed(const Duration(milliseconds: 50));

      // Verify operate was called
      verify(() => mockUsp.operate(
            'Device.IP.Diagnostics.IPPing()',
            args: {'Host': '8.8.8.8'},
            commandKey: any(named: 'commandKey'),
          )).called(1);

      // Verify subscription was registered
      verify(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: 'Device.IP.Diagnostics.IPPing()',
            notifType: 4, // OperationComplete
          )).called(1);

      // Now deliver the result via SSE
      streamController.add(notificationEvent(
        subscriptionId: 'cpe-internal-id',
        type: 'OperationComplete',
        operComplete: {
          'command_name': 'IPPing()',
          'command_key': 'test-key-123',
          'output_args': {
            'Status': 'Complete',
            'SuccessCount': '5',
          },
        },
      ));

      final result = await future;
      expect(result.commandName, 'IPPing()');
      expect(result.status, 'Complete');
      expect(result.outputArgs['SuccessCount'], '5');
    });

    test('wildcard handler matches by commandKey', () async {
      await connectManager();

      nextKey = 'specific-key-456';

      final future = awaiter.execute(
        operateCommand: 'Device.IP.Diagnostics.TraceRoute()',
        referencePath: 'Device.IP.Diagnostics.TraceRoute()',
        timeout: const Duration(seconds: 5),
      );

      await Future.delayed(const Duration(milliseconds: 50));

      // Wrong commandKey — should not match
      streamController.add(notificationEvent(
        subscriptionId: 'cpe-1',
        type: 'OperationComplete',
        operComplete: {
          'command_name': 'TraceRoute()',
          'command_key': 'wrong-key',
          'output_args': {'Status': 'Complete'},
        },
      ));
      await Future.delayed(Duration.zero);

      // Right commandKey — should match
      streamController.add(notificationEvent(
        subscriptionId: 'cpe-2',
        type: 'OperationComplete',
        operComplete: {
          'command_name': 'TraceRoute()',
          'command_key': 'specific-key-456',
          'output_args': {'Status': 'Complete'},
        },
      ));

      final result = await future;
      expect(result.commandKey, 'specific-key-456');
    });

    test('result parsed from oper_complete payload', () async {
      await connectManager();

      final future = awaiter.execute(
        operateCommand: 'Device.IP.Diagnostics.IPPing()',
        referencePath: 'Device.IP.Diagnostics.IPPing()',
        timeout: const Duration(seconds: 5),
      );

      await Future.delayed(const Duration(milliseconds: 50));

      streamController.add(notificationEvent(
        subscriptionId: 'cpe-1',
        type: 'OperationComplete',
        operComplete: {
          'command_name': 'IPPing()',
          'command_key': 'test-key-123',
          'output_args': {
            'Status': 'Complete',
            'SuccessCount': '10',
            'FailureCount': '0',
            'AverageResponseTime': '15',
          },
        },
      ));

      final result = await future;
      expect(result.commandName, 'IPPing()');
      expect(result.commandKey, 'test-key-123');
      expect(result.outputArgs['SuccessCount'], '10');
      expect(result.outputArgs['AverageResponseTime'], '15');
    });

    test('timeout throws TimeoutError', () async {
      await connectManager();

      expect(
        () => awaiter.execute(
          operateCommand: 'Device.IP.Diagnostics.IPPing()',
          referencePath: 'Device.IP.Diagnostics.IPPing()',
          timeout: const Duration(milliseconds: 200),
        ),
        throwsA(isA<TimeoutError>()),
      );
    });

    test('cleanup called even on timeout', () async {
      await connectManager();

      try {
        await awaiter.execute(
          operateCommand: 'Device.IP.Diagnostics.IPPing()',
          referencePath: 'Device.IP.Diagnostics.IPPing()',
          timeout: const Duration(milliseconds: 200),
        );
      } catch (_) {}

      await Future.delayed(const Duration(milliseconds: 50));

      // Unsubscribe should have been called (cleanup)
      verify(() => mockBridge.unsubscribe(
            subscriptionId: any(named: 'subscriptionId'),
          )).called(greaterThanOrEqualTo(1));
    });
  });

  // ---------------------------------------------------------------------------
  // executeNoWait
  // ---------------------------------------------------------------------------
  group('executeNoWait', () {
    test('calls usp.operate', () async {
      await awaiter.executeNoWait(
        operateCommand: 'Device.IP.Diagnostics.IPPing()',
        args: {'Host': '8.8.8.8'},
      );

      verify(() => mockUsp.operate(
            'Device.IP.Diagnostics.IPPing()',
            args: {'Host': '8.8.8.8'},
            commandKey: any(named: 'commandKey'),
          )).called(1);
    });

    test('does not subscribe or wait', () async {
      await awaiter.executeNoWait(
        operateCommand: 'Device.IP.Diagnostics.IPPing()',
      );

      verifyNever(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: any(named: 'path'),
            notifType: any(named: 'notifType'),
          ));
    });
  });

  // ---------------------------------------------------------------------------
  // _parseOperateResult (tested indirectly)
  // ---------------------------------------------------------------------------
  group('parseOperateResult', () {
    test('valid oper_complete payload returns OperateResult', () async {
      await connectManager();

      final future = awaiter.execute(
        operateCommand: 'Device.IP.Diagnostics.IPPing()',
        referencePath: 'Device.IP.Diagnostics.IPPing()',
        timeout: const Duration(seconds: 5),
      );

      await Future.delayed(const Duration(milliseconds: 50));

      streamController.add(notificationEvent(
        subscriptionId: 'cpe-1',
        type: 'OperationComplete',
        operComplete: {
          'command_name': 'IPPing()',
          'command_key': 'test-key-123',
          'output_args': {'Status': 'Complete'},
        },
      ));

      final result = await future;
      expect(result, isNotNull);
      expect(result.isComplete, isTrue);
    });

    test('missing oper_complete does not match', () async {
      await connectManager();

      final future = awaiter.execute(
        operateCommand: 'Device.IP.Diagnostics.IPPing()',
        referencePath: 'Device.IP.Diagnostics.IPPing()',
        timeout: const Duration(milliseconds: 500),
      );

      await Future.delayed(const Duration(milliseconds: 50));

      // Notification without oper_complete — should be ignored
      streamController.add(notificationEvent(
        subscriptionId: 'cpe-1',
        type: 'OperationComplete',
      ));

      expect(() => future, throwsA(isA<TimeoutError>()));
    });

    test('a cmd_failure is a refusal', () async {
      await connectManager();

      final future = awaiter.execute(
        operateCommand: 'Device.IP.Diagnostics.IPPing()',
        referencePath: 'Device.IP.Diagnostics.IPPing()',
        timeout: const Duration(seconds: 5),
      );
      await Future.delayed(const Duration(milliseconds: 50));

      streamController.add(notificationEvent(
        subscriptionId: 'cpe-1',
        type: 'OperationComplete',
        operComplete: {
          'command_name': 'IPPing()',
          'command_key': 'test-key-123',
          'cmd_failure': {'err_code': '7004', 'err_msg': 'refused'},
        },
      ));

      final result = await future;
      expect(result.isFailure, isTrue);
      expect(result.errorCode, '7004');
      expect(result.errorMessage, 'refused');
      // `cmd_failure` carries no `Status` of its own, so a caller checking
      // `isError` has to be told something.
      expect(result.status, 'Error');
    });

    test('a cmd_failure the router did not put a code in is still a refusal',
        () async {
      // The one misparse that matters on this channel. `cmd_failure` is the only
      // way a refusal ever arrives, and keying "was this refused" off having
      // successfully read `err_code` out of it meant a refusal named with a
      // message and no code — or with a third spelling of the code, after the two
      // this already hedges — read as a **success**. For a firmware check that is
      // "you are up to date"; for an install it is "still installing" for the full
      // twenty-minute ceiling.
      await connectManager();

      final future = awaiter.execute(
        operateCommand: 'Device.IP.Diagnostics.IPPing()',
        referencePath: 'Device.IP.Diagnostics.IPPing()',
        timeout: const Duration(seconds: 5),
      );
      await Future.delayed(const Duration(milliseconds: 50));

      streamController.add(notificationEvent(
        subscriptionId: 'cpe-1',
        type: 'OperationComplete',
        operComplete: {
          'command_name': 'IPPing()',
          'command_key': 'test-key-123',
          'cmd_failure': {'err_msg': 'not permitted'},
        },
      ));

      final result = await future;
      expect(result.isFailure, isTrue);
      expect(result.status, 'Error');
      // Still null, deliberately: the router named no code and inventing one
      // would put a fabricated value in the message the user reads.
      expect(result.errorCode, isNull);
      expect(result.errorMessage, 'not permitted');
    });

    test('an OperationComplete carrying neither key is a success (#1579)',
        () async {
      // The third outcome, and the one that read as `Unknown` until #1579. A
      // diagnostic that ran and produced nothing carries **neither**
      // `output_args` nor `cmd_failure` — the spec's rule is that the *absence*
      // of `cmd_failure` is what makes an OperationComplete a success, so a
      // missing `output_args` says nothing about the outcome.
      //
      // This is why the defect survived: every other fixture in this file feeds
      // `output_args`, and with one present the expression that produced
      // `Unknown` is never reached.
      await connectManager();

      final future = awaiter.execute(
        operateCommand: 'Device.IP.Diagnostics.IPPing()',
        referencePath: 'Device.IP.Diagnostics.IPPing()',
        timeout: const Duration(seconds: 5),
      );
      await Future.delayed(const Duration(milliseconds: 50));

      streamController.add(notificationEvent(
        subscriptionId: 'cpe-1',
        type: 'OperationComplete',
        operComplete: {
          'command_name': 'IPPing()',
          'command_key': 'test-key-123',
        },
      ));

      final result = await future;
      expect(result.isComplete, isTrue,
          reason: 'no cmd_failure means the command completed');
      expect(result.isFailure, isFalse);
      expect(result.status, 'Complete');
      expect(result.outputArgs, isEmpty);
      // Nameable, which is the half `status: 'Complete'` alone would hide: a
      // caller that needs to tell "completed and told us nothing" from
      // "completed and told us something" has one question to ask.
      expect(result.completedWithoutOutput, isTrue);
    });

    test('output_args without a Status is still a success (#1579)', () async {
      // The same defect from the other side. `output_args` present but carrying
      // no `Status` key also read as `Unknown`, so "the router answered" and "the
      // router said nothing at all" were the same value to a caller.
      await connectManager();

      final future = awaiter.execute(
        operateCommand: 'Device.IP.Diagnostics.IPPing()',
        referencePath: 'Device.IP.Diagnostics.IPPing()',
        timeout: const Duration(seconds: 5),
      );
      await Future.delayed(const Duration(milliseconds: 50));

      streamController.add(notificationEvent(
        subscriptionId: 'cpe-1',
        type: 'OperationComplete',
        operComplete: {
          'command_name': 'IPPing()',
          'command_key': 'test-key-123',
          'output_args': {'SuccessCount': '4'},
        },
      ));

      final result = await future;
      expect(result.isComplete, isTrue);
      expect(result.status, 'Complete');
      expect(result.outputArgs['SuccessCount'], '4');
      // Not this one: the router did produce output args.
      expect(result.completedWithoutOutput, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // Shared Session
  // ---------------------------------------------------------------------------
  group('Shared Session', () {
    test('startSharedSession creates subscription', () async {
      await connectManager();

      await awaiter.startSharedSession(referencePath: 'Device.IP.Diagnostics.');

      verify(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: 'Device.IP.Diagnostics.',
            notifType: 4, // OperationComplete
          )).called(1);
    });

    test('a forced teardown unsubscribes the pair', () async {
      await connectManager();

      await awaiter.startSharedSession(referencePath: 'Device.IP.Diagnostics.');
      await awaiter.endSharedSession();
      await awaiter.tearDownSharedSessionNow();

      verify(() => mockBridge.unsubscribe(
            subscriptionId: any(named: 'subscriptionId'),
          )).called(1);
    });

    test('executeInSession uses shared subscription', () async {
      await connectManager();

      await awaiter.startSharedSession(referencePath: 'Device.IP.Diagnostics.');

      // Reset verification for subscribe to check it's not called again
      clearInteractions(mockBridge);

      final future = awaiter.executeInSession(
        operateCommand: 'Device.IP.Diagnostics.IPPing()',
        args: {'Host': '8.8.8.8'},
        timeout: const Duration(seconds: 5),
      );

      await Future.delayed(const Duration(milliseconds: 50));

      // Verify operate was called
      verify(() => mockUsp.operate(
            'Device.IP.Diagnostics.IPPing()',
            args: {'Host': '8.8.8.8'},
            commandKey: any(named: 'commandKey'),
          )).called(1);

      // Verify NO new subscription was created (uses shared session)
      verifyNever(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: any(named: 'path'),
            notifType: any(named: 'notifType'),
          ));

      // Deliver result
      streamController.add(notificationEvent(
        subscriptionId: 'shared-session-id',
        type: 'OperationComplete',
        operComplete: {
          'command_name': 'IPPing()',
          'command_key': 'test-key-123',
          'output_args': {'Status': 'Complete', 'SuccessCount': '3'},
        },
      ));

      final result = await future;
      expect(result.status, 'Complete');

      await awaiter.endSharedSession();
    });

    test('executeInSession throws if no shared session active', () async {
      await connectManager();

      expect(
        () => awaiter.executeInSession(
          operateCommand: 'Device.IP.Diagnostics.IPPing()',
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('multiple executeInSession calls share same subscription', () async {
      await connectManager();

      await awaiter.startSharedSession(referencePath: 'Device.IP.Diagnostics.');

      clearInteractions(mockBridge);

      // First operation
      final future1 = awaiter.executeInSession(
        operateCommand: 'Device.IP.Diagnostics.IPPing()',
        args: {'Host': '8.8.8.8'},
        timeout: const Duration(seconds: 5),
      );

      await Future.delayed(const Duration(milliseconds: 50));

      streamController.add(notificationEvent(
        subscriptionId: 'shared',
        type: 'OperationComplete',
        operComplete: {
          'command_name': 'IPPing()',
          'command_key': 'test-key-123',
          'output_args': {'Status': 'Complete'},
        },
      ));

      await future1;

      // Second operation — same session
      nextKey = 'test-key-456';

      final future2 = awaiter.executeInSession(
        operateCommand: 'Device.IP.Diagnostics.TraceRoute()',
        args: {'Host': 'google.com'},
        timeout: const Duration(seconds: 5),
      );

      await Future.delayed(const Duration(milliseconds: 50));

      streamController.add(notificationEvent(
        subscriptionId: 'shared',
        type: 'OperationComplete',
        operComplete: {
          'command_name': 'TraceRoute()',
          'command_key': 'test-key-456',
          'output_args': {'Status': 'Complete'},
        },
      ));

      await future2;

      // NO new subscriptions should have been created
      verifyNever(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: any(named: 'path'),
            notifType: any(named: 'notifType'),
          ));

      await awaiter.endSharedSession();
    });

    test('execute() uses shared session if active', () async {
      await connectManager();

      await awaiter.startSharedSession(referencePath: 'Device.IP.Diagnostics.');

      clearInteractions(mockBridge);

      final future = awaiter.execute(
        operateCommand: 'Device.IP.Diagnostics.IPPing()',
        referencePath: 'Device.IP.Diagnostics.IPPing()',
        timeout: const Duration(seconds: 5),
      );

      await Future.delayed(const Duration(milliseconds: 50));

      // Should NOT create a new subscription since shared session is active
      verifyNever(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: any(named: 'path'),
            notifType: any(named: 'notifType'),
          ));

      streamController.add(notificationEvent(
        subscriptionId: 'shared',
        type: 'OperationComplete',
        operComplete: {
          'command_name': 'IPPing()',
          'command_key': 'test-key-123',
          'output_args': {'Status': 'Complete'},
        },
      ));

      final result = await future;
      expect(result.isComplete, isTrue);

      await awaiter.endSharedSession();
    });

    test('two acquires share single subscription (ref-count)', () async {
      await connectManager();

      await awaiter.startSharedSession(referencePath: 'Device.IP.Diagnostics.');
      await awaiter.startSharedSession(referencePath: 'Device.IP.Diagnostics.');

      // Second acquire only increments ref-count; subscribe runs once
      verify(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: any(named: 'path'),
            notifType: any(named: 'notifType'),
          )).called(1);

      // First release: ref-count > 0, no teardown
      await awaiter.endSharedSession();
      verifyNever(() => mockBridge.unsubscribe(
            subscriptionId: any(named: 'subscriptionId'),
          ));

      // Second release: ref-count hits zero, and the pair is still held for
      // the session. Force a teardown to assert the unsubscribe call.
      await awaiter.endSharedSession();
      verifyNever(() => mockBridge.unsubscribe(
            subscriptionId: any(named: 'subscriptionId'),
          ));
      await awaiter.tearDownSharedSessionNow();
      verify(() => mockBridge.unsubscribe(
            subscriptionId: any(named: 'subscriptionId'),
          )).called(1);
    });

    test('endSharedSession beyond zero is no-op', () async {
      await connectManager();

      await awaiter.startSharedSession(referencePath: 'Device.IP.Diagnostics.');
      await awaiter.endSharedSession();
      await awaiter.endSharedSession(); // Already at zero — no-op
      await awaiter.tearDownSharedSessionNow();

      // Unsubscribe should only be called once
      verify(() => mockBridge.unsubscribe(
            subscriptionId: any(named: 'subscriptionId'),
          )).called(1);
    });

    test('multi referencePaths subscribes each path', () async {
      await connectManager();

      await awaiter.startSharedSession(referencePaths: const [
        'Device.IP.Diagnostics.',
        'Device.DNS.Diagnostics.',
      ]);

      verify(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: 'Device.IP.Diagnostics.',
            notifType: 4,
          )).called(1);
      verify(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: 'Device.DNS.Diagnostics.',
            notifType: 4,
          )).called(1);

      await awaiter.endSharedSession();
      await awaiter.tearDownSharedSessionNow();

      // Both subscriptions cleaned up
      verify(() => mockBridge.unsubscribe(
            subscriptionId: any(named: 'subscriptionId'),
          )).called(2);
    });

    test('a later page load registers the same ids, so it replaces the pair',
        () async {
      // #2049 item 9: with an id minted per page load, a reload left the
      // previous page's pair on the router, and the router then sent — and
      // Guardian stored — every diagnostic result once per pair.
      await connectManager();
      const paths = ['Device.IP.Diagnostics.', 'Device.DNS.Diagnostics.'];
      await awaiter.startSharedSession(referencePaths: paths);
      final firstLoad = verify(() => mockBridge.subscribe(
            subscriptionId: captureAny(named: 'subscriptionId'),
            path: any(named: 'path'),
            notifType: 4,
          )).captured;

      final reloadedManager = SseManager(
        usp: mockUsp,
        bridge: mockBridge,
        strategy: FakeSseOperationStrategy(mockBridge),
      );
      final reloaded = SseOperationAwaiter(reloadedManager, mockUsp,
          hasStore: false, newCommandKey: () => nextKey);
      await reloaded.startSharedSession(referencePaths: paths);
      final secondLoad = verify(() => mockBridge.subscribe(
            subscriptionId: captureAny(named: 'subscriptionId'),
            path: any(named: 'path'),
            notifType: 4,
          )).captured;

      expect(secondLoad, firstLoad);
      expect(firstLoad.toSet(), hasLength(2));
      await reloaded.tearDownSharedSessionNow();
      await reloadedManager.dispose();
    });

    test('startSharedSession requires path argument', () async {
      await connectManager();

      expect(
        () => awaiter.startSharedSession(),
        throwsA(isA<ArgumentError>()),
      );
    });

    // -------------------------------------------------------------------------
    // The pair is held for the session (#2049). Tearing it down when the last
    // page released it is what a page load re-registering it fought with, and
    // under Remote Assistance each teardown and re-registration is a round
    // trip to Guardian that a Ping started on the next page waited behind.
    // -------------------------------------------------------------------------
    test('leaving the page keeps the pair, and the next page reuses it', () {
      fakeAsync((async) {
        final sessionManager = SseManager(
          usp: mockUsp,
          bridge: mockBridge,
          strategy: FakeSseOperationStrategy(mockBridge),
        );
        final sessionAwaiter =
            SseOperationAwaiter(sessionManager, mockUsp, hasStore: false);
        const paths = ['Device.IP.Diagnostics.', 'Device.DNS.Diagnostics.'];

        sessionAwaiter.startSharedSession(referencePaths: paths);
        async.flushMicrotasks();
        sessionAwaiter.endSharedSession();
        async.elapse(const Duration(minutes: 10));

        verifyNever(() => mockBridge.unsubscribe(
              subscriptionId: any(named: 'subscriptionId'),
            ));
        expect(sessionAwaiter.hasSharedSubscription, isTrue);

        clearInteractions(mockBridge);
        sessionAwaiter.startSharedSession(referencePaths: paths);
        async.flushMicrotasks();
        verifyNever(() => mockBridge.subscribe(
              subscriptionId: any(named: 'subscriptionId'),
              path: any(named: 'path'),
              notifType: any(named: 'notifType'),
            ));

        sessionAwaiter.dispose();
        sessionManager.dispose();
        async.flushMicrotasks();
      });
    });

    test('a session\'s end forgets the pair, so the next session registers it',
        () async {
      await connectManager();
      const paths = ['Device.IP.Diagnostics.', 'Device.DNS.Diagnostics.'];
      await awaiter.startSharedSession(referencePaths: paths);
      await awaiter.endSharedSession();

      // Logout: the registry forgets every subscription, and under Remote
      // Assistance Guardian is told to drop them all, this pair included.
      await manager.disconnect();
      expect(awaiter.hasSharedSubscription, isFalse);

      clearInteractions(mockBridge);
      await awaiter.startSharedSession(referencePaths: paths);
      verify(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: any(named: 'path'),
            notifType: 4,
          )).called(2);
    });

    test('tearDownSharedSessionNow forces immediate teardown', () async {
      await connectManager();

      await awaiter.startSharedSession(referencePath: 'Device.IP.Diagnostics.');
      await awaiter.endSharedSession();

      // Held for the session — no unsubscribe yet.
      verifyNever(() => mockBridge.unsubscribe(
            subscriptionId: any(named: 'subscriptionId'),
          ));

      await awaiter.tearDownSharedSessionNow();

      verify(() => mockBridge.unsubscribe(
            subscriptionId: any(named: 'subscriptionId'),
          )).called(1);
      expect(awaiter.hasSharedSubscription, isFalse);
    });
  });
}
