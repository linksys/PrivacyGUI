/// Builds the add-nodes motion's Lottie files from `AddNodesScanRingsSpec`
/// and `AddNodesJoinSceneSpec`.
///
/// Each file is one loop cycle of one shape — a ring, an arc, a dot — over the
/// whole of its timeline; the widgets play several copies of it, staggered.
/// Colours are placeholders: the widgets paint every fill and stroke in the
/// theme's primary colour at runtime, so the files hold no theme.
///
/// Kept apart from `generate.dart`, which writes the files, so that
/// `add_nodes_motion_assets_test.dart` can build the same JSON and compare it
/// with what is committed.
library;

import 'dart:math' as math;

import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_spec.dart';

const _fps = 60;
const _linear = [0.0, 0.0, 1.0, 1.0];
const _fadeOut = [0.33, 0.0, 0.67, 1.0];

/// A placeholder white; see the library comment.
const _placeholderColor = [1, 1, 1, 1];

/// Every file, keyed by its asset path.
Map<String, Map<String, Object?>> buildAddNodesCompositions() => {
      AddNodesMotionAssets.scanRing: buildScanRing(),
      AddNodesMotionAssets.searchArc: buildSearchArc(),
      AddNodesMotionAssets.packet: buildPacket(),
    };

/// One scan ring, centred in its square.
Map<String, Object?> buildScanRing() {
  final frames = _frames(AddNodesScanRingsSpec.cycleMs);
  final size = AddNodesScanRingsSpec.compositionSize;
  const start = AddNodesScanRingsSpec.startDiameter;
  const end = AddNodesScanRingsSpec.endDiameter;

  return _composition(
    name: 'add-nodes-scan-ring',
    frames: frames,
    width: size,
    height: size,
    layers: [
      _shapeLayer(
        name: 'ring',
        frames: frames,
        position: [size / 2, size / 2],
        opacity: _fadeInHoldOut(
          frames: frames,
          peak: AddNodesScanRingsSpec.opacity,
          fadeInEnd: AddNodesScanRingsSpec.fadeInEnd,
          fadeOutStart: AddNodesScanRingsSpec.fadeOutStart,
          fadeOutEasing: _fadeOut,
        ),
        groups: [
          _group('ring', [
            _ellipse(
              size: _animated([
                _Key(0, [start, start], AddNodesScanRingsSpec.easing),
                _Key(frames, [end, end]),
              ]),
            ),
            _stroke(
              name: 'ring-stroke',
              width: _animated([
                _Key(0, [AddNodesScanRingsSpec.strokeStart], _linear),
                _Key(frames, [AddNodesScanRingsSpec.strokeEnd]),
              ]),
            ),
            _fill(
                name: 'ring-fill', opacity: AddNodesScanRingsSpec.fillOpacity),
          ]),
        ],
      ),
    ],
  );
}

/// One arc of the finding beat: a slice of a widening circle centred on the
/// controller, facing the node.
///
/// Lottie draws an ellipse from its top, clockwise, so the slice around three
/// o'clock is the trim from `90° - span / 2` to `90° + span / 2`, as fractions
/// of the whole turn.
Map<String, Object?> buildSearchArc() {
  final frames = _frames(AddNodesJoinSceneSpec.arcCycleMs);
  final r0 = AddNodesJoinSceneSpec.arcStartRadius;
  final r1 = AddNodesJoinSceneSpec.arcEndRadius;
  final size = AddNodesJoinSceneSpec.arcCompositionSize;
  const halfSpan = AddNodesJoinSceneSpec.arcSpanDegrees / 2;

  return _composition(
    name: 'add-nodes-search-arc',
    frames: frames,
    width: size,
    height: size,
    layers: [
      _shapeLayer(
        name: 'arc',
        frames: frames,
        position: [size / 2, size / 2],
        // The fade-out is linear: the arc's reach is what eases.
        opacity: _fadeInHoldOut(
          frames: frames,
          peak: AddNodesJoinSceneSpec.arcOpacity,
          fadeInEnd: AddNodesJoinSceneSpec.arcFadeInEnd,
          fadeOutStart: AddNodesJoinSceneSpec.arcFadeOutStart,
          fadeOutEasing: _linear,
        ),
        groups: [
          _group('arc', [
            _ellipse(
              size: _animated([
                _Key(0, [r0 * 2, r0 * 2], AddNodesJoinSceneSpec.arcEasing),
                _Key(frames, [r1 * 2, r1 * 2]),
              ]),
            ),
            {
              'ty': 'tm',
              'nm': 'arc-trim',
              's': _static(_round((90 - halfSpan) / 360 * 100)),
              'e': _static(_round((90 + halfSpan) / 360 * 100)),
              'o': _static(0),
              'm': 1,
            },
            _stroke(
              name: 'arc-stroke',
              width: _static(AddNodesJoinSceneSpec.arcStroke),
            ),
          ]),
        ],
      ),
    ],
  );
}

