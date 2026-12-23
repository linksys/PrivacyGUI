import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/router_session_provider.dart';
import 'package:privacy_gui/core/usp/providers/bridge_request_throttler_provider.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/bridge_request_throttler.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';

class _MockUspClient extends Mock implements UspClient {}

class _MockThrottler extends Mock implements BridgeRequestThrottler {}

/// `routerSessionProvider` replaced direct reads of `uspClientProvider` and
/// `bridgeRequestThrottlerProvider` above the service layer (#2167 1d). Each
/// member must do what those callers did, which is what these pin:
/// - `token` is the client's `sessionToken`. The apps page puts it in the app
///   store's and each app's link.
/// - `dropReadCache` clears the client's throttler cache (Wi-Fi and WAN
///   read-backs).
/// - `whenIdle` waits on the singleton throttler, with or without a session
///   (the firmware verify step).
/// - The provider rebuilds when, and only when, the client does. Channel
///   Finder's "a new session starts over" depends on it.
void main() {
  late _MockUspClient usp;
  late _MockThrottler clientThrottler;
  late _MockThrottler sharedThrottler;

  setUp(() {
    usp = _MockUspClient();
    clientThrottler = _MockThrottler();
    sharedThrottler = _MockThrottler();
    when(() => usp.throttler).thenReturn(clientThrottler);
    when(() => usp.sessionToken).thenReturn('tok-123');
    when(() => sharedThrottler.whenIdle()).thenAnswer((_) async {});
  });

  ProviderContainer containerWith(UspClient? client) {
    final container = ProviderContainer(overrides: [
      uspClientProvider.overrideWith((ref) => client),
      bridgeRequestThrottlerProvider.overrideWithValue(sharedThrottler),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  group('with a session', () {
    test('is open, and its token is the client session token', () {
      final session = containerWith(usp).read(routerSessionProvider);

      expect(session.isOpen, isTrue);
      expect(session.token, 'tok-123');
    });

    test("dropReadCache clears the client's throttler cache, once per call",
        () {
      final session = containerWith(usp).read(routerSessionProvider);

      session.dropReadCache();

      verify(() => clientThrottler.clearCache()).called(1);
      verifyNever(() => sharedThrottler.clearCache());
    });

    test('whenIdle waits on the shared throttler', () async {
      await containerWith(usp).read(routerSessionProvider).whenIdle();

      verify(() => sharedThrottler.whenIdle()).called(1);
    });
  });

  group('with no session', () {
    test('is not open and has no token', () {
      final session = containerWith(null).read(routerSessionProvider);

      expect(session.isOpen, isFalse);
      expect(session.token, isNull);
    });

    test('dropReadCache does nothing and does not throw', () {
      final session = containerWith(null).read(routerSessionProvider);

      expect(session.dropReadCache, returnsNormally);
    });

    test('whenIdle still waits on the shared throttler', () async {
      await containerWith(null).read(routerSessionProvider).whenIdle();

      verify(() => sharedThrottler.whenIdle()).called(1);
    });
  });

  test('a client with no throttler: dropReadCache is not an error', () {
    when(() => usp.throttler).thenReturn(null);

    expect(containerWith(usp).read(routerSessionProvider).dropReadCache,
        returnsNormally);
  });

  group('rebuilds', () {
    // The client the session reads, switchable mid-test.
    late StateProvider<UspClient?> client;
    late ProviderContainer container;

    setUp(() {
      client = StateProvider<UspClient?>((ref) => usp);
      container = ProviderContainer(overrides: [
        uspClientProvider.overrideWith((ref) => ref.watch(client)),
        bridgeRequestThrottlerProvider.overrideWithValue(sharedThrottler),
      ]);
      addTearDown(container.dispose);
    });

    test('not while the client is the same, even if its provider re-runs', () {
      final first = container.read(routerSessionProvider);

      container.invalidate(uspClientProvider);

      expect(container.read(routerSessionProvider), same(first));
    });

    test('when the client changes, and the new session reads the new client',
        () {
      final first = container.read(routerSessionProvider);
      final next = _MockUspClient();
      when(() => next.sessionToken).thenReturn('tok-456');

      container.read(client.notifier).state = next;

      final second = container.read(routerSessionProvider);
      expect(second, isNot(same(first)));
      expect(second.token, 'tok-456');
    });

    test('when the session ends', () {
      container.read(client.notifier).state = null;

      expect(container.read(routerSessionProvider).isOpen, isFalse);
    });
  });
}
