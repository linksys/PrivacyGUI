import 'dart:convert';

import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/errors/refusal_reason.dart';
import 'package:privacy_gui/core/usp/errors/usp_refusal_reason.dart';
import 'package:privacy_gui/core/usp/models/usp_operation_result.dart'
    show UspErrorDetail;
import 'package:privacy_gui/core/utils/logger.dart';

/// Error categories from the Rust WASM client's UspError hierarchy.
enum UspErrorCategory {
  transport,
  protocol,
  auth,
  operation,
  validation,
}

/// Parsed representation of a USP error string thrown by the WASM client.
///
/// The WASM client throws plain Dart [String] values (not [Exception]) with
/// a consistent format: `"{Op} failed: {category}: {detail}"`.
///
/// This class extracts structured fields from that string so the Service layer
/// can map it to the appropriate [ServiceError] subtype.
class UspError {
  /// The USP operation that failed (e.g., "Get", "Set", "Add", "Delete",
  /// "Operate", "Login").
  final String operation;

  /// High-level error category.
  final UspErrorCategory category;

  /// Human-readable detail message (everything after the category prefix).
  final String message;

  /// USP fault code from the router, if present (e.g., 7004, 7026).
  /// Extracted from `(code: XXXX)` suffix in Protocol errors.
  final int? faultCode;

  /// HTTP status code, if this is a Transport/HTTP error (e.g., 401, 504).
  final int? httpStatus;

  /// The `code` of the JSON body a non-2xx answer carried, when it had one:
  /// Guardian's `{"code": …, "errorMessage": …}` (#2049). Appended to the
  /// thrown string by [describeHttpErrorBody].
  final String? httpErrorCode;

  /// The `errorMessage` of that body, when it had one.
  final String? httpErrorMessage;

  /// The original raw error string from WASM.
  final String rawError;

  const UspError({
    required this.operation,
    required this.category,
    required this.message,
    required this.rawError,
    this.faultCode,
    this.httpStatus,
    this.httpErrorCode,
    this.httpErrorMessage,
  });

  /// Guardian says the Remote Assistance session this request was sent on is
  /// over: another session for the router replaced it (`forceCreate`).
  ///
  /// Measured on QA Guardian, 2026-12-08: the old session's token gets
  /// `400 {"code":"SESSION_EXPIRED","errorMessage":"Remote Assistance session
  /// has expired"}` on `actions/usp` at once. The status is a 400, not a 401,
  /// so only the body says so.
  bool get isSessionExpired =>
      httpStatus == 400 && httpErrorCode == 'SESSION_EXPIRED';

  /// The proxy says the router itself cannot be reached: it is offline.
  ///
  /// Measured on QA Guardian, 2026-12-08, with the router's WAN down: once
  /// Guardian notices (about 97 s later), `actions/usp` answers
  /// `400 {"code":"INVALID_REQUEST","errorMessage":"USP Device offline"}`.
  /// The code is Guardian's generic one, so only the message names the cause;
  /// Guardian's own design doc spells the same answer "IoT Device offline",
  /// hence the suffix match.
  bool get isDeviceOffline =>
      httpStatus == 400 &&
      (httpErrorMessage?.endsWith('Device offline') ?? false);

  @override
  String toString() => rawError;
}

// =============================================================================
// Parser
// =============================================================================

final _opPrefix = RegExp(r'^(\w+) failed: (.+)$', dotAll: true);
final _faultCode = RegExp(r'\(code:\s*(\d+)\)');
final _httpStatus = RegExp(r'HTTP error: HTTP (\d+)');
final _httpErrorBody = RegExp(r' \[http body: (\{.*\})\]$');

/// The suffix a thrown transport error carries for the JSON body of a non-2xx
/// answer, or `''` when [httpBody] is none or not such a body.
///
/// usp-client 0.17.0 keeps a failed request's body as `httpBody`, verbatim,
/// beside an `errorMessage` that names only the status (`HTTP error: HTTP
/// 400`). `UspClient` throws a string ([parseUspError] reads it), so the two
/// members of the body that classify an answer — Guardian's `code` and
/// `errorMessage` — are carried in it, as JSON:
/// `… HTTP 400 [http body: {"code":"SESSION_EXPIRED","errorMessage":"…"}]`.
///
/// A `(code: N)` in the message is requoted as `[code: N]`, because the last
/// `(code: N)` in a thrown string is read as the router's fault code.
String describeHttpErrorBody(Object? httpBody) {
  if (httpBody is! String) return '';
  final (:code, :message) = _codeAndMessageOf(httpBody);
  final fields = {
    if (code != null) 'code': code,
    if (message != null)
      'errorMessage':
          message.replaceAllMapped(_faultCode, (m) => '[code: ${m.group(1)}]'),
  };
  if (fields.isEmpty) return '';
  return ' [http body: ${jsonEncode(fields)}]';
}

