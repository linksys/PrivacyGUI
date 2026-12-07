import 'package:flutter/widgets.dart';
import 'package:lottie/lottie.dart';

/// [count] copies of one Lottie file, each a fraction of a cycle behind the
/// last, all driven by [progress].
///
/// The files under `assets/lottie/add_nodes/` hold one cycle of one shape —
/// one ring, one arc, one dot — over their whole timeline. Copy `i` plays at
/// `(progress + i / count) % 1`, so a repeating [progress] keeps [count] of the
/// shape in flight, evenly spaced, with no keyframes that wrap round.
///
/// Every fill and stroke is painted [color]: the files hold placeholders, so
/// the theme decides the colour and a dark theme needs no file of its own.
///
/// Decorative: it adds nothing to the semantics tree.
class AddNodesLottieLoop extends StatelessWidget {
  const AddNodesLottieLoop({
    super.key,
    required this.asset,
    required this.progress,
    required this.count,
    required this.color,
    required this.width,
    required this.height,
    this.mirrored = false,
  });

  /// The file's asset path, one of `AddNodesMotionAssets`.
  final String asset;

  /// The shared cycle, 0..1. Repeating to animate; held still for a frame.
  final Animation<double> progress;

  final int count;
  final Color color;

  /// The file's own size: the copies are laid out over each other at it.
  final double width;
  final double height;

  /// Plays the file right to left: the dots coming back from the node.
  final bool mirrored;

  @override
  Widget build(BuildContext context) {
    // One set of delegates, shared by every copy.
    final delegates = LottieDelegates(values: [
      ValueDelegate.color(const ['**'], value: color),
      ValueDelegate.strokeColor(const ['**'], value: color),
    ]);
    return ExcludeSemantics(
      child: Transform.flip(
        flipX: mirrored,
        child: SizedBox(
          width: width,
          height: height,
          child: Stack(
            children: [
              for (var i = 0; i < count; i++)
                Positioned.fill(
                  child: Lottie.asset(
                    asset,
                    controller: _PhaseShifted(progress, i / count),
                    delegates: delegates,
                    width: width,
                    height: height,
                    fit: BoxFit.fill,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [parent] a fixed fraction of a cycle ahead, wrapped to 0..1.
class _PhaseShifted extends Animation<double>
    with AnimationWithParentMixin<double> {
  _PhaseShifted(this.parent, this.shift);

  @override
  final Animation<double> parent;
  final double shift;

  @override
  double get value => (parent.value + shift) % 1.0;

  // Equal for the same parent and shift, so a rebuild hands each Lottie the
  // controller it already listens to rather than a new one to swap in.
  @override
  bool operator ==(Object other) =>
      other is _PhaseShifted && other.parent == parent && other.shift == shift;

  @override
  int get hashCode => Object.hash(parent, shift);
}
