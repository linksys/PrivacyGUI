import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/core/usp/transport/usp_transport.dart';

import '../../../mocks/test_data/usp_envelope_test_data.dart';

class _MockTransport extends Mock implements UspTransport {}

// =============================================================================
// `operate()`'s reading of the unified response (#1533).
//
// usp-client 0.13.0 (usp_framework#59) fixed the schema defect that swallowed
// synchronous Operate failures: a command the agent refuses now arrives as
// `success: false` with the agent's code in band, and the JS Promise **fulfils**
// — the reject path would replace the agent's code with a 9999 transport
// sentinel, so the failure is only observable by reading the returned value.
//
// This extraction used to read `data` and nothing else, so a refused command
// returned `{}` and every caller reported success. A router-refused firmware
// chunk completed normally in the UI with no error anywhere.
//
// Two properties this file holds:
//
//  * **A refusal throws, and it throws in the USP layer's own shape** —
//    `Operate failed: Operation error: … (code: N)` — so `parseUspError` reads it
//    as an *operation* failure carrying the agent's code, and every existing
//    `catch (e) => mapUspErrorToServiceError(e)` classifies it correctly. The
//    transport layer does not throw `ServiceError` itself: that is the service
//    layer's currency (constitution Article XIII).
//  * **Success is unchanged, plus `requestPath`** — 0.13.0 adds it for an
//    accepted asynchronous command, and it is the only server-assigned handle
//    for that outcome when not subscribed to Notify.
// =============================================================================

/// The string `extractOperateResult` throws for [raw].
///
/// A helper rather than a `try`/`catch` in each test: the thrown value is a `String`
/// by design (the USP layer's own error currency, so `parseUspError` can read it),
/// and `expect(..., throwsA(...))` cannot hand the value back for inspection.
String _thrownFrom(Map<String, dynamic> raw) {
  try {
    UspClient.extractOperateResult(raw);
  } catch (e) {
    return e as String;
  }
  throw StateError('expected extractOperateResult to throw for $raw');
}

/// The same refusal with its `errorCode` as a `double`, which is how an integral JS
/// number can arrive across the interop boundary.
extension on Map<String, dynamic> {
  Map<String, dynamic> withDoubleCode() {
    final entry = ((this['result'] as Map)['errors'] as List).single as Map;
    return UspEnvelopeTestData.pathErrors({
      entry['path'] as String: (
        code: (entry['errorCode'] as int).toDouble(),
        message: entry['errorMessage'] as String,
      ),
    }, success: false);
  }
}

/// A command the router refused (`kind: path`) whose entry is exactly [error].
Map<String, dynamic> _refusedWith(({Object? code, String message}) error) =>
    UspEnvelopeTestData.pathErrors({'Device.X()': error},
        success: false, data: null);

