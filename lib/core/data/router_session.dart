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

  /// Whether the router has accepted the session's login: false when there
  /// is no session, and after a page reload until [restoreSession] brings it
  /// back. Read at call time, so it answers for the session as it is now.
  ///
  /// Under Remote Assistance the transport is authorized by the cloud, not by
  /// a router login, and this can read false while the session works: a
  /// caller there goes by the login type, as the dashboard does.
  bool get isAuthenticated;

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

  /// Re-establishes the session after the router dropped it (a page reload
  /// loses the transport's login, and so does a router that restarted).
  /// Ends nothing on failure: whether the router is back is for the caller's
  /// next read to say (#1666).
  Future<void> restoreSession();

  /// Logs in again with [newPassword] after the admin password changed, so
  /// the session's token is one the router still accepts. Throws when that
  /// login fails; the caller decides what a failed relogin means.
  Future<void> reloginWithNewPassword(String newPassword);
}
