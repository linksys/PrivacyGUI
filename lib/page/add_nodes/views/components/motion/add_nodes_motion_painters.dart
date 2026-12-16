/// The looping shapes of the add-nodes waiting motion — the scan rings, the
/// finding arcs and the dots on the link — painted straight onto the canvas.
///
/// Each painter draws several copies of one shape, each a fraction of a cycle
/// behind the last: copy `i` is at `(progress + i / count) % 1`, so a repeating
/// progress keeps that many in flight, evenly spaced. It repaints on its own as
/// the progress moves, so the widget around it builds once per beat, not once
/// per frame.
///
/// Every shape is painted in one colour, the theme's primary, so a dark theme
/// needs nothing of its own.
library;

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_spec.dart';

/// Where copy [index] of [count] is in its cycle, with the shared cycle at
/// [progress] (0..1).
@visibleForTesting
double addNodesStaggered(double progress, int index, int count) =>
    (progress + index / count) % 1.0;

/// 0 up to [peak] by [fadeInEnd], held, then down to 0 from [fadeOutStart] to
/// the end of the cycle along [fadeOut]. All but [peak] are fractions of the
/// cycle.
@visibleForTesting
double addNodesFadeInHoldOut(
  double t, {
  required double peak,
  required double fadeInEnd,
  required double fadeOutStart,
  Curve fadeOut = Curves.linear,
}) {
  if (t < fadeInEnd) return peak * t / fadeInEnd;
  if (t < fadeOutStart) return peak;
  return peak *
      (1 - fadeOut.transform((t - fadeOutStart) / (1 - fadeOutStart)));
}

