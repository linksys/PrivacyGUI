import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/data/invalidation_domain.dart';
import 'package:privacy_gui/core/data/live_updates_channel.dart';
import 'package:privacy_gui/core/data/live_updates_readiness.dart';
import 'package:privacy_gui/core/data/live_updates_state.dart';
import 'package:privacy_gui/core/data/router_session.dart';

/// The backend below the services, as `lib/core/data/` sees it: the body of
/// each neutral facade there. The facades name no backend; they call the one
/// installed (#2220).
///
/// Installed once, before any provider is read: by `lib/backend.dart` when
/// the app starts, and for the tests by `test/flutter_test_config.dart`.
abstract interface class DataBackend {
  /// The body of `routerSessionProvider`.
  RouterSession routerSession(Ref ref);

  /// The body of `liveUpdatesStateProvider`.
  Stream<LiveUpdatesState> liveUpdatesState(Ref ref);

  /// The body of `liveUpdatesReadinessProvider`.
  Stream<LiveUpdatesReadiness> liveUpdatesReadiness(Ref ref);

  /// The body of `liveUpdatesChannelProvider`.
  LiveUpdatesChannel? liveUpdatesChannel(Ref ref);

  /// The body of `liveUpdatesBootstrapProvider`.
  Future<void> liveUpdatesBootstrap(Ref ref);

  /// The body of `dataInvalidationProvider`.
  Stream<InvalidationEvent> invalidationEvents(Ref ref);

  /// The body of `retryInvalidationRouting`.
  void retryInvalidationRouting(Ref ref);
}

DataBackend? _installed;

/// Installs [backend] as the body of every facade. Installing again replaces
/// it.
void installDataBackend(DataBackend backend) => _installed = backend;

/// The installed backend. Reading a facade before one is installed is a
/// startup bug, so it fails loudly instead of answering for a backend.
DataBackend get installedDataBackend =>
    _installed ??
    (throw StateError('No data backend installed: call installBackend() '
        '(lib/backend.dart) before reading a provider.'));