void main() {
  Map<String, dynamic> refused({
    String path = 'Device.LocalAgent.X_LINKSYS_Download()',
    int code = 7022,
    String message = 'Command Failure',
  }) =>
      UspEnvelopeTestData.pathErrors({path: (code: code, message: message)},
          success: false);

  // ══════════════════════════════════════════════════════════════════════════
  // Round-1 review remediation — the three defects the reviews found
  // ══════════════════════════════════════════════════════════════════════════
  //
  // All three are the *same* failure mode as the bug this PR was written to fix: a
  // refusal that reaches a user as something other than a refusal. Each was a
  // different way back into it.
  group('UspClient.extractOperateResult — review remediation', () {
    test('a refusal with no `result` key still throws', () {
      // The guard used to sit *after* `if (result == null) return raw`, so this
      // shape returned the raw map and a caller reading it saw a success. Whether
      // the agent can produce it is not knowable from this repo — `success` is
      // assembled inside the wasm and the JS shim holds no `success: false` literal
      // — which is the argument for checking rather than against.
      expect(
        () => UspClient.extractOperateResult({'success': false}),
        throwsA(isA<String>()),
      );
    });

    test('a refusal with a null `result` still throws', () {
      expect(
        () =>
            UspClient.extractOperateResult({'success': false, 'result': null}),
        throwsA(isA<String>()),
      );
    });

    test('an already-flat response is passed through untouched', () {
      final raw = {'commandKey': 'k', 'Result': 'accepted'};
      expect(UspClient.extractOperateResult(raw), same(raw));
    });

    test('an integral code arriving as a double still reads as a fault code',
        () {
      // JS numbers are doubles, and `errorCode` crosses the interop boundary
      // untyped. Interpolated raw it rendered `(code: 7022.0)`, whose digits the
      // fault-code pattern cannot match through the `.` — so `faultCode` came back
      // null and the user got "Something went wrong" for the one code this change
      // exists to give a message to.
      final thrown = _thrownFrom(refused(code: 7022).withDoubleCode());

      expect(thrown, contains('(code: 7022)'));
      expect(thrown, isNot(contains('7022.0')));
      expect(parseUspError(thrown)?.faultCode, 7022);
    });

    test('a non-integral code is left alone, because it is not a fault code',
        () {
      // Normalising means "render an integer as an integer", not "coerce anything
      // numeric into one". A fractional value is not a USP fault code and must not
      // be promoted into looking like one.
      final thrown = _thrownFrom(_refusedWith((code: 70.5, message: 'odd')));

      expect(thrown, contains('70.5'));
      expect(parseUspError(thrown)?.faultCode, isNull);
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // The refusal reaches the user in their own language, whatever the code
  // ══════════════════════════════════════════════════════════════════════════
  //
  // The review's Critical, and the one finding that was a user-visible regression
  // **this PR introduced**: `_mapOperationError` was dead in the WASM build until
  // refusals started throwing, so its `UnexpectedError` fallthrough could not be
  // reached. Once it could, every code other than 7022 landed on it — and
  // `service_error_localizations.dart` surfaces `UnexpectedError`'s `detail`
  // verbatim, so a log-shaped English string went on screen in all 26 locales.
  group('mapUspErrorToServiceError — a refusal is never raw English', () {
    test('7022 maps to a batch failure carrying its code', () {
      final error = mapUspErrorToServiceError(_thrownFrom(refused(code: 7022)));

      expect(error, isA<UspCompleteFailureError>());
      expect(
          (error as UspCompleteFailureError).failures.single.errorCode, 7022);
    });

    test('a code other than 7022 maps the same way, not to UnexpectedError',
        () {
      // 9005 is the interesting one: `_localizeFaultCode` already knows it as
      // `errorResourceNotFound`, so generalising this arm is not merely "less raw"
      // — it is *more specific* than the 7022-only version could ever be.
      final error = mapUspErrorToServiceError(_thrownFrom(refused(code: 9005)));

      expect(error, isA<UspCompleteFailureError>(),
          reason:
              'UnexpectedError surfaces its detail verbatim, which would put '
              'the log string on screen in every locale');
      expect(
          (error as UspCompleteFailureError).failures.single.errorCode, 9005);
    });

    test('an unknown code still maps to a batch failure', () {
      // `_localizeFaultCode`'s `_` arm is `errorUnexpected` — localized. So even a
      // code nothing recognises reaches the user in their own language, which the
      // raw-detail path did not.
      final error = mapUspErrorToServiceError(_thrownFrom(refused(code: 8123)));

      expect(error, isA<UspCompleteFailureError>());
      expect(
          (error as UspCompleteFailureError).failures.single.errorCode, 8123);
    });

    test('a refusal with NO code is not raw English either', () {
      // Round 2's Critical, and the half the coded arm could not reach. Two reviewers
      // disagreed about whether this path exists; it does — `_operateRefusal` builds
      // exactly this when the agent's error detail is absent, which the
      // "still throws when the error detail is missing entirely" test above
      // establishes independently.
      //
      // Asserted as "the log string is not the user-facing message" rather than as an
      // exact sentence: the point is that `UnexpectedError.detail` is rendered
      // verbatim, so leaving it set is what put English on screen in all 26 locales.
      final thrown = _thrownFrom({
        'success': false,
        'result': {'data': <String, dynamic>{}},
      });
      final error = mapUspErrorToServiceError(thrown);

      expect(error, isA<UnexpectedError>());
      expect((error as UnexpectedError).detail, isNull,
          reason:
              'a set `detail` is surfaced verbatim, and this one is a log line');
      // The raw string is not lost — it stays available for logs and diagnostics.
      expect(error.originalError, thrown);
    });

    test('a native operation error with no code keeps its own mapping', () {
      // The three string arms sit after the generalised one and must stay
      // reachable: they match native `OperationError::*` strings, which carry no
      // `(code: N)` suffix, so `faultCode` is null and the new `if` declines.
      // The `<verb> failed: ` prefix is what `parseUspError` strips before reading
      // the category, so the bare `Operation error: …` a first draft of this test
      // used was never classified as one at all.
      expect(
        mapUspErrorToServiceError(
            'Get failed: Operation error: Path not found: Device.Bogus.Path'),
        isA<ResourceNotFoundError>(),
      );
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // Round-2 review remediation
  // ══════════════════════════════════════════════════════════════════════════
  group('UspClient.extractOperateResult — round-2 remediation', () {
    test('an infinite code does not crash the refusal', () {
      // My own round-1 fix had this hole, and it is a measured one:
      // `double.infinity.truncateToDouble()` **is** infinity, so the normalisation
      // guard passed for ±Infinity and `toInt()` threw
      // `UnsupportedError: Infinity or NaN toInt` — swapping the refusal string for
      // a crash and losing the code and the router's message with it. NaN was safe
      // only because `NaN != NaN`.
      final thrown =
          _thrownFrom(_refusedWith((code: double.infinity, message: 'odd')));

      expect(thrown, contains('refused'));
      expect(thrown, contains('Infinity'),
          reason: 'not a fault code, so it is rendered rather than normalised');
      expect(parseUspError(thrown)?.faultCode, isNull);
    });

    test('a code in the router message does not steer the category', () {
      // The suffix is appended *after* the router's verbatim message, so a vendor
      // message carrying its own `(code: N)` used to win `firstMatch`. Measured:
      // with 9001 in the message and 7022 in the suffix, the parser returned 9001.
      final thrown = _thrownFrom(
          _refusedWith((code: 7022, message: 'upstream said (code: 9001)')));

      expect(parseUspError(thrown)?.faultCode, 7022,
          reason:
              'the suffix is the code; a code-shaped substring of prose is not');
    });

    for (final code in [9997, 9998, 9999]) {
      test('the client\'s own $code is not treated as a refusal', () {
        // `_localizeFaultCode` maps 9999 to `errorNetwork`, and its own table says
        // 9999 "never reached the router". Routing a *refusal* there would report
        // the router answering as the network failing — the exact confusion #1533
        // exists to remove. 9998 and 9997 are the client's too since usp-client
        // 0.15.0 (#1787). None should arrive as a command failure (the client
        // reports them as the call failing as a whole), which is why this is a
        // guard rather than a branch.
        final error =
            mapUspErrorToServiceError(_thrownFrom(refused(code: code)));

        // The positive outcome, not just the negative: `isNot(isA<...>())` also
        // passes for the inverse regression this guard exists to stop.
        expect(error, isA<UnexpectedError>());
        expect(error, isNot(isA<UspCompleteFailureError>()));
      });
    }

    test('the failure detail is not labelled with 7022\'s own name', () {
      // `'Command Failure'` is TR-369's name for 7022 alone. Once the arm covered
      // every code it was being stamped onto 9005 and 7004 refusals too — a wrong
      // label, and a visible one: the USP test console rendered `failures` (it was
      // deleted in #1836).
      //
      // What the field carries *instead* moved once more in round 3 (the formatted
      // summary was too long for a field five other sites use for a short message),
      // so that half of the assertion lives in the round-3 group below and this one
      // keeps only the claim it was opened for.
      final error = mapUspErrorToServiceError(
          _thrownFrom(refused(code: 9005, message: 'no such object')));

      final detail = (error as UspCompleteFailureError).failures.single;
      expect(detail.errorMessage, isNot('Command Failure'));
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // Round-3 remediation
  // ══════════════════════════════════════════════════════════════════════════
  group('a fault code comes from our suffix, never from the router prose', () {
    test('a code-less refusal does not adopt a code from its message', () {
      // The hole the round-2 `last`-match fix did **not** close, and the worst of the
      // three because it invents a *specific* wrong answer: with no `errorCode` there
      // is no suffix at all, so the only match in the string was the router's own
      // `(code: 9001)` — adopted as the fault code and rendered to the user as
      // "request denied" for a refusal the router gave no code for. Measured on head
      // before the fix.
      final thrown = _thrownFrom(
          _refusedWith((code: null, message: 'upstream said (code: 9001)')));

      expect(parseUspError(thrown)?.faultCode, isNull,
          reason: 'the router named no code; ours is the only one that counts');
      expect(mapUspErrorToServiceError(thrown), isA<UnexpectedError>());
      // What it said is still readable — requoted, not discarded.
      expect(thrown, contains('[code: 9001]'));
    });

    test('our suffix still wins when the message also carries one', () {
      final thrown = _thrownFrom(
          _refusedWith((code: 7022, message: 'upstream said (code: 9001)')));

      expect(parseUspError(thrown)?.faultCode, 7022);
      expect(thrown, contains('[code: 9001]'));
      expect(thrown, contains('(code: 7022)'));
    });

    test('a mid-string code on the protocol path still parses', () {
      // Why the consumer's pattern was **not** anchored to end-of-string, which is
      // what a reviewer proposed: measured, protocol errors carry the code mid-string
      // and anchoring returns null for them. The producer removes the ambiguity
      // instead.
      expect(
        parseUspError('Get failed: Protocol error: not writable (code: 7004) '
                'for Device.X')
            ?.faultCode,
        7004,
      );
    });

    test('the failure detail carries a short label, not the whole log line',
        () {
      // The USP test console (deleted in #1836) printed `errorMessage` immediately
      // after `Code ${errorCode}`, so the formatted summary put the code on the line
      // twice.
      final error = mapUspErrorToServiceError(
          _thrownFrom(refused(code: 9005, message: 'no such object')));

      final detail = (error as UspCompleteFailureError).failures.single;
      expect(detail.errorMessage, 'Command refused');
      expect(detail.errorMessage, isNot(contains('9005')));
      // The full text is still reachable, on the fields meant for it.
      expect(error.summary, contains('no such object'));
    });
  });

  group('UspClient.extractOperateResult — a refused command', () {
    test('throws, rather than returning an empty map', () {
      expect(
        () => UspClient.extractOperateResult(refused()),
        throwsA(anything),
        reason: 'the defect was that this returned {} and read as success',
      );
    });

    test('throws in a shape parseUspError reads as an operation failure', () {
      Object? thrown;
      try {
        UspClient.extractOperateResult(refused());
      } catch (e) {
        thrown = e;
      }

      final parsed = parseUspError(thrown!);
      expect(parsed, isNotNull,
          reason: 'an unparseable throw would map to UnexpectedError');
      expect(parsed!.operation, 'Operate');
      expect(parsed.category, UspErrorCategory.operation,
          reason: 'a refusal is not a transport problem');
      expect(parsed.faultCode, 7022,
          reason: "the agent's code must survive to the mapper");
    });

    test('names the command and the agent message', () {
      Object? thrown;
      try {
        UspClient.extractOperateResult(
          refused(path: 'Device.Reboot()', message: 'Command Failure'),
        );
      } catch (e) {
        thrown = e;
      }

      expect(thrown.toString(), contains('Device.Reboot()'));
      expect(thrown.toString(), contains('Command Failure'));
    });

    test('still throws when the error detail is missing entirely', () {
      // Fail closed: `success: false` is the fact that matters, and a caller
      // that receives {} cannot tell it from a success.
      final bare = {
        'success': false,
        'result': {'data': <String, dynamic>{}}
      };

      Object? thrown;
      try {
        UspClient.extractOperateResult(bare);
      } catch (e) {
        thrown = e;
      }

      expect(thrown, isNotNull);
      expect(parseUspError(thrown!)?.category, UspErrorCategory.operation);
    });
  });

  // usp-client 0.15.0 emits 9998 and 9997 where every failure of a call as a
  // whole used to be 9999, and keeps the router's own code when it refuses the
  // request; 0.16.0 marks all of them `kind: request` (#1787). None of them is
  // the command failing. Messages are the vendored client's, measured from Node.
  group('UspClient.extractOperateResult — a call that failed as a whole', () {
    const command =
        'Device.WiFi.DataElements.Network.Device.9.X_LINKSYS_Reboot()';

    ServiceError mapped(int code, String message) => mapUspErrorToServiceError(
        _thrownFrom(UspEnvelopeTestData.failedAsAWhole([command],
            errorCode: code, errorMessage: message)));

    test('9998, an answer that does not decode, is a client failure', () {
      final error =
          mapped(9998, 'Protocol error: Decoding error: Empty response data');

      expect(error, isA<UnexpectedError>());
      expect(error.code, 9998);
      expect(error.detail, isNull,
          reason: "the decoder's English is not shown to the user");
    });

    test('9997, input the client refused, is a client failure', () {
      final error = mapped(
          9997, 'Validation error: Command path must contain parentheses');

      expect(error, isA<InvalidInputError>());
      expect(error.code, 9997);
    });

    test('a 9999 401 still reads as the session ending', () {
      expect(mapped(9999, 'Transport error: HTTP error: HTTP 401'),
          isA<NotAuthenticatedError>());
    });

    test('the router refusing the whole request is not a refused command', () {
      // obuspa's 7016 for a node that has left DataElements (#876): the node
      // action page tells the user the node is gone from ResourceNotFoundError.
      final error = mapped(7016, 'Object does not exist');

      expect(error, isA<ResourceNotFoundError>());
      expect(error.code, 7016);
    });
  });

  group('UspClient.extractOperateResult — success', () {
    test('flattens commandKey and outputArgs as before', () {
      final out = UspClient.extractOperateResult({
        'success': true,
        'result': {
          'data': {
            'commandKey': 'a1b2c3d4-0000-0000-0000-000000000000',
            'outputArgs': {'Status': 'Success', 'AverageResponseTime': 12},
          },
        },
      });

      expect(out['commandKey'], 'a1b2c3d4-0000-0000-0000-000000000000');
      expect(out['Status'], 'Success');
      expect(out['AverageResponseTime'], '12',
          reason: 'output args are stringified, as before');
    });

    test('carries requestPath, which 0.13.0 adds for an accepted async command',
        () {
      final out = UspClient.extractOperateResult({
        'success': true,
        'result': {
          'data': {
            'commandKey': 'k',
            'requestPath': 'Device.IP.Diagnostics.IPPing()',
          },
        },
      });

      expect(out['requestPath'], 'Device.IP.Diagnostics.IPPing()');
    });

    test('returns the raw map when it is not the unified shape', () {
      final raw = {'commandKey': 'legacy'};
      expect(UspClient.extractOperateResult(raw), same(raw));
    });

    test('returns empty when a successful response carries no data', () {
      final out = UspClient.extractOperateResult({
        'success': true,
        'result': {'data': null},
      });
      expect(out, isEmpty);
    });
  });

  // The two groups above test the extraction in isolation. This one runs the real
  // `operate()` over a faked transport, so the path a caller actually takes —
  // transport answers `success: false` → `operate` throws → a service maps it — is
  // covered end to end. Worth having because `UspClient` is mocked wholesale in the
  // firmware tests, which means nothing there ever executes this extraction: a
  // refusal is injected as a pre-formatted throw, and the two halves are only
  // joined by the mock.
  group('operate() over a faked transport', () {
    setUpAll(() => registerFallbackValue(<String, String>{}));

    test(
        'a transport that answers success:false makes operate() throw a mappable refusal',
        () async {
      final transport = _MockTransport();
      when(() => transport.operate(any(), args: any(named: 'args')))
          .thenAnswer((_) async => UspEnvelopeTestData.pathErrors({
                'Device.LocalAgent.X_LINKSYS_Download()': (
                  code: 7022,
                  message: 'Command Failure',
                ),
              }, success: false));
      final client = UspClient.withTransport(transport);

      Object? thrown;
      try {
        await client.operate('Device.LocalAgent.X_LINKSYS_Download()');
      } catch (e) {
        thrown = e;
      }

      expect(thrown, isNotNull, reason: 'the refusal must not read as success');

      final mapped = mapUspErrorToServiceError(thrown!);
      expect(mapped, isA<UspCompleteFailureError>());
      expect(mapped.code, 7022);
      expect(mapped, isNot(isA<NetworkError>()));
      // Non-empty, because an empty list localizes as the generic
      // "something went wrong" — see service_error_localizations_test.dart.
      expect((mapped as UspCompleteFailureError).failures, isNotEmpty);
    });

    test('a transport that answers success:true returns the flattened output',
        () async {
      final transport = _MockTransport();
      when(() => transport.operate(any(), args: any(named: 'args')))
          .thenAnswer((_) async => {
                'success': true,
                'result': {
                  'data': {
                    'commandKey': 'k-1',
                    'outputArgs': {'Status': 'Complete'}
                  },
                },
              });
      final client = UspClient.withTransport(transport);

      final out = await client.operate('Device.Reboot()');

      expect(out['commandKey'], 'k-1');
      expect(out['Status'], 'Complete');
    });
  });

  // #2049 item 1: the key exists before the request goes out, so a caller can
  // still correlate the result when the response is lost.
  group('UspClient.operate — the caller\'s commandKey', () {
    late _MockTransport transport;
    late UspClient client;

    setUp(() {
      transport = _MockTransport();
      when(() => transport.operate(any(),
              args: any(named: 'args'), commandKey: any(named: 'commandKey')))
          .thenAnswer((inv) async => {
                'success': true,
                'result': {
                  'data': {
                    'commandKey': inv.namedArguments[#commandKey] ?? 'minted',
                    'outputArgs': <String, String>{},
                  },
                },
              });
      client = UspClient.withTransport(transport, baseUrl: 'https://router');
    });

    test('is the key the Operate carries', () async {
      final out = await client.operate('Device.IP.Diagnostics.IPPing()',
          commandKey: 'mine');

      verify(() => transport.operate('Device.IP.Diagnostics.IPPing()',
          args: any(named: 'args'), commandKey: 'mine')).called(1);
      expect(out['commandKey'], 'mine');
    });

    test('left out, lets the client mint one', () async {
      await client.operate('Device.IP.Diagnostics.IPPing()');

      verify(() => transport.operate('Device.IP.Diagnostics.IPPing()',
          args: any(named: 'args'), commandKey: null)).called(1);
    });
  });
}