Cubic _cubic(List<double> p) => Cubic(p[0], p[1], p[2], p[3]);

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
          _cubic(AddNodesScanRingsSpec.easing).transform(t))!,
      stroke: lerpDouble(AddNodesScanRingsSpec.strokeStart,
          AddNodesScanRingsSpec.strokeEnd, t)!,
      opacity: addNodesFadeInHoldOut(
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
      final ring = addNodesRingAt(addNodesStaggered(progress.value, i, count));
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

/// One finding arc, [t] of the way through its flight from [startRadius] to
/// [endRadius]: its [radius], its [opacity] and its core's [stroke] at the
/// arc's middle.
typedef AddNodesArcFrame = ({double radius, double opacity, double stroke});

@visibleForTesting
AddNodesArcFrame addNodesArcAt(
  double t, {
  required double startRadius,
  required double endRadius,
}) =>
    (
      radius: lerpDouble(startRadius, endRadius,
          _cubic(AddNodesJoinSceneSpec.arcEasing).transform(t))!,
      // The fade-out is linear: the arc's reach is what eases.
      opacity: addNodesFadeInHoldOut(
        t,
        peak: AddNodesJoinSceneSpec.arcOpacity,
        fadeInEnd: AddNodesJoinSceneSpec.arcFadeInEnd,
        fadeOutStart: AddNodesJoinSceneSpec.arcFadeOutStart,
      ),
      // Linear in time, not in reach: the arc thins as it travels.
      stroke: lerpDouble(AddNodesJoinSceneSpec.arcStrokeStart,
          AddNodesJoinSceneSpec.arcStrokeEnd, t)!,
    );

/// How much of an arc's brightness and width is left at [s] across it: 1 at
/// its middle (s = 0), falling to 0 at either tip (s = ±1).
@visibleForTesting
double addNodesArcTaper(double s) => math
    .pow(math.cos(s * math.pi / 2), AddNodesJoinSceneSpec.arcTaperExponent)
    .toDouble();

const _arcSpan = AddNodesJoinSceneSpec.arcSpanDegrees * math.pi / 180;

/// One layer of a finding arc: the outline to fill, and the sweep of colour
/// to fill it with.
typedef AddNodesArcLayer = ({Path path, SweepGradient gradient});

/// One layer of a finding arc of [radius] round [centre], facing the node:
/// [stroke] wide and [opacity] strong at its middle, narrowing to
/// [tipFraction] of [stroke] and fading to nothing at its tips.
///
/// A filled outline with a sweep of colour over it, rather than the arc
/// stroked in slices: overlapping translucent slices showed as a brighter seam
/// at every join, and a fill is one draw per layer.
@visibleForTesting
AddNodesArcLayer addNodesArcLayer(
  Offset centre,
  double radius, {
  required Color color,
  required double opacity,
  required double stroke,
  required double tipFraction,
}) {
  const samples = AddNodesJoinSceneSpec.arcSamples;
  final outer = <Offset>[];
  final inner = <Offset>[];
  final colors = <Color>[];
  final stops = <double>[];
  for (var k = 0; k <= samples; k++) {
    final s = k / samples * 2 - 1;
    final taper = addNodesArcTaper(s);
    // Angle 0 is three o'clock: the arc centred on it faces the node.
    final angle = s * _arcSpan / 2;
    final direction = Offset(math.cos(angle), math.sin(angle));
    final half = stroke * lerpDouble(tipFraction, 1, taper)! / 2;
    outer.add(centre + direction * (radius + half));
    inner.add(centre + direction * (radius - half));
    colors.add(color.withValues(alpha: opacity * taper));
    stops.add(k / samples);
  }
  return (
    path: Path()..addPolygon([...outer, ...inner.reversed], true),
    // Swept from three o'clock through the arc's span, then turned back by
    // half of it, so its middle stop lies on the arc's middle.
    gradient: SweepGradient(
      endAngle: _arcSpan,
      colors: colors,
      stops: stops,
      transform: const GradientRotation(-_arcSpan / 2),
    ),
  );
}

/// The finding arcs: slices of circles widening from [startRadius] to
/// [endRadius] about the centre of a square of
/// `AddNodesJoinSceneSpec.arcBoxSize(endRadius)`, which sits on the
/// controller, facing right, towards the node.
///
/// Each arc is a halo and a core over it, each an [addNodesArcLayer].
class AddNodesArcsPainter extends CustomPainter {
  AddNodesArcsPainter({
    required this.progress,
    required this.color,
    required this.startRadius,
    required this.endRadius,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  /// Just outside the controller's body, and at the node's: the two images'
  /// bodies decide them (`AddNodesJoinSceneSpec.arcStartRadius`).
  final double startRadius;
  final double endRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    const count = AddNodesJoinSceneSpec.arcCount;
    for (var i = 0; i < count; i++) {
      final arc = addNodesArcAt(addNodesStaggered(progress.value, i, count),
          startRadius: startRadius, endRadius: endRadius);
      if (arc.opacity <= 0) continue;
      // The halo first, the core over it.
      for (final layer in [
        addNodesArcLayer(
          centre,
          arc.radius,
          color: color,
          opacity: arc.opacity * AddNodesJoinSceneSpec.arcHaloOpacity,
          stroke: arc.stroke * AddNodesJoinSceneSpec.arcHaloWidthFactor,
          tipFraction: AddNodesJoinSceneSpec.arcHaloTipWidthFraction,
        ),
        addNodesArcLayer(
          centre,
          arc.radius,
          color: color,
          opacity: arc.opacity,
          stroke: arc.stroke,
          tipFraction: AddNodesJoinSceneSpec.arcTipWidthFraction,
        ),
      ]) {
        canvas.drawPath(
          layer.path,
          Paint()
            ..shader = layer.gradient.createShader(
                Rect.fromCircle(center: centre, radius: arc.radius)),
        );
      }
    }
  }

  @override
  bool shouldRepaint(AddNodesArcsPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.startRadius != startRadius ||
      old.endRadius != endRadius;
}

/// One dot on a link [linkLength] long, [t] of the way along it: [x] from the
/// link's start, strongest mid-way and gone at either end.
typedef AddNodesPacketFrame = ({double x, double opacity});

@visibleForTesting
AddNodesPacketFrame addNodesPacketAt(double t, {required double linkLength}) =>
    (
      x: linkLength * _cubic(AddNodesJoinSceneSpec.packetEasing).transform(t),
      // sin(πt)^0.7: rounder than a plain sine at the ends.
      opacity: math.pow(math.sin(math.pi * t), 0.7).toDouble(),
    );

/// The dots crossing a link [linkLength] long, in a box of
/// `AddNodesJoinSceneSpec.packetBoxWidth(linkLength)` by `.packetBoxHeight`:
/// the link with room for a dot's disc at either end. Controller to node, or
/// node to controller when [towardsController].
class AddNodesPacketsPainter extends CustomPainter {
  AddNodesPacketsPainter({
    required this.progress,
    required this.color,
    required this.linkLength,
    this.towardsController = false,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  /// From the controller's body to the node's: the two images' bodies decide
  /// it (`AddNodesJoinSceneSpec.linkLength`).
  final double linkLength;
  final bool towardsController;

  @override
  void paint(Canvas canvas, Size size) {
    const count = AddNodesJoinSceneSpec.packetCount;
    final halo = AddNodesJoinSceneSpec.packetHaloRadius;
    final y = size.height / 2;
    for (var i = 0; i < count; i++) {
      final packet = addNodesPacketAt(
          addNodesStaggered(progress.value, i, count),
          linkLength: linkLength);
      if (packet.opacity <= 0) continue;
      final x =
          towardsController ? size.width - halo - packet.x : halo + packet.x;
      final centre = Offset(x, y);
      // The disc first, the dot over it.
      canvas.drawCircle(
        centre,
        halo,
        Paint()
          ..color = color.withValues(
              alpha: packet.opacity * AddNodesJoinSceneSpec.packetHaloOpacity),
      );
      canvas.drawCircle(
        centre,
        AddNodesJoinSceneSpec.packetRadius,
        Paint()..color = color.withValues(alpha: packet.opacity),
      );
    }
  }

  @override
  bool shouldRepaint(AddNodesPacketsPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.linkLength != linkLength ||
      old.towardsController != towardsController;
}