/// [raw] without the suffix [describeHttpErrorBody] appended.
///
/// A check that looks for the client's own words in a thrown string
/// (`HTTP 401`, `Failed to fetch`) reads it through this, because the suffix
/// carries the proxy's message, which can contain the same words (PR #2080
/// review).
String withoutHttpErrorBody(String raw) => raw.replaceFirst(_httpErrorBody, '');

/// The fields [describeHttpErrorBody] appended to [raw], if it did.
({String? code, String? message}) _httpErrorBodyIn(String raw) {
  final match = _httpErrorBody.firstMatch(raw);
  return _codeAndMessageOf(match?.group(1) ?? '');
}

/// The non-empty string `code` and `errorMessage` of the JSON object [json],
/// each null when absent; both null when [json] is not a JSON object.
({String? code, String? message}) _codeAndMessageOf(String json) {
  const none = (code: null, message: null);
  if (json.isEmpty) return none;
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    return none;
  }
  if (decoded is! Map) return none;
  String? text(Object? value) =>
      value is String && value.isNotEmpty ? value : null;
  return (code: text(decoded['code']), message: text(decoded['errorMessage']));
}

/// Attempts to parse a raw USP error string into a structured [UspError].
///
/// Returns `null` if the string does not match the expected USP error format.
UspError? parseUspError(Object error) {
  final raw = error.toString();
  // Everything but the body's two fields is read from the client's own text:
  // the proxy's message must reach neither `message` (a ServiceError's
  // `detail`, which Auto-IPoE matches tokens in) nor the code and status
  // patterns (PR #2080 review). `rawError` keeps the whole string for logs.
  final clientText = withoutHttpErrorBody(raw);
  final opMatch = _opPrefix.firstMatch(clientText);
  if (opMatch == null) return null;

  final operation = opMatch.group(1)!;
  final rest = opMatch.group(2)!;

  final (category, message) = _parseCategoryAndMessage(rest);

  // **The last match, not the first.** The suffix this pattern is written for is
  // appended *after* the router's verbatim message — `UspClient._operateRefusal`
  // builds `… refused: $why (code: N)` — so a vendor message that happens to
  // contain its own `(code: M)` would otherwise win, and `firstMatch` would hand
  // the user-facing category to a substring of prose. Measured: with a message
  // containing `(code: 9001)` and a real suffix of `(code: 7022)`, `firstMatch`
  // returns 9001.
  //
  // Refusals are why this matters now. Before #1533 an operation error carried a
  // message *or* a code; a refusal routinely carries both.
  final matches = _faultCode.allMatches(clientText);
  final faultCodeMatch = matches.isEmpty ? null : matches.last;
  final httpStatusMatch = _httpStatus.firstMatch(clientText);
  final httpErrorBody = _httpErrorBodyIn(raw);

  return UspError(
    operation: operation,
    category: category,
    message: message,
    rawError: raw,
    faultCode:
        faultCodeMatch != null ? int.parse(faultCodeMatch.group(1)!) : null,
    httpStatus:
        httpStatusMatch != null ? int.parse(httpStatusMatch.group(1)!) : null,
    httpErrorCode: httpErrorBody.code,
    httpErrorMessage: httpErrorBody.message,
  );
}

(UspErrorCategory, String) _parseCategoryAndMessage(String rest) {
  if (rest.startsWith('Transport error: ')) {
    return (UspErrorCategory.transport, rest.substring(17));
  }
  if (rest.startsWith('Protocol error: ')) {
    return (UspErrorCategory.protocol, rest.substring(16));
  }
  if (rest.startsWith('Authentication error: ')) {
    return (UspErrorCategory.auth, rest.substring(22));
  }
  if (rest.startsWith('Operation error: ')) {
    return (UspErrorCategory.operation, rest.substring(17));
  }
  if (rest.startsWith('Validation error: ')) {
    return (UspErrorCategory.validation, rest.substring(18));
  }
  // Fallback — treat entire rest as message under protocol (most common
  // for error strings that don't perfectly match a known prefix).
  return (UspErrorCategory.protocol, rest);
}

