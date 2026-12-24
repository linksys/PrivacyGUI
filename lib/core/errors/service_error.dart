import 'package:privacy_gui/core/errors/refusal_reason.dart';
import 'package:privacy_gui/core/usp/models/usp_operation_result.dart'
    show UspErrorDetail;

/// Unified service error hierarchy for all data sources.
///
/// This sealed class serves as the contract between Service layer and Provider layer.
/// All data source errors (JNAP, Cloud, future systems) MUST be mapped to these types.
///
/// Provider layer catches these errors without knowing the underlying data source.
///
/// Example:
/// ```dart
/// // In Service layer - map USP/JNAP errors to ServiceError
/// try {
///   await uspService.setParameters(...);
/// } catch (e) {
///   throw switch (e) {
///     UspError(:final code) when code == 7010 => const InvalidInputError(),
///     _ => UnexpectedError(originalError: e),
///   };
/// }
///
/// // In Provider layer - catch ServiceError only
/// try {
///   await service.updateSettings(settings);
/// } on InvalidInputError {
///   state = state.copyWith(hasInputError: true);
/// }
/// ```
sealed class ServiceError implements Exception {
  /// Diagnostic raw fault code (firmware 7xxx/9xxx, WASM client 9997–9999,
  /// codegen 9998/9996…). For logging/debugging only — `null` when there is no
  /// code.
  ///
  /// 9998 has two sources: the WASM client (an answer it could not decode,
  /// usp-client 0.15.0) and codegen (a required leaf missing from a read). The
  /// error's category tells them apart, not the code: the client's is mapped
  /// as `Protocol error:`, codegen's as `Validation error:` (see
  /// `mapUspErrorToServiceError`).
  final int? code;

  /// Raw technical message (firmware text / WASM string / error identifier).
  ///
  /// Primarily for logging/debugging. For most subtypes the UI derives a
  /// localized message from the subtype itself and ignores [detail]. The
  /// exception is fallback types like [UnexpectedError] that carry no
  /// type-specific semantics — there the UI may surface [detail] directly.
  final String? detail;

  const ServiceError({this.code, this.detail});

  /// Human-readable label derived from the class name.
  ///
  /// `NetworkError` → `Network error`, `InvalidCredentialsError` → `Invalid credentials`.
  /// Subtypes with a `message` field override this to append details.
  @override
  String toString() {
    final name = runtimeType.toString();
    final base =
        name.endsWith('Error') ? name.substring(0, name.length - 5) : name;
    // Split into words: before uppercase after lowercase/digit, and before
    // an uppercase letter followed by lowercase after an uppercase run.
    final spaced = base
        .replaceAllMapped(RegExp(r'(?<=[a-z\d])(?=[A-Z])'), (_) => ' ')
        .replaceAllMapped(RegExp(r'(?<=[A-Z])(?=[A-Z][a-z])'), (_) => ' ');
    if (spaced.isEmpty) return 'Unknown error';
    // Lowercase each word unless it's all-uppercase (acronym like VPN, DNS, IP).
    final words = spaced.split(' ');
    final result = words.asMap().entries.map((e) {
      final word = e.value;
      if (word == word.toUpperCase() && word.length > 1) return word;
      if (e.key == 0) return word;
      return word.toLowerCase();
    }).join(' ');
    return result;
  }
}

// ============================================================================
// Authentication & Session Errors
// ============================================================================

/// User not authenticated
final class NotAuthenticatedError extends ServiceError {
  const NotAuthenticatedError({super.code, super.detail});
}

/// Session token is invalid or expired
final class InvalidSessionTokenError extends ServiceError {
  const InvalidSessionTokenError({super.code, super.detail});
}

/// Session token has expired and cannot be refreshed
final class SessionTokenExpiredError extends ServiceError {
  const SessionTokenExpiredError({super.code, super.detail});
}

/// Invalid credentials (username/password combination)
final class InvalidCredentialsError extends ServiceError {
  const InvalidCredentialsError({super.code, super.detail});
}

/// Unauthorized access attempt
final class UnauthorizedError extends ServiceError {
  const UnauthorizedError({super.code, super.detail});
}

// ============================================================================
// Resource Errors
// ============================================================================

/// Requested resource not found
final class ResourceNotFoundError extends ServiceError {
  const ResourceNotFoundError({super.code, super.detail});
}

// ============================================================================
// General Errors
// ============================================================================

/// USP service not initialized or not registered.
///
/// Thrown when `uspServiceProvider` returns null — the app was not properly
/// initialized (e.g. non-Web platform or WASM not loaded). This is a setup
/// error, not a network connectivity issue.
final class ServiceNotInitializedError extends ServiceError {
  const ServiceNotInitializedError({super.code, super.detail});

