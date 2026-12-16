import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:privacy_gui/page/add_nodes/views/components/add_nodes_light_colors.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_device_image.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_painters.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_spec.dart';

/// The controller adding a node: the controller on the left, one node on the
/// right standing for every node of the session, playing [beat].
///
/// Kept mounted across beats, so each change plays as a change. Finding to
/// handing over is the contact — the node turns solid as the link draws to it;
/// a beat to an ending plays the ending once and holds its last frame. Handing
/// over plays the contact too when it is the scene's first beat: PnP's session
/// comes to it from the scan rings, and the contact is the moment it found a
/// node.
///
/// The arcs and the dots loop on their own controllers
/// (`add_nodes_motion_painters.dart`); the router images, their lights, the
/// link, the fade of the node and the check follow the beat. The lights keep
/// the product's colours, the light guide's (`AddNodesLightColors`), in either
/// theme.
///
/// With animations turned off (`MediaQuery.disableAnimations`) every beat holds
/// one frame: the arcs and dots spread mid-flight, the lights full, the
/// contact and the ending already played.
///
/// Decorative: the screen around it says the same in words.
class AddNodesJoinScene extends StatefulWidget {
  const AddNodesJoinScene({
    super.key,
    required this.beat,
    required this.controller,
    required this.node,
  }) : assert(beat == AddNodesMotion.finding ||
            beat == AddNodesMotion.handingOver ||
            beat == AddNodesMotion.arriving ||
            beat == AddNodesMotion.added ||
            beat == AddNodesMotion.someAdded ||
            beat == AddNodesMotion.noneAdded);

  /// One of the scene's beats or endings (`AddNodesMotion.isScene`).
  final AddNodesMotion beat;

  /// The controller, as its own model draws it.
  final AddNodesRouterArt controller;

  /// The node: one router standing for every node of the session, drawn as
  /// the first of them whose model the session learnt (#2120), or as a node of
  /// no known model until then.
  final AddNodesRouterArt node;

  /// For tests: the node image's [Opacity], which says whether it was found.
  static const nodeKey = ValueKey('add-nodes-join-scene-node');

  @override
  State<AddNodesJoinScene> createState() => _AddNodesJoinSceneState();
}

