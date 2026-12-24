import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_scene.dart';
import 'package:privacy_gui/page/add_nodes/providers/add_nodes_state.dart';

/// What a waiting screen of the add-nodes page animates.
///
/// Two motions for two questions the router is answering. While it looks for
/// whatever node is in range, the controller sends out scan rings. Once there
/// are nodes it is after — the ones the user picked, or the one a session
/// found — the scene shows the controller adding a node, in beats that follow
/// the session, and then the ending that the result screen goes on to explain.
enum AddNodesMotion {
  /// Reading the router's session: nothing is being looked for yet.
  spinner,

  /// Looking for any node in range.
  scanRings,

  /// The scene, before contact: arcs go out to the nodes the user picked
  /// (#2012), not yet found.
  finding,

  /// The scene, in contact: the controller handing a node the backhaul
  /// credential, dots running out along a dashed link.
  handingOver,

  /// The scene, the session over: the node coming onto the mesh, dots running
  /// back along a solid link.
  arriving,

  /// The scene's ending for [AddNodesPhase.joined]: a check on the node, its
  /// light steady white, the link flaring once.
  added,

  /// The scene's ending for [AddNodesPhase.partial]: the link kept, the light
  /// yellow, no check — the screen after it names the node that did not join.
  someAdded,

  /// The scene's ending for [AddNodesPhase.failed]: the light yellow and the
  /// link, if there was one, drawn back into the node.
  noneAdded;

  /// Whether this is a beat of the scene rather than the spinner or the rings.
  bool get isScene => index >= finding.index;

  /// Whether this is one of the scene's endings.
  bool get isEnding => index >= added.index;

  /// The scene's beat for this motion (`MeshScene`), or null for the spinner
  /// and the rings, which are not the scene.
  MeshSceneBeat? get sceneBeat => switch (this) {
        spinner || scanRings => null,
        finding => MeshSceneBeat.finding,
        handingOver => MeshSceneBeat.handingOver,
        arriving => MeshSceneBeat.arriving,
        added => MeshSceneBeat.added,
        someAdded => MeshSceneBeat.someAdded,
        noneAdded => MeshSceneBeat.noneAdded,
      };
}

/// The motion of [state]'s screen, or null for a screen with none — one the
/// user reads or acts on.
///
/// A `Start()` or a `Scan()` (nothing selected) looks for any node, so it scans;
/// a `Start(MACAddresses)` (#2012) looks for the nodes it named, so the scene
/// starts at finding. Onboarding and joining are the scene's whatever started
/// the session: by then there is a node.
AddNodesMotion? addNodesMotionFor(AddNodesState state) => switch (state.phase) {
      // A session winding down is no scene: nothing is being looked for or
      // added, and the scene's motion would say otherwise (#2072).
      AddNodesPhase.checking ||
      AddNodesPhase.stopping =>
        AddNodesMotion.spinner,
      AddNodesPhase.scanning => AddNodesMotion.scanRings,
      AddNodesPhase.starting ||
      AddNodesPhase.searching =>
        state.selected.isEmpty
            ? AddNodesMotion.scanRings
            : AddNodesMotion.finding,
      AddNodesPhase.onboarding => AddNodesMotion.handingOver,
      AddNodesPhase.joining => AddNodesMotion.arriving,
      AddNodesPhase.loadFailed ||
      AddNodesPhase.ready ||
      AddNodesPhase.busy ||
      AddNodesPhase.unavailable ||
      AddNodesPhase.picking ||
      AddNodesPhase.joined ||
      AddNodesPhase.partial ||
      AddNodesPhase.noNodesFound ||
      AddNodesPhase.failed ||
      AddNodesPhase.cancelled =>
        null,
    };

/// The ending the scene plays when the flow moves from a screen showing
/// [shown] to [next], or null when the result screen should show at once.
///
/// Only the scene has endings, and only for a result: a cancel leaves the
/// page, and "no nodes found" follows the rings. An ending already on show
/// plays once — a second result does not restart it.
AddNodesMotion? addNodesEndingFor({
  required AddNodesMotion? shown,
  required AddNodesPhase next,
}) {
  if (shown == null || !shown.isScene || shown.isEnding) return null;
  return switch (next) {
    AddNodesPhase.joined => AddNodesMotion.added,
    AddNodesPhase.partial => AddNodesMotion.someAdded,
    AddNodesPhase.failed => AddNodesMotion.noneAdded,
    _ => null,
  };
}
