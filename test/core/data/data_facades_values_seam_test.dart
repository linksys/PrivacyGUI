import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/data_invalidation_provider.dart';
import 'package:privacy_gui/core/data/live_updates_provider.dart';
import 'package:privacy_gui/core/data/router_session_provider.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/providers/wan_interface_path_provider.dart';
import 'package:privacy_gui/core/usp/services/sse_connection_manager.dart';
import 'package:privacy_gui/core/usp/services/sse_manager.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';

class _MockSseManager extends Mock implements SseManager {}

class _MockConnection extends Mock implements SseConnectionManager {}

class _MockUspClient extends Mock implements UspClient {}

/// What each neutral facade in `lib/core/data/` hands the app, read through
/// the facade with only the USP layer below it set up: the router session,
/// the live-updates state, readiness, channel and bootstrap, the invalidation
/// stream, and the invalidation routing retry (#2220).
///
/// Pinned on `f164885a9`, before the facades get their bodies from an
/// installed backend instead of naming the USP ones.
void main() {
  late _MockSseManager manager;
  late _MockConnection connection;
  late ValueNotifier<LiveUpdatesState> state;
  late ValueNotifier<LiveUpdatesReadiness> readiness;

  setUp(() {
    manager = _MockSseManager();
    connection = _MockConnection();
    state = ValueNotifier(LiveUpdatesState.connecting);
    readiness = ValueNotifier(const LiveUpdatesPending());
    when(() => manager.connection).thenReturn(connection);
    when(() => connection.connectionState).thenReturn(state);
    when(() => manager.coreSubscriptions).thenReturn(readiness);
    when(() => connection.lastDisconnectCause)
        .thenReturn(LiveUpdatesDisconnectCause.deviceOffline);
  });

  ProviderContainer containerWith({SseManager? sse, UspClient? usp}) {
    final container = ProviderContainer(overrides: [
      sseManagerProvider.overrideWith((ref) => sse),
      uspClientProvider.overrideWithValue(usp),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  group('router session', () {
    test('no client', () {
      final session = containerWith().read(routerSessionProvider);
      expect([session.isOpen, session.isAuthenticated, session.token],
          [false, false, null]);
    });

    test('a client with a session', () {
      final usp = _MockUspClient();
      when(() => usp.isAuthenticated).thenReturn(true);
      when(() => usp.sessionToken).thenReturn('token-1');
      final session = containerWith(usp: usp).read(routerSessionProvider);
      expect([session.isOpen, session.isAuthenticated, session.token],
          [true, true, 'token-1']);
    });
  });

  group('live updates', () {
    test('no SSE manager', () async {
      final c = containerWith();
      expect(await c.read(liveUpdatesStateProvider.future),
          LiveUpdatesState.disconnected);
      expect(await c.read(liveUpdatesReadinessProvider.future),
          const LiveUpdatesReady(registered: 0, failed: 0));
      expect(c.read(liveUpdatesChannelProvider), isNull);
      await c.read(liveUpdatesBootstrapProvider.future);
    });

    test('an SSE manager: the state and readiness it reports, as they change',
        () async {
      final c = containerWith(sse: manager);
      final states = <LiveUpdatesState?>[];
      final ready = <LiveUpdatesReadiness?>[];
      c.listen(liveUpdatesStateProvider, (_, next) => states.add(next.value),
          fireImmediately: true);
      c.listen(liveUpdatesReadinessProvider, (_, next) => ready.add(next.value),
          fireImmediately: true);
      await Future<void>.delayed(Duration.zero);
      state.value = LiveUpdatesState.connected;
      readiness.value = const LiveUpdatesReady(registered: 5, failed: 1);
      await Future<void>.delayed(Duration.zero);
      expect(states.whereType<LiveUpdatesState>(),
          [LiveUpdatesState.connecting, LiveUpdatesState.connected]);
      expect(ready.whereType<LiveUpdatesReadiness>(), [
        const LiveUpdatesPending(),
        const LiveUpdatesReady(registered: 5, failed: 1),
      ]);
      expect(c.read(liveUpdatesChannelProvider)!.lastDisconnectCause,
          LiveUpdatesDisconnectCause.deviceOffline);
    });

    test('an SSE manager but no client: the bootstrap ends at once', () async {
      await containerWith(sse: manager)
          .read(liveUpdatesBootstrapProvider.future);
    });

    test('the bootstrap is the SSE bootstrap: its failure reaches the facade',
        () async {
      final container = ProviderContainer(overrides: [
        sseManagerProvider.overrideWith((ref) => manager),
        uspClientProvider.overrideWithValue(null),
        sseBootstrapProvider
            .overrideWith((ref) async => throw StateError('bootstrap failed')),
      ]);
      addTearDown(container.dispose);
      await expectLater(container.read(liveUpdatesBootstrapProvider.future),
          throwsA(isA<StateError>()));
    });
  });

  group('invalidation', () {
    test('no SSE manager: no events', () async {
      final events = <InvalidationEvent>[];
      final c = containerWith();
      c.listen(dataInvalidationProvider, (_, next) {
        if (next.value case final e?) events.add(e);
      });
      await Future<void>.delayed(Duration.zero);
      expect(events, isEmpty);
    });

    test(
        'the routing retry re-resolves an unresolved WAN path, once per '
        'interval', () async {
      var builds = 0;
      final retry = Provider<void Function()>(
          (ref) => () => retryInvalidationRouting(ref));
      final container = ProviderContainer(overrides: [
        sseManagerProvider.overrideWith((ref) => null),
        uspClientProvider.overrideWithValue(null),
        wanInterfacePathProvider.overrideWith((ref) async {
          builds++;
          return null;
        }),
        wanInterfacePathRetryIntervalProvider
            .overrideWithValue(const Duration(hours: 1)),
      ]);
      addTearDown(container.dispose);
      await container.read(wanInterfacePathProvider.future);
      container.read(retry)();
      await Future<void>.delayed(Duration.zero);
      container.read(retry)();
      await Future<void>.delayed(Duration.zero);
      expect(builds, 2);
    });
  });
}
