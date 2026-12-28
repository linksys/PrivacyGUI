import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/components/shortcuts/dialogs.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/localization/localization_hook.dart';
import 'package:privacy_gui/page/_shared/helpers/node_restart_identifier.dart';
import 'package:privacy_gui/page/_shared/mode/surface_strategy_provider.dart';
import 'package:privacy_gui/page/_shared/models/node_restart_state.dart';
import 'package:privacy_gui/page/_shared/providers/node_restart_notifier.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// Shows the follow-up of a reboot `nodeRestartProvider` was prepared and
/// begun for (#2021), and returns whether every node came back.
///
/// The dialog closes itself once every node is back, and when the follow-up
/// ends anywhere else (the session ended, or the flow dismissed it). When the
/// limit runs out with a node not back, it stays, naming that node, until it
/// is closed. Closing it ends the follow-up, never the reboot.
///
/// While the app waits for the router to come back, it offers the mode's way
/// out of the session instead of Close, as the recovery dialog does: a page
/// shown with no connection and no dialog over it would read as working.
/// [routerWaitMessage] is what it says meanwhile; without one, the mode's own
/// recovery hint.
Future<bool> showNodeRestartDialog(
  BuildContext context, {
  required String title,
  String? routerWaitMessage,
}) async =>
    await showAppDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          NodeRestartDialog(title: title, routerWaitMessage: routerWaitMessage),
    ) ??
    false;

/// See [showNodeRestartDialog].
class NodeRestartDialog extends ConsumerStatefulWidget {
  const NodeRestartDialog({
    super.key,
    required this.title,
    this.routerWaitMessage,
  });

  final String title;
  final String? routerWaitMessage;

  @override
  ConsumerState<NodeRestartDialog> createState() => _NodeRestartDialogState();
}

class _NodeRestartDialogState extends ConsumerState<NodeRestartDialog> {
  late final NodeRestartNotifier _tracker;

  /// The follow-up this dialog shows, as it was when the dialog opened.
  late final int _followUp;
  ModalRoute<dynamic>? _route;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _tracker = ref.read(nodeRestartProvider.notifier);
    _followUp = _tracker.followUp;
    // A follow-up that ended before the dialog was built closes it at once.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _closeIfOver(ref.read(nodeRestartProvider));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    // However the dialog went (its own close, the browser's Back, the page
    // stack replaced at a logout), the follow-up goes with it, so nothing
    // keeps reading the router for a dialog nobody sees. In a microtask, not
    // here: a provider may not change while the tree is being torn down.
    // Its own follow-up only: by the time the microtask runs, a newer reboot
    // may have prepared one of its own.
    final tracker = _tracker;
    final followUp = _followUp;
    scheduleMicrotask(() => tracker.dismiss(followUp: followUp));
    super.dispose();
  }

  void _closeIfOver(NodeRestartState state) {
    if (state.phase == NodeRestartPhase.idle) {
      _close(false);
    } else if (state.allBack) {
      _close(true);
    }
  }

  /// Closes this dialog's own route, wherever it is in the stack, not whatever
  /// is on top: the shell's "Connection lost" dialog may be over it.
  void _close(bool allBack) {
    if (_closing) return;
    final route = _route;
    final navigator = route?.navigator;
    if (!mounted || route == null || navigator == null || !route.isActive) {
      return;
    }
    _closing = true;
    if (route.isCurrent) {
      navigator.pop(allBack);
    } else {
      navigator.removeRoute(route, allBack);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(nodeRestartProvider, (_, next) => _closeIfOver(next));
    final l = loc(context);
    final state = ref.watch(nodeRestartProvider);
    final waitingForRouter = ref.watch(appConnectionStateProvider) !=
        AppConnectionState.authenticated;
    final over = state.phase == NodeRestartPhase.done;
    final surface = ref.watch(surfaceStrategyProvider);

    final message = switch ((over, waitingForRouter)) {
      (_, true) =>
        widget.routerWaitMessage ?? surface.recoveryMessages().firstOrNull,
      (true, false) => l.nodeRestartNotBackMessage,
      (false, false) => l.nodeRestartWaitMessage,
    };

    return AppDialog(
      title: SizedBox(
        width: kDefaultDialogWidth,
        child: AppText.titleLarge(widget.title),
      ),
      scrollable: true,
      content: SizedBox(
        width: kDefaultDialogWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!over) ...[
              const Center(child: AppLoader()),
              AppGap.md(),
            ],
            if (message != null) ...[
              AppText.bodyMedium(message),
              AppGap.sm(),
            ],
            for (final node in state.nodes) NodeRestartRow(node: node),
          ],
        ),
      ),
      actions: [
        // Waiting for the router, the mode's exit, as the recovery dialog
        // offers, however long it has been: Close here would leave a page with
        // no connection and nothing over it. Once the router is back, Close.
        if (waitingForRouter)
          surface.sessionExitAction()
        else
          AppButton.text(
            identifier: 'node-restart-close',
            label: l.close,
            onTap: () => _tracker.dismiss(followUp: _followUp),
          ),
      ],
    );
  }
}

/// One node of the restart dialog: its name, and whether it is back.
class NodeRestartRow extends StatelessWidget {
  const NodeRestartRow({super.key, required this.node});

  final NodeRestartNode node;

  @override
  Widget build(BuildContext context) {
    final l = loc(context);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      identifier: nodeRestartRowIdentifier(node.deviceId),
      child: AppListTile(
        title: AppText.labelLarge(node.name),
        subtitle: AppText.bodySmall(
          switch (node.status) {
            NodeRestartNodeStatus.restarting => l.nodeRestartRowRestarting,
            NodeRestartNodeStatus.back => l.nodeRestartRowBack,
            NodeRestartNodeStatus.notBack => l.nodeRestartRowNotBack,
          },
          maxLines: 3,
        ),
        trailing: switch (node.status) {
          NodeRestartNodeStatus.back =>
            Icon(Icons.check_circle, color: scheme.primary),
          NodeRestartNodeStatus.notBack =>
            Icon(Icons.error_outline, color: scheme.onSurfaceVariant),
          NodeRestartNodeStatus.restarting => null,
        },
      ),
    );
  }
}
