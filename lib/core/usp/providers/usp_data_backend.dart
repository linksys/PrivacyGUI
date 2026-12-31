import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/data/data_backend.dart';
import 'package:privacy_gui/core/data/invalidation_domain.dart';
import 'package:privacy_gui/core/data/live_updates_channel.dart';
import 'package:privacy_gui/core/data/live_updates_readiness.dart';
import 'package:privacy_gui/core/data/live_updates_state.dart';
import 'package:privacy_gui/core/data/router_session.dart';
import 'package:privacy_gui/core/usp/providers/sse_invalidation_source.dart';
import 'package:privacy_gui/core/usp/providers/sse_providers.dart';
import 'package:privacy_gui/core/usp/providers/usp_router_session.dart';
import 'package:privacy_gui/core/usp/providers/wan_interface_path_provider.dart';

/// The `lib/core/data/` facades over USP: the session is a USP client, the
/// live updates and the invalidation events arrive over SSE, and the
/// invalidation routing needs the WAN interface's TR-181 path (#2220).
///
/// The bodies are the ones the facades named before: [uspRouterSession], the
/// SSE functions in `sse_providers.dart`, [sseInvalidationEvents] and
/// [retryWanInterfacePathIfUnresolved].
class UspDataBackend implements DataBackend {
  const UspDataBackend();

  @override
  RouterSession routerSession(Ref ref) => uspRouterSession(ref);

  @override
  Stream<LiveUpdatesState> liveUpdatesState(Ref ref) =>
      sseLiveUpdatesState(ref);

  @override
  Stream<LiveUpdatesReadiness> liveUpdatesReadiness(Ref ref) =>
      sseLiveUpdatesReadiness(ref);

  @override
  LiveUpdatesChannel? liveUpdatesChannel(Ref ref) => sseLiveUpdatesChannel(ref);

  @override
  Future<void> liveUpdatesBootstrap(Ref ref) =>
      ref.watch(sseBootstrapProvider.future);

  @override
  Stream<InvalidationEvent> invalidationEvents(Ref ref) =>
      sseInvalidationEvents(ref);

  @override
  void retryInvalidationRouting(Ref ref) =>
      retryWanInterfacePathIfUnresolved(ref);
}
