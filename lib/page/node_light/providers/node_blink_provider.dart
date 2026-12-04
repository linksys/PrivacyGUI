import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/providers/node_blink_state.dart';
import 'package:privacy_gui/page/node_light/services/usp_node_light_service.dart';

/// The blink action of the node detail page (#1899, REQ-9).
///
/// Not autoDispose: the blink outlives the page that started it, so a detail
/// page opened again within the 20 s, or another node's page, still knows
/// which node this app made blink. Leaving a page does not stop the blink; the
/// firmware ends it at 20 s.
final nodeBlinkProvider =
    NotifierProvider<NodeBlinkNotifier, NodeBlinkState>(NodeBlinkNotifier.new);

class NodeBlinkNotifier extends Notifier<NodeBlinkState> {
  /// How long ledsmngr blinks a node for, and so the countdown's length.
  static const blinkSeconds = 20;

  static const _tag = '[USP][NodeLight]';

  Timer? _ticker;

  @override
  NodeBlinkState build() {
    ref.onDispose(() => _ticker?.cancel());
    return const NodeBlinkState();
  }

  /// Makes [node] blink for 20 s, and starts the countdown once the router has
  /// accepted.
  ///
  /// [node] already blinking restarts both: the firmware restarts its 20 s on
  /// every `Enable=true`. Another node blinking is stopped first, so one node
  /// blinks at a time, as in 1.0; that stop failing does not keep [node] from
  /// starting, because the firmware ends the other blink at 20 s anyway.
  ///
  /// Each Set takes the mutation lock on its own, and the service reads the
  /// table again inside it before writing. Throws the [ServiceError] the
  /// start failed with, anything else wrapped as [UnexpectedError]; no
  /// countdown starts then, and the other node's countdown stays if it could
  /// not be stopped. Ignored while another start or stop is in flight.
  Future<void> start(NodeLightTarget node) async {
    if (state.isBusy) return;
    final other = state.blinking;
    state = NodeBlinkState(
      blinking: state.blinking,
      secondsLeft: state.secondsLeft,
      pending: node,
    );
    try {
      if (other != null && other != node && state.secondsLeft > 0) {
        try {
          await _send(other, on: false);
          _stopCountdown();
        } on ServiceError catch (e) {
          // Its countdown stays until [node] starts: if that fails too, the
          // other node is still blinking, and its Stop is still the way out.
          logger.w('$_tag stopping ${other.alMac} before blinking '
              '${node.alMac} failed; it stops at 20 s: $e');
        }
      }
      await _send(node, on: true);
      _startCountdown(node);
    } on ServiceError catch (e) {
      logger.e('$_tag blink ${node.alMac} failed', error: e);
      _endWrite();
      rethrow;
    } catch (e, stack) {
      // Constitution §13.4.3: a write left pending would keep every blink
      // action disabled until the app restarts, so whatever was thrown ends
      // the write, typed like a ServiceError.
      logger.e('$_tag blink ${node.alMac} failed outside the service',
          error: e, stackTrace: stack);
      _endWrite();
      throw UnexpectedError(originalError: e);
    }
  }

  /// Stops [node]'s blink at once and ends its countdown.
  ///
  /// Throws the [ServiceError] the stop failed with, anything else wrapped as
  /// [UnexpectedError], and the countdown keeps running then: the node may
  /// still be blinking. Ignored while another start or stop is in flight.
  Future<void> stop(NodeLightTarget node) async {
    if (state.isBusy) return;
    state = NodeBlinkState(
      blinking: state.blinking,
      secondsLeft: state.secondsLeft,
      pending: node,
      stopping: true,
    );
    try {
      await _send(node, on: false);
      _ticker?.cancel();
      _ticker = null;
      state = const NodeBlinkState();
    } on ServiceError catch (e) {
      logger.e('$_tag stopping the blink on ${node.alMac} failed', error: e);
      _endWrite();
      rethrow;
    } catch (e, stack) {
      logger.e(
          '$_tag stopping the blink on ${node.alMac} failed outside '
          'the service',
          error: e,
          stackTrace: stack);
      _endWrite();
      throw UnexpectedError(originalError: e);
    }
  }

  /// Ends a write that failed: the countdown, if one runs, carries on.
  void _endWrite() {
    state = NodeBlinkState(
      blinking: state.blinking,
      secondsLeft: state.secondsLeft,
    );
  }

  Future<void> _send(NodeLightTarget node, {required bool on}) {
    final svc = ref.read(uspNodeLightServiceProvider);
    return ref
        .read(uspMutationLockProvider)
        .withLock(() => svc.setBlink(node, on: on));
  }

  void _startCountdown(NodeLightTarget node) {
    _ticker?.cancel();
    state = NodeBlinkState(blinking: node, secondsLeft: blinkSeconds);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    final left = state.secondsLeft - 1;
    if (left <= 0) {
      _stopCountdown();
      return;
    }
    state = NodeBlinkState(
      blinking: state.blinking,
      secondsLeft: left,
      pending: state.pending,
      stopping: state.stopping,
    );
  }

  void _stopCountdown() {
    _ticker?.cancel();
    _ticker = null;
    state = NodeBlinkState(pending: state.pending, stopping: state.stopping);
  }
}
