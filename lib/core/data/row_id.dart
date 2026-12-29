import 'package:flutter/foundation.dart' show immutable;

/// Which row of a router table a model stands for, in a form only a service
/// can read.
///
/// Above the service layer a [RowId] is opaque. Compare two with `==`, use one
/// as a map key or a widget key, and hand it back to the service that gave it
/// out; nothing else. A service creates one with [RowId.fromService] and reads
/// it back with [serviceValue]. `test/architecture/presentation_no_usp_concepts_test.dart`
/// refuses both outside `services/`, and refuses turning a [RowId] into a
/// string there (constitution §5.4.5).
///
/// Not an `Equatable`, on purpose: the diagnostic log (`DiagnosticNamed`)
/// renders an `Equatable` as its props, and a [RowId] has to render as the
/// value it carries, exactly as the `String` it replaced did.
@immutable
final class RowId {
  /// For services only.
  ///
  /// [serviceValue] is what the service reads back and what diagnostics print.
  /// [identity] is what equality compares; a service may normalise it, so that
  /// two spellings of one row are equal. [shortKey] is a short, stable key for
  /// the row where it has no name (a widget identifier), or null.
  const RowId.fromService(
    this.serviceValue, {
    required String identity,
    this.shortKey,
  }) : _identity = identity;

  /// The value the service handed out. For services only.
  final String serviceValue;

  final String _identity;

  /// A short, stable key for the row where it has no name, or null.
  final String? shortKey;

  @override
  bool operator ==(Object other) =>
      other is RowId && other._identity == _identity;

  @override
  int get hashCode => _identity.hashCode;

  /// [serviceValue], so that diagnostics print what they printed when this was
  /// a `String`. Refused outside `services/` by the guard.
  @override
  String toString() => serviceValue;
}
