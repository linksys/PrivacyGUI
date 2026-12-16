import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/core/utils/browser_history/browser_history.dart';
import 'package:privacy_gui/components/ui_kit_page_view.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_notifier.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';
import 'package:privacy_gui/page/add_nodes/views/components/add_nodes_phase_content.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_device_image.dart';
import 'package:privacy_gui/route/constants.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// Adds nodes from the PnP wizard's Your Network step (#1734).
///
/// The topology's flow in the wizard's frame: the same [addNodesProvider] and
/// [AddNodesPhaseContent], so every phase, command and stop behaves as it does
/// there (#879) — except how a run starts. PnP onboards every node in range
/// with `Start()`, where the topology scans and onboards the nodes the user
/// picks (#2012). Only the shell differs: no app bar, as on every PnP page, and
/// Done pops back to the step rather than to the topology.
///
/// Pushed over the PnP shell from Your Network, which stays mounted under it,
/// so the wizard keeps its step and its drafts. Done is the browser's Back on
/// web, so it and the browser's own Back are one path, and so is Cancel, which
/// only leaves; the notifier, page-scoped, stops a session it started when it
/// is disposed. Every way out passes the route's `onExit`, which asks first
/// when the session has reached a node (#2071) and has the step read the nodes
/// again (`_pnpAddNodesExit` in `route_pnp.dart`).
///
/// The route is [RouteNamed.pnpAddNodes], which the idle checker exempts as it
/// does [RouteNamed.addNodes]: a full session can outlast the idle window.
class PnpAddNodesView extends ConsumerWidget {
  const PnpAddNodesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = addNodesProvider(AddNodesEntry.pnp);
    final state = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    final controllerArt = watchAddNodesControllerArt(ref);

    return UiKitPageView(
      identifier: 'pnp-add-nodes-view',
      appBarStyle: UiKitAppBarStyle.none,
      // The page scrolls itself, as the topology's does (`AddNodesView`):
      // AppPageView's own scroll wrapper sizes its content to at least the
      // window's height, so the page always scrolls and every phase, which
      // centres itself, sits low.
      scrollable: false,
      child: (childContext, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          // At least the viewport, so a phase shorter than it centres in it;
          // a taller one scrolls.
          constraints: BoxConstraints(
            minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.lg,
            ),
            child: AddNodesPhaseContent(
              state: state,
              entry: AddNodesEntry.pnp,
              controllerArt: controllerArt,
              // Inside the padding above and below.
              viewportHeight: constraints.hasBoundedHeight
                  ? math.max(0, constraints.maxHeight - 2 * AppSpacing.lg)
                  : 0,
              onStart: notifier.start,
              onRecheck: notifier.recheck,
              // The browser's own Back on web, for the reason the wizard's
              // step footer gives: a `pop` is recorded as a new history entry
              // too, so Your Network's Back would then return here. This page
              // is only ever pushed from Your Network, so the previous entry is
              // that step.
              onDone: () {
                if (!browserHistoryBack()) context.pop();
              },
            ),
          ),
        ),
      ),
    );
  }
}
