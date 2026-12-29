import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/services/mac_filter_service.dart';

/// Block, Unblock and the Instant Privacy switch, written at once from Live
/// (#2180, decision 5), not on a page's Save.
///
/// Each writes as a page's Save does, under the mutation lock, against the
/// filter the router holds now (the service reads it first), and puts what
/// it left in the session's filter, the L1 ([MacFilterDataNotifier.written]),
/// which every surface reads: one copy of the filter (Austin, 2026-12-29).
/// Not read back: a read across the write's Wi‑Fi reload can return the
/// filter from before it.
final macFilterActionsProvider =
    NotifierProvider<MacFilterActionsNotifier, void>(
  MacFilterActionsNotifier.new,
);

class MacFilterActionsNotifier extends Notifier<void> {
  @override
  void build() {}

  /// Blocks or unblocks the device with [mac]. Throws the service's
  /// `ServiceError`, and the session's filter stays as it was.
  Future<MacFilterData> apply(String mac, MacFilterBlockAction action) =>
      _write(
          () => ref.read(uspMacFilterServiceProvider).applyBlock(mac, action));

  /// Sets Instant Privacy [on] or off; on, [onlineWifiMacs] become the allowed
  /// list. Throws as [apply] does.
  Future<MacFilterData> setInstantPrivacy({
    required bool on,
    required List<String> onlineWifiMacs,
  }) =>
      _write(() => ref
          .read(uspMacFilterServiceProvider)
          .applyInstantPrivacy(on: on, onlineWifiMacs: onlineWifiMacs));

  Future<MacFilterData> _write(Future<MacFilterData> Function() write) async {
    final after = await ref.read(uspMutationLockProvider).withLock(write);
    ref.read(macFilterDataProvider.notifier).written(after);
    return after;
  }
}
