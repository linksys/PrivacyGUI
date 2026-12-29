import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/data/router_session.dart';
import 'package:privacy_gui/core/usp/providers/bridge_request_throttler_provider.dart';
import 'package:privacy_gui/core/usp/providers/usp_auth_coordinator.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/bridge_request_throttler.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';

/// The USP body of `routerSessionProvider`
/// (`lib/core/data/router_session_provider.dart`).
///
/// It watches [uspClientProvider] and nothing else that changes:
/// [bridgeRequestThrottlerProvider] is a singleton with no dependencies, and
/// [uspAuthCoordinatorProvider] is read at call time, as its callers read it.
/// So it rebuilds exactly when the client does, which is when a caller that
/// watched [uspClientProvider] itself would have rebuilt.
RouterSession uspRouterSession(Ref ref) => _UspRouterSession(
      ref.watch(uspClientProvider),
      ref.read(bridgeRequestThrottlerProvider),
      () => ref.read(uspAuthCoordinatorProvider),
    );

/// Each member does what its caller did with the client before (#2167 1d).
class _UspRouterSession implements RouterSession {
  _UspRouterSession(this._usp, this._throttler, this._auth);

  final UspClient? _usp;
  final BridgeRequestThrottler _throttler;
  final UspAuthCoordinator Function() _auth;

  @override
  bool get isOpen => _usp != null;

  @override
  bool get isAuthenticated => _usp?.isAuthenticated ?? false;

  @override
  String? get token => _usp?.sessionToken;

  @override
  void dropReadCache() => _usp?.throttler?.clearCache();

  @override
  Future<void> whenIdle() => _throttler.whenIdle();

  @override
  Future<void> restoreSession() async {
    await _auth().restoreSession();
  }

  @override
  Future<void> reloginWithNewPassword(String newPassword) =>
      _auth().reloginWithNewPassword(newPassword);
}
