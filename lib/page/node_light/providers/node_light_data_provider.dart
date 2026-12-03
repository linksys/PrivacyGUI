import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/node_light/models/node_light_ui_model.dart';
import 'package:privacy_gui/page/node_light/services/usp_node_light_service.dart';

/// L1: the router's node lights, `Device.LEDs` (#1898).
///
/// Not autoDispose (constitution Article IV Rule 1). Read the first time a
/// page asks, and again whenever a node detail page opens ([refresh]): no
/// push is expected for `Device.LEDs`, the table follows the topology, and a
/// physical night mode switch may change the setting (FWDEV#210).
///
/// A router without `Device.LEDs` is data, [NodeLightsUIModel.unsupported],
/// not an error, so nothing retries it. Any other failure is an `AsyncError`
/// holding a [ServiceError]. A first read that fails has no table, so the
/// pages show no light control; a re-read that fails keeps the last table
/// beside the error, because every write reads the table again before it
/// sends anything.
final nodeLightDataProvider =
    AsyncNotifierProvider<NodeLightDataNotifier, NodeLightsUIModel>(
  NodeLightDataNotifier.new,
);

class NodeLightDataNotifier extends AsyncNotifier<NodeLightsUIModel> {
  @override
  Future<NodeLightsUIModel> build() =>
      ref.read(uspNodeLightServiceProvider).fetch();

  /// The read [refresh] started and has not finished, or null.
  Future<void>? _reading;

  /// Reads the table from the router again, past the throttler's cache. The
  /// last read stays in [state] while it runs.
  ///
  /// Does nothing while a read is on its way, the first one included: a page
  /// that opens before anything read the table would otherwise read it twice.
  /// A refresh joining one on its way returns when that one ends.
  ///
  /// [afterWrite] is for the read that confirms a write. A read already on
  /// its way may have left before the write landed and hold the table from
  /// before it, so this one waits for it and then reads again rather than
  /// joining it. (The first read is not awaited: whoever wrote did so from a
  /// page that showed its result.)
  Future<void> refresh({bool afterWrite = false}) async {
    final onItsWay = _reading;
    if (afterWrite) {
      await onItsWay;
    } else {
      if (onItsWay != null) return onItsWay;
      if (state.isLoading) return;
    }
    final read = _read();
    _reading = read;
    try {
      await read;
    } finally {
      if (identical(_reading, read)) _reading = null;
    }
  }

  /// One fresh read into [state]. Never throws: every failure ends as an
  /// [AsyncError], so a caller awaiting it can read the outcome from [state].
  Future<void> _read() async {
    state = const AsyncLoading<NodeLightsUIModel>().copyWithPrevious(state);
    try {
      state = AsyncData(
          await ref.read(uspNodeLightServiceProvider).fetch(fresh: true));
    } on ServiceError catch (e, stack) {
      logger.w('[USP][NodeLight] re-reading Device.LEDs failed: $e');
      state = AsyncError<NodeLightsUIModel>(e, stack);
    } catch (e, stack) {
      // Not the router's answer but a bug of ours. Left loading, the
      // `isLoading` guard in [refresh] would skip every later refresh for the
      // session, so it ends as an error like any other (constitution
      // §13.4.3's reasoning, for a state the user cannot leave).
      logger.e(
          '[USP][NodeLight] re-reading Device.LEDs failed outside the '
          'service',
          error: e,
          stackTrace: stack);
      state = AsyncError<NodeLightsUIModel>(
          UnexpectedError(originalError: e), stack);
    }
  }
}
