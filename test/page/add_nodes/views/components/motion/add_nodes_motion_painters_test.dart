import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_painters.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_spec.dart';

/// Records the circles and arcs a painter draws, and nothing else.
class _RecordingCanvas implements Canvas {
  final circles = <({Offset centre, double radius, Paint paint})>[];
  final arcs = <({Rect rect, double start, double sweep, Paint paint})>[];

  @override
  void drawCircle(Offset c, double radius, Paint paint) =>
      circles.add((centre: c, radius: radius, paint: paint));

  @override
  void drawArc(Rect rect, double startAngle, double sweepAngle, bool useCenter,
          Paint paint) =>
      arcs.add(
          (rect: rect, start: startAngle, sweep: sweepAngle, paint: paint));

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

const _color = Color(0xFF005BC1);

void main() {
  group('the shared timing', () {
    test('copies are spread evenly over a cycle, and wrap round', () {
      expect([for (var i = 0; i < 4; i++) addNodesStaggered(0.5, i, 4)],
          [0.5, 0.75, 0.0, 0.25]);
    });

    test('a fade rises to its peak, holds, and is gone at the end', () {
      double fade(double t) => addNodesFadeInHoldOut(t,
          peak: 0.8, fadeInEnd: 0.1, fadeOutStart: 0.5);
      expect(fade(0), 0);
      expect(fade(0.05), closeTo(0.4, 1e-9));
      expect(fade(0.1), 0.8);
      expect(fade(0.49), 0.8);
      expect(fade(1), closeTo(0, 1e-9));
    });
  });

  group('one ring, arc or dot through its cycle', () {
    test('a ring widens and thins from the controller and fades out', () {
      final first = addNodesRingAt(0);
      final last = addNodesRingAt(1);
      expect(first.diameter, AddNodesScanRingsSpec.startDiameter);
      expect(last.diameter, closeTo(AddNodesScanRingsSpec.endDiameter, 1e-9));
      expect(first.stroke, AddNodesScanRingsSpec.strokeStart);
      expect(last.stroke, AddNodesScanRingsSpec.strokeEnd);
      expect(first.opacity, 0);
      expect(addNodesRingAt(AddNodesScanRingsSpec.fadeInEnd).opacity,
          AddNodesScanRingsSpec.opacity);
      expect(last.opacity, closeTo(0, 1e-9));
    });

    test("an arc leaves the controller's body and reaches the node's", () {
      expect(addNodesArcAt(0).radius, AddNodesJoinSceneSpec.arcStartRadius);
      expect(addNodesArcAt(1).radius,
          closeTo(AddNodesJoinSceneSpec.arcEndRadius, 1e-9));
      expect(addNodesArcAt(0).opacity, 0);
      expect(addNodesArcAt(1).opacity, closeTo(0, 1e-9));
    });

    test('an arc thins as it travels', () {
      expect(addNodesArcAt(0).stroke, AddNodesJoinSceneSpec.arcStrokeStart);
      expect(addNodesArcAt(0.5).stroke,
          lessThan(AddNodesJoinSceneSpec.arcStrokeStart));
      expect(addNodesArcAt(1).stroke,
          closeTo(AddNodesJoinSceneSpec.arcStrokeEnd, 1e-9));
    });

    test('an arc is whole at its middle and gone at its tips', () {
      expect(addNodesArcTaper(0), 1);
      expect(addNodesArcTaper(0.5), allOf(greaterThan(0), lessThan(1)));
      expect(addNodesArcTaper(-0.5), closeTo(addNodesArcTaper(0.5), 1e-12));
      expect(addNodesArcTaper(1), closeTo(0, 1e-9));
    });

    test('a dot crosses the whole link, strongest mid-way', () {
      expect(addNodesPacketAt(0).x, 0);
      expect(addNodesPacketAt(1).x,
          closeTo(AddNodesJoinSceneSpec.linkLength, 1e-9));
      expect(addNodesPacketAt(0).opacity, 0);
      expect(addNodesPacketAt(0.5).opacity, closeTo(1, 1e-9));
      expect(addNodesPacketAt(1).opacity, closeTo(0, 1e-9));
    });
  });

  group('each box holds its shape at its widest', () {
    test('the widest ring and its stroke fit the rings box', () {
      expect(
          AddNodesScanRingsSpec.endDiameter +
              math.max(AddNodesScanRingsSpec.strokeStart,
                  AddNodesScanRingsSpec.strokeEnd),
          lessThanOrEqualTo(AddNodesScanRingsSpec.boxSize));
    });

    test('the widest arc and its stroke fit the arcs box', () {
      expect(
          AddNodesJoinSceneSpec.arcEndRadius +
              AddNodesJoinSceneSpec.arcMaxStroke / 2,
          lessThanOrEqualTo(AddNodesJoinSceneSpec.arcBoxSize / 2));
    });

    test("a dot's disc fits the dots box at either end of the link", () {
      final halo = AddNodesJoinSceneSpec.packetHaloRadius;
      expect(
          halo * 2, lessThanOrEqualTo(AddNodesJoinSceneSpec.packetBoxHeight));
      expect(halo * 2 + AddNodesJoinSceneSpec.linkLength,
          lessThanOrEqualTo(AddNodesJoinSceneSpec.packetBoxWidth));
    });
  });

  group('the painters', () {
    test('the rings are concentric, one fill and one stroke each', () {
      final canvas = _RecordingCanvas();
      final box = Size.square(AddNodesScanRingsSpec.boxSize);
      AddNodesRingsPainter(
              progress: const AlwaysStoppedAnimation(0.1), color: _color)
          .paint(canvas, box);
      expect(canvas.circles, hasLength(AddNodesScanRingsSpec.ringCount * 2));
      for (final circle in canvas.circles) {
        expect(circle.centre, box.center(Offset.zero));
      }
      expect(canvas.circles.where((c) => c.paint.style == PaintingStyle.stroke),
          hasLength(AddNodesScanRingsSpec.ringCount));
    });

    test('a ring at the very start of its cycle is not drawn', () {
      final canvas = _RecordingCanvas();
      // Copy 0 sits at t = 0, where it has not faded in.
      AddNodesRingsPainter(
              progress: const AlwaysStoppedAnimation(0), color: _color)
          .paint(canvas, Size.square(AddNodesScanRingsSpec.boxSize));
      expect(
          canvas.circles, hasLength((AddNodesScanRingsSpec.ringCount - 1) * 2));
    });

    test('the arcs face the node: a slice centred on three o\'clock', () {
      final canvas = _RecordingCanvas();
      AddNodesArcsPainter(
              progress: const AlwaysStoppedAnimation(0.1), color: _color)
          .paint(canvas, Size.square(AddNodesJoinSceneSpec.arcBoxSize));
      // A halo and a core per copy, each in slices.
      expect(
          canvas.arcs,
          hasLength(AddNodesJoinSceneSpec.arcCount *
              2 *
              AddNodesJoinSceneSpec.arcSlices));
      const span = AddNodesJoinSceneSpec.arcSpanDegrees * math.pi / 180;
      final starts = [for (final a in canvas.arcs) a.start];
      final ends = [for (final a in canvas.arcs) a.start + a.sweep];
      expect(starts.reduce(math.min), closeTo(-span / 2, 1e-9));
      expect(ends.reduce(math.max), closeTo(span / 2, 1e-9));
    });

    test('an arc is brightest and widest at its middle, a halo under a core',
        () {
      final canvas = _RecordingCanvas();
      // The first copy is painted first: its halo's slices, then its core's.
      AddNodesArcsPainter(
              progress: const AlwaysStoppedAnimation(0.1), color: _color)
          .paint(canvas, Size.square(AddNodesJoinSceneSpec.arcBoxSize));
      const slices = AddNodesJoinSceneSpec.arcSlices;
      final halo = canvas.arcs.sublist(0, slices);
      final core = canvas.arcs.sublist(slices, slices * 2);
      for (final layer in [halo, core]) {
        final middle = layer[slices ~/ 2];
        final tip = layer.first;
        expect(middle.paint.color.a, greaterThan(tip.paint.color.a));
        expect(middle.paint.strokeWidth, greaterThan(tip.paint.strokeWidth));
        expect(layer.last.paint.color.a, closeTo(tip.paint.color.a, 1e-6),
            reason: 'the two tips taper alike');
      }
      // The halo is wider and fainter than the core it sits under.
      expect(halo[slices ~/ 2].paint.strokeWidth,
          greaterThan(core[slices ~/ 2].paint.strokeWidth));
      expect(halo[slices ~/ 2].paint.color.a,
          lessThan(core[slices ~/ 2].paint.color.a));
    });

    test('dots going back to the controller run the mirror of going out', () {
      List<double> xs({required bool back}) {
        final canvas = _RecordingCanvas();
        AddNodesPacketsPainter(
          progress: const AlwaysStoppedAnimation(0.2),
          color: _color,
          towardsController: back,
        ).paint(
            canvas,
            Size(AddNodesJoinSceneSpec.packetBoxWidth,
                AddNodesJoinSceneSpec.packetBoxHeight));
        return [for (final c in canvas.circles) c.centre.dx];
      }

      final out = xs(back: false);
      final back = xs(back: true);
      // A disc and a dot per copy.
      expect(out, hasLength(AddNodesJoinSceneSpec.packetCount * 2));
      for (var i = 0; i < out.length; i++) {
        expect(back[i],
            closeTo(AddNodesJoinSceneSpec.packetBoxWidth - out[i], 1e-9));
      }
    });
  });
}