  @override
  String toString() =>
      detail != null ? 'Service not initialized: $detail' : super.toString();
}

/// Invalid input data
final class InvalidInputError extends ServiceError {
  final String? field;
  const InvalidInputError({this.field, super.code, super.detail});

  @override
  String toString() {
    final parts = [
      if (field != null) field,
      if (detail != null) detail,
    ].join(': ');
    return parts.isNotEmpty ? 'Invalid input: $parts' : super.toString();
  }
}

/// Unexpected error (fallback for unmapped errors).
///
/// This is the one type whose semantics the UI cannot derive from the type
/// alone, so [detail] is meant to be surfaced to the user / used by callers
/// (e.g. the local-login flow reads [detail] as an error-code identifier).
final class UnexpectedError extends ServiceError {
  final Object? originalError;
  const UnexpectedError({this.originalError, super.code, super.detail});

  @override
  String toString() =>
      detail != null ? 'Unexpected error: $detail' : super.toString();
}

/// Network communication error
final class NetworkError extends ServiceError {
  const NetworkError({super.code, super.detail});

  @override
  String toString() =>
      detail != null ? 'Network error: $detail' : super.toString();
}

/// Operation timed out before completing.
///
/// A generic timeout (any operation may time out) — not bound to a specific
/// feature. Raised where the timeout is, so a provider never sees Dart's
/// [TimeoutException] (#1831): the mutation lock, the operation awaiter and the
/// request throttler in `lib/core/usp/`, or a provider's own `onTimeout`.
/// `mapUspErrorToServiceError` passes it through unchanged.
final class TimeoutError extends ServiceError {
  const TimeoutError({super.code, super.detail});

  @override
  String toString() => detail != null ? 'Timeout: $detail' : super.toString();
}

/// Storage operation error
final class StorageError extends ServiceError {
  final Object? originalError;
  const StorageError({this.originalError, super.code, super.detail});
}

// ============================================================================
// Write refusals (#2169)
// ============================================================================

/// One part of a write the router refused: [reason] when the router said
/// why, else [RefusalReason.unknown], and its fault [code].
///
/// [code] is diagnostic, as [ServiceError.code] is, with one use beyond the
/// log: a refusal whose [reason] is unknown is localized by it
/// (`localizeServiceError`).
final class WriteRefusal {
  const WriteRefusal({required this.code, this.reason = RefusalReason.unknown});

  final int code;
  final RefusalReason reason;
}

/// The router refused a write, and wrote none of it.
///
/// A page keeps the user's edit for a retry. [refusals] says what was
/// refused, for the message; [summary] is the service's own account, for the
/// log.
final class WriteRefusedError extends ServiceError {
  const WriteRefusedError({
    required this.summary,
    required this.refusals,
    super.code,
    super.detail,
  });

  final String summary;
  final List<WriteRefusal> refusals;

  @override
  String toString() => summary;
}

/// The router refused part of a write and wrote the rest: it now holds some
/// of what was sent.
///
/// A page reads the router back before the next save
/// (`saveReadingBackAfterPartialWrite`), so rows the write created are not
/// created again. [refusals] and [summary] as for [WriteRefusedError].
final class WritePartlyRefusedError extends ServiceError {
  const WritePartlyRefusedError({
    required this.summary,
    required this.refusals,
    super.code,
    super.detail,
  });

  final String summary;
  final List<WriteRefusal> refusals;

  @override
  String toString() => '(Partial) $summary';
}

// ============================================================================
// Mesh node command failures (#2169)
// ============================================================================

/// The router can no longer reach the node a command was for: it left the
/// topology, or its mesh link is down. ledsmngr answers a blink so (9007).
/// [detail] is the service's account, for the log.
final class NodeUnreachableError extends ServiceError {
  const NodeUnreachableError({super.code, super.detail});

  @override
  String toString() => detail ?? super.toString();
}

/// The node did not confirm a reboot or reset (7022). It may still act on
/// it: linksys-mesh-sync sends the command once more, and a command that
/// reached the node runs when its confirmation is lost (linksys/FWDEV#202).
/// [detail] is the service's account, for the log.
final class NodeActionNotConfirmedError extends ServiceError {
  const NodeActionNotConfirmedError({super.code, super.detail});

  @override
  String toString() => detail ?? super.toString();
}

/// The router would not send a node its command, so nothing was sent: the
/// controller could not call linksys-mesh-sync (7003), or the row was the
/// controller's own (7002). [detail] is the service's account, for the log.
final class NodeActionRefusedError extends ServiceError {
  const NodeActionRefusedError({super.code, super.detail});

