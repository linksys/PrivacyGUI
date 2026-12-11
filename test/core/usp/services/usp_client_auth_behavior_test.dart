// #1627: a 401 on a credential that cannot be refreshed ends the session.
//
// THE DEFECT. `_withAuthRetry` answered every 401 the same way: `reauth()`, then
// retry. Locally that is right — the router's own session token refreshes. Under
// Remote Assistance the credential is Guardian's `temporaryAccessToken`, minted
// for one support session, and a 401 means that session is over. So a rejected
// remote command ran the *local* recovery: a WASM `refreshToken()` against a token
// that cannot be refreshed, then `restoreSession()`, whose "network error — might
// recover" branch returns without logging out. The request failed, the session
// stayed on screen, and nothing told the operator it had ended.
//
// THE MEASUREMENT (2026-09-24, Guardian QA and dev, `POST /actions/usp`, status
// only): no auth, a garbage bearer and a fake expired JWT all answer `401`, and
// auth is checked before the session lookup — an all-zero session id is still a
// 401, not a 404. `_isAuthError` matches on `HTTP 401`, so it already recognises
// the real response and needed no widening.
//
// THE FIX THESE TESTS PIN. The decision keys on the existing [AuthBehavior], the
// same value `UspBridgeClient` has always used for its own REST 401s. Remote:
// no reauth, the session ends, rethrow. Local: unchanged. Since #1666 the
// decision is [SessionAuthGate]'s and this façade acts on it; these tests attach
// a gate with a session live, as a login or an activation leaves it.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/usp/services/session_auth_gate.dart';
import 'package:privacy_gui/core/usp/services/session_restore_outcome.dart';
import 'package:privacy_gui/core/usp/services/sse_operation_strategy.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';

import '../../../mocks/test_data/usp_envelope_test_data.dart';
import '../mocks.dart';

const _path = 'Device.DeviceInfo.SerialNumber';

/// Attaches a gate in [mode] with a session live, and returns it.
SessionAuthGate _liveGate(
  UspClient client,
  AuthBehavior mode, {
  required void Function() onEnd,
}) {
  final gate = SessionAuthGate(authBehavior: mode, endSession: onEnd)..begin();
  client.attachAuthGate(gate);
  return gate;
}

/// One call per verb that goes through `_withAuthRetry`, so a gate added to one
/// verb's private helper instead of the shared wrapper cannot pass.
final _commands = <String, Future<Object?> Function(UspClient)>{
  'get': (c) => c.get([_path]),
  'set': (c) => c.set({'Device.X.Enable': 'true'}),
  'set (batch)': (c) => c.set({'Device.X.Enable': 'true', 'Device.Y': '1'}),
  'setOrdered': (c) => c.setOrdered([
        [
          {'Device.X.Enable': 'true'}
        ]
      ]),
  'add': (c) => c.add([
        {'path': 'Device.NAT.PortMapping.'}
      ]),
  'delete': (c) => c.delete(['Device.NAT.PortMapping.1.']),
  'operate': (c) => c.operate('Device.Reboot()'),
  'listSubscriptions': (c) => c.listSubscriptions(),
};

