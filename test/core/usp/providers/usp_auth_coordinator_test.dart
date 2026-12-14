import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/constants/error_code.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/usp/providers/usp_token_storage.dart';
import 'package:privacy_gui/core/usp/services/session_auth_gate.dart';
import 'package:privacy_gui/core/usp/services/session_restore_outcome.dart';
import 'package:privacy_gui/core/usp/services/sse_operation_strategy.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';

/// Mock that stores callback fields (mocktail Mock swallows setter calls).
class TestUspClient extends Mock implements UspClient {
  @override
  Future<SessionRestoreOutcome> Function()? onReauthRequired;

  @override
  VoidCallback? onRefreshTokenSuccess;

  SessionAuthGate? attachedGate;

  @override
  void attachAuthGate(SessionAuthGate gate) => attachedGate = gate;
}

class MockTokenStorage extends Mock implements UspTokenStorage {}

/// What `refreshToken` throws when the router will not refresh the session,
/// verbatim: a plain String, from the vendored usp-client (#1666 AC4).
///
/// Measured on the bench (2026-11-26, M60, FW `2.0.4.26112201`, usp-client
/// 0.16.0) for a token that genuinely expired 312 s, 910 s and 2192 s before,
/// and word for word the same for one the router never issued and one whose
/// signature was changed. (94 s after expiry the refresh still succeeded.) It
/// never carries `HTTP 401`: these stubs threw `Exception('HTTP 401
/// Unauthorized')` before, a shape `refreshToken` does not produce, which is
/// how a heartbeat that could never refresh again went on retrying.
const _sessionNotRefreshable = 'Token refresh failed: Authentication error: '
    'Authentication token has expired (code: 2)';