/// One dot crossing the link, controller to node, with a faint disc around
/// it. Strongest mid-way, gone at either end.
Map<String, Object?> buildPacket() {
  final frames = _frames(AddNodesJoinSceneSpec.handoverCycleMs);
  const core = AddNodesJoinSceneSpec.packetRadius;
  final halo = AddNodesJoinSceneSpec.packetHaloRadius;
  final length = AddNodesJoinSceneSpec.linkLength;
  final width = AddNodesJoinSceneSpec.packetCompositionWidth;
  final height = AddNodesJoinSceneSpec.packetCompositionHeight;
  final y = height / 2;
  const easing = AddNodesJoinSceneSpec.packetEasing;

  Map<String, Object?> travel() => _animated([
        _Key(0, [halo, y], easing),
        _Key(frames, [halo + length, y]),
      ]);

  // sin(πt)^0.7, sampled: rounder than a plain sine at the ends.
  const samples = 10;
  final opacity = _animated([
    for (var i = 0; i <= samples; i++)
      _Key(
        frames * i / samples,
        [math.pow(math.sin(math.pi * i / samples), 0.7) * 100],
        i < samples ? _linear : null,
      ),
  ]);

  return _composition(
    name: 'add-nodes-packet',
    frames: frames,
    width: width,
    height: height,
    layers: [
      _shapeLayer(
        name: 'packet',
        frames: frames,
        position: [0, 0],
        opacity: opacity,
        // Drawn top first: the dot over its disc.
        groups: [
          _group('packet-core', [
            _ellipse(size: _static([core * 2, core * 2]), position: travel()),
            _fill(name: 'packet-core', opacity: 1),
          ]),
          _group('packet-halo', [
            _ellipse(size: _static([halo * 2, halo * 2]), position: travel()),
            _fill(
                name: 'packet-halo',
                opacity: AddNodesJoinSceneSpec.packetHaloOpacity),
          ]),
        ],
      ),
    ],
  );
}

// -----------------------------------------------------------------------------
// Lottie building blocks
// -----------------------------------------------------------------------------

int _frames(int ms) => math.max(12, (ms / 1000 * _fps).round());

double _round(num v) => (v * 1000).round() / 1000;

/// A keyframe at [t] frames; [easing] is the curve to the next one.
class _Key {
  final num t;
  final List<num> value;
  final List<double>? easing;
  const _Key(this.t, this.value, [this.easing]);
}

Map<String, Object?> _static(Object value) =>
    {'a': 0, 'k': value is List<num> ? value.map(_round).toList() : value};

Map<String, Object?> _animated(List<_Key> keys) => {
      'a': 1,
      'k': [
        for (var i = 0; i < keys.length; i++)
          {
            't': _round(keys[i].t),
            's': keys[i].value.map(_round).toList(),
            if (i < keys.length - 1)
              ...() {
                final e = keys[i].easing ?? _linear;
                final d = keys[i].value.length;
                return {
                  'o': {
                    'x': List.filled(d, e[0]),
                    'y': List.filled(d, e[1]),
                  },
                  'i': {
                    'x': List.filled(d, e[2]),
                    'y': List.filled(d, e[3]),
                  },
                };
              }(),
          },
      ],
    };

/// 0 → [peak] by [fadeInEnd], held, then → 0 from [fadeOutStart] to the end.
Map<String, Object?> _fadeInHoldOut({
  required int frames,
  required double peak,
  required double fadeInEnd,
  required double fadeOutStart,
  required List<double> fadeOutEasing,
}) {
  final fadeIn = (fadeInEnd * frames).round();
  final fadeOut = math.max(fadeIn, (fadeOutStart * frames).round());
  final top = peak * 100;
  return _animated([
    if (fadeIn > 0) _Key(0, [0], _linear),
    _Key(fadeIn, [top], fadeOut > fadeIn ? _linear : fadeOutEasing),
    if (fadeOut > fadeIn) _Key(fadeOut, [top], fadeOutEasing),
    _Key(frames, [0]),
  ]);
}

Map<String, Object?> _composition({
  required String name,
  required int frames,
  required int width,
  required int height,
  required List<Map<String, Object?>> layers,
}) =>
    {
      'v': '5.9.0',
      'fr': _fps,
      'ip': 0,
      'op': frames,
      'w': width,
      'h': height,
      'nm': name,
      'ddd': 0,
      'assets': <Object>[],
      'layers': [
        for (final (i, layer) in layers.indexed) {'ind': i + 1, ...layer},
      ],
      'markers': <Object>[],
    };

Map<String, Object?> _shapeLayer({
  required String name,
  required int frames,
  required List<num> position,
  required Map<String, Object?> opacity,
  required List<Map<String, Object?>> groups,
}) =>
    {
      'ddd': 0,
      'ty': 4,
      'nm': name,
      'sr': 1,
      'ks': {
        'o': opacity,
        'r': _static(0),
        'p': _static([...position, 0]),
        'a': _static([0, 0, 0]),
        's': _static([100, 100, 100]),
      },
      'ao': 0,
      'shapes': groups,
      'ip': 0,
      'op': frames,
      'st': 0,
      'bm': 0,
    };

Map<String, Object?> _group(String name, List<Map<String, Object?>> items) => {
      'ty': 'gr',
      'nm': name,
      'it': [
        ...items,
        {
          'ty': 'tr',
          'p': _static([0, 0]),
          'a': _static([0, 0]),
          's': _static([100, 100]),
          'r': _static(0),
          'o': _static(100),
          'sk': _static(0),
          'sa': _static(0),
        },
      ],
      'np': items.length,
      'cix': 2,
      'bm': 0,
    };

Map<String, Object?> _ellipse({
  required Map<String, Object?> size,
  Map<String, Object?>? position,
}) =>
    {
      'ty': 'el',
      'nm': 'path',
      'd': 1,
      'p': position ?? _static([0, 0]),
      's': size,
    };

Map<String, Object?> _stroke({
  required String name,
  required Map<String, Object?> width,
}) =>
    {
      'ty': 'st',
      'nm': name,
      'c': _static(_placeholderColor),
      'o': _static(100),
      'w': width,
      'lc': 2,
      'lj': 2,
      'bm': 0,
    };

Map<String, Object?> _fill({required String name, required double opacity}) => {
      'ty': 'fl',
      'nm': name,
      'c': _static(_placeholderColor),
      'o': _static(_round(opacity * 100)),
      'r': 1,
      'bm': 0,
    };
