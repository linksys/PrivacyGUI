import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/data/router_session.dart';
import 'package:privacy_gui/core/usp/providers/bridge_request_throttler_provider.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/bridge_request_throttler.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';

/// The USP body of `routerSessionProvider`
/// (`lib/core/data/router_session_provider.dart`).
///
/// It watches [uspClientProvider] and nothing else that changes:
/// [bridgeRequestThrottlerProvider] is a singleton with no dependencies. So it
/// rebuilds exactly when the client does, which is when a caller that watched
/// [uspClientProvider] itself would have rebuilt.
RouterSession uspRouterSession(Ref ref) => _UspRouterSession(
      ref.watch(uspClientProvider),
      ref.read(bridgeRequestThrottlerProvider),
    );

/// Each member does what its caller did with the client before (#2167 1d).
class _UspRouterSession implements RouterSession {
  _UspRouterSession(this._usp, this._throttler);

  final UspClient? _usp;
  final BridgeRequestThrottler _throttler;

  @override
  bool get isOpen => _usp != null;

  @override
  String? get token => _usp?.sessionToken;

  @override
  void dropReadCache() => _usp?.throttler?.clearCache();

  @override
  Future<void> whenIdle() => _throttler.whenIdle();
}
