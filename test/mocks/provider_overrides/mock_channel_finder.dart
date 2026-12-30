/// Provider overrides for the Channel Finder dashboard card (#1778).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/channel_finder/models/auto_channel_status.dart';
import 'package:privacy_gui/page/channel_finder/providers/auto_channel_status_provider.dart';
import 'package:privacy_gui/page/channel_finder/providers/channel_finder_provider.dart';
import 'package:privacy_gui/page/channel_finder/providers/channel_finder_state.dart';

import '../test_data/scenes/channel_finder_scene_data.dart';

/// A `channelFinderProvider` pinned to one state, whose [scan] does nothing:
/// a fixture must never start a scan, and a harness that taps the button
/// should see the state it pinned, not one a scan moved it to.
class FixedChannelFinderNotifier extends ChannelFinderNotifier {
  FixedChannelFinderNotifier(this._fixedState);

  final ChannelFinderState _fixedState;

  @override
  ChannelFinderState build() => _fixedState;

  @override
  Future<void> scan() async {}
}

/// Overrides for the Channel Finder card and page, defaulting to
/// [channelFinderDoneState] and the automatic channel lines of
/// [channelFinderAutoChannelStatuses] (#2010).
///
/// The lines are pinned as they are, past `wifiDataProvider`: which radio
/// state gives which line is `AutoChannelStatus.of`'s, tested on its own,
/// and a harness that pins `wifiDataProvider` for other cards must not decide
/// what this card shows.
List<Override> channelFinderOverrides([
  ChannelFinderState? state,
  List<AutoChannelStatus>? autoChannel,
]) =>
    [
      channelFinderProvider.overrideWith(
          () => FixedChannelFinderNotifier(state ?? channelFinderDoneState)),
      autoChannelStatusProvider
          .overrideWithValue(autoChannel ?? channelFinderAutoChannelStatuses),
    ];
