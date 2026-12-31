import 'package:privacy_gui/core/errors/refusal_kind.dart';

/// The [RefusalKind] a USP fault [code] stands for: the USP side of
/// [RefusalKind] (#2190; moved from the localizer).
///
/// Mirrors the fault-code arm of `_mapProtocolError` in `usp_error.dart`. The
/// fetch path (string → `mapUspErrorToServiceError`) and the write path
/// (envelope → refusal) otherwise disagree on the same firmware code (e.g. a
/// 9001 would localize differently depending on which path produced it).
///
/// Codes:
/// - 7004/7005/7006 (TR-369) + 9008 (bbfdm non-writable) → invalid input
/// - 7016/7026/7027 (TR-369 not found) + 9005/9007 (bbfdm) → resource not found
/// - 9001 (bbfdm request denied) → unauthorized
/// - 7022 (TR-369 command failure — the agent refused the command) → command
///   refused. Reached via `_mapOperationError`, not `_mapProtocolError`, which is
///   the one asymmetry in the "mirrors" rule above; see PrivacyGUI#1533.
/// - 9999 (WASM client transport failure — never reached the router) → network
/// - 9997 (input the WASM client refused before sending) → invalid input, as
///   `mapUspErrorToServiceError` reads a `Validation error:`
/// - 9998 (an answer the WASM client could not decode) → unexpected, named so
///   the mirror of `_mapProtocolError`'s 9998 arm is visible (#1787)
/// - anything else → unexpected (firmware vendor codes are an open set; the
///   raw firmware `errorMessage` is deliberately not surfaced).
RefusalKind refusalKindOf(int code) => switch (code) {
      7004 || 7005 || 7006 || 9008 || 9997 => RefusalKind.invalidInput,
      7016 || 7026 || 7027 || 9005 || 9007 => RefusalKind.resourceNotFound,
      7022 => RefusalKind.commandRefused,
      9001 => RefusalKind.unauthorized,
      9998 => RefusalKind.unexpected,
      9999 => RefusalKind.network,
      _ => RefusalKind.unexpected,
    };