/// Restores the underlying category inside a client's code-9999 envelope.
///
/// The envelope prefixes every failure with `Transport error: `, including
/// protocol refusals and authentication failures. Remove that one wrapper only
/// when its detail starts with a known category; never infer a category from
/// words inside the detail. Older untyped messages keep their transport fallback.
String unwrapUspClientError(String message) {
  const transportPrefix = 'Transport error: ';
  final detail = message.startsWith(transportPrefix)
      ? message.substring(transportPrefix.length)
      : message;
  const categoryPrefixes = [
    transportPrefix,
    'Protocol error: ',
    'Authentication error: ',
    'Operation error: ',
    'Validation error: ',
  ];
  if (categoryPrefixes.any(detail.startsWith)) return detail;
  return message.startsWith(transportPrefix)
      ? message
      : '$transportPrefix$message';
}

/// Whether an envelope's `errorCode` is the WASM client's own rather than the
/// router's (usp-client 0.15.0): 9999 a transport or session failure, 9998 an
/// answer it could not decode, 9997 input it refused before sending. Every
/// other code in an envelope is the router's.
bool isUspClientFaultCode(int code) => code >= 9997 && code <= 9999;

// =============================================================================
// ServiceError mapping
// =============================================================================

/// Converts any caught error from a USP codegen call into a [ServiceError].
///
/// ## Error Contract (the match points this function depends on)
///
/// Errors reach this function from FOUR sources. Each match point below is a
/// brittle coupling — if the source string/code changes, the mapping silently
/// breaks. This table lists ONLY the values actually compared against (not the
/// full set of strings the sources can emit). Keep it in sync with the sources.
///
/// ### Source 1 — Rust WASM client string `Display` (`usp-client/src/error.rs`)
///
/// | Dart match string         | Rust variant (error.rs)              | → ServiceError              |
/// |---------------------------|--------------------------------------|-----------------------------|
/// | `'Invalid credentials'`   | `AuthError::InvalidCredentials`      | InvalidCredentialsError     |
/// | `'Session expired'`       | `AuthError::SessionExpired`          | SessionTokenExpiredError    |
/// | `'Invalid token'`         | `AuthError::InvalidToken`            | InvalidSessionTokenError    |
/// | `'Permission denied'`     | `AuthError::PermissionDenied`        | UnauthorizedError           |
/// | `'Authentication required'`| `AuthError::AuthenticationRequired` | NotAuthenticatedError       |
/// | `'Request timeout'`       | `TransportError::Timeout`            | NetworkError                |
/// | `'Connection refused'`    | `TransportError::ConnectionRefused`  | ConnectivityError           |
/// | HTTP status `401`         | `HTTP error: HTTP 401` (regex)       | NotAuthenticatedError       |
/// | HTTP `400` + body code `SESSION_EXPIRED` | `[http body: …]` (Guardian, #2049) | SessionTokenExpiredError |
/// | HTTP `400` + body message `…Device offline` | `[http body: …]` (Guardian, #2049) | ConnectivityError |
///
/// ### Source 2 — fault codes in `(code: XXXX)`, passed through from firmware
///
/// **These rows are the *protocol* path.** A fault code alone does not decide the
/// mapping — the category prefix picks the mapper first, and the same code reaching
/// `_mapOperationError` (i.e. a refusal, `Operation error: …`) maps to
/// `UspCompleteFailureError` instead. A round-2 reviewer read `9001 → UnauthorizedError`
/// off this table and concluded that generalising the refusal arm had broken
/// `on UnauthorizedError` at two firmware call sites; it had not, because a 9001
/// *refusal* never took that row. Stated here so the next reader does not repeat the
/// inference.
/// (7xxx = TR-369 standard; 9xxx = bbfdm vendor). Rust only relays these.
///
/// | code | meaning                          | → ServiceError          |
/// |------|----------------------------------|-------------------------|
/// | 7004 | parameter not writable           | InvalidInputError       |
/// | 7005 | invalid parameter name¹          | InvalidInputError       |
/// | 7006 | invalid parameter value          | InvalidInputError       |
/// | 7016 | object does not exist³           | ResourceNotFoundError   |
/// | 7022 | command refused by the agent²    | UspCompleteFailureError |
/// | 7026 | parameter (path) not found       | ResourceNotFoundError   |
/// | 7027 | object not found                 | ResourceNotFoundError   |
/// | 9001 | bbfdm: request denied            | UnauthorizedError       |
/// | 9005 | bbfdm: invalid/unimplemented param | ResourceNotFoundError |
/// | 9007 | bbfdm: (resource not found)      | ResourceNotFoundError   |
/// | 9008 | bbfdm: non-writable parameter    | InvalidInputError       |
///
/// ² 7022 reaches this mapping only because `UspClient.extractOperateResult`
/// throws a refused synchronous Operate instead of returning an empty map
/// (#1533). It is mapped away from the `UnexpectedError` fallthrough on purpose:
/// that reads as "something went wrong", indistinguishable from a network blip,
/// and a refusal is the router answering. The 7022 seen on FL-WRT 2.0 has its own
/// cause — `rpcd` missing from the image, so `bbf.diag` never reaches ubus — but
/// this mapping is about reporting a refusal correctly whatever its reason.
///
/// ³ 7016 is obuspa refusing an Operate on an instance that no longer exists,
/// before the command runs, so the request is refused as a whole (a USP
/// `Error`). Up to usp-client 0.14.0 that arrived inside the client's 9999
/// envelope and was unwrapped to this protocol arm; since 0.15.0 it carries
/// its own code, and `UspClient` writes it in the same protocol shape (#1787),
/// so it still lands here rather than on `_mapOperationError`. Measured on FW
/// 2.0.3.26102008 with `Device.WiFi.DataElements.Network.Device.9.X_LINKSYS_Reboot()`
/// on a one-node mesh (#876): the shape of a node command sent to a node that
/// has just left DataElements.
///
/// ¹ 7005 has a second, broker-level meaning on OBUSPA: an atomic SET
/// (`allow_partial=false`) that spans more than one USP micro-service is
/// rejected with 7005 "Allow partial=false not supported across more than one
/// USP Service". This is NOT an invalid parameter name — it is a cross-service
/// atomicity limit. The fix is on the caller (pass `allowPartial: true` for
/// multi-service SETs), not this mapping; InvalidInputError remains a reasonable
/// surface if it ever reaches here. See `_saveIpv6Settings` in
/// usp_internet_settings_service.dart.
///
/// ### Source 3 — Dart codegen (`lib/generated/*.g.dart`), NOT from Rust
///
/// | Dart match  | emitted by                                          | → ServiceError        |
/// |-------------|-----------------------------------------------------|-----------------------|
/// | code `9998` | codegen "Required fields missing from response"     | InvalidInputError     |
/// |             | (category=validation → handled by the validation arm)|                      |
/// | code `9996` | codegen `_resolveInstance` "Could not resolve …":   | ResourceNotFoundError |
/// |             | no row has the Alias it resolves by, so this        |                       |
/// |             | firmware has no such instance (usp-codegen 0.18).   |                       |
/// |             | Parsed with no category word, so the protocol arm.  |                       |
/// |             | The number is set by `dart_emit_resolve_failure()`  |                       |
/// |             | in usp_framework `usp-codegen/src/dart_generator.c`;|                       |
/// |             | a codegen that renumbers it breaks this arm.        |                       |
///
/// ### Source 4 — synthesised in Dart by `UspClient._operateRefusal` (#1533)
///
/// | Dart match       | emitted by                                        | → ServiceError          |
/// |------------------|---------------------------------------------------|-------------------------|
/// | code `7022`      | a refused synchronous Operate, thrown rather than | UspCompleteFailureError |
/// |                  | returned as `{}` — `Operation error:` category    |                         |
///
/// This is the only source that is **not** produced outside Dart, and it is the
/// reason `_mapOperationError` is no longer dead in production (see below).
///
/// ### Source 5 — a refusal reason the router names (linksys/FWDEV#204, #1775)
///
/// | Dart match                                  | → ServiceError           |
/// |---------------------------------------------|--------------------------|
/// | router message starts with a                | UspCompleteFailureError, |
/// | [RefusalReason] name (`ErrorRulesOverlap`   | one entry carrying the   |
/// | …), bare or after `Received error response: `| reason                  |
///
/// Checked before the category arms (`_mapNamedRefusal`). A write's refusal
/// usually arrives in its envelope instead, where `UspResultParser` reads the
/// same names; this arm is for one that is thrown.
///
/// ### Source 6 — the WASM client's own codes, written in by `UspClient` (#1787)
///
/// | Dart match | emitted by                                        | → ServiceError          |
/// |------------|---------------------------------------------------|-------------------------|
/// | code `9997`| input the client refused (`Validation error: …`); | InvalidInputError       |
/// |            | the validation arm takes it before this table     |                         |
/// | code `9998`| an answer the client could not decode             | UnexpectedError, with   |
/// |            | (`Protocol error: …`)                             | no `detail`             |
///
/// usp-client 0.15.0 emits both; every failure of a call as a whole used to
/// be 9999. `UspClient` appends them to the client's message when a Get or an
/// Operate fails as a whole. It does not append 9999: the transport and auth
/// arms read the message, and a 401 has to keep reading `HTTP 401`.
///
/// ### Dead match points (kept for completeness / contract tests only)
/// `_mapOperationError`'s *string* match points — `'Path not found'`,
/// `'read-only'`, `'Invalid value'` — map `OperationError::*`, which is
/// constructed ONLY in the Rust `ffi` module (native,
/// `#[cfg(not(target_arch = "wasm32"))]`). Those never fire in the production WASM
/// build. **Its coded-refusal arm does**, from source 4 — any fault code except the
/// client's own 9997–9999 — so the function itself is live even though its string
/// arms are not. See [_mapOperationError].
///
/// ### Already a [ServiceError]
///
/// Returned unchanged. `lib/core/usp/` raises a few itself — the mutation lock's,
/// the operation awaiter's and the request throttler's timeouts are
/// [TimeoutError] (#1831) — and a service that maps everything it catches must
/// not turn one into an [UnexpectedError]: every USP GET goes through the
/// throttler, and most read services hand whatever they catch to this function.
///
/// **Warning**: anything not matched above falls through to NetworkError
/// (transport) or UnexpectedError (auth/protocol/unparseable). If source
/// strings/codes change, update this table AND the contract tests together.
ServiceError mapUspErrorToServiceError(Object error) {
  if (error is ServiceError) return error;
  final parsed = parseUspError(error);
  if (parsed == null) {
    final result = UnexpectedError(originalError: error);
    logger.w('[USP][ServiceError]: "$error" → ${result.runtimeType}');
    return result;
  }

  final result = _mapNamedRefusal(parsed) ??
      switch (parsed.category) {
        UspErrorCategory.auth => _mapAuthError(parsed),
        UspErrorCategory.transport => _mapTransportError(parsed),
        UspErrorCategory.protocol => _mapProtocolError(parsed),
        UspErrorCategory.operation => _mapOperationError(parsed),
        UspErrorCategory.validation =>
          InvalidInputError(code: parsed.faultCode, detail: parsed.message),
      };
  logger.w('[USP][ServiceError]: "$error" → ${result.runtimeType}');
  return result;
}

