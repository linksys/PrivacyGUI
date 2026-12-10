/// The tuned values of the add-nodes waiting motion: the scan rings, and the
/// scene of the controller adding a node.
///
/// One source for the whole motion: the widgets read it for timing and layout,
/// and the painters (`add_nodes_motion_painters.dart`) for the shapes they
/// draw. Lengths are logical pixels, durations milliseconds, opacities 0..1,
/// and curves cubic-bezier control points `[x1, y1, x2, y2]`.
library;

/// The scan rings: the controller sending out rings while the router looks for
/// any node in range.
abstract final class AddNodesScanRingsSpec {
  /// How many rings are in flight at once, evenly staggered over one cycle.
  static const ringCount = 3;

  /// One ring, from the controller out to its widest.
  static const cycleMs = 2800;

  static const startDiameter = 110.0;
  static const endDiameter = 248.0;

  /// The stroke thins as the ring widens.
  static const strokeStart = 2.0;
  static const strokeEnd = 1.0;

  /// The ring is filled too, faintly.
  static const fillOpacity = 0.1;

  /// How strong a ring is once it has faded in.
  static const opacity = 0.7;

  /// Fractions of the cycle: fully faded in at [fadeInEnd], fading out from
  /// [fadeOutStart] to nothing at the end.
  static const fadeInEnd = 0.06;
  static const fadeOutStart = 0.3;

  /// Ease out cubic: fast off the controller, slow as it fades.
  static const easing = [0.33, 1.0, 0.68, 1.0];

  /// The router image's square box.
  static const deviceSize = 110.0;

  /// The image breathes once per ring cycle, from 1 to this scale and back.
  static const breathScale = 1.035;

  /// The square the rings are painted in: the widest ring, with room for its
  /// stroke.
  static double get boxSize => (endDiameter.ceil() +
          2 * ((strokeStart > strokeEnd ? strokeStart : strokeEnd).ceil() + 4))
      .toDouble();
}

/// The scene of the controller adding a node: the controller on the left, one
/// node on the right standing for every node of the session.
///
/// Three beats and an ending. Finding: arcs go out to a faded node. Contact:
/// the node turns solid as a link draws to it. Handing over: dots run along a
/// dashed link to the node. Arriving: they run back along a solid one. Then
/// a check (added), the link kept with the light yellow (some added), or the
/// link withdrawn with the light yellow (none added).
abstract final class AddNodesJoinSceneSpec {
  /// Each router image's square box.
  static const deviceSize = 110.0;

  /// From the controller's centre to the node's.
  static const distance = 200.0;

  /// The node before the controller has found it.
  static const ghostOpacity = 0.3;

  /// The router image is square with a margin: its body is about 38% of the
  /// box's width (measured on the MX6200 XL image, 110 of 288 px).
  static const bodyWidthFraction = 0.38;

  /// The link's gap from each body.
  static const linkInset = 8.0;

  static const width = distance + deviceSize;
  static const height = deviceSize * 1.55;

  static double get bodyHalfWidth => deviceSize * bodyWidthFraction / 2;

  /// The controller's centre, and the node's.
  static double get controllerX => width / 2 - distance / 2;
  static double get nodeX => width / 2 + distance / 2;
  static double get centerY => height / 2;

  /// Where the link starts, by the controller, and ends, by the node.
  static double get linkStartX => controllerX + bodyHalfWidth + linkInset;
  static double get linkEndX => nodeX - bodyHalfWidth - linkInset;
  static double get linkLength => linkEndX - linkStartX;

  // Finding --------------------------------------------------------------------

  static const arcCount = 3;

  /// How wide each slice of circle opens, centred on the node. The radius is
  /// set by the distance to the node, so the span alone sets how tall an arc
  /// stands: the widest is 2·r·sin(span / 2), about 123 px — well inside the
  /// scene's height, so the arcs read as aimed at the node rather than as a
  /// broadcast.
  static const arcSpanDegrees = 40.3;
  static const arcCycleMs = 1800;
  static const arcOpacity = 0.92;

  /// An arc is a beam rather than a line, in the dots' terms: a bright core
  /// inside a faint wider halo (the dot's disc), brightest and widest at its
  /// middle — the point aimed at the node — and tapering to nothing at its
  /// tips, as a dot fades in and out along the link.
  ///
  /// The core's width at the arc's middle: wide as it leaves the controller,
  /// thinning as it spreads, as a signal weakens with distance.
  static const arcStrokeStart = 3.5;
  static const arcStrokeEnd = 1.2;

  /// The core's width at the tips, as a fraction of its width at the middle.
  static const arcTipWidthFraction = 0.35;

