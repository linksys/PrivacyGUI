import 'package:privacy_gui/core/data/live_updates_state.dart';

/// What a view may do with the live-updates channel (the router pushing its
/// changes to the app) beyond watching its [LiveUpdatesState]: read why it last
/// dropped, and ask it to reconnect.
///
/// Read through `liveUpdatesChannelProvider`, which answers null when there is
/// no channel at all (the demo build, or no session yet). The channel is SSE
/// today, so its one implementation lives in `lib/core/usp/providers/sse_providers.dart`;
/// a view sees this interface and never the SSE manager (constitution §5.4.5).
abstract interface class LiveUpdatesChannel {
  /// Why the last attempt failed, or [LiveUpdatesDisconnectCause.none] (#1577).
  ///
  /// Read at render time rather than published on its own stream: it only ever
  /// changes at the same moment the [LiveUpdatesState] does, and that value *is*
  /// published, so the rebuild a reader needs has already happened.
  LiveUpdatesDisconnectCause get lastDisconnectCause;

  /// Attempts to reconnect from [LiveUpdatesState.suspended] or a
  /// non-intentional [LiveUpdatesState.disconnected].
  ///
  /// Returns `true` if a reconnect attempt was started.
  Future<bool> tryReconnect();

  /// Closes the channel on purpose, so its reconnect failures do not count as
  /// the router going away. The LAN and WAN saves call it before the app's
  /// origin moves to the router's new address.
  Future<void> disconnect();
}
