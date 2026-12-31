import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/data/data_backend.dart';
import 'package:privacy_gui/core/data/live_updates_channel.dart';
import 'package:privacy_gui/core/data/live_updates_readiness.dart';
import 'package:privacy_gui/core/data/live_updates_state.dart';

export 'package:privacy_gui/core/data/live_updates_channel.dart';
export 'package:privacy_gui/core/data/live_updates_readiness.dart';
export 'package:privacy_gui/core/data/live_updates_state.dart';

// The live-updates channel: the router pushing its changes to the app. A view
// watches its state and readiness and may ask it to reconnect; it never sees
// how the pushes arrive. They arrive over SSE today; each provider's body is
// the installed DataBackend's, and the SSE manager stays in `lib/core/usp/`
// (constitution §5.4.5).

/// The channel's connection state, for the shell's banner and the session chip.
final liveUpdatesStateProvider = StreamProvider<LiveUpdatesState>(
    (ref) => installedDataBackend.liveUpdatesState(ref));

/// Whether the session's core subscriptions are registered, so that the page
/// keeps itself current. See [LiveUpdatesReadiness].
final liveUpdatesReadinessProvider = StreamProvider<LiveUpdatesReadiness>(
    (ref) => installedDataBackend.liveUpdatesReadiness(ref));

/// The channel's cause and reconnect, or null when there is no channel (the
/// demo build, or no session yet). See [LiveUpdatesChannel].
final liveUpdatesChannelProvider = Provider<LiveUpdatesChannel?>(
    (ref) => installedDataBackend.liveUpdatesChannel(ref));

/// Opens the live-updates channel once the session holds its credential: a
/// best-effort health check, then the connect. The app shell watches it, so
/// the channel opens as soon as the shell is on screen after login; the core
/// subscriptions come later, from the dashboard. Its body is the installed
/// [DataBackend]'s (#2171, #2220).
final liveUpdatesBootstrapProvider = FutureProvider<void>(
    (ref) => installedDataBackend.liveUpdatesBootstrap(ref));
