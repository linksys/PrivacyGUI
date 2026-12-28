import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/data/router_session_provider.dart';
import 'package:privacy_gui/core/usp/providers/bridge_request_throttler_provider.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/bridge_request_throttler.dart';
import 'package:privacy_gui/core/usp/services/session_restore_outcome.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';

class _MockUspClient extends Mock implements UspClient {}

class _MockThrottler extends Mock implements BridgeRequestThrottler {}

class _MockAuth extends Mock implements UspAuthCoordinator {}

/// `routerSessionProvider` replaced direct reads of `uspClientProvider` and
/// `bridgeRequestThrottlerProvider` above the service layer (#2167 1d). Each
/// member must do what those callers did, which is what these pin:
/// - `token` is the client's `sessionToken`. The apps page puts it in the app
///   store's and each app's link.
/// - `dropReadCache` clears the client's throttler cache (Wi-Fi and WAN
///   read-backs).
/// - `whenIdle` waits on the singleton throttler, with or without a session
///   (the firmware verify step).
/// - `restoreSession` and `reloginWithNewPassword` call the auth coordinator
///   that is current when they are called (PnP, the admin password change).
/// - The provider rebuilds when, and only when, the client does. Channel
///   Finder's "a new session starts over" depends on it.
/// - `isAuthenticated` is the client's, read when it is asked (#2171): the
///   dashboard asks again after a restore, on the same session.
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

    test("isAuthenticated is the client's, as it is when asked", () {
      var authenticated = false;
      when(() => usp.isAuthenticated).thenAnswer((_) => authenticated);
      final session = containerWith(usp).read(routerSessionProvider);

      expect(session.isAuthenticated, isFalse);
      authenticated = true;
      expect(session.isAuthenticated, isTrue);
    });
  });

  group('with no session', () {
    test('is not open and has no token', () {
      final session = containerWith(null).read(routerSessionProvider);

      expect(session.isOpen, isFalse);
      expect(session.token, isNull);
    });

    test('is not authenticated', () {
      expect(containerWith(null).read(routerSessionProvider).isAuthenticated,
          isFalse);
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

  group('auth', () {
    // The coordinator the session reads, switchable mid-test.
    late StateProvider<UspAuthCoordinator> auth;
    late ProviderContainer container;
    late _MockAuth first;

    setUp(() {
      first = _MockAuth();
      when(() => first.restoreSession())
          .thenAnswer((_) async => SessionRestoreOutcome.restored);
      when(() => first.reloginWithNewPassword(any())).thenAnswer((_) async {});
      auth = StateProvider<UspAuthCoordinator>((ref) => first);
      container = ProviderContainer(overrides: [
        uspClientProvider.overrideWith((ref) => usp),
        bridgeRequestThrottlerProvider.overrideWithValue(sharedThrottler),
        uspAuthCoordinatorProvider.overrideWith((ref) => ref.watch(auth)),
      ]);
      addTearDown(container.dispose);
    });

    test('restoreSession restores through the coordinator', () async {
      await container.read(routerSessionProvider).restoreSession();

      verify(() => first.restoreSession()).called(1);
    });

    test('reloginWithNewPassword passes the password through', () async {
      await container
          .read(routerSessionProvider)
          .reloginWithNewPassword('new-pass');

      verify(() => first.reloginWithNewPassword('new-pass')).called(1);
    });

    test('a failed relogin reaches the caller', () async {
      // As the real coordinator fails: its method is async, so a failure is a
      // failed future, not a synchronous throw.
      when(() => first.reloginWithNewPassword(any()))
          .thenAnswer((_) async => throw StateError('relogin refused'));

      await expectLater(
        container.read(routerSessionProvider).reloginWithNewPassword('x'),
        throwsA(isA<StateError>()),
      );
    });

    test('uses the coordinator current at the call, not at the build',
        () async {
      final session = container.read(routerSessionProvider);
      final next = _MockAuth();
      when(() => next.restoreSession())
          .thenAnswer((_) async => SessionRestoreOutcome.restored);

      container.read(auth.notifier).state = next;
      await session.restoreSession();

      verify(() => next.restoreSession()).called(1);
      verifyNever(() => first.restoreSession());
      expect(container.read(routerSessionProvider), same(session),
          reason: 'a new coordinator is not a new session');
    });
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