void main() {
  late TestUspClient mockUsp;
  late MockTokenStorage mockStorage;
  late UspAuthCoordinator coordinator;
  late SessionAuthGate gate;
  // How many times the gate ended the session.
  late int ends;

  setUp(() {
    mockUsp = TestUspClient();
    mockStorage = MockTokenStorage();

    // Default stubs
    when(() => mockUsp.isAuthenticated).thenReturn(true);
    when(() => mockUsp.isReauthInProgress).thenReturn(false);
    when(() => mockUsp.refreshToken(token: any(named: 'token')))
        .thenAnswer((_) async {});
    when(() => mockUsp.sessionToken).thenReturn('test-token');
    when(() => mockStorage.save(any())).thenReturn(null);
    when(() => mockStorage.clear()).thenReturn(null);
    when(() => mockStorage.load()).thenReturn(null);

    ends = 0;
    gate = SessionAuthGate(
        authBehavior: AuthBehavior.local, endSession: () => ends++)
      ..begin();
    coordinator = UspAuthCoordinator(mockUsp, mockStorage, gate: gate);
  });

  // ---------------------------------------------------------------------------
  // ensureAuth — threshold gating
  // ---------------------------------------------------------------------------
  group('ensureAuth — threshold', () {
    test('refreshes when _lastTokenRefresh is null', () async {
      await coordinator.ensureAuth();

      verify(() => mockUsp.refreshToken(token: null)).called(1);
    });

    test('skips refresh when elapsed < 12 minutes', () async {
      // First call sets _lastTokenRefresh
      await coordinator.ensureAuth();
      reset(mockUsp);
      when(() => mockUsp.isAuthenticated).thenReturn(true);
      when(() => mockUsp.isReauthInProgress).thenReturn(false);
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenAnswer((_) async {});
      when(() => mockUsp.sessionToken).thenReturn('test-token');

      // Immediate second call — well within 12 min
      await coordinator.ensureAuth();

      verifyNever(() => mockUsp.refreshToken(token: any(named: 'token')));
    });

    test('refreshes when elapsed >= 12 minutes', () async {
      // First call to set _lastTokenRefresh
      await coordinator.ensureAuth();
      verify(() => mockUsp.refreshToken(token: null)).called(1);

      // Simulate time passage by calling syncAfterLogout
      // (which resets _lastTokenRefresh to null)
      when(() => mockUsp.logout()).thenAnswer((_) async {});
      await coordinator.syncAfterLogout();

      // Now _lastTokenRefresh is null → next call should refresh
      when(() => mockUsp.isAuthenticated).thenReturn(true);
      when(() => mockUsp.isReauthInProgress).thenReturn(false);
      await coordinator.ensureAuth();

      verify(() => mockUsp.refreshToken(token: null)).called(1);
    });
  });

  // ---------------------------------------------------------------------------
  // ensureAuth — refresh success
  // ---------------------------------------------------------------------------
  group('ensureAuth — success', () {
    test('updates _lastTokenRefresh on success', () async {
      await coordinator.ensureAuth();

      verify(() => mockUsp.refreshToken(token: null)).called(1);

      // Second immediate call should skip (timestamp was set)
      await coordinator.ensureAuth();
      verifyNever(() => mockUsp.refreshToken(token: any(named: 'token')));
    });

    test('persists token on refresh success', () async {
      await coordinator.ensureAuth();

      verify(() => mockStorage.save('test-token')).called(1);
    });
  });

  // ---------------------------------------------------------------------------
  // ensureAuth — a session the router will not refresh triggers force logout
  // ---------------------------------------------------------------------------
  group('ensureAuth — the router will not refresh the session', () {
    // #1666 AC4: a tab that slept past the token's lifetime wakes to this on
    // its next heartbeat. It used to be read as a network error and retried
    // on every beat, so the session stayed on screen and never worked again.
    test('ends the session', () async {
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenThrow(_sessionNotRefreshable);

      await coordinator.ensureAuth();

      expect(ends, 1);
    });

    test('clears token storage', () async {
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenThrow(_sessionNotRefreshable);
      when(() => mockStorage.load()).thenReturn('test-token');

      await coordinator.ensureAuth();

      verify(() => mockStorage.clear()).called(1);
    });

    // The ticket is the one taken when the refresh started (#1666): a refresh
    // that outlives its session must not end the one that replaced it, nor take
    // that session's freshly stored token with it.
    test('a refusal that lands after a new session began ends nothing',
        () async {
      final answer = Completer<void>();
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenAnswer((_) => answer.future);

      final refresh = coordinator.ensureAuth();
      gate.begin(); // the user logged in again meanwhile
      when(() => mockStorage.load()).thenReturn('the-new-session-token');
      answer.completeError(_sessionNotRefreshable);
      await refresh;

      expect(ends, 0);
      expect(gate.isLive, isTrue);
      verifyNever(() => mockStorage.clear());
    });
  });

  // ---------------------------------------------------------------------------
  // ensureAuth — network error does NOT trigger force logout
  // ---------------------------------------------------------------------------
  group('ensureAuth — network error', () {
    test('does NOT end the session on a network error', () async {
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenThrow(Exception('SocketException: Connection refused'));

      await coordinator.ensureAuth();

      expect(ends, 0);
    });
  });

  // ---------------------------------------------------------------------------
  // ensureAuth — guards
  // ---------------------------------------------------------------------------
  group('ensureAuth — guards', () {
    test('skips when usp is not authenticated', () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);

      await coordinator.ensureAuth();

      verifyNever(() => mockUsp.refreshToken(token: any(named: 'token')));
    });

    test('skips when reauth is in progress', () async {
      when(() => mockUsp.isReauthInProgress).thenReturn(true);

      await coordinator.ensureAuth();

      verifyNever(() => mockUsp.refreshToken(token: any(named: 'token')));
    });

    test('concurrent ensureAuth calls do not stack', () async {
      final completer = Completer<void>();
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenAnswer((_) => completer.future);

      // Launch two concurrent calls
      final f1 = coordinator.ensureAuth();
      final f2 = coordinator.ensureAuth();

      completer.complete();
      await f1;
      await f2;

      // refreshToken should only be called once
      verify(() => mockUsp.refreshToken(token: null)).called(1);
    });
  });

  // ---------------------------------------------------------------------------
  // _lastTokenRefresh — login paths
  // ---------------------------------------------------------------------------
  group('_lastTokenRefresh updates on login paths', () {
    test('syncAfterLocalLogin updates timestamp and persists token', () async {
      when(() => mockUsp.login(any())).thenAnswer((_) async {});

      await coordinator.syncAfterLocalLogin('password');

      // Token should be persisted
      verify(() => mockStorage.save('test-token')).called(1);

      // Immediate ensureAuth should skip (timestamp just set)
      await coordinator.ensureAuth();
      verifyNever(() => mockUsp.refreshToken(token: any(named: 'token')));
    });

    test('tryUspLogin updates timestamp and persists token on success',
        () async {
      when(() => mockUsp.login(any())).thenAnswer((_) async {});

      await coordinator.tryUspLogin('password');

      // Token should be persisted
      verify(() => mockStorage.save('test-token')).called(1);

      // Immediate ensureAuth should skip
      await coordinator.ensureAuth();
      verifyNever(() => mockUsp.refreshToken(token: any(named: 'token')));
    });
  });

  // ---------------------------------------------------------------------------
  // tryUspLogin error mapping — WASM errors → typed ServiceError for the UI
  // ---------------------------------------------------------------------------
  group('tryUspLogin error mapping', () {
    test(
        'account-locked WASM error → UnexpectedError carrying '
        'errorAdminAccountLocked (so the login view shows the lockout message)',
        () async {
      when(() => mockUsp.login(any()))
          .thenThrow(Exception('Account is locked'));

      await expectLater(
        coordinator.tryUspLogin('password'),
        throwsA(isA<UnexpectedError>()
            .having((e) => e.detail, 'detail', errorAdminAccountLocked)),
      );
    });

    test('invalid-credentials WASM error → InvalidCredentialsError', () async {
      when(() => mockUsp.login(any())).thenThrow(
          Exception('Login failed: Authentication error: Invalid credentials'));

      await expectLater(
        coordinator.tryUspLogin('password'),
        throwsA(isA<InvalidCredentialsError>()),
      );
    });

    test('a proxy message after the client\'s text is not read as a refusal',
        () async {
      // PR #2080 review (Peter W1): the credential and lock patterns read only
      // the client's text, as `UspClient` does since #2049. No login error is
      // known to carry the suffix today; this keeps the two in step.
      when(() => mockUsp.login(any())).thenThrow(
          'Login failed: Transport error: HTTP error: HTTP 400 [http body: '
          '{"code":"INVALID_REQUEST","errorMessage":"Invalid password; '
          'Account is locked"}]');

      await expectLater(
        coordinator.tryUspLogin('password'),
        throwsA(isA<UnexpectedError>().having(
            (e) => e.detail,
            'detail',
            'Login failed: Transport error: '
                'HTTP error: HTTP 400')),
      );
    });

    test('authenticated=false after login → InvalidCredentialsError', () async {
      when(() => mockUsp.login(any())).thenAnswer((_) async {});
      when(() => mockUsp.isAuthenticated).thenReturn(false);

      await expectLater(
        coordinator.tryUspLogin('password'),
        throwsA(isA<InvalidCredentialsError>()),
      );
    });
  });

  // ---------------------------------------------------------------------------
  // syncAfterLogout resets _lastTokenRefresh and clears token
  // ---------------------------------------------------------------------------
  group('syncAfterLogout', () {
    test('resets _lastTokenRefresh and clears token storage', () async {
      // Set timestamp via login
      when(() => mockUsp.login(any())).thenAnswer((_) async {});
      await coordinator.syncAfterLocalLogin('password');

      // Logout resets it
      when(() => mockUsp.logout()).thenAnswer((_) async {});
      await coordinator.syncAfterLogout();

      // Token storage should be cleared
      verify(() => mockStorage.clear()).called(1);

      // ensureAuth should now refresh (timestamp is null)
      await coordinator.ensureAuth();
      verify(() => mockUsp.refreshToken(token: null)).called(1);
    });
  });

  // ---------------------------------------------------------------------------
  // restoreSession — token-based strategy
  // ---------------------------------------------------------------------------
  group('restoreSession (token-based)', () {
    test('uses refreshToken when isAuthenticated=true and token is valid',
        () async {
      when(() => mockUsp.isAuthenticated).thenReturn(true);

      await coordinator.restoreSession();

      // Should use in-memory token refresh (no external token)
      verify(() => mockUsp.refreshToken(token: null)).called(1);
      verifyNever(() => mockUsp.login(any()));
    });

    test('falls back to stored token when in-memory refresh fails with 401',
        () async {
      // First call with in-memory token fails
      when(() => mockUsp.isAuthenticated).thenReturn(true);
      var callCount = 0;
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenAnswer((invocation) async {
        callCount++;
        if (callCount == 1) {
          throw _sessionNotRefreshable;
        }
        // Second call with stored token succeeds
      });
      when(() => mockStorage.load()).thenReturn('stored-token');

      await coordinator.restoreSession();

      // Should try in-memory first, then stored token
      verify(() => mockUsp.refreshToken(token: null)).called(1);
      verify(() => mockUsp.refreshToken(token: 'stored-token')).called(1);
    });

    test('uses stored token directly when isAuthenticated=false (page reload)',
        () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      when(() => mockStorage.load()).thenReturn('stored-token');

      await coordinator.restoreSession();

      verifyNever(() => mockUsp.refreshToken(token: null));
      verify(() => mockUsp.refreshToken(token: 'stored-token')).called(1);
    });

    test('returns early when no stored token available', () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      when(() => mockStorage.load()).thenReturn(null);

      await coordinator.restoreSession();

      verifyNever(() => mockUsp.refreshToken(token: any(named: 'token')));
    });

    test('clears stored token when it is expired/invalid', () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      when(() => mockStorage.load()).thenReturn('expired-token');
      when(() => mockUsp.refreshToken(token: 'expired-token'))
          .thenThrow(_sessionNotRefreshable);

      await coordinator.restoreSession();

      verify(() => mockStorage.clear()).called(1);
    });

    test('concurrent calls are coalesced — only one restore attempt', () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      when(() => mockStorage.load()).thenReturn('stored-token');
      // Slow refresh to ensure concurrent calls overlap
      when(() => mockUsp.refreshToken(token: 'stored-token'))
          .thenAnswer((_) => Future.delayed(const Duration(milliseconds: 50)));

      // Launch multiple concurrent calls
      final futures = [
        coordinator.restoreSession(),
        coordinator.restoreSession(),
        coordinator.restoreSession(),
      ];
      await Future.wait(futures);

      // refreshToken should only be called once despite 3 concurrent calls
      verify(() => mockUsp.refreshToken(token: 'stored-token')).called(1);
    });

    test('cooldown skips restore within 1 second after failure', () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      when(() => mockStorage.load()).thenReturn('stored-token');
      when(() => mockUsp.refreshToken(token: 'stored-token'))
          .thenThrow(Exception('Connection refused'));

      // First call — fails
      await coordinator.restoreSession();
      verify(() => mockUsp.refreshToken(token: 'stored-token')).called(1);

      // Second call within cooldown — should be skipped
      await coordinator.restoreSession();
      verifyNever(
          () => mockUsp.refreshToken(token: any(named: 'token'))); // No extra
    });

    // restoreSession reports nothing (#1666): the outcome is its caller's to
    // act on. `UspClient.reauth` ends the session on `rejected`; a recovery
    // after an outage ignores it.
    test('an in-memory refresh that works is restored', () async {
      expect(
          await coordinator.restoreSession(), SessionRestoreOutcome.restored);
    });

    test('no stored token is rejected, and ends nothing by itself', () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      when(() => mockStorage.load()).thenReturn(null);

      expect(
          await coordinator.restoreSession(), SessionRestoreOutcome.rejected);
      expect(ends, 0);
    });

    test('a refused stored token is rejected and cleared, and ends nothing',
        () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      when(() => mockStorage.load()).thenReturn('expired-token');
      when(() => mockUsp.refreshToken(token: 'expired-token'))
          .thenThrow(_sessionNotRefreshable);

      expect(
          await coordinator.restoreSession(), SessionRestoreOutcome.rejected);
      expect(ends, 0);
      verify(() => mockStorage.clear()).called(1);
    });

    // A network error on the token in memory, and none in storage: nothing was
    // refused, so it is not a verdict on the credential (#1666, C1 review).
    test('an unanswered in-memory refresh with no stored token is unreachable',
        () async {
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenThrow(Exception('Connection refused'));
      when(() => mockStorage.load()).thenReturn(null);

      expect(await coordinator.restoreSession(),
          SessionRestoreOutcome.unreachable);
    });

    test('a refused in-memory refresh with no stored token is rejected',
        () async {
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenThrow(_sessionNotRefreshable);
      when(() => mockStorage.load()).thenReturn(null);

      expect(
          await coordinator.restoreSession(), SessionRestoreOutcome.rejected);
    });

    test('a network error is unreachable, and keeps the token', () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      when(() => mockStorage.load()).thenReturn('stored-token');
      when(() => mockUsp.refreshToken(token: 'stored-token'))
          .thenThrow(Exception('Connection refused'));

      expect(await coordinator.restoreSession(),
          SessionRestoreOutcome.unreachable);
      verifyNever(() => mockStorage.clear());
    });

    test('a retry inside the cooldown is unreachable, not a verdict', () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      when(() => mockStorage.load()).thenReturn('stored-token');
      when(() => mockUsp.refreshToken(token: 'stored-token'))
          .thenThrow(Exception('Connection refused'));

      await coordinator.restoreSession();

      expect(await coordinator.restoreSession(),
          SessionRestoreOutcome.unreachable);
    });

    test('callers that join an in-flight restore get its outcome', () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      when(() => mockStorage.load()).thenReturn('expired-token');
      when(() => mockUsp.refreshToken(token: 'expired-token')).thenAnswer((_) =>
          Future.delayed(const Duration(milliseconds: 20),
              () => throw _sessionNotRefreshable));

      final outcomes = await Future.wait([
        coordinator.restoreSession(),
        coordinator.restoreSession(),
      ]);

      expect(outcomes, [
        SessionRestoreOutcome.rejected,
        SessionRestoreOutcome.rejected,
      ]);
    });

    // A refresh can be slow and a login can land while it runs: the token in
    // storage is then the new session's (#1666).
    test('a refused token is cleared only if it is still the one stored',
        () async {
      when(() => mockUsp.isAuthenticated).thenReturn(false);
      final answer = Completer<void>();
      when(() => mockStorage.load()).thenReturn('old-token');
      when(() => mockUsp.refreshToken(token: 'old-token'))
          .thenAnswer((_) => answer.future);

      final restore = coordinator.restoreSession();
      await Future<void>.delayed(Duration.zero);
      when(() => mockStorage.load()).thenReturn('new-token');
      answer.completeError(_sessionNotRefreshable);

      expect(await restore, SessionRestoreOutcome.rejected);
      verifyNever(() => mockStorage.clear());
    });
  });

  // ---------------------------------------------------------------------------
  // onRefreshTokenSuccess callback
  // ---------------------------------------------------------------------------
  group('onRefreshTokenSuccess wiring', () {
    // The coordinator is the first thing in Riverpod that holds the façade,
    // and the boot restore builds it before anything else needs the gate.
    test('constructor attaches the gate to the client', () {
      expect(mockUsp.attachedGate, same(gate));
    });

    test('constructor wires the reauth restore to restoreSession', () async {
      expect(await mockUsp.onReauthRequired!(), SessionRestoreOutcome.restored);
    });

    test('constructor wires onRefreshTokenSuccess to update timestamp',
        () async {
      // Verify callback was set
      expect(mockUsp.onRefreshTokenSuccess, isNotNull);

      // Simulate Stage 1 refresh success in reauth
      mockUsp.onRefreshTokenSuccess!();

      // ensureAuth should now skip (timestamp was just set)
      await coordinator.ensureAuth();
      verifyNever(() => mockUsp.refreshToken(token: any(named: 'token')));
    });

    test('onRefreshTokenSuccess persists token', () async {
      mockUsp.onRefreshTokenSuccess!();

      verify(() => mockStorage.save('test-token')).called(1);
    });
  });

  // ---------------------------------------------------------------------------
  // ensureAuth — 401 resets _lastTokenRefresh
  // ---------------------------------------------------------------------------
  group('ensureAuth — 401 resets timestamp', () {
    test('resets _lastTokenRefresh on 401 so next call retries immediately',
        () async {
      // Make refreshToken throw 401
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenThrow(_sessionNotRefreshable);

      // ensureAuth gets 401 — should reset _lastTokenRefresh
      await coordinator.ensureAuth();
      verify(() => mockUsp.refreshToken(token: null)).called(1);

      // Immediately call again — should attempt refresh because
      // _lastTokenRefresh was reset to null on 401
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenAnswer((_) async {});
      await coordinator.ensureAuth();
      verify(() => mockUsp.refreshToken(token: null)).called(1);
    });
  });

  // ---------------------------------------------------------------------------
  // reloginWithNewPassword
  // ---------------------------------------------------------------------------
  group('reloginWithNewPassword', () {
    test(
        'clears old token, logs out, logs in with new password, persists token',
        () async {
      when(() => mockUsp.logout()).thenAnswer((_) async {});
      when(() => mockUsp.login(any())).thenAnswer((_) async {});

      await coordinator.reloginWithNewPassword('newPassword123');

      // Verify sequence: clear → logout → login → persist
      verifyInOrder([
        () => mockStorage.clear(),
        () => mockUsp.logout(),
        () => mockUsp.login('newPassword123'),
        () => mockStorage.save('test-token'),
      ]);
    });

    test('continues even if logout fails (best-effort)', () async {
      when(() => mockUsp.logout()).thenThrow(Exception('Session expired'));
      when(() => mockUsp.login(any())).thenAnswer((_) async {});

      // Should not throw despite logout failure
      await coordinator.reloginWithNewPassword('newPassword123');

      verify(() => mockUsp.login('newPassword123')).called(1);
      verify(() => mockStorage.save('test-token')).called(1);
    });

    test(
        'throws InvalidCredentialsError when login succeeds but isAuthenticated=false',
        () async {
      when(() => mockUsp.logout()).thenAnswer((_) async {});
      when(() => mockUsp.login(any())).thenAnswer((_) async {});
      when(() => mockUsp.isAuthenticated).thenReturn(false);

      await expectLater(
        coordinator.reloginWithNewPassword('newPassword123'),
        throwsA(isA<InvalidCredentialsError>()),
      );
    });

    test('throws UnexpectedError when login throws non-ServiceError', () async {
      when(() => mockUsp.logout()).thenAnswer((_) async {});
      when(() => mockUsp.login(any())).thenThrow(Exception('Network failure'));

      await expectLater(
        coordinator.reloginWithNewPassword('newPassword123'),
        throwsA(isA<UnexpectedError>()),
      );
    });

    test('rethrows ServiceError from login', () async {
      when(() => mockUsp.logout()).thenAnswer((_) async {});
      when(() => mockUsp.login(any()))
          .thenThrow(const NetworkError(detail: 'timeout'));

      await expectLater(
        coordinator.reloginWithNewPassword('newPassword123'),
        throwsA(isA<NetworkError>()),
      );
    });

    test('updates _lastTokenRefresh on success', () async {
      when(() => mockUsp.logout()).thenAnswer((_) async {});
      when(() => mockUsp.login(any())).thenAnswer((_) async {});

      await coordinator.reloginWithNewPassword('newPassword123');

      // Immediate ensureAuth should skip (timestamp just set)
      await coordinator.ensureAuth();
      verifyNever(() => mockUsp.refreshToken(token: any(named: 'token')));
    });
  });

  // ---------------------------------------------------------------------------
  // Null UspClient guards
  // ---------------------------------------------------------------------------
  group('null UspClient guards', () {
    late UspAuthCoordinator nullCoordinator;

    setUp(() {
      nullCoordinator = UspAuthCoordinator(null, mockStorage, gate: gate);
    });

    test('reloginWithNewPassword throws ServiceNotInitializedError', () async {
      await expectLater(
        nullCoordinator.reloginWithNewPassword('password'),
        throwsA(isA<ServiceNotInitializedError>()),
      );
    });

    test('tryUspLogin throws ServiceNotInitializedError', () async {
      await expectLater(
        nullCoordinator.tryUspLogin('password'),
        throwsA(isA<ServiceNotInitializedError>()),
      );
    });

    test('restoreSession is unreachable without error', () async {
      // Should not throw, just log warning
      expect(await nullCoordinator.restoreSession(),
          SessionRestoreOutcome.unreachable);
      verifyNever(() => mockStorage.load());
    });

    test('syncAfterLocalLogin returns early without error', () async {
      await nullCoordinator.syncAfterLocalLogin('password');
      verifyNever(() => mockStorage.save(any()));
    });

    test('syncAfterLogout clears storage even with null client', () async {
      await nullCoordinator.syncAfterLogout();
      verify(() => mockStorage.clear()).called(1);
    });

    test('ensureAuth returns early without error', () async {
      await nullCoordinator.ensureAuth();
      // No assertions needed — just verify no exception
    });
  });

  // ---------------------------------------------------------------------------
  // _isAuthError — pattern matching
  // ---------------------------------------------------------------------------
  group('_isAuthError pattern matching', () {
    test(
        "matches refreshToken's text for a session the router will not "
        'refresh (#1666)', () async {
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenThrow(_sessionNotRefreshable);

      await coordinator.ensureAuth();

      expect(ends, 1);
    });

    test('does NOT match an authentication error nobody has measured',
        () async {
      // The client carries other auth texts ("Session expired",
      // "Authentication required"); none was seen from `refreshToken`, so
      // none ends the session until it is (#1666, PR B's decision).
      when(() => mockUsp.refreshToken(token: any(named: 'token'))).thenThrow(
          'Token refresh failed: Authentication error: Authentication required');

      await coordinator.ensureAuth();

      expect(ends, 0);
    });

    test('matches actual WASM error format', () async {
      when(() => mockUsp.refreshToken(token: any(named: 'token'))).thenThrow(
          Exception('Get failed: Transport error: HTTP error: HTTP 401'));

      await coordinator.ensureAuth();

      expect(ends, 1);
    });

    test('does NOT match HTTP 500', () async {
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenThrow(Exception('HTTP 500 Internal Server Error'));

      await coordinator.ensureAuth();

      expect(ends, 0);
    });

    test('does NOT match HTTP 403', () async {
      when(() => mockUsp.refreshToken(token: any(named: 'token')))
          .thenThrow(Exception('HTTP error: HTTP 403 Forbidden'));

      await coordinator.ensureAuth();

      expect(ends, 0);
    });
  });
}
