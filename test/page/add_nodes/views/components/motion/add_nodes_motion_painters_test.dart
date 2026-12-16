import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart' show GradientRotation;
import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_device_image.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_painters.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_spec.dart';

/// Records the circles, arcs and paths a painter draws, and nothing else.
class _RecordingCanvas implements Canvas {
  final circles = <({Offset centre, double radius, Paint paint})>[];
  final arcs = <({Rect rect, double start, double sweep, Paint paint})>[];
  final paths = <({Path path, Paint paint})>[];

  @override
  void drawPath(Path path, Paint paint) =>
      paths.add((path: path, paint: paint));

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

/// The scene's geometry for two routers of the MX6200's image, the one every
/// node draws today.
const _body = AddNodesRouterArt.mx6200BodyWidthFraction;
final _arcStart = AddNodesJoinSceneSpec.arcStartRadius(_body);
final _arcEnd = AddNodesJoinSceneSpec.arcEndRadius(_body);
final _arcBox = AddNodesJoinSceneSpec.arcBoxSize(_arcEnd);
final _link = AddNodesJoinSceneSpec.linkLength(_body, _body);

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
      expect(
          addNodesArcAt(0, startRadius: _arcStart, endRadius: _arcEnd).radius,
          _arcStart);
      expect(
          addNodesArcAt(1, startRadius: _arcStart, endRadius: _arcEnd).radius,
          closeTo(_arcEnd, 1e-9));
      expect(
          addNodesArcAt(0, startRadius: _arcStart, endRadius: _arcEnd).opacity,
          0);
      expect(
          addNodesArcAt(1, startRadius: _arcStart, endRadius: _arcEnd).opacity,
          closeTo(0, 1e-9));
    });

    test('an arc thins as it travels', () {
      expect(
          addNodesArcAt(0, startRadius: _arcStart, endRadius: _arcEnd).stroke,
          AddNodesJoinSceneSpec.arcStrokeStart);
      expect(
          addNodesArcAt(0.5, startRadius: _arcStart, endRadius: _arcEnd).stroke,
          lessThan(AddNodesJoinSceneSpec.arcStrokeStart));
      expect(
          addNodesArcAt(1, startRadius: _arcStart, endRadius: _arcEnd).stroke,
          closeTo(AddNodesJoinSceneSpec.arcStrokeEnd, 1e-9));
    });

    test('an arc is whole at its middle and gone at its tips', () {
      expect(addNodesArcTaper(0), 1);
      expect(addNodesArcTaper(0.5), allOf(greaterThan(0), lessThan(1)));
      expect(addNodesArcTaper(-0.5), closeTo(addNodesArcTaper(0.5), 1e-12));
      expect(addNodesArcTaper(1), closeTo(0, 1e-9));
    });

    test('a dot crosses the whole link, strongest mid-way', () {
      expect(addNodesPacketAt(0, linkLength: _link).x, 0);
      expect(addNodesPacketAt(1, linkLength: _link).x, closeTo(_link, 1e-9));
      expect(addNodesPacketAt(0, linkLength: _link).opacity, 0);
      expect(
          addNodesPacketAt(0.5, linkLength: _link).opacity, closeTo(1, 1e-9));
      expect(addNodesPacketAt(1, linkLength: _link).opacity, closeTo(0, 1e-9));
    });
  });

  group('each box holds its shape at its widest', () {
    test('every ring, halo and all, fits the rings box in every frame', () {
      // The halo is widest as a ring leaves the controller and the ring is
      // widest as it fades, so no single frame is the widest of both.
      for (var i = 0; i <= 200; i++) {
        final ring = addNodesRingAt(i / 200);
        final reach = ring.diameter / 2 +
            ring.stroke * AddNodesScanRingsSpec.haloWidthFactor / 2;
        expect(reach, lessThanOrEqualTo(AddNodesScanRingsSpec.boxSize / 2),
            reason: 't = ${i / 200}');
      }
    });

    test('the widest arc and its stroke fit the arcs box', () {
      expect(_arcEnd + AddNodesJoinSceneSpec.arcMaxStroke / 2,
          lessThanOrEqualTo(_arcBox / 2));
    });

    test("a dot's disc fits the dots box at either end of the link", () {
      final halo = AddNodesJoinSceneSpec.packetHaloRadius;
      expect(
          halo * 2, lessThanOrEqualTo(AddNodesJoinSceneSpec.packetBoxHeight));
      expect(halo * 2 + _link,
          lessThanOrEqualTo(AddNodesJoinSceneSpec.packetBoxWidth(_link)));
    });
  });

  group('the painters', () {
    test('the rings are concentric: a ripple, a halo and a core each', () {
      final canvas = _RecordingCanvas();
      final box = Size.square(AddNodesScanRingsSpec.boxSize);
      AddNodesRingsPainter(
              progress: const AlwaysStoppedAnimation(0.1), color: _color)
          .paint(canvas, box);
      expect(canvas.circles, hasLength(AddNodesScanRingsSpec.ringCount * 3));
      for (final circle in canvas.circles) {
        expect(circle.centre, box.center(Offset.zero));
      }
      for (var i = 0; i < AddNodesScanRingsSpec.ringCount; i++) {
        final [ripple, halo, core] = canvas.circles.sublist(i * 3, i * 3 + 3);
        expect(ripple.paint.style, PaintingStyle.fill);
        expect(ripple.paint.shader, isNotNull,
            reason: 'light rising to the edge, not a flat fill');
        expect(halo.paint.style, PaintingStyle.stroke);
        expect(core.paint.style, PaintingStyle.stroke);
        expect(halo.paint.strokeWidth, greaterThan(core.paint.strokeWidth));
        expect(halo.paint.color.a, lessThan(core.paint.color.a),
            reason: 'the halo is wider and fainter than the core');
        expect(halo.radius, core.radius);
      }
    });

    test('a ring at the very start of its cycle is not drawn', () {
      final canvas = _RecordingCanvas();
      // Copy 0 sits at t = 0, where it has not faded in.
      AddNodesRingsPainter(
              progress: const AlwaysStoppedAnimation(0), color: _color)
          .paint(canvas, Size.square(AddNodesScanRingsSpec.boxSize));
      // Three circles for each of the others: ripple, halo and core.
      expect(
          canvas.circles, hasLength((AddNodesScanRingsSpec.ringCount - 1) * 3));
    });

    test('the arcs face the node: a slice centred on three o\'clock', () {
      final canvas = _RecordingCanvas();
      final box = Size.square(_arcBox);
      AddNodesArcsPainter(
              progress: const AlwaysStoppedAnimation(0.1),
              color: _color,
              startRadius: _arcStart,
              endRadius: _arcEnd)
          .paint(canvas, box);
      // A halo and a core per copy, one fill each.
      expect(canvas.paths, hasLength(AddNodesJoinSceneSpec.arcCount * 2));
      final centre = box.center(Offset.zero);
      for (final drawn in canvas.paths) {
        final bounds = drawn.path.getBounds();
        expect(bounds.left, greaterThan(centre.dx),
            reason: 'right of the controller, towards the node');
        // A path is held in single precision.
        expect(bounds.center.dy, closeTo(centre.dy, 1e-3),
            reason: 'as far above three o\'clock as below');
        expect(drawn.paint.shader, isNotNull);
      }
    });

    group('one layer of an arc', () {
      const centre = Offset(200, 200);
      const radius = 100.0;
      const stroke = 4.0;
      const span = AddNodesJoinSceneSpec.arcSpanDegrees * math.pi / 180;

      AddNodesArcLayer layer({double opacity = 0.9}) => addNodesArcLayer(
            centre,
            radius,
            color: _color,
            opacity: opacity,
            stroke: stroke,
            tipFraction: 0.35,
          );

      /// The point [offset] out from the arc's centre line, at [s] across it.
      Offset at(double s, double offset) {
        final angle = s * span / 2;
        return centre +
            Offset(math.cos(angle), math.sin(angle)) * (radius + offset);
      }

      test('is widest at its middle and narrows to its tips', () {
        final path = layer().path;
        // 1.8 out from the centre line: inside a 4-wide middle, outside the
        // tips' 1.4.
        expect(path.contains(at(0, 1.8)), isTrue);
        expect(path.contains(at(0, -1.8)), isTrue);
        expect(path.contains(at(0.95, 1.8)), isFalse);
        expect(path.contains(at(-0.95, 1.8)), isFalse);
        expect(path.contains(at(0.95, 0)), isTrue,
            reason: 'still there along its centre line');
      });

      test('ends at the span, on either side of three o\'clock', () {
        final path = layer().path;
        expect(path.contains(at(0.99, 0)), isTrue);
        expect(path.contains(at(1.05, 0)), isFalse);
        expect(path.contains(at(-1.05, 0)), isFalse);
      });

      test('is brightest at its middle and gone at its tips, alike', () {
        final colors = layer(opacity: 0.9).gradient.colors;
        final middle = colors[colors.length ~/ 2];
        expect(middle.a, closeTo(0.9, 1e-3));
        expect(colors.first.a, closeTo(0, 1e-3));
        expect(colors.last.a, closeTo(0, 1e-3));
        for (var k = 0; k < colors.length; k++) {
          expect(colors[k].a, closeTo(colors[colors.length - 1 - k].a, 1e-6),
              reason: 'the two tips taper alike');
        }
      });

      test('its sweep is centred on three o\'clock', () {
        final gradient = layer().gradient;
        expect(gradient.startAngle, 0);
        expect(gradient.endAngle, closeTo(span, 1e-12));
        expect((gradient.transform! as GradientRotation).radians,
            closeTo(-span / 2, 1e-12));
      });
    });

    test('an arc is a halo under a core: wider than the core it sits under',
        () {
      final canvas = _RecordingCanvas();
      // The first copy is painted first: its halo, then its core.
      AddNodesArcsPainter(
              progress: const AlwaysStoppedAnimation(0.1),
              color: _color,
              startRadius: _arcStart,
              endRadius: _arcEnd)
          .paint(canvas, Size.square(_arcBox));
      final halo = canvas.paths[0].path.getBounds();
      final core = canvas.paths[1].path.getBounds();
      expect(halo.width, greaterThan(core.width));
      expect(halo.left, lessThan(core.left));
      expect(halo.right, greaterThan(core.right));
      expect(AddNodesJoinSceneSpec.arcHaloOpacity, lessThan(1),
          reason: 'and fainter');
    });

    test('dots going back to the controller run the mirror of going out', () {
      List<double> xs({required bool back}) {
        final canvas = _RecordingCanvas();
        AddNodesPacketsPainter(
          progress: const AlwaysStoppedAnimation(0.2),
          color: _color,
          linkLength: _link,
          towardsController: back,
        ).paint(
            canvas,
            Size(AddNodesJoinSceneSpec.packetBoxWidth(_link),
                AddNodesJoinSceneSpec.packetBoxHeight));
        return [for (final c in canvas.circles) c.centre.dx];
      }

      final out = xs(back: false);
      final back = xs(back: true);
      // A disc and a dot per copy.
      expect(out, hasLength(AddNodesJoinSceneSpec.packetCount * 2));
      for (var i = 0; i < out.length; i++) {
        expect(
            back[i],
            closeTo(
                AddNodesJoinSceneSpec.packetBoxWidth(_link) - out[i], 1e-9));
      }
    });
  });
}
