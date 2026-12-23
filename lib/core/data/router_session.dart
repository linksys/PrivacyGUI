/// What a provider or a view may know about the session with the router,
/// beyond the data it reads through a service.
///
/// Read through `routerSessionProvider`, which rebuilds exactly when the
/// session's client changes, so `ref.watch` on it is "start over when the
/// session changes". The session is a USP client today, so the one
/// implementation lives in `lib/core/usp/providers/usp_router_session.dart`;
/// a caller sees this interface and never the client (constitution §5.4.5).
abstract interface class RouterSession {
  /// Whether there is a session at all: false before login, after it ended,
  /// and in a build with no router transport.
  bool get isOpen;

  /// The session's auth token, for a link that opens a router-hosted page as
  /// this user (the app store, an app's own page). Null when there is no
  /// session or no token.
  String? get token;

  /// Drops the session's cached reads, so the next read asks the router
  /// rather than a cached answer. A no-op when there is no session.
  void dropReadCache();

  /// Completes when no request to the router is in flight or queued. It does
  /// not depend on the session: requests queued under an earlier session
  /// still count.
  Future<void> whenIdle();
}
