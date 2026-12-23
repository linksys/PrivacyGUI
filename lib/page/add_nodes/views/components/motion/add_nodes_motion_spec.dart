/// The tuned values of the add-nodes motion of its own: the scan rings, and
/// how the page moves between what it shows. The scene of the controller and a
/// node is shared with the reset cleanup (#2117): `MeshSceneSpec`.
///
/// One source for the whole motion: the widgets read it for timing and layout,
/// and the painters (`add_nodes_motion_painters.dart`) for the shapes they
/// draw. Lengths are logical pixels, durations milliseconds, opacities 0..1,
/// and curves cubic-bezier control points `[x1, y1, x2, y2]`.
library;

/// The scan rings: the controller sending out rings while the router looks for
/// any node in range.
///
/// Each ring is drawn as the finding arcs are, a faint halo under a solid
/// core that both thin as it widens, with a ripple of light just inside it
/// fading towards the centre.
abstract final class AddNodesScanRingsSpec {
  /// How many rings are in flight at once, evenly staggered over one cycle.
  static const ringCount = 3;

  /// One ring, from the controller out to its widest.
  static const cycleMs = 2800;

  static const startDiameter = 110.0;
  static const endDiameter = 248.0;

  /// The core's stroke, thinning as the ring widens: the arcs' widths
  /// (`MeshSceneSpec.arcStrokeStart` / `End`).
  static const strokeStart = 3.5;
  static const strokeEnd = 1.2;

  /// The halo under the core: this many times as wide, this much as strong.
  static const haloWidthFactor = 2.8;
  static const haloOpacity = 0.28;

  /// The ripple: light from the ring this far in towards the centre, fading
  /// to nothing, as strong as this at the ring.
  static const rippleDepth = 26.0;
  static const rippleOpacity = 0.22;

  /// How strong a ring is once it has faded in.
  static const opacity = 0.92;

  /// Fractions of the cycle: fully faded in at [fadeInEnd], fading out from
  /// [fadeOutStart] to nothing at the end.
  static const fadeInEnd = 0.08;
  static const fadeOutStart = 0.35;

  /// Ease out cubic: fast off the controller, slow as it fades.
  static const easing = [0.33, 1.0, 0.68, 1.0];

  /// The router image's square box.
  static const deviceSize = 110.0;

  /// The image breathes once per ring cycle, from 1 to this scale and back.
  static const breathScale = 1.035;

  /// The square the rings are painted in: the widest ring, with room for its
  /// halo as it is then, and a margin. The halo is widest as a ring leaves the
  /// controller, but a ring is narrow then; it is near its widest only once
  /// its stroke has thinned (the painter tests check every frame fits).
  static double get boxSize =>
      ((endDiameter + strokeEnd * haloWidthFactor) / 2 + 4).ceilToDouble() * 2;
}

/// How the add-nodes page moves between what it shows.
abstract final class AddNodesTransitionSpec {
  /// Fade through: the old content fades out over the first 40%, the new one
  /// fades in and rises over the rest.
  static const durationMs = 360;
  static const outFraction = 0.4;
  static const riseOffset = 12.0;
}