/// A thrown error whose router message names why it refused
/// ([RefusalReason], linksys/FWDEV#204), whatever category the client put
/// it under: the name can only come from the router, so it is read before the
/// category picks a mapper.
///
/// It becomes the shape a refused write's envelope becomes in
/// `UspResultParser`: a complete failure with one entry carrying the reason,
/// which `service_error_localizations.dart` maps to that reason's message.
/// Without this, a 7012 refusal fell through `_mapProtocolError` to
/// `UnexpectedError(detail: …)`, whose detail is shown verbatim.
///
/// Null when the message names no reason; the category mappers decide.
ServiceError? _mapNamedRefusal(UspError e) {
  final reason = refusalReasonOf(e.message);
  if (reason == RefusalReason.unknown) return null;
  // The name, as the short message: the whole text is in summary and detail.
  return _refusal(e,
      code: e.faultCode,
      errorMessage: refusalErrorName(reason)!,
      reason: reason);
}

/// A thrown refusal as the one-entry complete failure a refused write's
/// envelope also becomes, so the localizer reads both one way.
///
/// `requestedPath` is empty on purpose: the thrown string carries the path in
/// its text, and recovering it would couple this mapper to a format built
/// elsewhere (see `_mapOperationError`).
UspCompleteFailureError _refusal(
  UspError e, {
  required int? code,
  required String errorMessage,
  RefusalReason reason = RefusalReason.unknown,
}) =>
    UspCompleteFailureError(
      summary: e.message,
      failures: [
        UspErrorDetail(
          requestedPath: '',
          errorCode: code ?? 0,
          errorMessage: errorMessage,
          refusalReason: reason,
        ),
      ],
      code: code,
      detail: e.message,
    );

