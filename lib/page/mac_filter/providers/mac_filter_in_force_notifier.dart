import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/usp/providers/usp_mutation_lock.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/services/mac_filter_service.dart';
import 'package:privacy_gui/page/mac_filter/services/usp_mac_filter_data_service.dart';

/// The MAC filter as the router holds it, list included, for a surface that
/// shows the list outside the two pages: Live's map and the device list's
/// Blocked status (#2180). Block and Unblock from such a surface go through
/// [MacFilterInForceNotifier.apply].
///
/// Not the L1: `macFilterDataProvider` keeps only the mode current, since the
/// router pushes a change of the mode and not of the list (#1755), and says
/// not to show the list from it. Not an L2 either: there is no working copy to
/// save, as an action writes at once. So this reads the list past the GET
/// cache as a surface first watches it, again when the L1 reports a pushed
/// change of the mode, and keeps what each of its writes leaves; it goes with
/// the last surface that watches it.
final macFilterInForceProvider =
    AsyncNotifierProvider.autoDispose<MacFilterInForceNotifier, MacFilterData>(
  MacFilterInForceNotifier.new,
);

class MacFilterInForceNotifier extends AutoDisposeAsyncNotifier<MacFilterData> {
  static const _none = MacFilterData(mode: MacFilterMode.disabled, macs: []);

  @override
  Future<MacFilterData> build() async {
    // Firmware without the filter has nothing to read and nothing in force.
    if (!ref
        .watch(deviceCapabilitiesProvider)
        .has(DeviceCapability.wifiMacFilter)) {
      return _none;
    }
    // A pushed change of the mode (a page's Save, the router's privacy switch)
    // can come with a new list: read it again then. Only a change from one
    // mode to another: the L1's first read is not one.
    ref.listen(
      macFilterDataProvider.select((data) => data.valueOrNull?.mode),
      (previous, next) {
        if (previous != null && next != null && previous != next) {
          ref.invalidateSelf();
        }
      },
    );
    return ref.read(uspMacFilterDataServiceProvider).fetch(fresh: true);
  }

  /// Blocks or unblocks the device with [mac], under the mutation lock as a
  /// page's Save is, and keeps the filter the write leaves. Then the session's
  /// filter is read again, as after a page's Save. Throws the service's
  /// `ServiceError` and keeps the filter it had.
  Future<MacFilterData> apply(String mac, MacFilterBlockAction action) async {
    final after = await ref.read(uspMutationLockProvider).withLock(
        () => ref.read(uspMacFilterServiceProvider).applyBlock(mac, action));
    state = AsyncData(after);
    ref.invalidate(macFilterDataProvider);
    return after;
  }

  /// Sets Instant Privacy [on] or off from the protection popup (#2180,
  /// decision 4): on, [onlineWifiMacs] become the allowed list. Written as
  /// [apply] writes, under the mutation lock, keeping the filter the write
  /// leaves, and then the session's filter is read again. Throws the
  /// service's `ServiceError` and keeps the filter it had.
  Future<MacFilterData> setInstantPrivacy({
    required bool on,
    required List<String> onlineWifiMacs,
  }) async {
    final after = await ref.read(uspMutationLockProvider).withLock(() => ref
        .read(uspMacFilterServiceProvider)
        .applyInstantPrivacy(on: on, onlineWifiMacs: onlineWifiMacs));
    state = AsyncData(after);
    ref.invalidate(macFilterDataProvider);
    return after;
  }
}