  @override
  String toString() => detail ?? super.toString();
}

// ============================================================================
// USP Operation Errors
// ============================================================================

/// USP operation failed completely (all parameters failed)
final class UspCompleteFailureError extends ServiceError {
  final String summary;

  /// Full per-path diagnostics (path + errorCode + errorMessage), retained so
  /// the UI can later derive a localized message from each [UspErrorDetail].
  final List<UspErrorDetail> failures;

  const UspCompleteFailureError({
    required this.summary,
    required this.failures,
    super.code,
    super.detail,
  });

  /// Backward-compatible: the failed TR-181 paths.
  List<String> get failedPaths => failures.map((f) => f.requestedPath).toList();

  @override
  String toString() => summary;
}

/// USP operation partially failed (some succeeded, some failed)
final class UspPartialFailureError extends ServiceError {
  final String summary;
  final List<String> successPaths;

  /// Full per-path diagnostics for the failed entries.
  final List<UspErrorDetail> failures;

  const UspPartialFailureError({
    required this.summary,
    required this.successPaths,
    required this.failures,
    super.code,
    super.detail,
  });

  /// Backward-compatible: the failed TR-181 paths.
  List<String> get failedPaths => failures.map((f) => f.requestedPath).toList();

  @override
  String toString() => '(Partial) $summary';
}

// ============================================================================
// Device/Router Errors
// ============================================================================

/// The device is no longer in the router's device table: it left the network
/// after the page read it. Nothing was written (#1840).
final class DeviceNotOnNetworkError extends ServiceError {
  const DeviceNotOnNetworkError({super.code, super.detail});
}

/// Serial number mismatch between expected and actual router
final class SerialNumberMismatchError extends ServiceError {
  final String expected;
  final String actual;
  const SerialNumberMismatchError(
      {required this.expected, required this.actual, super.code, super.detail});
}

/// The user cancelled the operation (e.g. a local firmware upload).
///
/// Not a failure: callers stop quietly instead of reporting it, and catch it
/// before a general `on ServiceError` arm that would.
final class OperationCancelledError extends ServiceError {
  const OperationCancelledError({super.code, super.detail});
}

/// The write landed, but reading the router back afterwards failed.
///
/// Thrown by the Preservable `save()` when its confirming read fails (#1212,
/// #1279). The page keeps the values that were written, so it does not become
/// an error page; the caller reports this in place of "saved". It is not a
/// save failure, and must not read as one: a retry would write again what the
/// router already holds. [cause] is the read's own error, for the log.
final class SavedButUnconfirmedError extends ServiceError {
  final ServiceError cause;
  const SavedButUnconfirmedError(this.cause, {super.code, super.detail});

  @override
  String toString() => 'Saved, but the read-back failed: $cause';
}

/// Nothing was saved: the page was reloaded from the router first.
///
/// Thrown by the Preservable `save()` when the previous save added a row whose
/// read-back failed (#1212). The router holds that row under a path the page
/// never saw, so writing the pending edit would add it again; instead the
/// router is read, the page shows its rows, and the user's change is dropped
/// for them to make again on the right row. Not a failure of the router, and
/// not a save that landed — the message says neither.
final class SaveDiscardedForRouterRowsError extends ServiceError {
  const SaveDiscardedForRouterRowsError({super.code, super.detail});
}

/// A save failed after part of it had been applied.
///
/// Thrown by a save the router applies in steps, one Set at a time (the WAN
/// save, issue #1711), when a step fails after an earlier step landed, or when
/// the failing step itself landed in part. The router now holds some of the
/// save, so this is not a save that wrote nothing, and the message says so.
/// [cause] is the failing step's own error: it still says why, including the
/// field a firmware refusal names. A consumer that tells errors apart by type
/// unwraps [cause] first, as `localizeServiceError` and `localizeWanSaveError`
/// do.
final class SavePartlyAppliedError extends ServiceError {
  final ServiceError cause;
  const SavePartlyAppliedError(this.cause);

  /// [cause]'s, so a log keyed on the code reads the same as the bare error.
  @override
  int? get code => cause.code;

  /// [cause]'s, for the same reason as [code].
  @override
  String? get detail => cause.detail;

  @override
  String toString() => 'Partly applied: $cause';
}

/// Router connectivity error (cannot reach router)
final class ConnectivityError extends ServiceError {
  const ConnectivityError({super.code, super.detail});

  @override
  String toString() =>
      detail != null ? 'Connectivity error: $detail' : super.toString();
}
