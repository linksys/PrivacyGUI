/// The sweep family for the restart dialog (linksys/PrivacyGUI#2021): the
/// dialog that follows a reboot node by node.
///
/// A dialog, so neither the card nor the page families render it: no page
/// case reboots anything. Its axes are the ones its layout turns on: the
/// screen, which bounds the dialog's width; the state, which decides the title,
/// the message, each row's status and the one action; and the locale, which
/// sets the length of all of them. The longest are the German and Finnish
/// messages, where a mid-word break would show first.
///
/// Three states, each with its own strings:
/// * `restarting`: an agent's reboot under way, connected, so Close is offered;
/// * `not_back`: the limit ran out with a node not back, so the spinner is
///   gone and the message says so;
/// * `router_away`: a whole-network reboot with the router down, so the title
///   is the router's, the message the reboot's wait message, and the action the
///   way out of the session instead of Close.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/components/session/session_exit_actions.dart';
import 'package:privacy_gui/core/connection/models/app_connection_state.dart';
import 'package:privacy_gui/core/connection/providers/app_connection_state_provider.dart';
import 'package:privacy_gui/l10n/gen/app_localizations.dart';
import 'package:privacy_gui/page/_shared/components/node_restart_dialog.dart';
import 'package:privacy_gui/page/_shared/models/node_restart_state.dart';
import 'package:privacy_gui/page/_shared/providers/node_restart_notifier.dart';
import 'package:ui_kit_library/ui_kit.dart';

import '../../util/dashboard/text_readability_probe.dart';
import '../collector.dart';
import '../locale_tag.dart';
import '../sweep.dart';
import 'page_surface_family.dart';

/// The screens the dialog is measured on: the product's narrowest supported
/// screen, where the dialog is at its narrowest, and a desktop one.
const kNodeRestartScreenWidths = <double>[320, 1280];

const _screenHeight = 900.0;

/// The states the dialog is measured in, by the name its cells carry.
enum NodeRestartDialogScene { restarting, notBack, routerAway }

extension on NodeRestartDialogScene {
  String get axis => switch (this) {
        NodeRestartDialogScene.restarting => 'restarting',
        NodeRestartDialogScene.notBack => 'not_back',
        NodeRestartDialogScene.routerAway => 'router_away',
      };
}

final _before = DateTime.utc(2026, 12, 24, 7, 18, 35);

/// Three nodes, named as users name them, in each state's mix of statuses.
NodeRestartState nodeRestartSceneState(NodeRestartDialogScene scene) {
  NodeRestartNode node(String id, String name, NodeRestartNodeStatus status) =>
      NodeRestartNode(
          deviceId: id, name: name, contactBefore: _before, status: status);
  const restarting = NodeRestartNodeStatus.restarting;
  const back = NodeRestartNodeStatus.back;
  return switch (scene) {
    NodeRestartDialogScene.restarting => NodeRestartState(
        phase: NodeRestartPhase.running,
        nodes: [
          node('AA:BB:CC:DD:EE:0A', 'Living room', restarting),
          node('AA:BB:CC:DD:EE:0B', 'Upstairs office', back),
          node('AA:BB:CC:DD:EE:0C', 'Garage', restarting),
        ],
      ),
    NodeRestartDialogScene.notBack => NodeRestartState(
        phase: NodeRestartPhase.done,
        nodes: [
          node('AA:BB:CC:DD:EE:0A', 'Living room', back),
          node('AA:BB:CC:DD:EE:0B', 'Upstairs office',
              NodeRestartNodeStatus.notBack),
          node('AA:BB:CC:DD:EE:0C', 'Garage', back),
        ],
      ),
    NodeRestartDialogScene.routerAway => NodeRestartState(
        phase: NodeRestartPhase.running,
        nodes: [
          node('AA:BB:CC:DD:EE:00', 'Linksys router', restarting),
          node('AA:BB:CC:DD:EE:0A', 'Living room', restarting),
          node('AA:BB:CC:DD:EE:0B', 'Upstairs office', restarting),
        ],
      ),
  };
}

/// A follow-up that holds one scene's state.
class _SceneTracker extends NodeRestartNotifier {
  _SceneTracker(this._scene);

  final NodeRestartState _scene;

  @override
  NodeRestartState build() => _scene;
}

class _Connection extends AppConnectionStateNotifier {
  _Connection(this._initial);

  final AppConnectionState _initial;

  @override
  AppConnectionState build() => _initial;
}

/// What opens the dialog: a page with one button, as each flow opens it with
/// its own title and, for the router's reboot, its own wait message.
class _Opener extends StatelessWidget {
  const _Opener(this.scene);

