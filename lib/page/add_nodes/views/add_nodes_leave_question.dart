import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:privacy_gui/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_notifier.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// Whether the add-nodes page opened from [entry] may be left now, asking the
/// user first when leaving would stop a session that has already reached a
/// node (#2071).
///
/// Called by the page's route `onExit`, the one place every way out of the
/// page passes: Cancel, which only leaves, the back arrow, which pops the route,
/// and the browser's Back, which restores the earlier route list. The page's
/// notifier is page-scoped and sends `Stop()` when it is disposed, so a `true`
/// here is the stop.
///
/// Lets the page go without asking:
/// * on a sign-out ([AppConnectionState.loggedOut]), which is not a navigation
///   to argue with, as for the firmware pages' exit guard;
/// * when no session runs ([AddNodesState.isRunning]): once the session has
///   ended there is nothing to stop;
/// * when the session has reached no node ([AddNodesState.stopCounts] is
///   zero), as a stop would lose nothing.
///
/// Otherwise asks "Stop adding nodes?": **Keep adding** keeps the page and
/// sends nothing, **Stop** leaves. One question at a time: a way out taken
/// while it is open is refused, and the open question answers for the page.
/// Asking again would stack a second dialog, and on the topology, whose page
/// is in the shell while the dialog is on the root navigator, the first one
/// would outlive the page.
///
/// A browser Back the question keeps, or refuses while it is open, needs
/// nothing further to keep the browser's history in step: the router reports
/// the page it kept as a new entry when the restore it refused completes
/// (`Router` in Flutter 3.47.2 rebuilds after `setNewRoutePath` and reports
/// its current configuration; go_router 17.5.0 pushes it, as it differs from
/// the entry the browser moved to). A refused `go` reports the same push
/// although the browser never moved, so the page is then in the history twice
/// — as for any route guard that refuses a `go` (`LinksysRoute`'s dirty
/// guard included).
Future<bool> confirmLeaveAddNodes(
  BuildContext context,
  AddNodesEntry entry,
) async {
  final container = ProviderScope.containerOf(context);
  if (container.read(appConnectionStateProvider) ==
      AppConnectionState.loggedOut) {
    return true;
  }
  final provider = addNodesProvider(entry);
  // The page watches its flow for as long as it is mounted, so a flow that
  // does not exist is a page with nothing running.
  if (!container.exists(provider)) return true;
  final state = container.read(provider);
  if (!state.isRunning) return true;
  final (:added, :mayComeOnline) = state.stopCounts;
  if (added == 0 && mayComeOnline == 0) return true;
  final flow = container.read(provider.notifier);
  if (_asking[flow] == true) return false;

  _asking[flow] = true;
  try {
    return await _ask(context, added: added, mayComeOnline: mayComeOnline);
  } finally {
    _asking[flow] = null;
  }
}

/// The flows a question is open for. Keyed on the page's own flow rather than
/// one flag for the app, so a question that never completes — its dialog torn
/// down unanswered — cannot refuse the ways out of a later page.
final _asking = Expando<bool>('add nodes leave question');

/// Shows the question; true is Stop.
Future<bool> _ask(
  BuildContext context, {
  required int added,
  required int mayComeOnline,
}) async {
  final stop = await showSimpleAppDialog<bool>(
    context,
    title: loc(context).addNodesStopTitle,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (added > 0)
          AppText.bodyMedium(loc(context).addNodesStopDescAdded(added)),
        if (added > 0 && mayComeOnline > 0) AppGap.sm(),
        if (mayComeOnline > 0)
          AppText.bodyMedium(
              loc(context).addNodesStopDescMayComeOnline(mayComeOnline)),
      ],
    ),
    actions: [
      AppButton.text(
        identifier: 'add-nodes-stop-keep',
        label: loc(context).addNodesKeepAdding,
        onTap: () => context.pop(false),
      ),
      AppButton.primary(
        identifier: 'add-nodes-stop-confirm',
        label: loc(context).addNodesStopAdding,
        onTap: () => context.pop(true),
      ),
    ],
  );
  // Dismissed without an answer keeps the page, as Keep adding does.
  return stop == true;
}
