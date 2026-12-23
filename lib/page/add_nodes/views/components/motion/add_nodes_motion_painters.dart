/// The scan rings of the add-nodes waiting motion, painted straight onto the
/// canvas, on the timing the scene's shapes share (`mesh_scene_painters.dart`).
library;

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_scene_painters.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_spec.dart';

/// One scan ring, [t] of the way through its flight.
typedef AddNodesRingFrame = ({
  double diameter,
  double stroke,
  double opacity,
});

/// Ease in and out, with no sharp start: how the scan ring fades.
const _ringFadeOut = Cubic(0.33, 0, 0.67, 1);

@visibleForTesting
AddNodesRingFrame addNodesRingAt(double t) => (
      diameter: lerpDouble(
          AddNodesScanRingsSpec.startDiameter,
          AddNodesScanRingsSpec.endDiameter,
          meshCubic(AddNodesScanRingsSpec.easing).transform(t))!,
      stroke: lerpDouble(AddNodesScanRingsSpec.strokeStart,
          AddNodesScanRingsSpec.strokeEnd, t)!,
      opacity: meshFadeInHoldOut(
        t,
        peak: AddNodesScanRingsSpec.opacity,
        fadeInEnd: AddNodesScanRingsSpec.fadeInEnd,
        fadeOutStart: AddNodesScanRingsSpec.fadeOutStart,
        fadeOut: _ringFadeOut,
      ),
    );

/// The scan rings, widening from the centre of a square of
/// `AddNodesScanRingsSpec.boxSize`.
///
/// Each ring, back to front: the ripple (a disc of light rising to the ring's
/// edge from `rippleDepth` inside it), the halo, and the core over it.
class AddNodesRingsPainter extends CustomPainter {
  AddNodesRingsPainter({required this.progress, required this.color})
      : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    const count = AddNodesScanRingsSpec.ringCount;
    for (var i = 0; i < count; i++) {
      final ring = addNodesRingAt(meshStaggered(progress.value, i, count));
      if (ring.opacity <= 0) continue;
      final radius = ring.diameter / 2;
      final rim = color.withValues(
          alpha: ring.opacity * AddNodesScanRingsSpec.rippleOpacity);
      // Transparent up to the ripple's depth inside the ring, then rising.
      final inner = ((radius - AddNodesScanRingsSpec.rippleDepth) / radius)
          .clamp(0.0, 1.0);
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [rim.withValues(alpha: 0), rim],
            stops: [inner, 1],
          ).createShader(Rect.fromCircle(center: centre, radius: radius)),
      );
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ring.stroke * AddNodesScanRingsSpec.haloWidthFactor
          ..color = color.withValues(
              alpha: ring.opacity * AddNodesScanRingsSpec.haloOpacity),
      );
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ring.stroke
          ..color = color.withValues(alpha: ring.opacity),
      );
    }
  }

  @override
  bool shouldRepaint(AddNodesRingsPainter old) =>
      old.progress != progress || old.color != color;
}