class _AddNodesJoinSceneState extends State<AddNodesJoinScene>
    with TickerProviderStateMixin {
  static const _contactTotalMs =
      AddNodesJoinSceneSpec.contactMs + AddNodesJoinSceneSpec.packetsInMs;
  static final _endingTotalMs = [
    AddNodesJoinSceneSpec.badgePopMs,
    AddNodesJoinSceneSpec.flashMs,
    AddNodesJoinSceneSpec.withdrawMs,
    AddNodesJoinSceneSpec.packetsOutMs,
  ].reduce(math.max);

  static const _standard = Cubic(0.2, 0, 0, 1);
  static const _decelerate = Cubic(0, 0, 0.2, 1);

  late final _arcs = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: AddNodesJoinSceneSpec.arcCycleMs));
  late final _packets =
      AnimationController(vsync: this, duration: _packetCycle(widget.beat));
  late final _light = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: AddNodesJoinSceneSpec.ledPulseMs));
  late final _contact = AnimationController(
      vsync: this, duration: const Duration(milliseconds: _contactTotalMs));
  late final _ending = AnimationController(
      vsync: this, duration: Duration(milliseconds: _endingTotalMs));

  bool _still = false;
  bool _entered = false;

  /// Whether a link has been drawn: an ending after finding has none to keep
  /// or withdraw, and its node was never found, so it stays faded.
  bool _linked = false;

  /// The beat an ending came from, which its first frames carry on: the
  /// dots' direction, and the dashes of a link being withdrawn.
  AddNodesMotion? _beforeEnding;

  static Duration _packetCycle(AddNodesMotion beat) => Duration(
      milliseconds: beat == AddNodesMotion.handingOver
          ? AddNodesJoinSceneSpec.handoverCycleMs
          : AddNodesJoinSceneSpec.arriveCycleMs);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (!_entered) {
      _entered = true;
      _enter(from: null, to: widget.beat);
    }
    _syncLoops();
  }

  @override
  void didUpdateWidget(AddNodesJoinScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.beat != widget.beat) {
      _enter(from: oldWidget.beat, to: widget.beat);
    }
  }

  void _enter({required AddNodesMotion? from, required AddNodesMotion to}) {
    if (to == AddNodesMotion.handingOver) {
      if (from != AddNodesMotion.handingOver) _play(_contact);
    } else if (to != AddNodesMotion.finding) {
      _contact.value = 1;
    }
    if (to == AddNodesMotion.handingOver || to == AddNodesMotion.arriving) {
      _linked = true;
    } else if (from == null && to.isEnding) {
      // Mounted at its ending: nothing to say whether there was a link, and
      // an ending with none would hide what it is ending.
      _linked = to != AddNodesMotion.noneAdded;
    }
    if (to.isEnding) {
      _beforeEnding = from;
      _play(_ending);
    } else {
      final cycle = _packetCycle(to);
      if (_packets.duration != cycle) {
        _packets.duration = cycle;
        if (_packets.isAnimating) _packets.repeat();
      }
    }
  }

  /// Plays a one-off from its start, or jumps to its end when held still.
  void _play(AnimationController controller) {
    if (_still) {
      controller.value = 1;
    } else {
      controller.forward(from: 0);
    }
  }

  /// Runs the loops, or holds each at a frame that shows it spread out.
  void _syncLoops() {
    for (final (controller, stillAt) in [
      (_arcs, 0.5 / AddNodesJoinSceneSpec.arcCount),
      (_packets, 0.5 / AddNodesJoinSceneSpec.packetCount),
      // Mid-cycle: the pulse at its brightest.
      (_light, 0.5),
    ]) {
      if (_still) {
        controller.stop();
        controller.value = stillAt;
      } else if (!controller.isAnimating) {
        controller.repeat();
      }
    }
    if (_still) {
      if (_contact.isAnimating) _contact.value = 1;
      if (_ending.isAnimating) _ending.value = 1;
    }
  }

  @override
  void dispose() {
    _arcs.dispose();
    _packets.dispose();
    _light.dispose();
    _contact.dispose();
    _ending.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final beat = widget.beat;
    const size = AddNodesJoinSceneSpec.deviceSize;
    final arcStart = AddNodesJoinSceneSpec.arcStartRadius(
        widget.controller.bodyWidthFraction);
    final arcEnd =
        AddNodesJoinSceneSpec.arcEndRadius(widget.node.bodyWidthFraction);
    final arcBox = AddNodesJoinSceneSpec.arcBoxSize(arcEnd);
    final controllerArt = widget.controller;
    final nodeArt = widget.node;
    final linkStart =
        AddNodesJoinSceneSpec.linkStartX(controllerArt.bodyWidthFraction);
    final linkLength = AddNodesJoinSceneSpec.linkLength(
        controllerArt.bodyWidthFraction, nodeArt.bodyWidthFraction);
    final packetWidth = AddNodesJoinSceneSpec.packetBoxWidth(linkLength);
    final packetHeight = AddNodesJoinSceneSpec.packetBoxHeight;
    final top = AddNodesJoinSceneSpec.centerY - size / 2;

    // Built once per beat, not per frame: each painter repaints as its own
    // controller moves, and the same instance on every tick is one Flutter
    // skips.
    final arcs = CustomPaint(
      size: Size.square(arcBox),
      painter: AddNodesArcsPainter(
        progress: _arcs,
        color: scheme.primary,
        startRadius: arcStart,
        endRadius: arcEnd,
      ),
    );
    final packets = CustomPaint(
      size: Size(packetWidth, packetHeight),
      painter: AddNodesPacketsPainter(
        progress: _packets,
        color: scheme.primary,
        linkLength: linkLength,
        towardsController: beat == AddNodesMotion.arriving ||
            (beat.isEnding && _beforeEnding == AddNodesMotion.arriving),
      ),
    );
    final controllerImage = Image(
        image: controllerArt.motion,
        width: size,
        height: size,
        fit: BoxFit.contain);
    final nodeImage = Image(
        image: nodeArt.motion, width: size, height: size, fit: BoxFit.contain);

    return ExcludeSemantics(
      child: FittedBox(
        // Shrinks on a narrow screen, never grows past its tuned size.
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: AddNodesJoinSceneSpec.width,
          height: AddNodesJoinSceneSpec.height,
          child: AnimatedBuilder(
            animation: Listenable.merge([_contact, _ending, _light]),
            builder: (context, _) {
              final f = _frame(beat);
              return Stack(
                // Unclipped, so nothing drawn near the scene's edge, an arc's
                // stroke included, is ever cut flat.
                clipBehavior: Clip.none,
                children: [
                  if (f.arcsOpacity > 0.001)
                    Positioned(
                      left: AddNodesJoinSceneSpec.controllerX - arcBox / 2,
                      top: AddNodesJoinSceneSpec.centerY - arcBox / 2,
                      child: Opacity(opacity: f.arcsOpacity, child: arcs),
                    ),
                  if (f.link != null)
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _LinkPainter(
                          link: f.link!,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  if (f.packetsOpacity > 0.001)
                    Positioned(
                      left: linkStart - AddNodesJoinSceneSpec.packetHaloRadius,
                      top: AddNodesJoinSceneSpec.centerY - packetHeight / 2,
                      child: Opacity(opacity: f.packetsOpacity, child: packets),
                    ),
                  Positioned(
                    left: AddNodesJoinSceneSpec.controllerX - size / 2,
                    top: top,
                    child: controllerImage,
                  ),
                  Positioned(
                    left: AddNodesJoinSceneSpec.nodeX - size / 2,
                    top: top,
                    child: Opacity(
                      key: AddNodesJoinScene.nodeKey,
                      opacity: f.nodeOpacity,
                      child: nodeImage,
                    ),
                  ),
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _LightsPainter(
                        // Each light where its own image has it.
                        controllerLight: Offset(
                            AddNodesJoinSceneSpec.controllerX -
                                size / 2 +
                                controllerArt.ledX * size,
                            top + controllerArt.ledY * size),
                        nodeLight: Offset(
                            AddNodesJoinSceneSpec.nodeX -
                                size / 2 +
                                nodeArt.ledX * size,
                            top + nodeArt.ledY * size),
                        nodeColor: _lightColor(f.nodeLight),
                        nodeStrength: f.nodePulsing ? _pulse() : 1,
                        badgeCentre: Offset(
                            AddNodesJoinSceneSpec.nodeX +
                                AddNodesJoinSceneSpec.bodyHalfWidth(
                                    nodeArt.bodyWidthFraction) +
                                AddNodesJoinSceneSpec.badgeOffsetX,
                            top + size * AddNodesJoinSceneSpec.badgeY),
                        badgeRadius: f.badgeRadius,
                        badgeColor: scheme.primary,
                        checkColor: scheme.onPrimary,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// The light's strength now: 0.3 up to full and back, once a pulse.
  double _pulse() => _still
      ? 1
      : 0.3 + 0.7 * (0.5 - 0.5 * math.cos(2 * math.pi * _light.value));

  static Color _lightColor(_Light light) => switch (light) {
        _Light.blue => AddNodesLightColors.blue,
        _Light.white => AddNodesLightColors.white,
        _Light.yellow => AddNodesLightColors.yellow,
      };

  /// Everything the beat draws at this moment.
  _Frame _frame(AddNodesMotion beat) {
    final contactMs = _contact.value * _contactTotalMs;
    final contact = _standard.transform(
        (contactMs / AddNodesJoinSceneSpec.contactMs).clamp(0.0, 1.0));
    final packetsIn = ((contactMs - AddNodesJoinSceneSpec.contactMs) /
            AddNodesJoinSceneSpec.packetsInMs)
        .clamp(0.0, 1.0);
    final endingMs = _ending.value * _endingTotalMs;
    double since(int ms) => (endingMs / ms).clamp(0.0, 1.0);
    final packetsOut =
        _linked ? 1 - since(AddNodesJoinSceneSpec.packetsOutMs) : 0.0;
    const faded = AddNodesJoinSceneSpec.ghostOpacity;
    final linkStart =
        AddNodesJoinSceneSpec.linkStartX(widget.controller.bodyWidthFraction);
    final linkEnd =
        AddNodesJoinSceneSpec.linkEndX(widget.node.bodyWidthFraction);
    final y = AddNodesJoinSceneSpec.centerY;

    _LinkLine solid({double opacity = AddNodesJoinSceneSpec.linkOpacity}) =>
        _LinkLine(linkStart, linkEnd, y, opacity: opacity, dashed: false);

    switch (beat) {
      case AddNodesMotion.finding:
        return _Frame(
          arcsOpacity: 1,
          nodeOpacity: faded,
          nodeLight: _Light.blue,
        );
      case AddNodesMotion.handingOver:
        return _Frame(
          arcsOpacity: 1 - contact,
          link: contact > 0.001
              ? _LinkLine(
                  linkStart, lerpDouble(linkStart, linkEnd, contact)!, y,
                  opacity: AddNodesJoinSceneSpec.linkOpacity, dashed: true)
              : null,
          packetsOpacity: packetsIn,
          nodeOpacity: lerpDouble(faded, 1, contact)!,
          nodeLight: _Light.white,
        );
      case AddNodesMotion.arriving:
        return _Frame(
          link: solid(),
          packetsOpacity: 1,
          nodeOpacity: 1,
          nodeLight: _Light.white,
        );
      case AddNodesMotion.added:
        return _Frame(
          // Flares once, then settles.
          link: solid(
              opacity: lerpDouble(
                  math.min(1, AddNodesJoinSceneSpec.linkOpacity + 0.5),
                  AddNodesJoinSceneSpec.linkOpacity,
                  _decelerate
                      .transform(since(AddNodesJoinSceneSpec.flashMs)))!),
          packetsOpacity: packetsOut,
          nodeOpacity: 1,
          nodeLight: _Light.white,
          nodePulsing: false,
          badgeRadius: AddNodesJoinSceneSpec.badgeRadius *
              math.max(
                  0, _easeOutBack(since(AddNodesJoinSceneSpec.badgePopMs))),
        );
      case AddNodesMotion.someAdded:
        return _Frame(
          link: _linked ? solid() : null,
          packetsOpacity: packetsOut,
          nodeOpacity: _linked ? 1 : faded,
          nodeLight: _Light.yellow,
        );
      case AddNodesMotion.noneAdded:
        // Drawn back into the node.
        final left = 1 - since(AddNodesJoinSceneSpec.withdrawMs);
        return _Frame(
          link: _linked && left > 0.001
              ? _LinkLine(lerpDouble(linkEnd, linkStart, left)!, linkEnd, y,
                  opacity: AddNodesJoinSceneSpec.linkOpacity * left,
                  dashed: _beforeEnding == AddNodesMotion.handingOver)
              : null,
          packetsOpacity: packetsOut,
          nodeOpacity: _linked ? 1 : faded,
          nodeLight: _Light.yellow,
        );
      case AddNodesMotion.spinner || AddNodesMotion.scanRings:
        throw ArgumentError.value(beat, 'beat', 'not a beat of the scene');
    }
  }

  /// Overshoots a little before it settles: the check pops in.
  static double _easeOutBack(double t) {
    const c1 = 1.70158;
    const c3 = c1 + 1;
    return 1 + c3 * math.pow(t - 1, 3) + c1 * math.pow(t - 1, 2);
  }
}

enum _Light { blue, white, yellow }

class _Frame {
  const _Frame({
    this.arcsOpacity = 0,
    this.link,
    this.packetsOpacity = 0,
    required this.nodeOpacity,
    required this.nodeLight,
    this.nodePulsing = true,
    this.badgeRadius = 0,
  });

  final double arcsOpacity;
  final _LinkLine? link;
  final double packetsOpacity;
  final double nodeOpacity;
  final _Light nodeLight;
  final bool nodePulsing;
  final double badgeRadius;
}

class _LinkLine {
  const _LinkLine(this.startX, this.endX, this.y,
      {required this.opacity, required this.dashed});

  final double startX;
  final double endX;
  final double y;
  final double opacity;
  final bool dashed;

  @override
  bool operator ==(Object other) =>
      other is _LinkLine &&
      other.startX == startX &&
      other.endX == endX &&
      other.y == y &&
      other.opacity == opacity &&
      other.dashed == dashed;

  @override
  int get hashCode => Object.hash(startX, endX, y, opacity, dashed);
}

/// The line between the two routers.
class _LinkPainter extends CustomPainter {
  const _LinkPainter({required this.link, required this.color});

  final _LinkLine link;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: color.a * link.opacity)
      ..strokeWidth = AddNodesJoinSceneSpec.linkStroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    if (!link.dashed) {
      canvas.drawLine(
          Offset(link.startX, link.y), Offset(link.endX, link.y), paint);
      return;
    }
    const dash = AddNodesJoinSceneSpec.linkDash;
    const step = dash + AddNodesJoinSceneSpec.linkGap;
    for (var x = link.startX; x < link.endX; x += step) {
      canvas.drawLine(Offset(x, link.y),
          Offset(math.min(x + dash, link.endX), link.y), paint);
    }
  }

  @override
  bool shouldRepaint(_LinkPainter old) =>
      old.link != link || old.color != color;
}

/// Both routers' lights, and the check on an added node.
class _LightsPainter extends CustomPainter {
  const _LightsPainter({
    required this.controllerLight,
    required this.nodeLight,
    required this.nodeColor,
    required this.nodeStrength,
    required this.badgeCentre,
    required this.badgeRadius,
    required this.badgeColor,
    required this.checkColor,
  });

  final Offset controllerLight;
  final Offset nodeLight;
  final Color nodeColor;
  final double nodeStrength;
  final Offset badgeCentre;
  final double badgeRadius;
  final Color badgeColor;
  final Color checkColor;

  @override
  void paint(Canvas canvas, Size size) {
    // The controller is on the mesh: steady white.
    _light(canvas, controllerLight, AddNodesLightColors.white, 1);
    // The node's light is real even before it is found, so it shows at full
    // strength over the faded body.
    _light(canvas, nodeLight, nodeColor, nodeStrength);
    if (badgeRadius > 0.01) _badge(canvas);
  }

  void _light(Canvas canvas, Offset centre, Color color, double strength) {
    const r = AddNodesJoinSceneSpec.ledRadius;
    final tint = color.withValues(alpha: strength);
    // The glow: the light itself, blurred.
    canvas.drawCircle(
      centre,
      r,
      Paint()
        ..color = tint
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, r * 2),
    );
    canvas.drawCircle(centre, r, Paint()..color = tint);
    const ring = Color(AddNodesJoinSceneSpec.ledRing);
    canvas.drawCircle(
      centre,
      r,
      Paint()
        ..color = ring.withValues(alpha: ring.a * strength * 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75,
    );
  }

  void _badge(Canvas canvas) {
    final r = badgeRadius;
    final c = badgeCentre;
    canvas.drawCircle(c, r, Paint()..color = badgeColor);
    final check = Path()
      ..moveTo(c.dx - r * 0.45, c.dy + r * 0.02)
      ..lineTo(c.dx - r * 0.12, c.dy + r * 0.34)
      ..lineTo(c.dx + r * 0.48, c.dy - r * 0.3);
    canvas.drawPath(
      check,
      Paint()
        ..color = checkColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, r * 0.22)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_LightsPainter old) =>
      old.nodeColor != nodeColor ||
      old.nodeStrength != nodeStrength ||
      old.badgeRadius != badgeRadius ||
      old.badgeColor != badgeColor ||
      old.checkColor != checkColor ||
      old.controllerLight != controllerLight ||
      old.nodeLight != nodeLight ||
      old.badgeCentre != badgeCentre;
}
