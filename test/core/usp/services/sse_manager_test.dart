import 'dart:async';
import 'dart:ui';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/usp/models/sse_connection_state.dart';
import 'package:privacy_gui/core/usp/services/sse_manager.dart';
import 'package:privacy_gui/core/usp/models/core_subscription_state.dart';
import 'package:privacy_gui/core/usp/models/sse_notification.dart';
import 'package:privacy_gui/core/usp/services/sse_remote_strategy.dart';
import 'package:privacy_gui/core/usp/services/usp_bridge_client.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';

import '../helpers.dart';
import '../mocks.dart';

/// Mock that captures injected callbacks instead of swallowing them.
///
/// SseManager injects `_handleSseSubscribe` and `_onTokenRefreshed` via
/// setters. The standard [MockUspClient] mocks the setters to no-op,
/// losing the references. This class stores them for direct invocation.
class _CapturingUspClient extends Mock implements UspClient {
  SseSubscribeDelegate? capturedSseSubscribe;
  VoidCallback? capturedTokenRefreshed;

  @override
  set onSseSubscribe(SseSubscribeDelegate? value) =>
      capturedSseSubscribe = value;

  @override
  SseSubscribeDelegate? get onSseSubscribe => capturedSseSubscribe;

  @override
  set onTokenRefreshed(VoidCallback? value) => capturedTokenRefreshed = value;

  @override
  VoidCallback? get onTokenRefreshed => capturedTokenRefreshed;
}