ServiceError _mapAuthError(UspError e) {
  final msg = e.message;
  final code = e.faultCode;
  if (msg.contains('Invalid credentials')) {
    return InvalidCredentialsError(code: code, detail: msg);
  }
  if (msg.contains('Session expired')) {
    return SessionTokenExpiredError(code: code, detail: msg);
  }
  if (msg.contains('Invalid token')) {
    return InvalidSessionTokenError(code: code, detail: msg);
  }
  if (msg.contains('Permission denied')) {
    return UnauthorizedError(code: code, detail: msg);
  }
  if (msg.contains('Authentication required')) {
    return NotAuthenticatedError(code: code, detail: msg);
  }
  return UnexpectedError(originalError: e.rawError, detail: msg);
}

/// Which of [names] a refused write carries, and on which entry.
///
/// Some firmware checks name the rule a write broke at the start of the
/// refused leaf's `errorMessage` (1.0's error names, e.g.
/// `ErrorInvalidIPAddress: 127.20.0.0 is a reserved address.`), under a code
/// that says only that the value was refused. A refused Set gives every leaf
/// it carried the same code and a "group set failed at …" message, so the
/// name is looked for in every entry rather than in the first. Measured on
/// FLWRT 2.0.3.26101641, 2026-10-21 (static routes, linksys/FWDEV#213).
///
/// Null when no entry's message starts with one of [names].
({String name, UspErrorDetail detail})? refusalNameIn(
  List<UspErrorDetail> failures,
  List<String> names,
) {
  for (final f in failures) {
    for (final name in names) {
      if (f.errorMessage.startsWith(name)) return (name: name, detail: f);
    }
  }
  return null;
}

