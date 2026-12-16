import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/ui_kit_page_view.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_notifier.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';
import 'package:privacy_gui/page/add_nodes/views/components/add_nodes_phase_content.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_device_image.dart';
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
/// and sends `Stop()` when it is disposed — so Cancel only leaves, as the back
/// arrow and the browser's Back do. Each of them passes the route's `onExit`,
/// which asks first when the session has reached a node (#2071).
class AddNodesView extends ConsumerWidget {
  const AddNodesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = addNodesProvider(AddNodesEntry.topology);
    final state = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    final controllerArt = watchAddNodesControllerArt(ref);

    return UiKitPageView(
      identifier: 'add-nodes',
      // The page scrolls itself. AppPageView's own scroll wrapper sizes its
      // content to at least the window's height rather than the viewport's,
      // so the content always overflows by the top bar and the page header:
      // the page scrolls however tall the window is, and every phase, which
      // centres itself, sits low by half of that.
      scrollable: false,
      title: loc(context).addNodes,
      topbar: const PreferredSize(
        preferredSize: Size.fromHeight(64),
        child: UspTopBar(),
      ),
      backFallback: RouteNamed.uspTopology,
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: (childContext, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          // At least the viewport, so a phase shorter than it centres in it;
          // a taller one scrolls.
          constraints: BoxConstraints(
            minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
          ),
          child: AddNodesPhaseContent(
            state: state,
            entry: AddNodesEntry.topology,
            controllerArt: controllerArt,
            viewportHeight:
                constraints.hasBoundedHeight ? constraints.maxHeight : 0,
            // The topology scans, then onboards the nodes the user checks
            // (#2012).
            onStart: notifier.scan,
            onToggle: notifier.toggle,
            onAddSelected: notifier.addSelected,
            onRecheck: notifier.recheck,
            onDone: () =>
                context.navigateBack(fallback: RouteNamed.uspTopology),
          ),
        ),
      ),
    );
  }
}