void main() {
  late MockUspBridgeClient mockBridge;
  late MockUspClient mockUsp;
  late StreamController<SseEvent> streamController;

  setUp(() {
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

    // UspClient property setters
    when(() => mockUsp.onSseSubscribe = any(that: anything)).thenReturn(null);
    when(() => mockUsp.onTokenRefreshed = any(that: anything)).thenReturn(null);
  });

  tearDown(() {
    if (!streamController.isClosed) {
      streamController.close();
    }
  });

  SseManager createManager() => SseManager(
        usp: mockUsp,
        bridge: mockBridge,
        strategy: FakeSseOperationStrategy(mockBridge),
      );

  // ---------------------------------------------------------------------------
  // Construction / wiring
  // ---------------------------------------------------------------------------
  group('Construction / wiring', () {
    test('creates connection, registry, router', () {
      final manager = createManager();

      expect(manager.connection, isNotNull);
      expect(manager.registry, isNotNull);
      expect(manager.router, isNotNull);

      manager.dispose();
    });

    test('connection.onEvent wired to router.routeEvent', () async {
      final manager = createManager();

      // Add a handler to router and verify it receives events through
      // the connection → router wiring
      int handlerCalled = 0;
      manager.router.addWildcardHandler((_) => handlerCalled++);

      await manager.connect();
      streamController.add(notificationEvent(
        subscriptionId: 'sub-1',
        type: 'ValueChange',
      ));
      await Future.delayed(Duration.zero);

      // First event transitions to connected, second event type doesn't matter
      // The notification should be routed through
      expect(handlerCalled, 1);

      await manager.dispose();
    });

    test('connection.onConnected triggers resubscribe of existing records',
        () async {
      final manager = createManager();

      // First register subscriptions via registerCoreSubscriptions
      manager.setCoreSubscriptions([
        ('wifi-vc', 'ValueChange', 'Device.WiFi.SSID.'),
      ]);
      await manager.registerCoreSubscriptions();
      expect(manager.registry.activeIds, contains('wifi-vc'));

      // Reset mock to track resubscribe calls
      reset(mockBridge);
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

      // Connect triggers onSseConnected which resubscribes existing records
      await manager.connect();
      streamController.add(heartbeatEvent());
      await Future.delayed(const Duration(milliseconds: 100));

      // Should have resubscribed
      verify(() => mockBridge.subscribe(
            subscriptionId: 'wifi-vc',
            path: 'Device.WiFi.SSID.',
            notifType: 1,
          )).called(1);

      await manager.dispose();
    });

    test('injects onSseSubscribe into UspClient', () {
      createManager();

      verify(() => mockUsp.onSseSubscribe = any(that: isNotNull)).called(1);
    });

    test('injects onTokenRefreshed into UspClient', () {
      createManager();

      verify(() => mockUsp.onTokenRefreshed = any(that: isNotNull)).called(1);
    });
  });

  // ---------------------------------------------------------------------------
  // subscribe
  // ---------------------------------------------------------------------------
  group('subscribe', () {
    test('registers subscription on registry', () async {
      final manager = createManager();

      await manager.subscribe(
        subscriptionId: 'test-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.Test.',
        onNotification: (_) {},
      );

      expect(manager.registry.activeIds, contains('test-sub'));

      await manager.dispose();
    });

    test('adds handler on router', () async {
      final manager = createManager();

      await manager.subscribe(
        subscriptionId: 'test-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.Test.',
        onNotification: (_) {},
      );

      expect(manager.router.wildcardHandlerCount, 1);

      await manager.dispose();
    });

    test('cleanup removes handler', () async {
      final manager = createManager();

      final cleanup = await manager.subscribe(
        subscriptionId: 'test-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.Test.',
        onNotification: (_) {},
      );

      await cleanup();

      expect(manager.router.wildcardHandlerCount, 0);

      await manager.dispose();
    });

    test('cleanup unregisters subscription', () async {
      final manager = createManager();

      final cleanup = await manager.subscribe(
        subscriptionId: 'test-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.Test.',
        onNotification: (_) {},
      );

      await cleanup();

      expect(manager.registry.activeIds, isNot(contains('test-sub')));

      await manager.dispose();
    });

    test('handler receives notification', () async {
      final manager = createManager();
      int handlerCalled = 0;

      await manager.subscribe(
        subscriptionId: 'test-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.Test.',
        onNotification: (_) => handlerCalled++,
      );

      await manager.connect();
      streamController.add(notificationEvent(
        subscriptionId: 'test-sub',
        type: 'ValueChange',
        valueChange: {'param_path': 'Device.Test.Value', 'param_value': '1'},
      ));
      await Future.delayed(Duration.zero);

      expect(handlerCalled, 1);

      await manager.dispose();
    });
  });

  // ---------------------------------------------------------------------------
  // Several holders of one subscription id (#1887)
  // ---------------------------------------------------------------------------
  group('holders of one subscription id', () {
    // Package widgets share one id per widget, `pkg-<widgetId>-valuechange`:
    // two live notifiers keyed by two templates of one widget hold it at once.
    Future<Future<void> Function()> hold(
      SseManager manager, {
      SseNotificationHandler? onNotification,
    }) =>
        manager.subscribe(
          subscriptionId: 'pkg-w1-valuechange',
          notifType: 'ValueChange',
          referenceList: 'Device.X.',
          onNotification: onNotification ?? (_) {},
        );

    test(
        'one holder cleaning up leaves the other subscribed and hearing, with '
        'no unregister sent', () async {
      final manager = createManager();
      addTearDown(manager.dispose);
      var heard = 0;
      final first = await hold(manager);
      await hold(manager, onNotification: (_) => heard++);

      await first();
      await manager.connect();
      streamController.add(notificationEvent(
        subscriptionId: 'pkg-w1-valuechange',
        type: 'ValueChange',
        valueChange: {'param_path': 'Device.X.Value', 'param_value': '1'},
      ));
      await Future.delayed(Duration.zero);

      verifyNever(() => mockBridge.unsubscribe(
            subscriptionId: 'pkg-w1-valuechange',
          ));
      expect(manager.registry.activeIds, contains('pkg-w1-valuechange'));
      expect(heard, 1);
    });

    test('the last holder to clean up unregisters the id, once', () async {
      final manager = createManager();
      addTearDown(manager.dispose);
      final first = await hold(manager);
      final second = await hold(manager);

      await first();
      await second();

      verify(() => mockBridge.unsubscribe(
            subscriptionId: 'pkg-w1-valuechange',
          )).called(1);
      expect(manager.registry.activeIds, isNot(contains('pkg-w1-valuechange')));
    });

    test('two holders registering one id at once send one registration',
        () async {
      final gate = Completer<Map<String, dynamic>>();
      when(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: any(named: 'path'),
            notifType: any(named: 'notifType'),
          )).thenAnswer((_) => gate.future);
      final manager = createManager();
      addTearDown(manager.dispose);

      final both = Future.wait([hold(manager), hold(manager)]);
      await Future.delayed(Duration.zero);
      gate.complete({});
      await both;

      verify(() => mockBridge.subscribe(
            subscriptionId: 'pkg-w1-valuechange',
            path: any(named: 'path'),
            notifType: any(named: 'notifType'),
          )).called(1);
    });

    test('calling one cleanup twice counts once', () async {
      final manager = createManager();
      addTearDown(manager.dispose);
      final first = await hold(manager);
      await hold(manager);

      await first();
      await first();

      verifyNever(() => mockBridge.unsubscribe(
            subscriptionId: 'pkg-w1-valuechange',
          ));
      expect(manager.registry.activeIds, contains('pkg-w1-valuechange'));
    });

    test(
        'a cleanup from before an intentional disconnect does not cancel the '
        'next session\'s holder of the id', () async {
      final manager = createManager();
      addTearDown(manager.dispose);
      final stale = await hold(manager);
      await manager.disconnect();
      await hold(manager);
      clearInteractions(mockBridge);

      await stale();

      verifyNever(() => mockBridge.unsubscribe(
            subscriptionId: any(named: 'subscriptionId'),
          ));
      expect(manager.registry.activeIds, contains('pkg-w1-valuechange'));
    });
  });

  // ---------------------------------------------------------------------------
  // Hearing a subscription: by type and path, not by id (#1887)
  // ---------------------------------------------------------------------------
  group('hearing a subscription', () {
    // Guardian sends a notification under `remote-<id>`, the id the remote
    // strategy registered there (measured on QA Guardian, 2026-11-26), so a
    // handler keyed by our id never heard it under Remote Assistance. See
    // SseNotification.subscriptionId for why no id is a key to hear by.
    Future<int Function()> listen(
      SseManager manager, {
      String notifType = 'ValueChange',
      required String referenceList,
    }) async {
      var heard = 0;
      await manager.subscribe(
        subscriptionId: 'pkg-w1-valuechange',
        notifType: notifType,
        referenceList: referenceList,
        onNotification: (_) => heard++,
      );
      await manager.connect();
      return () => heard;
    }

    void push(String path, {String type = 'ValueChange'}) {
      streamController.add(notificationEvent(
        subscriptionId: 'remote-pkg-w1-valuechange',
        type: type,
        valueChange: type == 'ValueChange'
            ? {'param_path': path, 'param_value': 'v'}
            : null,
        objCreation: type == 'ObjectCreation' ? {'obj_path': path} : null,
      ));
    }

    test(
        'a value change Guardian sends under its remote- id reaches the handler',
        () async {
      final manager = createManager();
      addTearDown(manager.dispose);
      final heard = await listen(manager, referenceList: 'Device.X.');

      push('Device.X.1.Value');
      await Future.delayed(Duration.zero);

      expect(heard(), 1);
    });

    test('a reference list with a wildcard instance matches each instance',
        () async {
      final manager = createManager();
      addTearDown(manager.dispose);
      final heard = await listen(
        manager,
        referenceList: 'Device.WiFi.SSID.*.SSID',
      );

      push('Device.WiFi.SSID.1.SSID');
      push('Device.WiFi.SSID.2.SSID');
      push('Device.WiFi.SSID.2.Status');
      await Future.delayed(Duration.zero);

      expect(heard(), 2);
    });

    test('a parameter reference list does not match a longer parameter name',
        () async {
      final manager = createManager();
      addTearDown(manager.dispose);
      final heard = await listen(manager, referenceList: 'Device.X.Enable');

      push('Device.X.Enable');
      push('Device.X.EnableExtra');
      await Future.delayed(Duration.zero);

      expect(heard(), 1);
    });

    test('a notification of another type or under another path is not heard',
        () async {
      final manager = createManager();
      addTearDown(manager.dispose);
      final heard = await listen(manager, referenceList: 'Device.X.');

      push('Device.X.1.', type: 'ObjectCreation');
      push('Device.Y.1.Value');
      await Future.delayed(Duration.zero);

      expect(heard(), 0);
    });
  });

  // ---------------------------------------------------------------------------
  // addWildcardHandler
  // ---------------------------------------------------------------------------
  group('addWildcardHandler', () {
    test('delegates to router', () {
      final manager = createManager();

      expect(manager.router.wildcardHandlerCount, 0);
      manager.addWildcardHandler((_) {});
      expect(manager.router.wildcardHandlerCount, 1);

      manager.dispose();
    });

    test('cleanup removes handler', () {
      final manager = createManager();

      final cleanup = manager.addWildcardHandler((_) {});
      expect(manager.router.wildcardHandlerCount, 1);

      cleanup();
      expect(manager.router.wildcardHandlerCount, 0);

      manager.dispose();
    });
  });

  // ---------------------------------------------------------------------------
  // setCoreSubscriptions / registerDeferredSubscriptions
  // ---------------------------------------------------------------------------
  group('setCoreSubscriptions / registerDeferredSubscriptions', () {
    test('setCoreSubscriptions stores but does not register yet', () {
      final manager = createManager();

      manager.setCoreSubscriptions([
        ('sub-1', 'ValueChange', 'Device.Test.'),
      ]);

      // No bridge call until connect
      verifyNever(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: any(named: 'path'),
            notifType: any(named: 'notifType'),
          ));

      manager.dispose();
    });

    test('registerCoreSubscriptions registers core subs', () async {
      final manager = createManager();

      manager.setCoreSubscriptions([
        ('sub-1', 'ValueChange', 'Device.WiFi.SSID.'),
        ('sub-2', 'ObjectCreation', 'Device.Hosts.Host.'),
      ]);

      // In new architecture, orchestrator calls registerCoreSubscriptions
      await manager.registerCoreSubscriptions();

      expect(manager.registry.activeIds, containsAll(['sub-1', 'sub-2']));

      await manager.dispose();
    });

    test('reconnect re-registers existing subs', () async {
      final manager = createManager();

      // First: register a subscription
      await manager.subscribe(
        subscriptionId: 'existing-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.Test.',
        onNotification: (_) {},
      );

      // Simulate connect → connected
      await manager.connect();
      streamController.add(heartbeatEvent());
      await Future.delayed(const Duration(milliseconds: 100));

      // Simulate disconnect + reconnect
      await streamController.close();
      await Future.delayed(Duration.zero);

      // Create a new stream for reconnect
      final newStreamController = StreamController<SseEvent>();
      when(() => mockBridge.notifications())
          .thenAnswer((_) => newStreamController.stream);

      await manager.connection.tryReconnect();
      await Future.delayed(Duration.zero);
      newStreamController.add(heartbeatEvent());
      await Future.delayed(const Duration(milliseconds: 100));

      // Bridge.subscribe should have been called again for existing-sub
      verify(() => mockBridge.subscribe(
            subscriptionId: 'existing-sub',
            path: 'Device.Test.',
            notifType: 1,
          )).called(greaterThanOrEqualTo(2));

      newStreamController.close();
      await manager.dispose();
    });

    test('registerCoreSubscriptions registers all subscriptions', () async {
      final manager = createManager();

      manager.setCoreSubscriptions([
        ('sub-1', 'ValueChange', 'Device.Test.'),
      ]);

      await manager.registerCoreSubscriptions();

      expect(manager.registry.activeIds, contains('sub-1'));

      manager.dispose();
    });
  });

  // ---------------------------------------------------------------------------
  // dispose
  // ---------------------------------------------------------------------------
  group('dispose', () {
    test('calls connection.disconnect', () async {
      final manager = createManager();
      await manager.connect();
      streamController.add(heartbeatEvent());
      await Future.delayed(Duration.zero);

      await manager.dispose();

      expect(manager.connection.connectionState.value,
          SseConnectionState.disconnected);
    });

    test('calls registry.unregisterAll', () async {
      final manager = createManager();

      await manager.subscribe(
        subscriptionId: 'test-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.Test.',
        onNotification: (_) {},
      );

      await manager.dispose();

      expect(manager.registry.activeIds, isEmpty);
    });

    test('calls router.dispose', () async {
      final manager = createManager();
      manager.addWildcardHandler((_) {});

      await manager.dispose();

      expect(manager.router.wildcardHandlerCount, 0);
    });

    test('clears UspClient callbacks', () async {
      final manager = createManager();

      await manager.dispose();

      verify(() => mockUsp.onSseSubscribe = null).called(1);
      verify(() => mockUsp.onTokenRefreshed = null).called(1);
    });
  });

  // ---------------------------------------------------------------------------
  // Passthrough methods
  // ---------------------------------------------------------------------------
  group('passthrough methods', () {
    test('disconnect delegates to connection', () async {
      final manager = createManager();
      await manager.connect();
      streamController.add(heartbeatEvent());
      await Future.delayed(Duration.zero);

      expect(manager.isConnected, isTrue);
      await manager.disconnect();
      expect(manager.isConnected, isFalse);

      await manager.dispose();
    });

    // #2049: what lives as long as the session's subscriptions is told when
    // they end. The recovery wait is not their end, and a diagnostic waiting
    // through it for the reconnect must keep waiting.
    test(
        'an intentional disconnect is announced, after the records are '
        'forgotten; the recovery wait\'s is not', () async {
      final manager = createManager();
      await manager.subscribe(
        subscriptionId: 'widget-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.Test.',
        onNotification: (_) {},
      );
      final seenActiveIds = <Set<String>>[];
      manager.addIntentionalDisconnectListener(
          () => seenActiveIds.add({...manager.registry.activeIds}));
      await manager.connect();
      streamController.add(heartbeatEvent());
      await Future.delayed(const Duration(milliseconds: 100));

      await manager.disconnectKeepingSubscriptions();
      expect(seenActiveIds, isEmpty);

      await manager.disconnect();
      expect(seenActiveIds, [<String>{}]);

      await manager.dispose();
    });

    // A recovery wait (the router rebooting, the link dropping) closes the
    // stream but is not the end of the session: when the probe reconnects, every
    // subscription that was live before must be live again. `disconnect()` is
    // the terminal path and forgets them, which is what left the dashboard
    // frozen after a reboot.
    test(
        'disconnectKeepingSubscriptions keeps the records, so the next connect re-registers them',
        () async {
      final manager = createManager();
      await manager.subscribe(
        subscriptionId: 'widget-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.Test.',
        onNotification: (_) {},
      );
      await manager.connect();
      streamController.add(heartbeatEvent());
      await Future.delayed(const Duration(milliseconds: 100));

      await manager.disconnectKeepingSubscriptions();
      expect(manager.isConnected, isFalse);
      expect(manager.registry.activeIds, contains('widget-sub'));

      final reopened = StreamController<SseEvent>();
      when(() => mockBridge.notifications()).thenAnswer((_) => reopened.stream);
      clearInteractions(mockBridge);

      await manager.connect();
      reopened.add(heartbeatEvent());
      await Future.delayed(const Duration(milliseconds: 100));

      verify(() => mockBridge.subscribe(
            subscriptionId: 'widget-sub',
            path: 'Device.Test.',
            notifType: 1,
          )).called(1);

      await reopened.close();
      await manager.dispose();
    });

    test(
        'disconnectKeepingSubscriptions blocks auto-reconnect until connect is called',
        () async {
      final manager = createManager();
      await manager.connect();
      streamController.add(heartbeatEvent());
      await Future.delayed(Duration.zero);

      await manager.disconnectKeepingSubscriptions();

      expect(await manager.tryReconnect(), isFalse);
      expect(manager.isConnected, isFalse);

      await manager.dispose();
    });

    // The remote arm restores on stream-open, not on the first event, so it does
    // not depend on traffic arriving. Guardian heartbeats every 20 s now (#1577),
    // but it once did not, and a stream with nothing subscribed then never
    // produced the event the local arm waits for. No event is sent below.
    test(
        'disconnectKeepingSubscriptions: remote re-registers when the stream '
        'reopens, with no event arriving', () async {
      when(() => mockBridge.listSubscriptions())
          .thenAnswer((_) async => <String>[]);
      final manager = SseManager(
        usp: mockUsp,
        bridge: mockBridge,
        strategy: RemoteSseStrategy(mockBridge),
      );
      await manager.subscribe(
        subscriptionId: 'widget-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.Test.',
        onNotification: (_) {},
      );
      await manager.connect();

      await manager.disconnectKeepingSubscriptions();
      verifyNever(() => mockBridge.listSubscriptions());

      final reopened = StreamController<SseEvent>();
      when(() => mockBridge.notifications()).thenAnswer((_) => reopened.stream);
      clearInteractions(mockBridge);

      await manager.connect();
      await Future.delayed(const Duration(milliseconds: 300));

      verify(() => mockBridge.subscribe(
            subscriptionId: 'remote-widget-sub',
            path: 'Device.Test.',
            notifType: 1,
          )).called(1);

      await reopened.close();
      await manager.dispose();
    });

    // #2049 item 4: Guardian keeps a session's subscriptions on the router
    // across a reopen, and the reopened stream delivers them with nothing
    // registered again (measured on QA). Unregistering and re-registering
    // every one on each reopen — Guardian closes the stream every ~10 minutes —
    // left a window with the OperationComplete pair absent, and a Ping started
    // in it never got a result.
    test('remote: a routine reopen leaves the subscriptions alone', () async {
      when(() => mockBridge.listSubscriptions())
          .thenAnswer((_) async => <String>[]);
      final manager = SseManager(
        usp: mockUsp,
        bridge: mockBridge,
        strategy: RemoteSseStrategy(mockBridge),
      );
      await manager.subscribe(
        subscriptionId: 'widget-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.Test.',
        onNotification: (_) {},
      );
      await manager.connect();

      // A reconnect attempt after the stream ended on its own, with no
      // recovery wait in between.
      final reopened = StreamController<SseEvent>();
      when(() => mockBridge.notifications()).thenAnswer((_) => reopened.stream);
      clearInteractions(mockBridge);
      await manager.connect();
      await Future.delayed(const Duration(milliseconds: 300));

      verifyNever(() =>
          mockBridge.unsubscribe(subscriptionId: any(named: 'subscriptionId')));
      verifyNever(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: any(named: 'path'),
            notifType: any(named: 'notifType'),
          ));

      await reopened.close();
      await manager.dispose();
    });

    // #2049 item 3: the cleanup used to be fire-and-forget, so a logout went on
    // to end the Guardian session, the token was revoked, and the cleanup's
    // reads came back 401 with nothing removed. Each session left its whole set
    // on the router. Never connected below: under `fakeAsync`, cancelling a
    // live stream's subscription completes in the root zone and never settles.
    group('remote: disconnect waits for the cleanup', () {
      test('until every unregister has answered', () {
        fakeAsync((async) {
          final unregistered = Completer<Map<String, dynamic>>();
          when(() => mockBridge.listSubscriptions())
              .thenAnswer((_) async => ['remote-a', 'other']);
          when(() => mockBridge.unsubscribe(subscriptionId: 'remote-a'))
              .thenAnswer((_) => unregistered.future);
          final manager = SseManager(
            usp: mockUsp,
            bridge: mockBridge,
            strategy: RemoteSseStrategy(mockBridge),
          );

          var done = false;
          manager.disconnect().then((_) => done = true);
          async.flushMicrotasks();
          expect(done, isFalse);

          unregistered.complete({});
          async.flushMicrotasks();
          expect(done, isTrue);
          verifyNever(() => mockBridge.unsubscribe(subscriptionId: 'other'));
        });
      });

      // Ten, not five: Guardian answers each request in 1–5 s, and seven
      // unregisters in parallel took 3.1–5.7 s on QA (2026-10-02), after the
      // list call. A shorter bound cuts the cleanup short, and what is left
      // goes out after the token is revoked.
      test('for at most ten seconds', () {
        fakeAsync((async) {
          when(() => mockBridge.listSubscriptions())
              .thenAnswer((_) async => ['remote-a']);
          when(() => mockBridge.unsubscribe(subscriptionId: 'remote-a'))
              .thenAnswer((_) => Completer<Map<String, dynamic>>().future);
          final manager = SseManager(
            usp: mockUsp,
            bridge: mockBridge,
            strategy: RemoteSseStrategy(mockBridge),
          );

          var done = false;
          manager.disconnect().then((_) => done = true);
          async.elapse(const Duration(milliseconds: 9900));
          expect(done, isFalse);
          async.elapse(const Duration(milliseconds: 200));
          expect(done, isTrue, reason: 'a logout must not hang on Guardian');
        });
      });
    });

    test('disconnect still forgets the records (logout, bridge mode)',
        () async {
      final manager = createManager();
      await manager.subscribe(
        subscriptionId: 'widget-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.Test.',
        onNotification: (_) {},
      );

      await manager.disconnect();

      expect(manager.registry.activeIds, isEmpty);
      await manager.dispose();
    });

    test('tryReconnect delegates to connection', () async {
      final manager = createManager();

      // From disconnected state, tryReconnect should start a connection
      final result = await manager.tryReconnect();
      expect(result, isTrue);

      await manager.dispose();
    });
  });

  // ---------------------------------------------------------------------------
  // _handleSseSubscribe (SSE delegate injected into UspClient)
  // ---------------------------------------------------------------------------
  group('_handleSseSubscribe (SSE delegate)', () {
    late _CapturingUspClient capturingUsp;
    late SseManager manager;

    setUp(() {
      capturingUsp = _CapturingUspClient();
      manager = SseManager(
        usp: capturingUsp,
        bridge: mockBridge,
        strategy: FakeSseOperationStrategy(mockBridge),
      );
    });

    tearDown(() async {
      await manager.dispose();
    });

    test('delegate is injected into UspClient', () {
      expect(capturingUsp.capturedSseSubscribe, isNotNull);
    });

    test('delegate registers subscription on registry', () async {
      final result = await capturingUsp.capturedSseSubscribe!(
        subscriptionId: 'codegen-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.WiFi.SSID.',
        onNotification: () {},
      );

      expect(manager.registry.activeIds, contains('codegen-sub'));

      // Cleanup
      result.removeHandler();
      await result.unregister();
    });

    test('delegate adds wildcard handler on router', () async {
      expect(manager.router.wildcardHandlerCount, 0);

      final result = await capturingUsp.capturedSseSubscribe!(
        subscriptionId: 'codegen-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.WiFi.SSID.',
        onNotification: () {},
      );

      expect(manager.router.wildcardHandlerCount, 1);

      result.removeHandler();
      await result.unregister();
    });

    test('wildcard handler fires on matching ValueChange notification',
        () async {
      int callCount = 0;

      final result = await capturingUsp.capturedSseSubscribe!(
        subscriptionId: 'codegen-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.WiFi.SSID.',
        onNotification: () => callCount++,
      );

      await manager.connect();
      streamController.add(notificationEvent(
        subscriptionId: 'cpe-internal-id',
        type: 'ValueChange',
        valueChange: {'param_path': 'Device.WiFi.SSID.1.SSID'},
      ));
      await Future.delayed(Duration.zero);

      expect(callCount, 1);

      result.removeHandler();
      await result.unregister();
    });

    test('wildcard handler fires on matching ObjectCreation notification',
        () async {
      int callCount = 0;

      final result = await capturingUsp.capturedSseSubscribe!(
        subscriptionId: 'codegen-sub',
        notifType: 'ObjectCreation',
        referenceList: 'Device.Hosts.Host.',
        onNotification: () => callCount++,
      );

      await manager.connect();
      streamController.add(notificationEvent(
        subscriptionId: 'cpe-internal-id',
        type: 'ObjectCreation',
        objCreation: {'obj_path': 'Device.Hosts.Host.5.'},
      ));
      await Future.delayed(Duration.zero);

      expect(callCount, 1);

      result.removeHandler();
      await result.unregister();
    });

    test('wildcard handler fires on matching ObjectDeletion notification',
        () async {
      int callCount = 0;

      final result = await capturingUsp.capturedSseSubscribe!(
        subscriptionId: 'codegen-sub',
        notifType: 'ObjectDeletion',
        referenceList: 'Device.Hosts.Host.',
        onNotification: () => callCount++,
      );

      await manager.connect();
      streamController.add(notificationEvent(
        subscriptionId: 'cpe-internal-id',
        type: 'ObjectDeletion',
        objDeletion: {'obj_path': 'Device.Hosts.Host.3.'},
      ));
      await Future.delayed(Duration.zero);

      expect(callCount, 1);

      result.removeHandler();
      await result.unregister();
    });

    test('wildcard handler ignores non-matching type', () async {
      int callCount = 0;

      final result = await capturingUsp.capturedSseSubscribe!(
        subscriptionId: 'codegen-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.WiFi.SSID.',
        onNotification: () => callCount++,
      );

      await manager.connect();
      streamController.add(notificationEvent(
        subscriptionId: 'cpe-internal-id',
        type: 'ObjectCreation',
        objCreation: {'obj_path': 'Device.WiFi.SSID.1.'},
      ));
      await Future.delayed(Duration.zero);

      expect(callCount, 0);

      result.removeHandler();
      await result.unregister();
    });

    test('wildcard handler ignores non-matching path prefix', () async {
      int callCount = 0;

      final result = await capturingUsp.capturedSseSubscribe!(
        subscriptionId: 'codegen-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.WiFi.SSID.',
        onNotification: () => callCount++,
      );

      await manager.connect();
      streamController.add(notificationEvent(
        subscriptionId: 'cpe-internal-id',
        type: 'ValueChange',
        valueChange: {'param_path': 'Device.Hosts.Host.1.Active'},
      ));
      await Future.delayed(Duration.zero);

      expect(callCount, 0);

      result.removeHandler();
      await result.unregister();
    });

    test('wildcard handler ignores unknown notification type', () async {
      int callCount = 0;

      final result = await capturingUsp.capturedSseSubscribe!(
        subscriptionId: 'codegen-sub',
        notifType: 'SomeUnknownType',
        referenceList: 'Device.Test.',
        onNotification: () => callCount++,
      );

      await manager.connect();
      streamController.add(notificationEvent(
        subscriptionId: 'cpe-internal-id',
        type: 'SomeUnknownType',
      ));
      await Future.delayed(Duration.zero);

      // _extractNotifPath returns null for unknown type → path check fails
      expect(callCount, 0);

      result.removeHandler();
      await result.unregister();
    });

    test('cleanup removes handler and unregisters subscription', () async {
      final result = await capturingUsp.capturedSseSubscribe!(
        subscriptionId: 'codegen-sub',
        notifType: 'ValueChange',
        referenceList: 'Device.Test.',
        onNotification: () {},
      );

      expect(manager.registry.activeIds, contains('codegen-sub'));
      expect(manager.router.wildcardHandlerCount, 1);

      result.removeHandler();
      await result.unregister();

      expect(manager.registry.activeIds, isNot(contains('codegen-sub')));
      expect(manager.router.wildcardHandlerCount, 0);
    });
  });

  // ---------------------------------------------------------------------------
  // onTokenRefreshed callback
  // ---------------------------------------------------------------------------
  group('onTokenRefreshed callback', () {
    test('forces disconnect then reconnect', () async {
      final capturingUsp = _CapturingUspClient();
      final manager = SseManager(
        usp: capturingUsp,
        bridge: mockBridge,
        strategy: FakeSseOperationStrategy(mockBridge),
      );

      await manager.connect();
      streamController.add(heartbeatEvent());
      await Future.delayed(Duration.zero);
      expect(manager.isConnected, isTrue);

      // The onTokenRefreshed callback disconnects then reconnects
      // Create a new stream for the reconnection
      final newStreamController = StreamController<SseEvent>();
      when(() => mockBridge.notifications())
          .thenAnswer((_) => newStreamController.stream);

      capturingUsp.capturedTokenRefreshed!();
      await Future.delayed(const Duration(milliseconds: 100));

      // Connection should attempt reconnect (may be connecting or connected)
      expect(manager.connection.connectionState.value,
          isNot(SseConnectionState.suspended));

      newStreamController.close();
      await manager.dispose();
    });
  });

  // ---------------------------------------------------------------------------
  // registerCoreSubscriptions error handling
  // ---------------------------------------------------------------------------
  group('SseManager - core subscription readiness', () {
    // What the Remote Assistance "preparing" dialog waits on. The dashboard
    // renders and fetches before the core subscriptions are registered — on
    // purpose, so subscription POSTs do not compete with the first reads — so
    // "the page is up" and "the page will update itself" are different moments,
    // ~60 s apart on the QA router. This is the second one, made observable.
    test('starts pending, and is ready once every core subscription is in',
        () async {
      final manager = createManager();
      addTearDown(manager.dispose);
      manager.setCoreSubscriptions([
        ('sub-1', 'ValueChange', 'Device.WiFi.SSID.'),
        ('sub-2', 'ObjectCreation', 'Device.Hosts.Host.'),
      ]);

      expect(manager.coreSubscriptions.value, const CoreSubscriptionsPending());

      await manager.registerCoreSubscriptions();

      expect(manager.coreSubscriptions.value,
          const CoreSubscriptionsReady(registered: 2, failed: 0));
    });

    test('a subscription that failed still ends the wait, and is counted',
        () async {
      // Ending the wait is the point: an agent must never be left behind a
      // dialog that cannot close. The count is what lets the dialog say the
      // live updates may be incomplete.
      when(() => mockBridge.subscribe(
            subscriptionId: 'fail-sub',
            path: any(named: 'path'),
            notifType: any(named: 'notifType'),
          )).thenThrow(Exception('bridge error'));
      final manager = createManager();
      addTearDown(manager.dispose);
      manager.setCoreSubscriptions([
        ('fail-sub', 'ValueChange', 'Device.Fail.'),
        ('ok-sub', 'ValueChange', 'Device.OK.'),
      ]);

      await manager.registerCoreSubscriptions();

      expect(manager.coreSubscriptions.value,
          const CoreSubscriptionsReady(registered: 1, failed: 1));
    });

    test(
        'a second registration while one is in flight joins it: one '
        'registration per id, and both end ready', () async {
      // The orchestrator registers the core set again when it rebuilds.
      final gate = Completer<Map<String, dynamic>>();
      when(() => mockBridge.subscribe(
            subscriptionId: any(named: 'subscriptionId'),
            path: any(named: 'path'),
            notifType: any(named: 'notifType'),
          )).thenAnswer((_) => gate.future);
      final manager = createManager();
      addTearDown(manager.dispose);
      manager.setCoreSubscriptions([('sub-1', 'ValueChange', 'Device.X.')]);

      var secondDone = false;
      final first = manager.registerCoreSubscriptions();
      final second =
          manager.registerCoreSubscriptions().then((_) => secondDone = true);
      await Future.delayed(Duration.zero);
      expect(secondDone, isFalse, reason: 'it waits for the first');

      gate.complete({});
      await Future.wait([first, second]);

      verify(() => mockBridge.subscribe(
            subscriptionId: 'sub-1',
            path: any(named: 'path'),
            notifType: any(named: 'notifType'),
          )).called(1);
      expect(manager.coreSubscriptions.value,
          const CoreSubscriptionsReady(registered: 1, failed: 0));
    });

    test('an intentional disconnect puts it back to pending', () async {
      // The next session registers again, and must not inherit "ready".
      final manager = createManager();
      addTearDown(manager.dispose);
      manager.setCoreSubscriptions([('sub-1', 'ValueChange', 'Device.X.')]);
      await manager.registerCoreSubscriptions();

      await manager.disconnect();

      expect(manager.coreSubscriptions.value, const CoreSubscriptionsPending());
    });
  });

  group('registerCoreSubscriptions error handling', () {
    test('logs and continues when registration fails', () async {
      // Make bridge.subscribe throw for specific subscription
      when(() => mockBridge.subscribe(
            subscriptionId: 'fail-sub',
            path: any(named: 'path'),
            notifType: any(named: 'notifType'),
          )).thenThrow(Exception('bridge error'));

      final manager = createManager();

      manager.setCoreSubscriptions([
        ('fail-sub', 'ValueChange', 'Device.Fail.'),
        ('ok-sub', 'ValueChange', 'Device.OK.'),
      ]);

      // In new architecture, orchestrator calls registerCoreSubscriptions
      await manager.registerCoreSubscriptions();

      // ok-sub should still be registered despite fail-sub throwing
      expect(manager.registry.activeIds, contains('ok-sub'));

      await manager.dispose();
    });
  });
}
