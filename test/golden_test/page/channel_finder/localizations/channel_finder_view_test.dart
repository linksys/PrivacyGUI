import 'package:privacy_gui/page/channel_finder/views/channel_finder_view.dart';

import '../../../golden_framework/golden_runner.dart';
import '../../../golden_framework/golden_test_config.dart';
import '../../../../mocks/provider_overrides/mock_channel_finder.dart';
import '../../../../mocks/test_data/scenes/channel_finder_scene_data.dart';

/// The Channel Finder page (#1778) and its automatic channel card (#2010).
///
/// The automatic channel lines count their age from now, and the scenes are
/// taken relative to now, so a screenshot reads the same hours and days
/// whenever it is generated.
void main() {
  runViewGoldenTests(
    GoldenTestConfig(
      viewName: 'channel_finder',
      view: () => const ChannelFinderView(),
      shell: ShellType.custom,
      // Every 2.4 GHz channel of the page result, one per row on a phone.
      height: 2000,
      states: {
        // No scan this session: the scan card, the automatic channel card and
        // the "no scan yet" line.
        'idle': (overrides) => overrides.addAll(
              channelFinderOverrides(channelFinderIdleState),
            ),
        // The radios have not loaded, or report no check: no automatic
        // channel card at all.
        'idle_no_auto_channel': (overrides) => overrides.addAll(
              channelFinderOverrides(channelFinderIdleState, const []),
            ),
        'scanning': (overrides) => overrides.addAll(
              channelFinderOverrides(channelFinderScanningState),
            ),
        // A finished scan of the bench-shaped result, with Auto channel off on
        // 2.4 GHz, a check that moved 5 GHz and one on 6 GHz that did not
        // finish.
        'done': (overrides) => overrides.addAll(
              channelFinderOverrides(channelFinderPageDoneState),
            ),
        // The other automatic channel lines: a check that kept the channel, a
        // radar move, and a move that names no channel (the radio moved again
        // since the check).
        'done_auto_channel_other': (overrides) => overrides.addAll(
              channelFinderOverrides(channelFinderPageDoneState,
                  channelFinderAutoChannelOtherStatuses),
            ),
        // No scan, and no check yet on either band: a freshly flashed image.
        'idle_not_checked': (overrides) => overrides.addAll(
              channelFinderOverrides(channelFinderIdleState,
                  channelFinderAutoChannelNotCheckedStatuses),
            ),
        // A second scan that timed out, the first scan's result still shown.
        'failed': (overrides) => overrides.addAll(
              channelFinderOverrides(channelFinderFailedState),
            ),
      },
    ),
  );
}