  final NodeRestartDialogScene scene;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => switch (scene) {
            NodeRestartDialogScene.routerAway => showNodeRestartDialog(
                context,
                title: l.routerIsRebooting,
                routerWaitMessage: l.rebootWaitMessage,
              ),
            _ => showNodeRestartDialog(context, title: l.nodeRestartTitle(3)),
          },
          child: const Text(_openLabel),
        ),
      ),
    );
  }
}

const _openLabel = 'open';

/// The host: the page that opens the dialog, in [pageSurfaceHost].
Widget nodeRestartDialogHost(NodeRestartDialogScene scene, Locale locale) =>
    pageSurfaceHost(
      view: _Opener(scene),
      locale: locale,
      overrides: [
        nodeRestartProvider
            .overrideWith(() => _SceneTracker(nodeRestartSceneState(scene))),
        appConnectionStateProvider.overrideWith(() => _Connection(
            scene == NodeRestartDialogScene.routerAway
                ? AppConnectionState.waitingForRecovery
                : AppConnectionState.authenticated)),
      ],
    );

Finder _inDialog(Finder matching) =>
    find.descendant(of: find.byType(AppDialog), matching: matching);

/// Every string the dialog shows in [scene], by what it is.
Map<String, Finder> nodeRestartDialogTexts(
    AppLocalizations l, NodeRestartDialogScene scene) {
  final state = nodeRestartSceneState(scene);
  return {
    'title': _inDialog(find.text(switch (scene) {
      NodeRestartDialogScene.routerAway => l.routerIsRebooting,
      _ => l.nodeRestartTitle(3),
    })),
    'message': _inDialog(find.text(switch (scene) {
      NodeRestartDialogScene.restarting => l.nodeRestartWaitMessage,
      NodeRestartDialogScene.notBack => l.nodeRestartNotBackMessage,
      NodeRestartDialogScene.routerAway => l.rebootWaitMessage,
    })),
    for (final (i, node) in state.nodes.indexed) ...{
      'row.$i.name': find.descendant(
          of: find.byType(NodeRestartRow).at(i),
          matching: find.text(node.name)),
      'row.$i.status': find.descendant(
          of: find.byType(NodeRestartRow).at(i),
          matching: find.text(switch (node.status) {
            NodeRestartNodeStatus.restarting => l.nodeRestartRowRestarting,
            NodeRestartNodeStatus.back => l.nodeRestartRowBack,
            NodeRestartNodeStatus.notBack => l.nodeRestartRowNotBack,
          })),
    },
    // An AppButton ellipsises its own label, so a too-long label fits: its
    // paragraph is where the cut shows.
    'action': find.descendant(
      of: scene == NodeRestartDialogScene.routerAway
          ? find.byType(ReturnToLoginAction)
          : find.byWidgetPredicate(
              (w) => w is AppButton && w.identifier == 'node-restart-close'),
      matching: find.byType(RichText),
    ),
  };
}

class NodeRestartDialogFamily extends OverflowSurfaceFamily {
  const NodeRestartDialogFamily();

  @override
  String get name => 'dialog.node_restart';

  @override
  List<String> get axisNames => const ['scene', 'screen_px'];

  @override
  Iterable<OverflowSweepCell> enumerateCells() => [
        for (final scene in NodeRestartDialogScene.values)
          for (final width in kNodeRestartScreenWidths)
            for (final locale in AppLocalizations.supportedLocales)
              OverflowSweepCell(
                axes: {
                  'scene': scene.axis,
                  'screen_px': width.toStringAsFixed(0),
                },
                locale: locale,
                surfaceSize: Size(width, _screenHeight),
                build: () => nodeRestartDialogHost(scene, locale),
              ),
      ];

  /// Opens the dialog — inside the collector, so its overflow is this cell's —
  /// and asks the two questions an overflow cannot answer: was any text cut,
  /// and was a word broken in two.
  @override
  Future<void> onCellSettled(
      WidgetTester tester, OverflowSweepCell cell) async {
    final scene = NodeRestartDialogScene.values
        .firstWhere((s) => s.axis == cell.axes['scene']);
    await tester.tap(find.text(_openLabel));
    await settleIgnoringAnimations(tester);
    expect(find.byType(NodeRestartDialog), findsOneWidget,
        reason:
            'the button must open the dialog, or nothing below measures it');

    expectTextsReadable(
      tester,
      nodeRestartDialogTexts(lookupAppLocalizations(cell.locale), scene),
      tag: localeTag(cell.locale),
      where: '${cell.axes}',
    );
  }
}
