import 'package:equatable/equatable.dart';
import 'package:privacy_gui/framework/diagnostic_loggable.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';

/// The blink this app started, and the write in flight (#1899).
///
/// The countdown is the app's own, started when the router accepted the blink:
/// ledsmngr blinks for 20 s and nothing pushes when it ends, so the app counts
/// the same 20 s rather than polling `CyclePeriodRepetitions`.
class NodeBlinkState extends Equatable with DiagnosticLoggable {
  const NodeBlinkState({
    this.blinking,
    this.secondsLeft = 0,
    this.pending,
    this.stopping = false,
  });

  /// The node whose countdown runs, or null when none does. One at a time.
  final NodeLightTarget? blinking;

  /// Seconds left on [blinking]'s countdown.
  final int secondsLeft;

  /// The node a start or stop is being sent for, or null.
  final NodeLightTarget? pending;

  /// Whether the write in flight for [pending] is a stop. A start, or a
  /// restart while it blinks, is not.
  final bool stopping;

  /// Whether [node]'s countdown runs.
  bool isBlinking(NodeLightTarget node) => blinking == node && secondsLeft > 0;

  /// Whether a start or stop is in flight, for any node: the actions wait for
  /// it, because a second write would race the first one's re-read.
  bool get isBusy => pending != null;

  @override
  Map<String, Object?> get namedProps => {
        'blinking': blinking,
        'secondsLeft': secondsLeft,
        'pending': pending,
        'stopping': stopping,
      };
}
