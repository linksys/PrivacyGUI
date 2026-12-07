import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_lottie_loop.dart';
import 'package:privacy_gui/page/add_nodes/views/components/motion/add_nodes_motion_spec.dart';

/// The controller sending out rings while the router looks for any node in
/// range: the waiting motion of a `Scan()`, and of PnP's `Start()` until it
/// finds one.
///
/// The rings are a Lottie file (`AddNodesMotionAssets.scanRing`) played
/// [AddNodesScanRingsSpec.ringCount] times over, staggered; the router image
/// is Flutter's, so it is whatever model the page shows. The image breathes
/// once per ring cycle.
///
/// With animations turned off (`MediaQuery.disableAnimations`) it holds one
/// frame: every ring mid-flight, the image at rest.
class AddNodesScanRings extends StatefulWidget {
  const AddNodesScanRings({super.key, required this.device});

  /// The controller's image.
  final ImageProvider device;

  @override
  State<AddNodesScanRings> createState() => _AddNodesScanRingsState();
}

class _AddNodesScanRingsState extends State<AddNodesScanRings>
    with SingleTickerProviderStateMixin {
  late final AnimationController _cycle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: AddNodesScanRingsSpec.cycleMs),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _cycle.stop();
      // Half a stagger in: the rings spread across their flight.
      _cycle.value = 0.5 / AddNodesScanRingsSpec.ringCount;
    } else if (!_cycle.isAnimating) {
      _cycle.repeat();
    }
  }

  @override
  void dispose() {
    _cycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = AddNodesScanRingsSpec.compositionSize.toDouble();
    const device = AddNodesScanRingsSpec.deviceSize;
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: FittedBox(
        // Shrinks on a narrow screen, never grows past its tuned size.
        fit: BoxFit.scaleDown,
        child: SizedBox.square(
          dimension: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AddNodesLottieLoop(
                asset: AddNodesMotionAssets.scanRing,
                progress: _cycle,
                count: AddNodesScanRingsSpec.ringCount,
                color: Theme.of(context).colorScheme.primary,
                width: size,
                height: size,
              ),
              AnimatedBuilder(
                animation: _cycle,
                builder: (context, child) => Transform.scale(
                  // Up and back once a cycle, smoothly at both ends.
                  scale: still
                      ? 1
                      : 1 +
                          (AddNodesScanRingsSpec.breathScale - 1) *
                              (0.5 -
                                  0.5 * math.cos(2 * math.pi * _cycle.value)),
                  // From below its middle, so it swells rather than floats.
                  alignment: const Alignment(0, 0.2),
                  child: child,
                ),
                child: Image(
                  image: widget.device,
                  width: device,
                  height: device,
                  fit: BoxFit.contain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
