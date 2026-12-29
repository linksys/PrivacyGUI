import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/_shared/services/refused_add_service.dart';

/// Sends [write] and returns its envelope — or, when the router never answered
/// it, the failed envelope the client resolved with before #1666.
///
/// Since #1666 `UspClient` throws a write the router never answered (a lost
/// connection, a 5xx, a 401 it could not recover), so that a 401 reaches the
/// session check ([UspClient.throwIfUnanswered]). A save made of several
/// writes is read from their envelopes: a failed step is recorded and the
/// next one still goes out, and a save that landed in part says so — which is
/// what sends a page back to the router (`saveReadingBackAfterPartialWrite`).
/// Stopping at the throw would lose that: a page whose first step landed would
/// keep the edits as if nothing had been written, and its next save could add
/// the same row twice. So here the throw becomes the one `kind: request` 9999
/// entry it was built from, with the client's own text, and the caller parses
/// the step like any other — exactly what it did before #1666.
///
/// For the writes of [BatchTally] and the other multi-step saves that decide
/// "landed in part" from a failed envelope. Every other throw propagates.
///
/// **A 401 propagates too (#1666).** By the time one reaches here,
/// `UspClient` has already decided it: under Remote Assistance the session has
/// ended, and locally the reauth and its retry have failed. Recorded as one
/// failed step, the save went on writing, and every later step met the same 401
/// and the same session check again — under Remote Assistance four writes and
/// four session ends for a three-delete, one-add Port Forwarding save. So the
/// save stops at the first one.
///
/// **So do Guardian's `400 SESSION_EXPIRED` and `400 USP Device offline`
/// (#2049 item 5).** The first ends the session as a 401 does. Under the
/// second Guardian forwards nothing to the router, so the write did not land
/// and every later step would get the same answer.
Future<Map<String, dynamic>> writeOrUnanswered(
    Future<Map<String, dynamic>> Function() write) async {
  try {
    return await write();
  } catch (e) {
    final parsed = e is ServiceError ? null : parseUspError(e);
    if (parsed == null ||
        parsed.category != UspErrorCategory.transport ||
        parsed.httpStatus == 401 ||
        parsed.isSessionExpired ||
        parsed.isDeviceOffline) {
      rethrow;
    }
    return {
      'success': false,
      'result': {
        'data': const <String, dynamic>{},
        'errors': [
          {
            'kind': 'request',
            'errorCode': 9999,
            'errorMessage': 'Transport error: ${parsed.message}',
          },
        ],
      },
    };
  }
}

/// The outcome of every step in one batch save.
///
/// Any step that failed, partly or fully, fails the save: the batch used to
/// throw only when *every* step failed, so a save that left a rule behind on
/// the router still reported "saved". The user is shown the reason the router
/// named on any failure, else its error for the first one.
class BatchTally {
  /// [_tag] is the grep-friendly log prefix, e.g. `[PortForwarding]`.
  BatchTally(this._tag);

  final String _tag;
  final List<UspErrorDetail> _failures = [];
  int _steps = 0;
  int _failedSteps = 0;

  void record(String step, UspOperationResult<dynamic> result) {
    _steps++;
    final List<UspErrorDetail> failures;
    switch (result) {
      case UspSuccess():
        return;
      case UspPartialSuccess(failures: final f):
        failures = f;
      case UspFailure(errors: final e):
        _failedSteps++;
        failures = e;
    }
    _failures.addAll(failures);
    logger.w('$_tag: $step failed: '
        '${failures.map((f) => f.errorMessage).join('; ')}');
  }

  /// Records an Add step from its [raw] result, after deleting any row the
  /// router refused part of ([parseAddRemovingRefusedRows]); returns the
  /// parsed result, for a caller that needs the created path.
  Future<UspAddResult> recordAdd(
      UspClient usp, String step, Map<String, dynamic> raw) async {
    final result = await parseAddRemovingRefusedRows(usp, raw, tag: _tag);
    record(step, result);
    return result;
  }

  /// A step whose result said success but left the save unable to go on.
  void recordMissing(String step, String why) {
    _steps++;
    _failedSteps++;
    _failures.add(UspErrorDetail(
      requestedPath: '',
      errorCode: 0,
      errorMessage: why,
    ));
    logger.w('$_tag: $step failed: $why');
  }

  /// Throws when any step failed: [named]'s error when it names the refusal
  /// (a check the page shows as a field, read off the router's text here,
  /// where the text still is), else a [WriteRefusedError] when every step
  /// failed and a [WritePartlyRefusedError] when some step landed (#2169).
  void throwIfAnyFailed(
      {InvalidInputError? Function(List<UspErrorDetail> failures)? named}) {
    if (_failures.isEmpty) return;
    final refusal = named?.call(_failures);
    if (refusal != null) throw refusal;
    final summary = '$_tag batch: ${_failures.first.errorMessage}';
    if (_failedSteps == _steps) {
      throw WriteRefusedError(
        summary: summary,
        refusals: writeRefusalsOf(_failures),
      );
    }
    throw WritePartlyRefusedError(
      summary: summary,
      refusals: writeRefusalsOf(_failures),
    );
  }
}
