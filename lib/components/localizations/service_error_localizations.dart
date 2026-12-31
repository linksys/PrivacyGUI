import 'package:flutter/widgets.dart';
import 'package:privacy_gui/core/errors/refusal_kind.dart';
import 'package:privacy_gui/core/errors/refusal_reason.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/localization/localization_hook.dart';

/// Central mapper: turns a [ServiceError] into a localized, user-facing message.
///
/// This is the ONLY place error types become display strings. The Service layer
/// produces typed [ServiceError]s (carrying diagnostic `code`/`detail`); the
/// Provider layer passes them through untouched; the View calls this with a
/// [BuildContext] to localize.
///
/// Design:
/// - Most subtypes map purely by TYPE → one l10n string. `detail`/`code` are
///   diagnostic only and are NOT shown (they are firmware/WASM technical text).
/// - Write refusals ([WriteRefusedError]/[WritePartlyRefusedError]) are
///   containers; we localize the reason the router named
///   ([WriteRefusal.reason]), else the FIRST refusal's code, so the user sees
///   a concrete, actionable message (not a vague "N items failed").
/// - [UnexpectedError] is the one fallback type with no type-specific meaning,
///   so its `detail` is surfaced when present.
/// - [SavePartlyAppliedError] reads as its cause, then
///   [withPartlyAppliedLine]'s second line.
///
/// The `switch` is exhaustive over the sealed hierarchy — adding a new
/// [ServiceError] subtype will produce a compile-time warning here, forcing a
/// localization decision.
String localizeServiceError(BuildContext context, Object error) {
  final l = loc(context);
  // Non-ServiceError (shouldn't normally reach here, but be defensive).
  if (error is! ServiceError) return l.errorUnexpected;
  return switch (error) {
    NotAuthenticatedError() => l.errorNotAuthenticated,
    InvalidCredentialsError() => l.errorInvalidCredentials,
    SessionTokenExpiredError() => l.errorSessionExpired,
    InvalidSessionTokenError() => l.errorInvalidSessionToken,
    UnauthorizedError() => l.errorUnauthorized,
    ResourceNotFoundError() => l.errorResourceNotFound,
    DeviceNotOnNetworkError() => l.errorDeviceNotOnNetwork,
    InvalidInputError() => l.errorInvalidInput,
    NetworkError() => l.errorNetwork,
    ConnectivityError() => l.errorConnectivity,
    TimeoutError() => l.errorTimeout,
    SavedButUnconfirmedError() => l.errorSavedButUnconfirmed,
    SaveDiscardedForRouterRowsError() => l.errorSaveDiscardedForRouterRows,
    SavePartlyAppliedError(:final cause) =>
      withPartlyAppliedLine(context, localizeServiceError(context, cause)),
    ServiceNotInitializedError() => l.errorServiceNotReady,
    // Write refusals: the reason the router named, else the first code.
    WriteRefusedError(:final refusals) ||
    WritePartlyRefusedError(:final refusals) =>
      _localizeRefusals(context, refusals),
    // The node page says these in its own words; anywhere else they read as
    // the fault codes they replace did, the refused command as refused.
    NodeUnreachableError() => l.errorResourceNotFound,
    NodeActionNotConfirmedError() ||
    NodeActionRefusedError() =>
      l.errorCommandRefused,
    // Fallback: no type-specific semantics — surface detail if present.
    UnexpectedError(:final detail) => detail ?? l.errorUnexpected,
    // Infrastructure-level: caught at session/auth layer, never reaches UI.
    StorageError() => l.errorUnexpected,
    SerialNumberMismatchError() => l.errorUnexpected,
    // The user's own cancel: callers return before localizing it.
    OperationCancelledError() => l.errorUnexpected,
  };
}

/// [reason], then the line that says part of the save was applied: the message
/// for a [SavePartlyAppliedError] whose cause reads as [reason].
///
/// The two are separate lines, not one sentence, so each reads as translated
/// in every locale: a reason may be a short label with no full stop ("Invalid
/// IP address") or a whole sentence ending in one.
String withPartlyAppliedLine(BuildContext context, String reason) =>
    '$reason\n${loc(context).errorSavePartlyApplied}';

/// Localizes a write refusal ([WriteRefusedError], [WritePartlyRefusedError]):
/// by the reason the router named, else by the kind of failure the FIRST
/// refusal's fault code stands for.
///
/// Rationale: "N settings failed" is unactionable. Showing the first concrete
/// error lets the user fix it; the next save surfaces the next failure.
///
/// A refused Set lists every leaf it carried under the same code, and only the
/// refused leaf names the reason; it need not be listed first (bench
/// 2026-10-12, FWDEV#204). So every refusal is looked at for a reason before
/// the first one's code is used. The reason is read in the USP layer, off the
/// router's text; this file never sees that text.
String _localizeRefusals(BuildContext context, List<WriteRefusal> refusals) {
  final l = loc(context);
  if (refusals.isEmpty) return l.errorUnexpected;
  for (final refusal in refusals) {
    final reason = _localizeReason(l, refusal.reason);
    if (reason != null) return reason;
  }
  return _localizeKind(l, refusals.first.kind);
}

/// The message for the reason a refusal named; null for
/// [RefusalReason.unknown], which falls back to the fault code.
String? _localizeReason(AppLocalizations l, RefusalReason reason) =>
    switch (reason) {
      RefusalReason.rulesOverlap => l.errorRefusedRulesOverlap,
      RefusalReason.tooManyRules => l.errorRefusedTooManyRules,
      RefusalReason.invalidInternalServerIpAddress =>
        l.errorRefusedInvalidInternalServerIpAddress,
      RefusalReason.descriptionTooLong => l.errorRefusedDescriptionTooLong,
      RefusalReason.invalidDestinationIpAddress =>
        l.errorRefusedInvalidDestinationIpAddress,
      RefusalReason.invalidDestinationMacAddress =>
        l.errorRefusedInvalidDestinationMacAddress,
      RefusalReason.multipleDestinations => l.errorRefusedMultipleDestinations,
      RefusalReason.invalidSourceRestriction =>
        l.errorRefusedInvalidSourceRestriction,
      RefusalReason.noPortRanges => l.errorRefusedNoPortRanges,
      RefusalReason.invalidPortRange => l.errorRefusedInvalidPortRange,
      RefusalReason.invalidPort => l.errorRefusedInvalidPort,
      RefusalReason.descriptionInUse => l.errorRefusedDescriptionInUse,
      RefusalReason.unknown => null,
    };

/// The message for the [kind] of failure a refusal's fault code stands for,
/// as the USP layer read it (`refusalKindOf`, #2190).
String _localizeKind(AppLocalizations l, RefusalKind kind) => switch (kind) {
      RefusalKind.invalidInput => l.errorInvalidInput,
      RefusalKind.resourceNotFound => l.errorResourceNotFound,
      RefusalKind.commandRefused => l.errorCommandRefused,
      RefusalKind.unauthorized => l.errorUnauthorized,
      RefusalKind.network => l.errorNetwork,
      RefusalKind.unexpected => l.errorUnexpected,
    };