/// Whether a per-path SET error means the request **never got an answer** —
/// the browser's `fetch` itself failed — as opposed to the router answering
/// with a refusal.
///
/// Read from the message, which says it either way. Up to usp-client 0.14.0
/// the `errorCode` could not: the client reported both as `9999`, a refusal
/// with the router's fault inside the message
/// (`… Received error response: … (code: 7005)`), a lost answer with
/// `Failed to fetch`. Both measured on FLWRT 2.0.2, 2026-10-05 — mistaking the
/// first for the second is how a refused PnP WiFi save once reported itself as
/// applied. Since 0.15.0 a refusal carries the router's own code and message
/// instead (#1787), which contain neither `Failed to fetch` nor a fault-code
/// suffix, so it still reads as answered.
///
/// Fails closed: a message matching neither shape is not treated as unanswered,
/// so an unrecognized error is reported rather than assumed to have landed.
bool isUnansweredTransportFailure(String errorMessage) {
  final clientText = withoutHttpErrorBody(errorMessage);
  if (_faultCode.hasMatch(clientText)) return false;
  if (clientText.contains('Received error response')) return false;
  return clientText.contains('Failed to fetch');
}

/// [isUnansweredTransportFailure], widened for a WiFi write over Remote
/// Assistance.
///
/// Adds one shape only Remote Assistance produces: an `HTTP 5xx` carrying
/// **no** router fault code. Guardian answers 500 when it cannot reach a router
/// whose radios are reloading (CLOUD_GUARDIANS#215: the main-password SET came
/// back `HTTP error: HTTP 500` after 25.9 s, and GETs read empty for ~20 s more
/// until the router rejoined the cloud). A fault the router itself reported is
/// excluded: up to usp-client 0.14.0 its message carried `(code: N)`, and since
/// 0.15.0 its message is the router's own, with its code in `errorCode` and no
/// HTTP status in the text (#1787). A 4xx is never unanswered — a 401 must end
/// the session (#1627).
///
/// A separate predicate rather than a wider [isUnansweredTransportFailure],
/// because PnP uses that one and was bench-verified on it. Safe in local mode
/// too: a WiFi caller reads the router back before it believes an unanswered
/// write, and that read-back fails closed.
bool isUnansweredWifiWrite(String errorMessage) {
  if (isUnansweredTransportFailure(errorMessage)) return true;
  final clientText = withoutHttpErrorBody(errorMessage);
  if (_faultCode.hasMatch(clientText)) return false;
  final status = _httpStatus.firstMatch(clientText);
  return status != null && status.group(1)!.startsWith('5');
}

ServiceError _mapTransportError(UspError e) {
  final status = e.httpStatus;
  if (status != null) {
    // Read before the status: Guardian answers both with a 400 (#2049).
    if (e.isSessionExpired) {
      return SessionTokenExpiredError(code: status, detail: e.message);
    }
    if (e.isDeviceOffline) {
      return ConnectivityError(code: status, detail: e.message);
    }
    return switch (status) {
      401 => NotAuthenticatedError(code: status, detail: e.message),
      _ => NetworkError(code: status, detail: e.message),
    };
  }
  final msg = e.message;
  if (msg.contains('Request timeout')) {
    return NetworkError(detail: msg);
  }
  if (msg.contains('Connection refused')) {
    return ConnectivityError(detail: msg);
  }
  return NetworkError(detail: msg);
}

