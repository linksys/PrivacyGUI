import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_spec.dart';

import '../../../../../../tool/add_nodes_motion/lottie_compositions.dart';

/// The Lottie files under `assets/lottie/add_nodes/` are written from
/// `add_nodes_motion_spec.dart` by `tool/add_nodes_motion/generate.dart`, and
/// the widgets lay them out by the same spec. A spec change without the files
/// written again would play the old motion in a box sized for the new one.
void main() {
  const regenerate = 'run: fvm dart run tool/add_nodes_motion/generate.dart';

  test('every file is committed as the spec builds it', () {
    final built = buildAddNodesCompositions();
    expect(built.keys, unorderedEquals(AddNodesMotionAssets.all));
    for (final MapEntry(key: path, value: composition) in built.entries) {
      final file = File(path);
      expect(file.existsSync(), isTrue,
          reason: '$path is missing; $regenerate');
      expect(jsonDecode(file.readAsStringSync()),
          jsonDecode(jsonEncode(composition)),
          reason: '$path differs from the spec; $regenerate');
    }
  });

  test('each file plays, at the size and length the widgets expect', () async {
    final expected = {
      AddNodesMotionAssets.scanRing: (
        AddNodesScanRingsSpec.compositionSize,
        AddNodesScanRingsSpec.compositionSize,
        AddNodesScanRingsSpec.cycleMs,
      ),
      AddNodesMotionAssets.searchArc: (
        AddNodesJoinSceneSpec.arcCompositionSize,
        AddNodesJoinSceneSpec.arcCompositionSize,
        AddNodesJoinSceneSpec.arcCycleMs,
      ),
      // One cycle of the handover's: the arriving beat plays the same file
      // over its own, longer cycle.
      AddNodesMotionAssets.packet: (
        AddNodesJoinSceneSpec.packetCompositionWidth,
        AddNodesJoinSceneSpec.packetCompositionHeight,
        AddNodesJoinSceneSpec.handoverCycleMs,
      ),
    };
    for (final MapEntry(key: path, value: (width, height, ms))
        in expected.entries) {
      final composition =
          await LottieComposition.fromBytes(File(path).readAsBytesSync());
      expect(composition.bounds.width, width, reason: path);
      expect(composition.bounds.height, height, reason: path);
      // Whole frames at 60 fps: within one of the spec's length.
      expect(composition.duration.inMilliseconds, closeTo(ms, 17),
          reason: path);
    }
  });

  test('every file is in the directory', () {
    for (final path in AddNodesMotionAssets.all) {
      expect(path, startsWith('${AddNodesMotionAssets.directory}/'));
    }
  });

  test('the directory is bundled as assets', () {
    expect(File('pubspec.yaml').readAsStringSync(),
        contains('- ${AddNodesMotionAssets.directory}/'));
  });
}
