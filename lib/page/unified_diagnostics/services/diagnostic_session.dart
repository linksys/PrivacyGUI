import 'package:privacy_gui/core/usp/services/network_diagnostics_executor.dart';

/// A diagnostic session: the subscriptions the router answers diagnostic
/// commands on, held from the first command until [release].
///
/// A diagnostics service opens one and runs every command of a page in it; the
/// page keeps it and gives it back, and never sees what is inside. That inside,
/// [scope], is the USP layer's, so only a service may read it: anything above
/// `services/` that does is a USP concept, which the boundary guard refuses
/// (constitution Section 5.4.5, #2170).
class DiagnosticSession {
  DiagnosticSession(this.scope);

  /// The USP layer's scope this session runs its commands in. For the
  /// diagnostics services only.
  final DiagnosticScope scope;

  /// Whether the session has been given back.
  bool get isReleased => scope.isReleased;

  /// Gives the session back. Safe to call more than once.
  Future<void> release() => scope.release();

  /// Two sessions are the same session when they run in the same scope.
  @override
  bool operator ==(Object other) =>
      other is DiagnosticSession && identical(other.scope, scope);

  @override
  int get hashCode => identityHashCode(scope);
}