ServiceError _mapProtocolError(UspError e) {
  // Protocol errors with fault codes from the router
  final code = e.faultCode;
  if (code != null) {
    return switch (code) {
      7004 => InvalidInputError(code: code, detail: e.message), // not writable
      7005 =>
        InvalidInputError(code: code, detail: e.message), // bad param name
      7006 => InvalidInputError(code: code, detail: e.message), // bad value
      // Object does not exist: obuspa's answer to an Operate on a row that has
      // gone, e.g. a mesh node that left DataElements (#876).
      7016 => ResourceNotFoundError(code: code, detail: e.message),
      7026 => ResourceNotFoundError(code: code, detail: e.message), // path 404
      7027 =>
        ResourceNotFoundError(code: code, detail: e.message), // object 404
      9001 => UnauthorizedError(code: code, detail: e.message), // bbfdm denied
      9005 =>
        ResourceNotFoundError(code: code, detail: e.message), // unimplemented
      9007 => ResourceNotFoundError(code: code, detail: e.message),
      9008 => InvalidInputError(code: code, detail: e.message), // non-writable
      // Codegen: no instance has the Alias `resolveBy` names (emitted by
      // usp-codegen's dart_emit_resolve_failure(); see the table above).
      9996 => ResourceNotFoundError(code: code, detail: e.message),
      // The WASM client's own codes (source 6). 9997 is input it refused. This
      // arm is not reached from `UspClient`: its 9997 strings start with
      // `Validation error:`, and the validation arm takes them before the
      // category reaches here. It is kept so this table mirrors
      // `_localizeFaultCode`, which must map the same codes the same way.
      // 9998 is an answer it could not decode: no `detail`, so the user reads
      // the localized generic message rather than the decoder's English;
      // `originalError` keeps the text.
      9997 => InvalidInputError(code: code, detail: e.message),
      9998 => UnexpectedError(originalError: e.rawError, code: code),
      // The router's code is kept, as on every other arm. A caller that knows
      // what a code means for its own command reads it there: a whole-network
      // reboot refused as a whole with 7002 is one already running (#1777).
      _ => UnexpectedError(
          originalError: e.rawError, code: code, detail: e.message),
    };
  }
  return UnexpectedError(originalError: e.rawError, detail: e.message);
}

