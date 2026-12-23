import 'package:privacy_gui/page/topology/views/node_reset_cleanup_view.dart';

import '../../../golden_framework/golden_runner.dart';
import '../../../golden_framework/golden_test_config.dart';
import '../../../../mocks/provider_overrides/mock_topology.dart';
import '../../../../mocks/test_data/scenes/topology_scene_data.dart';

/// The cleanup after a node Factory Reset (#2117): the resets going out, the
/// wait with a cable prompt counting down, and the results.
void main() {
  runViewGoldenTests(
    GoldenTestConfig(
      viewName: 'node_reset_cleanup',
      view: () => const NodeResetCleanupView(),
      shell: ShellType.custom,
      // The results list five rows under the scene and the heading, which is
      // past the 800px default at the phone width.
      height: 1200,
      states: {
        'resetting': (overrides) => overrides.addAll(
              resetCleanupOverrides(resetCleanupResettingScene),
            ),
        'waiting': (overrides) => overrides.addAll(
              resetCleanupOverrides(resetCleanupWaitingScene),
            ),
        'done_all_removed': (overrides) => overrides.addAll(
              resetCleanupOverrides(resetCleanupAllRemovedScene),
            ),
        'done_not_all_removed': (overrides) => overrides.addAll(
              resetCleanupOverrides(resetCleanupDoneScene),
            ),
      },
    ),
  );
}
