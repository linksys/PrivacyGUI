import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_refusal_reason.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';

import '../../../mocks/test_data/usp_envelope_test_data.dart';

void main() {
  group('parseUspError', () {
    test('parses Protocol error with fault code 7026', () {
      const raw =
          'Set failed: Protocol error: Decoding error: Received error response: '
          'CheckPathProperties: Path (Device.Bogus) does not exist in the schema (code: 7026)';

      final result = parseUspError(raw);

      expect(result, isNotNull);
      expect(result!.operation, 'Set');
      expect(result.category, UspErrorCategory.protocol);
      expect(result.faultCode, 7026);
      expect(result.httpStatus, isNull);
      expect(result.message, contains('Decoding error'));
    });

    test('parses Protocol error with fault code 7004', () {
      const raw =
          'Add failed: Protocol error: Decoding error: Received error response: '
          'CheckPathProperties: Path (Device.DeviceInfo) is not a multi-instance object (code: 7004)';

      final result = parseUspError(raw);

      expect(result, isNotNull);
      expect(result!.operation, 'Add');
      expect(result.category, UspErrorCategory.protocol);
      expect(result.faultCode, 7004);
    });

    group('the JSON body of a non-2xx answer (#2049)', () {
      /// What `UspClient` throws for a Get the client resolved with [body].
      String thrownFor(int status, String? body) {
        try {
          UspClient.extractGetResult(UspEnvelopeTestData.httpFailure(
            const ['Device.DeviceInfo.SerialNumber'],
            httpStatus: status,
            httpBody: body,
          ));
        } catch (e) {
          return e as String;
        }
        fail('extractGetResult did not throw');
      }

      test('carries Guardian\'s code and message', () {
        final parsed = parseUspError(
            thrownFor(400, UspEnvelopeTestData.guardianSessionExpiredBody));

        expect(parsed!.httpStatus, 400);
        expect(parsed.httpErrorCode, 'SESSION_EXPIRED');
        expect(
            parsed.httpErrorMessage, 'Remote Assistance session has expired');
        expect(parsed.faultCode, isNull);
      });

      test('a "(code: N)" in the message is not read as the router\'s code',
          () {
        final parsed = parseUspError(thrownFor(400,
            '{"code":"INVALID_REQUEST","errorMessage":"Agent refused (code: 7002)"}'));

        expect(parsed!.faultCode, isNull,
            reason: 'the last "(code: N)" in a thrown string is the router\'s');
        expect(parsed.httpErrorMessage, 'Agent refused [code: 7002]');
      });

      test('the body stays out of the message and the detail', () {
        // PR #2080 review (Hank W2): Auto-IPoE reads `detail` as a code and
        // matches tokens in it, so the proxy's JSON must not land there.
        final thrown = thrownFor(400,
            '{"code":"INVALID_REQUEST","errorMessage":"Request rejected"}');
        final parsed = parseUspError(thrown)!;
        final mapped = mapUspErrorToServiceError(thrown);

        expect(parsed.message, 'HTTP error: HTTP 400');
        expect(parsed.rawError, contains('Request rejected'),
            reason: 'the log line keeps the whole answer');
        expect(mapped, isA<NetworkError>());
        expect(mapped.detail, 'HTTP error: HTTP 400');
      });

      group('withoutHttpErrorBody', () {
        test('drops the suffix', () {
          expect(
              withoutHttpErrorBody(thrownFor(
                  400, UspEnvelopeTestData.guardianDeviceOfflineBody)),
              'Get failed: Transport error: HTTP error: HTTP 400');
        });

        test('leaves a string without one as it is', () {
          const plain = 'Get failed: Transport error: HTTP error: HTTP 503';
          expect(withoutHttpErrorBody(plain), plain);
        });

        test('leaves one that is not at the end, as no client string has it',
            () {
          const inside = 'Get failed: Transport error: [http body: '
              '{"code":"X"}] then more';
          expect(withoutHttpErrorBody(inside), inside);
        });
      });

      test('Guardian\'s other spelling, "IoT Device offline", is offline too',
          () {
        // `deviceOffline` matches the end of the message for this spelling,
        // from Guardian's own design doc (usp_diagnostic_flow.md §8.3).
        final mapped = mapUspErrorToServiceError(thrownFor(400,
            '{"code":"INVALID_REQUEST","errorMessage":"IoT Device offline"}'));

        expect(mapped, isA<ConnectivityError>());
      });

      test('only a 400 says the router is offline', () {
        // Measured as a 400; a 5xx with the same words is not an answer seen.
        final parsed = parseUspError(
            thrownFor(500, UspEnvelopeTestData.guardianDeviceOfflineBody))!;

        expect(parsed.isDeviceOffline, isFalse);
        expect(mapUspErrorToServiceError(parsed.rawError), isA<NetworkError>());
      });

      test('only a 400 says the session was replaced', () {
        // Measured as a 400; a 5xx naming the code is not an answer seen.
        final parsed = parseUspError(
            thrownFor(500, UspEnvelopeTestData.guardianSessionExpiredBody));

        expect(parsed!.httpErrorCode, 'SESSION_EXPIRED');
        expect(parsed.isSessionExpired, isFalse);
        expect(mapUspErrorToServiceError(parsed.rawError), isA<NetworkError>());
      });

      for (final (name, body) in [
        ('no body', null),
        ('a body that is not JSON', '<html>Bad Request</html>'),
        ('JSON with neither member', '{"status":400}'),
      ]) {
        test('$name adds nothing to the thrown string', () {
          expect(thrownFor(400, body),
              'Get failed: Transport error: HTTP error: HTTP 400');
        });
      }
    });

    test('parses Transport error with HTTP status', () {
      const raw = 'Delete failed: Transport error: HTTP error: HTTP 504';

      final result = parseUspError(raw);

      expect(result, isNotNull);
      expect(result!.operation, 'Delete');
      expect(result.category, UspErrorCategory.transport);
      expect(result.httpStatus, 504);
      expect(result.faultCode, isNull);
    });

    test('parses Authentication error', () {
      const raw = 'Login failed: Authentication error: Invalid credentials';

      final result = parseUspError(raw);

      expect(result, isNotNull);
      expect(result!.operation, 'Login');
      expect(result.category, UspErrorCategory.auth);
      expect(result.message, 'Invalid credentials');
    });

    test('parses Validation error', () {
      const raw =
          "Get failed: Validation error: Path must start with 'Device.'";

      final result = parseUspError(raw);

      expect(result, isNotNull);
      expect(result!.operation, 'Get');
      expect(result.category, UspErrorCategory.validation);
      expect(result.message, "Path must start with 'Device.'");
    });

    test('parses Transport error with Connection refused', () {
      const raw = 'Get failed: Transport error: Connection refused';

      final result = parseUspError(raw);

      expect(result, isNotNull);
      expect(result!.category, UspErrorCategory.transport);
      expect(result.message, 'Connection refused');
      expect(result.httpStatus, isNull);
    });

    test('parses Transport error with Request timeout', () {
      const raw = 'Set failed: Transport error: Request timeout';

      final result = parseUspError(raw);

      expect(result, isNotNull);
      expect(result!.category, UspErrorCategory.transport);
      expect(result.message, 'Request timeout');
    });

    test('parses Authentication error with Session expired', () {
      const raw = 'Get failed: Authentication error: Session expired';

      final result = parseUspError(raw);

      expect(result, isNotNull);
      expect(result!.category, UspErrorCategory.auth);
      expect(result.message, 'Session expired');
    });

    test('parses Operation error with Path not found', () {
      const raw =
          'Get failed: Operation error: Path not found: Device.Bogus.Path';

      final result = parseUspError(raw);

      expect(result, isNotNull);
      expect(result!.category, UspErrorCategory.operation);
      expect(result.message, contains('Path not found'));
    });

    test('parses Operation error with read-only', () {
      const raw =
          'Set failed: Operation error: Parameter is read-only: Device.DeviceInfo.Manufacturer';

      final result = parseUspError(raw);

      expect(result, isNotNull);
      expect(result!.category, UspErrorCategory.operation);
      expect(result.message, contains('read-only'));
    });

    test('returns null for non-USP error string', () {
      expect(parseUspError('some random error'), isNull);
      expect(parseUspError(''), isNull);
      expect(parseUspError(42), isNull);
    });

    test('preserves rawError', () {
      const raw = 'Get failed: Validation error: Path cannot be empty';
      final result = parseUspError(raw);
      expect(result!.rawError, raw);
      expect(result.toString(), raw);
    });
  });

  group('mapUspErrorToServiceError', () {
    test('an error that is already a ServiceError comes back unchanged', () {
      // A read the request throttler gave up on is a TimeoutError before any
      // service sees it, and most read services hand whatever they catch to
      // this mapper. Re-mapped, it became an UnexpectedError (#1831).
      const timeout = TimeoutError(detail: 'Throttler: request exceeded 15s');
      const refusal = InvalidInputError(code: 7012);

      expect(identical(mapUspErrorToServiceError(timeout), timeout), isTrue);
      expect(identical(mapUspErrorToServiceError(refusal), refusal), isTrue);
    });

    // #1533: a refused synchronous Operate. usp-client 0.13.0 reports it as
    // `success: false` with the agent's code in band, and `UspClient
    // .extractOperateResult` throws it in this shape. Before that it read as a
    // success, so a router-refused firmware chunk completed normally.
    //
    // The type matters as much as the code: `UnexpectedError` — the fallthrough
    // this used to take — renders as "something went wrong", which is what a
    // network blip looks like too. A refusal is the router answering, not the
    // network failing.
    test('maps a refused Operate (7022) to UspCompleteFailureError', () {
      const raw = 'Operate failed: Operation error: '
          'Device.LocalAgent.X_LINKSYS_Download() refused: Command Failure '
          '(code: 7022)';

      final mapped = mapUspErrorToServiceError(raw);

      expect(mapped, isA<UspCompleteFailureError>());
      expect(mapped.code, 7022);
      expect(mapped.toString(), contains('Command Failure'));
      expect(mapped.toString(),
          contains('Device.LocalAgent.X_LINKSYS_Download()'));
      expect(mapped, isNot(isA<NetworkError>()));
      expect(mapped, isNot(isA<ConnectivityError>()));
    });

    test('an operation error without a known code still is not a network error',
        () {
      const raw = 'Operate failed: Operation error: the command refused: '
          'the router gave no reason';
      final mapped = mapUspErrorToServiceError(raw);

      expect(mapped, isNot(isA<NetworkError>()));
      expect(mapped, isNot(isA<ConnectivityError>()));
    });

    test('maps auth Invalid credentials to InvalidCredentialsError', () {
      const raw = 'Login failed: Authentication error: Invalid credentials';
      expect(mapUspErrorToServiceError(raw), isA<InvalidCredentialsError>());
    });

    test('maps auth Session expired to SessionTokenExpiredError', () {
      const raw = 'Get failed: Authentication error: Session expired';
      expect(mapUspErrorToServiceError(raw), isA<SessionTokenExpiredError>());
    });

    test('maps auth Invalid token to InvalidSessionTokenError', () {
      const raw = 'Get failed: Authentication error: Invalid token: bad_token';
      expect(mapUspErrorToServiceError(raw), isA<InvalidSessionTokenError>());
    });

    test('maps auth Permission denied to UnauthorizedError', () {
      const raw = 'Set failed: Authentication error: Permission denied';
      expect(mapUspErrorToServiceError(raw), isA<UnauthorizedError>());
    });

    test('maps auth Authentication required to NotAuthenticatedError', () {
      const raw = 'Get failed: Authentication error: Authentication required';
      expect(mapUspErrorToServiceError(raw), isA<NotAuthenticatedError>());
    });

    test('maps Transport HTTP 401 to NotAuthenticatedError', () {
      const raw = 'Get failed: Transport error: HTTP error: HTTP 401';
      expect(mapUspErrorToServiceError(raw), isA<NotAuthenticatedError>());
    });

    test('maps Transport HTTP 504 to NetworkError', () {
      const raw = 'Delete failed: Transport error: HTTP error: HTTP 504';
      expect(mapUspErrorToServiceError(raw), isA<NetworkError>());
    });

    test('maps Transport Connection refused to ConnectivityError', () {
      const raw = 'Get failed: Transport error: Connection refused';
      expect(mapUspErrorToServiceError(raw), isA<ConnectivityError>());
    });

    test('maps Transport Request timeout to NetworkError', () {
      const raw = 'Set failed: Transport error: Request timeout';
      expect(mapUspErrorToServiceError(raw), isA<NetworkError>());
    });

    test('maps Protocol fault 7026 to ResourceNotFoundError', () {
      const raw =
          'Set failed: Protocol error: Decoding error: Received error response: '
          'CheckPathProperties: Path (Device.Bogus) does not exist in the schema (code: 7026)';
      expect(mapUspErrorToServiceError(raw), isA<ResourceNotFoundError>());
    });

    test('maps Protocol fault 7004 to InvalidInputError', () {
      const raw =
          'Add failed: Protocol error: Decoding error: Received error response: '
          'CheckPathProperties: Path (Device.DeviceInfo) is not a multi-instance object (code: 7004)';
      expect(mapUspErrorToServiceError(raw), isA<InvalidInputError>());
    });

    test('maps Protocol fault 7005 to InvalidInputError', () {
      const raw =
          'Set failed: Protocol error: Decoding error: Received error response: '
          'SetFailed: Invalid parameter name (code: 7005)';
      expect(mapUspErrorToServiceError(raw), isA<InvalidInputError>());
    });

    test('maps Protocol fault 7006 to InvalidInputError', () {
      const raw =
          'Set failed: Protocol error: Decoding error: Received error response: '
          'SetFailed: Invalid parameter value (code: 7006)';
      expect(mapUspErrorToServiceError(raw), isA<InvalidInputError>());
    });

    // A thrown write the router refused with a FWDEV#204 name (#1775). Only
    // the wrapper is measured (7005/7026 above); a name inside it is not, so
    // these pin where it is read and what it becomes. It becomes the same
    // shape a refused write's envelope does, so one localizer path serves both.
    group('a thrown refusal that names its reason', () {
      const raw = 'Set failed: Protocol error: Decoding error: Received error '
          'response: ErrorMultipleDestinations: clear DestIP first. '
          '(code: 7012)';

      test('carries the reason on a one-entry complete failure', () {
        final error = mapUspErrorToServiceError(raw);
        expect(error, isA<UspCompleteFailureError>());
        final failure = (error as UspCompleteFailureError).failures.single;
        expect(failure.refusalReason, UspRefusalReason.multipleDestinations);
        expect(failure.errorCode, 7012);
        expect(error.code, 7012);
      });

      test('inside the client transport wrapper, too', () {
        final error = mapUspErrorToServiceError(
            'Set failed: Transport error: Protocol error: Decoding error: '
            'Received error response: ErrorInvalidDestinationMACAddress: '
            "'zz' is not a MAC address. (code: 7012)");
        expect((error as UspCompleteFailureError).failures.single.refusalReason,
            UspRefusalReason.invalidDestinationMacAddress);
      });

      test('a fault with no name it knows maps as before', () {
        // 7012 alone is not in the protocol table: UnexpectedError, unchanged.
        expect(
            mapUspErrorToServiceError(
                'Set failed: Protocol error: Decoding error: Received error '
                'response: Invalid value (code: 7012)'),
            isA<UnexpectedError>());
      });
    });

    test('maps Protocol fault 7027 to ResourceNotFoundError', () {
      const raw =
          'Delete failed: Protocol error: Decoding error: Received error response: '
          'DeleteFailed: Object does not exist (code: 7027)';
      expect(mapUspErrorToServiceError(raw), isA<ResourceNotFoundError>());
    });

    // obuspa refuses an Operate on a row that is gone before the command runs,
    // so the code arrives inside the WASM client's 9999 envelope. The string
    // is the one UspClient.extractOperateResult throws for the envelope
    // measured on FW 2.0.3.26102008 (#876).
    test('maps Protocol fault 7016 to ResourceNotFoundError', () {
      const raw = 'Operate failed: Protocol error: Decoding error: Received '
          'error response: CheckPathProperties: Object exists in schema, but '
          'instances are invalid: '
          'Device.WiFi.DataElements.Network.Device.9.X_LINKSYS_Reboot() '
          '(code: 7016)';
      final error = mapUspErrorToServiceError(raw);
      expect(error, isA<ResourceNotFoundError>());
      expect(error.code, 7016);
    });

    test('maps Protocol fault 9001 to UnauthorizedError', () {
      const raw =
          'Set failed: Protocol error: Decoding error: Received error response: '
          'SetFailed: Request denied (code: 9001)';
      expect(mapUspErrorToServiceError(raw), isA<UnauthorizedError>());
    });

    test('maps Protocol fault 9005 to ResourceNotFoundError', () {
      const raw =
          'Get failed: Protocol error: Decoding error: Received error response: '
          'InvalidParam: Invalid parameter name (code: 9005)';
      expect(mapUspErrorToServiceError(raw), isA<ResourceNotFoundError>());
    });

    test(
        'maps codegen 9996 (no instance matches resolveBy) to '
        'ResourceNotFoundError', () {
      // Thrown by the generated `_resolveInstance` when no row has the Alias it
      // resolves by: this firmware has no such instance.
      const raw = 'Get failed: Could not resolve Device.IP.Interface instance '
          'with Alias=wan (code: 9996)';
      final error = mapUspErrorToServiceError(raw);
      expect(error, isA<ResourceNotFoundError>());
      expect(error.code, 9996);
    });

    test('maps Protocol fault 9008 to InvalidInputError', () {
      const raw =
          'Set failed: Protocol error: Decoding error: Received error response: '
          'SetFailed: Non-writable parameter (code: 9008)';
      expect(mapUspErrorToServiceError(raw), isA<InvalidInputError>());
    });

    test('maps Operation Path not found to ResourceNotFoundError', () {
      const raw =
          'Get failed: Operation error: Path not found: Device.Bogus.Path';
      expect(mapUspErrorToServiceError(raw), isA<ResourceNotFoundError>());
    });

    test('maps Operation read-only to InvalidInputError', () {
      const raw =
          'Set failed: Operation error: Parameter is read-only: Device.DeviceInfo.Manufacturer';
      expect(mapUspErrorToServiceError(raw), isA<InvalidInputError>());
    });

    test('maps Validation error to InvalidInputError', () {
      const raw =
          "Get failed: Validation error: Path must start with 'Device.'";
      expect(mapUspErrorToServiceError(raw), isA<InvalidInputError>());
    });

    test('maps non-USP error to UnexpectedError', () {
      expect(mapUspErrorToServiceError('random error'), isA<UnexpectedError>());
    });

    test('maps non-string error to UnexpectedError', () {
      expect(mapUspErrorToServiceError(42), isA<UnexpectedError>());
    });

    test('maps Protocol error without fault code to UnexpectedError', () {
      const raw = 'Get failed: Protocol error: Malformed message: bad data';
      expect(mapUspErrorToServiceError(raw), isA<UnexpectedError>());
    });

    // A code with no arm of its own still says what the router answered, and
    // a caller that knows what it means for its own command reads it there:
    // a whole-network reboot refused as a whole with 7002 is one already
    // running (#1777).
    test('keeps the router code of an unmapped Protocol error', () {
      const raw = 'Operate failed: Protocol error: Busy (code: 7002)';

      final mapped = mapUspErrorToServiceError(raw);

      expect(mapped, isA<UnexpectedError>());
      expect(mapped.code, 7002);
    });
  });

  group('shared Operate error contract', () {
    final cases = jsonDecode(
      File('test/web/usp_operate_errors.json').readAsStringSync(),
    ) as List<dynamic>;
    for (final entry in cases) {
      final fixture = entry as Map<String, dynamic>;
      test(fixture['name'] as String, () {
        String? raw;
        const command = 'Device.X_LINKSYS_AutoIPoE.Apply()';
        try {
          // The `errors` entry the vendored client resolves for it
          // (test/web/usp_operate_test.mjs checks the fixture against it).
          UspClient.extractOperateResult(
              UspEnvelopeTestData.fromOperateErrorFixture(fixture, command));
        } catch (error) {
          raw = error as String;
        }
        expect(raw, isNotNull);
        final parsed = parseUspError(raw!);
        expect(parsed, isNotNull);
        expect(parsed!.operation, 'Operate');
        expect(parsed.category.name, fixture['category']);
        expect(parsed.faultCode, fixture['faultCode']);
        expect(parsed.httpStatus, fixture['httpStatus']);
        final mapped = mapUspErrorToServiceError(raw);
        expect(mapped.runtimeType.toString(), fixture['serviceError']);
        if (mapped is UspCompleteFailureError) {
          expect(mapped.failures.single.errorCode, fixture['faultCode']);
        } else {
          expect(mapped.code, fixture['mappedCode']);
        }
      });
    }
  });

  group('isUnansweredTransportFailure', () {
    test('a proxy message that says "Failed to fetch" is still an answer', () {
      // PR #2080 review: the thrown string now carries the proxy's message;
      // only the client's own text may say the request got no answer.
      String? thrown;
      try {
        UspClient.extractGetResult(UspEnvelopeTestData.httpFailure(
          const ['Device.DeviceInfo.SerialNumber'],
          httpStatus: 400,
          httpBody: '{"code":"INVALID_REQUEST",'
              '"errorMessage":"Failed to fetch the device state"}',
        ));
      } catch (e) {
        thrown = e as String;
      }

      expect(isUnansweredTransportFailure(thrown!), isFalse);
      expect(isUnansweredWifiWrite(thrown), isFalse);
    });

    // The first two messages are the per-path `errorMessage` the WASM client
    // returned on FLWRT 2.0.2 (2026-10-05), both under `errorCode: 9999`, which
    // is why the message has to decide. The last two are the same failures as
    // usp-client 0.15.0 reports them: one transport prefix, and the router's
    // own message for the refusal, its code in `errorCode` (#1787).
    test('is true when the browser never got an answer', () {
      expect(
        isUnansweredTransportFailure(
          'Transport error: Transport error: HTTP error: error sending request: '
          'JsValue(TypeError: Failed to fetch\nTypeError: Failed to fetch)',
        ),
        isTrue,
      );
    });

    test('is false when the router answered with a refusal', () {
      expect(
        isUnansweredTransportFailure(
          'Transport error: Protocol error: Decoding error: Received error '
          'response: ProcessSet_AllowPartialFalse: Allow partial=false not '
          'supported across more than one USP Service (code: 7005)',
        ),
        isFalse,
      );
    });

    test('is true for a lost answer on usp-client 0.15.0', () {
      expect(
        isUnansweredTransportFailure(
          'Transport error: HTTP error: error sending request: '
          'JsValue(TypeError: Failed to fetch\nTypeError: Failed to fetch)',
        ),
        isTrue,
      );
    });

    test('is false for a refusal on usp-client 0.15.0', () {
      expect(
        isUnansweredTransportFailure(
          'ProcessSet_AllowPartialFalse: Allow partial=false not supported '
          'across more than one USP Service',
        ),
        isFalse,
      );
      expect(
        isUnansweredWifiWrite(
          'ProcessSet_AllowPartialFalse: Allow partial=false not supported '
          'across more than one USP Service',
        ),
        isFalse,
      );
    });

    test('is false for a message it does not recognise', () {
      // Fails closed: an unknown error is reported, not assumed to have landed.
      expect(isUnansweredTransportFailure('Something else entirely'), isFalse);
    });
  });
  // A refused Set as FLWRT 2.0.3.26101641 answers it (bench 2026-10-21): every
  // leaf of the Set gets the same code, and only the refused leaf's message
  // starts with the firmware's error name.
  group('refusalNameIn', () {
    const names = ['ErrorInvalidIPAddress', 'ErrorDuplicateEntryName'];
    const p = 'Device.Routing.Router.1.IPv4Forwarding.30.';
    const groupFailed = UspErrorDetail(
      requestedPath: '${p}Enable',
      errorCode: 7012,
      errorMessage:
          "SetParameterGroup: group set failed at '${p}DestIPAddress' "
          '(Invalid value)',
    );

    test('finds the name on the refused leaf, wherever it is in the list', () {
      final refusal = refusalNameIn(const [
        groupFailed,
        UspErrorDetail(
          requestedPath: '${p}DestIPAddress',
          errorCode: 7012,
          errorMessage: 'ErrorInvalidIPAddress: 127.20.0.0 is a reserved '
              'address.',
        ),
      ], names);

      expect(refusal?.name, 'ErrorInvalidIPAddress');
      expect(refusal?.detail.errorCode, 7012);
      expect(refusal?.detail.requestedPath, '${p}DestIPAddress');
    });

    test('is null when no message starts with one of the names', () {
      expect(refusalNameIn(const [groupFailed], names), isNull);
      expect(
          refusalNameIn(const [
            UspErrorDetail(
              requestedPath: '${p}Enable',
              errorCode: 7012,
              errorMessage: 'Rejected: ErrorInvalidIPAddress later in text',
            ),
          ], names),
          isNull);
    });
  });

  group('isUnansweredWifiWrite', () {
    test('is true for everything isUnansweredTransportFailure accepts', () {
      expect(
        isUnansweredWifiWrite('Transport error: HTTP error: error sending '
            'request: JsValue(TypeError: Failed to fetch)'),
        isTrue,
      );
    });

    test(
        'is true for an HTTP 5xx with no router fault code — Guardian could '
        'not reach a router reloading its radios (CLOUD_GUARDIANS#215)', () {
      expect(
        // Verbatim from #215's log.
        isUnansweredWifiWrite(
            'Transport error: Transport error: HTTP error: HTTP 500'),
        isTrue,
      );
      expect(isUnansweredWifiWrite('Transport error: HTTP error: HTTP 503'),
          isTrue);
    });

    test('is false for a 4xx — a 401 must end the session (#1627)', () {
      expect(isUnansweredWifiWrite('Transport error: HTTP error: HTTP 401'),
          isFalse);
      expect(isUnansweredWifiWrite('Transport error: HTTP error: HTTP 404'),
          isFalse);
    });

    test('is false when a 5xx carries a fault the router reported', () {
      expect(
        isUnansweredWifiWrite('Transport error: HTTP error: HTTP 500 '
            'Received error response: Invalid value (code: 7012)'),
        isFalse,
      );
    });

    test('fails closed on a message it does not recognise', () {
      expect(isUnansweredWifiWrite('Something else entirely'), isFalse);
    });
  });
}