void main() {
  group('UspClient - remote: a 401 ends the session without a reauth (#1627)',
      () {
    for (final MapEntry(key: verb, value: send) in _commands.entries) {
      test(verb, () async {
        final transport = UnauthenticatedTransport();
        final client = UspClient.withTransport(transport);

        var relogins = 0;
        var forcedLogouts = 0;
        client.onReauthRequired = () async {
          relogins++;
          return SessionRestoreOutcome.restored;
        };
        _liveGate(client, AuthBehavior.remote, onEnd: () => forcedLogouts++);

        // `anything`, not `isA<Exception>()`: every verb's 401 arrives in the
        // envelope, and UspClient throws it as a USP string — Get since #1212,
        // the writes and Operate since #1666. Only `listSubscriptions` still
        // throws the transport's Exception.
        await expectLater(send(client), throwsA(anything),
            reason: 'the caller must still see the request fail');

        expect(transport.refreshCalls, 0,
            reason:
                'reauth Stage 1 refreshes a token Guardian will not refresh');
        expect(relogins, 0,
            reason: 'reauth Stage 2 is `restoreSession()`, whose network-error '
                'branch returns without logging out — the silent failure');
        expect(forcedLogouts, 1, reason: 'the session is over; say so');
        expect(transport.requests, 1, reason: 'no retry');
        expect(client.isReauthInProgress, isFalse);
      });
    }

    test('a failure that is not a 401 does not end the session', () async {
      final transport = UnauthenticatedTransport()
        ..failWith = Exception('Transport error: HTTP error: HTTP 503');
      final client = UspClient.withTransport(transport);

      var forcedLogouts = 0;
      _liveGate(client, AuthBehavior.remote, onEnd: () => forcedLogouts++);

      await expectLater(client.get([_path]),
          throwsA(predicate((e) => '$e'.contains('HTTP 503'))));

      expect(forcedLogouts, 0,
          reason: 'a Guardian or agent outage is the recovery probe\'s job, '
              'not a verdict on the credential');
    });

    test('a 401 from a connection that was since replaced ends nothing',
        () async {
      // The mirror of `reauth()`'s supersession rule. Remote Assistance rebinds
      // the façade when a new support session starts; a request still in flight
      // on the old one comes back 401 because *that* token is dead, and signing
      // the operator out of the new session over it would end a session that is
      // fine.
      final old = UnauthenticatedTransport()..requestGate = Completer<void>();
      final client = UspClient.withTransport(old);

      var forcedLogouts = 0;
      _liveGate(client, AuthBehavior.remote, onEnd: () => forcedLogouts++);

      final inFlight = client.get([_path]);
      client.rebindTransport(UnauthenticatedTransport(rejections: 0),
          baseUrl: 'https://two');
      old.requestGate!.complete();

      await expectLater(
          inFlight, throwsA(predicate((e) => '$e'.contains('HTTP 401'))));
      expect(forcedLogouts, 0);
    });

    test('ending the session throwing does not replace the 401', () async {
      final client = UspClient.withTransport(UnauthenticatedTransport());
      _liveGate(client, AuthBehavior.remote,
          onEnd: () => throw StateError('navigation failed'));

      await expectLater(
        client.get([_path]),
        throwsA(predicate((e) => '$e'.contains('HTTP 401'))),
      );
    });
  });

  group('UspClient - local: a 401 still refreshes and retries', () {
    // What a client gets before anything attaches a gate: a local session that
    // has not begun, where a 401 is retried and nothing is ended.
    test('with no gate attached, a 401 is retried', () async {
      final transport = UnauthenticatedTransport();
      final client = UspClient.withTransport(transport);

      await client.get([_path]);

      expect(transport.refreshCalls, 1);
      expect(transport.requests, 2);
    });

    for (final MapEntry(key: verb, value: send) in _commands.entries) {
      test(verb, () async {
        final transport = UnauthenticatedTransport();
        final client = UspClient.withTransport(transport);

        var forcedLogouts = 0;
        _liveGate(client, AuthBehavior.local, onEnd: () => forcedLogouts++);

        await send(client);

        expect(transport.refreshCalls, 1, reason: 'reauth Stage 1 ran');
        expect(transport.requests, 2, reason: 'the retry reached the router');
        expect(forcedLogouts, 0);
      });
    }
  });

  // #2049 item 5: Guardian answers a request on a session another one replaced
  // (`forceCreate`) with `400 SESSION_EXPIRED`, not a 401 (measured on QA
  // 2026-12-08). Before, only the status was read, so it was a NetworkError,
  // and the session ended only when the Remote Assistance poll noticed, about
  // 20 s later. It now reaches the same gate as a 401, which decides by mode.
  group('UspClient - Guardian\'s 400 SESSION_EXPIRED is a 401 to the gate', () {
    // Every verb that resolves an envelope. `listSubscriptions` throws the
    // transport's exception, which carries no body.
    final envelopeCommands = {..._commands}..remove('listSubscriptions');

    UnauthenticatedTransport sessionExpired() =>
        UnauthenticatedTransport(rejections: 0)
          ..failWithHttp = (
            status: 400,
            body: UspEnvelopeTestData.guardianSessionExpiredBody,
          );

    for (final MapEntry(key: verb, value: send) in envelopeCommands.entries) {
      test('remote: $verb ends the session without a reauth', () async {
        final transport = sessionExpired();
        final client = UspClient.withTransport(transport);

        var relogins = 0;
        var forcedLogouts = 0;
        client.onReauthRequired = () async {
          relogins++;
          return SessionRestoreOutcome.restored;
        };
        _liveGate(client, AuthBehavior.remote, onEnd: () => forcedLogouts++);

        await expectLater(send(client), throwsA(anything),
            reason: 'the caller must still see the request fail');

        expect(forcedLogouts, 1, reason: 'the session is over; say so');
        expect(transport.refreshCalls, 0);
        expect(relogins, 0);
        expect(transport.requests, 1, reason: 'no retry');
      });
    }

    test('local: the gate retries it, as it retries a 401', () async {
      // The mode decides, not this façade: a local session's credential can be
      // refreshed. The local bridge is not known to send this body at all.
      final transport = sessionExpired();
      final client = UspClient.withTransport(transport);

      var forcedLogouts = 0;
      _liveGate(client, AuthBehavior.local, onEnd: () => forcedLogouts++);

      await expectLater(client.get([_path]), throwsA(anything));

      expect(transport.refreshCalls, 1, reason: 'reauth Stage 1 ran');
      expect(forcedLogouts, 0);
    });

    test('remote: a body that only mentions "HTTP 401" ends nothing', () async {
      // PR #2080 review: the thrown string now carries the proxy's message,
      // and the 401 check used to search the whole string.
      final transport = UnauthenticatedTransport(rejections: 0)
        ..failWithHttp = (
          status: 400,
          body: '{"code":"INVALID_REQUEST",'
              '"errorMessage":"upstream answered HTTP 401"}',
        );
      final client = UspClient.withTransport(transport);

      var forcedLogouts = 0;
      _liveGate(client, AuthBehavior.remote, onEnd: () => forcedLogouts++);

      await expectLater(client.get([_path]), throwsA(anything));

      expect(forcedLogouts, 0);
      expect(transport.refreshCalls, 0);
      expect(transport.requests, 1);
    });

    test('remote: Guardian\'s other 400s end nothing', () async {
      final transport = UnauthenticatedTransport(rejections: 0)
        ..failWithHttp = (
          status: 400,
          body: UspEnvelopeTestData.guardianDeviceOfflineBody,
        );
      final client = UspClient.withTransport(transport);

      var forcedLogouts = 0;
      _liveGate(client, AuthBehavior.remote, onEnd: () => forcedLogouts++);

      await expectLater(client.get([_path]), throwsA(anything));

      expect(forcedLogouts, 0,
          reason: 'an offline router is the recovery wait\'s, not the '
              'credential\'s');
    });
  });
}