  /// The halo round the core: its width as a multiple of the core's, its
  /// width at the tips as a fraction of that, and its opacity as a fraction of
  /// the core's.
  static const arcHaloWidthFactor = 2.8;
  static const arcHaloTipWidthFraction = 0.4;
  static const arcHaloOpacity = 0.28;

  /// How sharply the brightness and width fall off towards the tips: the
  /// taper is cos(s·π/2) to this power, s running -1..1 across the arc.
  static const arcTaperExponent = 1.3;

  /// Each arc is painted as this many short slices, so its brightness and
  /// width can change along it. Each slice overlaps the next by
  /// [arcSliceOverlapRadians], so no hairline gap shows between them.
  static const arcSlices = 28;
  static const arcSliceOverlapRadians = 0.004;

  /// Fractions of an arc's flight.
  static const arcFadeInEnd = 0.08;
  static const arcFadeOutStart = 0.55;

  static const arcEasing = [0.33, 1.0, 0.68, 1.0];

  /// An arc leaves just outside the controller's body and reaches the node's.
  static double get arcStartRadius => bodyHalfWidth + 6;
  static double get arcEndRadius => nodeX - bodyHalfWidth - controllerX;

  /// The widest stroke an arc ever paints: its halo, as it leaves.
  static double get arcMaxStroke => arcStrokeStart * arcHaloWidthFactor;

  /// The square the arcs are painted in, centred on the controller: the
  /// widest arc, with room for its widest stroke.
  static double get arcBoxSize =>
      ((arcEndRadius + (arcMaxStroke / 2).ceil() + 4) * 2).ceilToDouble();

  // Contact --------------------------------------------------------------------

  /// The node turns solid and the link draws to it.
  static const contactMs = 1000;

  /// Then the dots fade in.
  static const packetsInMs = 250;

  // Handing over and arriving --------------------------------------------------

  static const packetCount = 3;
  static const packetRadius = 3.5;

  /// The faint disc around each dot, as a multiple of [packetRadius].
  static const packetHaloFactor = 2.5;
  static const packetHaloOpacity = 0.22;

  static double get packetHaloRadius => packetRadius * packetHaloFactor;

  /// The box the dots are painted in: the link's length plus a disc at either
  /// end, so a dot's centre runs from `packetHaloRadius` to `packetHaloRadius
  /// + linkLength` along the box's middle.
  static double get packetBoxWidth =>
      (linkLength + packetHaloRadius * 2).ceilToDouble();
  static double get packetBoxHeight => (packetHaloRadius * 2).ceilToDouble();

  /// One dot, controller to node, while handing over.
  static const handoverCycleMs = 1400;

  /// One dot, node to controller, while arriving.
  static const arriveCycleMs = 2000;

  static const packetEasing = [0.65, 0.0, 0.35, 1.0];

  static const linkOpacity = 0.45;
  static const linkStroke = 1.5;
  static const linkDash = 6.0;
  static const linkGap = 6.0;

  // Lights ---------------------------------------------------------------------

  /// Where the light sits on the router image, as fractions of its box. Placed
  /// on the MX6200 XL image (`devices_xl/router-mx6200.png`), which the motion
  /// shows for every model the image helper has no picture of — the M60, M61,
  /// M62 and SPNM6x among them (`addNodesDeviceImage`); on another model's
  /// image it is approximate.
  static const ledX = 0.59;
  static const ledY = 0.2;
  static const ledRadius = 4.5;
  static const ledPulseMs = 1200;

  /// A thin ring round the light, so a white one shows on a white router.
  static const ledRing = 0x591A1B21;

  // Ending ---------------------------------------------------------------------

  static const badgeRadius = 12.0;

  /// The check sits on the node's top right corner, clear of its light: its
  /// centre this far right of the body's edge, and this far down the image's
  /// box as a fraction of it.
  static const badgeOffsetX = 6.0;
  static const badgeY = 0.06;
  static const badgePopMs = 420;

  /// The link flares once when the node is added.
  static const flashMs = 600;

  /// The link draws back into the node when none was added.
  static const withdrawMs = 500;

  /// The dots fade out once the session has its result.
  static const packetsOutMs = 300;

  /// How long the ending holds, once played, before the result screen
  /// replaces it. See [holdMs].
  static const resultHoldMs = 1400;

  /// How long the waiting screen stays on after the result is in: the ending
  /// held for [resultHoldMs], counted from half-way through the link's flare,
  /// the ending's longest part — 1.7 s. Only with animations on: with them
  /// off there is no ending to watch, so the result screen shows at once.
  static const holdMs = resultHoldMs + flashMs ~/ 2;
}

/// How the add-nodes page moves between what it shows.
abstract final class AddNodesTransitionSpec {
  /// Fade through: the old content fades out over the first 40%, the new one
  /// fades in and rises over the rest.
  static const durationMs = 360;
  static const outFraction = 0.4;
  static const riseOffset = 12.0;
}
