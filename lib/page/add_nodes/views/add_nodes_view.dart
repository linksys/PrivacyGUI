import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/ui_kit_page_view.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_notifier.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';
import 'package:privacy_gui/page/add_nodes/views/components/add_nodes_phase_content.dart';
import 'package:privacy_gui/page/shell/usp_top_bar.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:privacy_gui/route/navigation_extensions.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// Adds the nodes the user picks from a scan to the mesh over BLE (#879,
/// #2012).
///
/// Reached from the controller's node menu on the topology. The route is named
/// [RouteNamed.addNodes], which the idle checker exempts: a full session can
/// outlast the idle window, and logging out mid-session would leave it running
/// with nobody watching.
///
/// Leaving the page stops a session it started — the notifier is page-scoped
/// and sends `Stop()` when it is disposed — so the back arrow needs no handler
/// of its own.
class AddNodesView extends ConsumerWidget {
  const AddNodesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = addNodesProvider(AddNodesEntry.topology);
    final state = ref.watch(provider);
    final notifier = ref.read(provider.notifier);

    return UiKitPageView(
      identifier: 'add-nodes',
      scrollable: true,
      title: loc(context).addNodes,
      topbar: const PreferredSize(
        preferredSize: Size.fromHeight(64),
        child: UspTopBar(),
      ),
      backFallback: RouteNamed.uspTopology,
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: (childContext, constraints) => AddNodesPhaseContent(
        state: state,
        entry: AddNodesEntry.topology,
        // The topology scans, then onboards the nodes the user checks (#2012).
        onStart: notifier.scan,
        onToggle: notifier.toggle,
        onAddSelected: notifier.addSelected,
        onCancel: notifier.cancel,
        onRecheck: notifier.recheck,
        onDone: () => context.navigateBack(fallback: RouteNamed.uspTopology),
      ),
    );
  }
}
