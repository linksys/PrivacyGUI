import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/node_light/models/night_mode_schedule.dart';
import 'package:privacy_gui/page/node_light/providers/node_light_data_provider.dart';
import 'package:privacy_gui/page/node_light/services/usp_node_light_service.dart';

/// Saves the network-wide light setting (#1900). It holds no state: the
/// dialog that edits the setting keeps its own draft, and what the router
/// holds is [nodeLightDataProvider]'s.
final nightModeProvider =
    NotifierProvider<NightModeNotifier, void>(NightModeNotifier.new);

class NightModeNotifier extends Notifier<void> {
  @override
  void build() {}

  /// Writes [target] (`UspNodeLightService.saveNightMode`), then reads the
  /// node lights again, whether the write landed or not.
  ///
  /// The read after a failure is what shows the user what the router holds:
  /// a save that stopped part-way may have left night mode off, or its ranges
  /// partly changed, and nothing rolls it back (the #1711 approach). The read
  /// waits for one already on its way, a page-open read say, and reads again
  /// after it, so it cannot answer with the table from before the write.
  ///
  /// The whole sequence, a Get and up to three Sets, runs inside one mutation
  /// lock, with [saveTimeout] rather than the lock's 30 s as its own limit.
  /// That keeps other writes out while it runs, but does not guarantee it:
  /// a writer that has waited for its own timeout force-releases the lock.
  /// And a save that runs past [saveTimeout] ends in a [TimeoutError], not a
  /// [SavePartlyAppliedError], although the router may hold part of it: the
  /// read after it is what shows which.
  ///
  /// Throws the [ServiceError] the save failed with, after the read. A save
  /// that landed but whose read failed throws [SavedButUnconfirmedError]
  /// (constitution §13.6): the page still shows the setting from before it,
  /// so the caller says the save could not be confirmed rather than "saved".
  Future<void> save(NightModeSetting target) async {
    var saved = false;
    try {
      final svc = ref.read(uspNodeLightServiceProvider);
      await ref
          .read(uspMutationLockProvider)
          .withLock(() => svc.saveNightMode(target), timeout: saveTimeout);
      saved = true;
    } on ServiceError catch (e) {
      logger.e('[USP][NodeLight] night mode save failed', error: e);
      rethrow;
    } finally {
      final readError = await _readAgain();
      if (saved && readError != null) {
        throw SavedButUnconfirmedError(readError);
      }
    }
  }

  /// How long one save may hold the mutation lock: a Get and three Sets.
  static const saveTimeout = Duration(seconds: 60);

  /// Reads the node lights again, and returns the read's error, or null.
  /// The read never throws, so it cannot replace the save's own error.
  Future<ServiceError?> _readAgain() async {
    await ref.read(nodeLightDataProvider.notifier).refresh(afterWrite: true);
    final error = ref.read(nodeLightDataProvider).error;
    return error is ServiceError ? error : null;
  }
}