/// Maps `Operation error:` category strings (e.g. "Path not found: ...",
/// "Parameter is read-only: ...", "Invalid value '...' for '...': ...").
///
/// Two things to know about this mapper:
///
/// 1. **Its string arms are effectively dead in production; the function is not.**
///    Since #1533 a refused synchronous Operate arrives here with `faultCode`
///    7022, thrown by `UspClient._operateRefusal` — so the 7022 arm below is the
///    live path and everything in this paragraph applies only to the string
///    matches. `UspError::OperationError` variants
///    are constructed ONLY in the Rust `ffi` module, gated behind
///    `#[cfg(not(target_arch = "wasm32"))]` — native FFI only, stripped from the
///    WASM binary the app actually runs. (The one WASM-side `OperationError`,
///    `OperateFailed` from subscribe/unsubscribe, surfaces as a thrown string
///    via Promise reject and never reaches codegen's catch, so it skips here.)
///    Kept only for completeness + the existing contract tests; don't rely on
///    it firing in prod.
///
/// 2. **No `code` is passed on the string arms — by design.** Unlike protocol
///    errors, the Rust `OperationError` Display strings carry NO `(code: XXXX)`
///    suffix (they are path/reason text only), so `parseUspError`'s regex extracts
///    no faultCode from them and forwarding `code:` would just forward null.
///    **The 7022 arm is the exception and passes one**, because source 4 writes the
///    suffix deliberately for exactly that purpose.
ServiceError _mapOperationError(UspError e) {
  final msg = e.message;
  // **Any refusal that carries a fault code, not 7022 alone.** The agent refused
  // the command (USP "Command Failure"); it arrives here because
  // `UspClient.extractOperateResult` throws a refused Operate in this shape
  // (#1533), and before that it read as a success and a router-refused firmware
  // chunk completed normally.
  //
  // This arm was `e.faultCode == 7022` and that was a **user-visible defect this
  // very change introduced**. Before #1533, `_mapOperationError` was dead in the
  // WASM build — nothing constructed an `Operation error:` string — so its
  // `UnexpectedError` fallthrough could not be reached. Making refusals throw made
  // the whole function live, fallthrough included: any code other than 7022 failed
  // this `if`, failed the three native-only string arms below, and landed on
  // `UnexpectedError(detail: msg)`. `service_error_localizations.dart` surfaces
  // `UnexpectedError`'s `detail` **verbatim**, so a code-9005 refusal put
  // `Operation error: Device.X() refused: … (code: 9005)` — raw English, built for
  // a log — on screen in all 26 locales. The fallthrough pre-existed; its
  // reachability did not, which is why "pre-existing" is the wrong reading.
  //
  // Generalising costs nothing and gains accuracy, because `_localizeFaultCode`
  // already knows more codes than this arm did: 9005 is `errorResourceNotFound`,
  // 7004 is `errorInvalidInput`, 7022 is `errorCommandRefused`, and its `_` arm is
  // `errorUnexpected` — **localized**, unlike the raw string it replaces. So every
  // refusal now reaches the user in their own language, and several reach them more
  // precisely than 7022 alone allowed.
  //
  // **`failures` must carry one entry, and that is not bookkeeping.**
  // `_localizeBatch` in `service_error_localizations.dart` returns
  // `l.errorUnexpected` for an *empty* list, so a refusal reported with no entries
  // reaches the screen as the very generic message this mapping exists to avoid.
  // The entry is what routes it to `_localizeFaultCode`.
  //
  // `requestedPath` is empty on purpose: the thrown string carries the path in its
  // summary, and recovering it here would couple this mapper to a format built in
  // `UspClient._operateRefusal` by a regex neither side declares. The path is in
  // `summary` for a human and in the log for a developer; `failedPaths` is not a
  // consumer this code has.
  //
  // The three string arms below stay *after* this one and are still reachable for
  // what they describe: they match native `OperationError::*` strings, which carry
  // no `(code: N)` suffix at all, so `faultCode` is null for them and this `if`
  // declines.
  // The client's own codes, 9997–9999, are excluded on purpose. `9999` is its
  // **transport** sentinel — `_localizeFaultCode`'s own table says "never reached
  // the router" and maps it to `l.errorNetwork`. Routing a *refusal* there would
  // report the router answering as the network failing, which is the exact
  // confusion #1533 exists to remove. 9998 (an answer that does not decode) and
  // 9997 (input the client refused) are the client's too since usp-client 0.15.0
  // (#1787): neither is the router refusing anything. They should not arrive here
  // at all — `UspClient` reads them as a failure of the whole call, not as a
  // command the router refused — which is why this is a guard rather than a branch.
  final refusalCode = e.faultCode;
  if (refusalCode != null && !isUspClientFaultCode(refusalCode)) {
    return _refusal(
      e,
      code: refusalCode,
      // Short and true for every code. Two wrong answers were tried here first:
      // `'Command Failure'` is TR-369's name for **7022 alone** and was being
      // stamped onto 9005 and 7004 refusals; the formatted summary that replaced
      // it is the whole log line, in a field five other construction sites use
      // for the agent's short message — the USP test console (deleted in #1836)
      // rendered it right after `Code ${errorCode}`, so the code appeared twice on one line.
      //
      // The router's own fragment is not recoverable here without re-parsing a
      // format built in `UspClient._operateRefusal`, which this mapper
      // deliberately does not couple itself to. `summary` and `detail` already
      // carry the full text for anyone who wants it.
      errorMessage: 'Command refused',
    );
  }
  if (msg.contains('Path not found')) return const ResourceNotFoundError();
  if (msg.contains('read-only')) {
    return InvalidInputError(detail: msg);
  }
  if (msg.contains('Invalid value')) {
    return InvalidInputError(detail: msg);
  }
  // **No `detail:`, and that omission is the fix — not an oversight.**
  //
  // `service_error_localizations.dart` renders `UnexpectedError`'s `detail`
  // **verbatim** (`UnexpectedError(:final detail) => detail ?? l.errorUnexpected`),
  // which is right for a type with no semantics of its own. But what lands here is a
  // string built for a log — `Operation error: Device.X() refused: …` — so passing it
  // through put raw English on screen in all 26 locales.
  //
  // Round 2's two reviewers disagreed about whether this was reachable. It is: a
  // refusal carrying **no** `errorCode` declines the coded arm above, fails the three
  // native-only string arms, and arrives here. `UspClient._operateRefusal` builds
  // exactly that shape when the agent's error detail is absent, and
  // `usp_client_operate_result_test.dart` already establishes it as a real one.
  //
  // Dropping `detail` costs no diagnostics: `originalError` still carries the raw
  // string, and `mapUspErrorToServiceError` logs it in full on the way out. The user
  // gets `l.errorUnexpected` instead — generic, but **localized**.
  //
  // Generic is the honest answer rather than a shortcoming: a refusal with no code and
  // no message is a router that declined without saying why, and there is nothing more
  // specific to tell. Saying it in the user's own language is what was missing. A
  // refusal-specific localized line for this case would need a new `ServiceError`
  // subtype or a codeless path through `_localizeFaultCode` — wider than #1533, and
  // whoever wants that copy should own it.
  return UnexpectedError(originalError: e.rawError);
}
