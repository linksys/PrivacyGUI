/// The looping shapes of the scene of the controller and one node — the
/// finding arcs and the dots on the link — painted straight onto the canvas,
/// and the timing every looping shape of the app's mesh motion shares.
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
import 'package:privacy_gui/page/_shared/components/mesh_scene/mesh_scene_spec.dart';

/// Where copy [index] of [count] is in its cycle, with the shared cycle at
/// [progress] (0..1). Shared with the add-nodes scan rings, which keep
/// their copies on the same timing.
double meshStaggered(double progress, int index, int count) =>
    (progress + index / count) % 1.0;

/// 0 up to [peak] by [fadeInEnd], held, then down to 0 from [fadeOutStart] to
/// the end of the cycle along [fadeOut]. All but [peak] are fractions of the
/// cycle. Shared with the add-nodes scan rings.
double meshFadeInHoldOut(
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

/// The curve of control points [p], `[x1, y1, x2, y2]`.
Cubic meshCubic(List<double> p) => Cubic(p[0], p[1], p[2], p[3]);

/// One finding arc, [t] of the way through its flight from [startRadius] to
/// [endRadius]: its [radius], its [opacity] and its core's [stroke] at the
/// arc's middle.
typedef MeshArcFrame = ({double radius, double opacity, double stroke});

@visibleForTesting
MeshArcFrame meshArcAt(
  double t, {
  required double startRadius,
  required double endRadius,
}) =>
    (
      radius: lerpDouble(startRadius, endRadius,
          meshCubic(MeshSceneSpec.arcEasing).transform(t))!,
      // The fade-out is linear: the arc's reach is what eases.
      opacity: meshFadeInHoldOut(
        t,
        peak: MeshSceneSpec.arcOpacity,
        fadeInEnd: MeshSceneSpec.arcFadeInEnd,
        fadeOutStart: MeshSceneSpec.arcFadeOutStart,
      ),
      // Linear in time, not in reach: the arc thins as it travels.
      stroke: lerpDouble(
          MeshSceneSpec.arcStrokeStart, MeshSceneSpec.arcStrokeEnd, t)!,
    );

/// How much of an arc's brightness and width is left at [s] across it: 1 at
/// its middle (s = 0), falling to 0 at either tip (s = ±1).
@visibleForTesting
double meshArcTaper(double s) => math
    .pow(math.cos(s * math.pi / 2), MeshSceneSpec.arcTaperExponent)
    .toDouble();

const _arcSpan = MeshSceneSpec.arcSpanDegrees * math.pi / 180;

/// One layer of a finding arc: the outline to fill, and the sweep of colour
/// to fill it with.
typedef MeshArcLayer = ({Path path, SweepGradient gradient});

/// One layer of a finding arc of [radius] round [centre], facing the node:
/// [stroke] wide and [opacity] strong at its middle, narrowing to
/// [tipFraction] of [stroke] and fading to nothing at its tips.
///
/// A filled outline with a sweep of colour over it, rather than the arc
/// stroked in slices: overlapping translucent slices showed as a brighter seam
/// at every join, and a fill is one draw per layer.
@visibleForTesting
MeshArcLayer meshArcLayer(
  Offset centre,
  double radius, {
  required Color color,
  required double opacity,
  required double stroke,
  required double tipFraction,
}) {
  const samples = MeshSceneSpec.arcSamples;
  final outer = <Offset>[];
  final inner = <Offset>[];
  final colors = <Color>[];
  final stops = <double>[];
  for (var k = 0; k <= samples; k++) {
    final s = k / samples * 2 - 1;
    final taper = meshArcTaper(s);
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
/// `MeshSceneSpec.arcBoxSize(endRadius)`, which sits on the
/// controller, facing right, towards the node.
///
/// Each arc is a halo and a core over it, each an [meshArcLayer].
class MeshArcsPainter extends CustomPainter {
  MeshArcsPainter({
    required this.progress,
    required this.color,
    required this.startRadius,
    required this.endRadius,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  /// Just outside the controller's body, and at the node's: the two images'
  /// bodies decide them (`MeshSceneSpec.arcStartRadius`).
  final double startRadius;
  final double endRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    const count = MeshSceneSpec.arcCount;
    for (var i = 0; i < count; i++) {
      final arc = meshArcAt(meshStaggered(progress.value, i, count),
          startRadius: startRadius, endRadius: endRadius);
      if (arc.opacity <= 0) continue;
      // The halo first, the core over it.
      for (final layer in [
        meshArcLayer(
          centre,
          arc.radius,
          color: color,
          opacity: arc.opacity * MeshSceneSpec.arcHaloOpacity,
          stroke: arc.stroke * MeshSceneSpec.arcHaloWidthFactor,
          tipFraction: MeshSceneSpec.arcHaloTipWidthFraction,
        ),
        meshArcLayer(
          centre,
          arc.radius,
          color: color,
          opacity: arc.opacity,
          stroke: arc.stroke,
          tipFraction: MeshSceneSpec.arcTipWidthFraction,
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
  bool shouldRepaint(MeshArcsPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.startRadius != startRadius ||
      old.endRadius != endRadius;
}

/// One dot on a link [linkLength] long, [t] of the way along it: [x] from the
/// link's start, strongest mid-way and gone at either end.
typedef MeshPacketFrame = ({double x, double opacity});

@visibleForTesting
MeshPacketFrame meshPacketAt(double t, {required double linkLength}) => (
      x: linkLength * meshCubic(MeshSceneSpec.packetEasing).transform(t),
      // sin(πt)^0.7: rounder than a plain sine at the ends.
      opacity: math.pow(math.sin(math.pi * t), 0.7).toDouble(),
    );

/// The dots crossing a link [linkLength] long, in a box of
/// `MeshSceneSpec.packetBoxWidth(linkLength)` by `.packetBoxHeight`:
/// the link with room for a dot's disc at either end. Controller to node, or
/// node to controller when [towardsController].
class MeshPacketsPainter extends CustomPainter {
  MeshPacketsPainter({
    required this.progress,
    required this.color,
    required this.linkLength,
    this.towardsController = false,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  /// From the controller's body to the node's: the two images' bodies decide
  /// it (`MeshSceneSpec.linkLength`).
  final double linkLength;
  final bool towardsController;

  @override
  void paint(Canvas canvas, Size size) {
    const count = MeshSceneSpec.packetCount;
    final halo = MeshSceneSpec.packetHaloRadius;
    final y = size.height / 2;
    for (var i = 0; i < count; i++) {
      final packet = meshPacketAt(meshStaggered(progress.value, i, count),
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
              alpha: packet.opacity * MeshSceneSpec.packetHaloOpacity),
      );
      canvas.drawCircle(
        centre,
        MeshSceneSpec.packetRadius,
        Paint()..color = color.withValues(alpha: packet.opacity),
      );
    }
  }

  @override
  bool shouldRepaint(MeshPacketsPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.linkLength != linkLength ||
      old.towardsController != towardsController;
}
