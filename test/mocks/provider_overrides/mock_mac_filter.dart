/// Provider overrides for the MAC Filtering tab of `usp_wifi_settings_view`
/// (save-based, #1636).
///
/// A `uspMacFilterProvider` pinned to one state, with `build()` returning it
/// directly (no fetch microtask) and the local mutations left as the real
/// mixin's — but since nothing calls `save()` here, no write happens. Used by
/// the golden suite, the layout gate and the view tests.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_block.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_in_force_notifier.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_notifier.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_state.dart';

import '../test_data/scenes/mac_filter_scene_data.dart';
import '../test_data/scenes/wifi_settings_scene_data.dart';
import 'mock_wifi_settings.dart';

class FixedMacFilterNotifier extends UspMacFilterNotifier {
  FixedMacFilterNotifier(this._fixedState);

  final MacFilterState _fixedState;

  @override
  MacFilterState build() => _fixedState;
}

/// The session-wide `macFilterDataProvider` (L1) pinned to [_fixedData], with no
/// read and no SSE listener. [push] stands in for a re-read after a pushed mode
/// change: it replaces the value the way the real notifier does.
class FixedMacFilterDataNotifier extends MacFilterDataNotifier {
  final MacFilterData _fixedData;

  FixedMacFilterDataNotifier(this._fixedData);

  @override
  Future<MacFilterData> build() async => _fixedData;

  void push(MacFilterData data) => state = AsyncData(data);
}

/// The MAC Filtering notifier alone, defaulting to [gateMacFilterState].
List<Override> macFilterOverrides([MacFilterState? state]) => [
      uspMacFilterProvider.overrideWith(
        () => FixedMacFilterNotifier(state ?? gateMacFilterState),
      ),
    ];

/// Everything the Wi-Fi page needs to open on its MAC Filtering tab: the two
/// Wi-Fi tabs' fixtures, the capability that makes the third tab exist (#1635),
/// and [macFilter] as that tab's notifier — defaulting to [gateMacFilterState].
///
/// Pass [macFilter] as an override list to swap in a recording notifier.
List<Override> wifiMacFilterTabOverrides(
        {MacFilterState? state, List<Override>? macFilter}) =>
    [
      ...wifiSettingsOverrides(
        wifiState: quickSetupOffState,
        advancedState: defaultAdvancedState,
      ),
      ...(macFilter ?? macFilterOverrides(state)),
      deviceCapabilitiesProvider.overrideWithValue(
          DeviceCapabilities(const {DeviceCapability.wifiMacFilter})),
    ];

/// `macFilterInForceProvider` (#2180) pinned to [filter], with no read. An
/// [apply] is recorded in [applied], and an Instant Privacy switch in
/// [instantPrivacy]; each moves [filter] by the real rules ([macFilterAfter],
/// [macFilterWithInstantPrivacy]), as the router would; nothing is written.
class FixedMacFilterInForceNotifier extends MacFilterInForceNotifier {
  FixedMacFilterInForceNotifier(this.filter);

  MacFilterData filter;
  final applied = <(String, MacFilterBlockAction)>[];

  @override
  Future<MacFilterData> build() async => filter;

  @override
  Future<MacFilterData> apply(String mac, MacFilterBlockAction action) async {
    applied.add((mac, action));
    filter = macFilterAfter(filter, action, mac);
    state = AsyncData(filter);
    return filter;
  }

  final instantPrivacy = <({bool on, List<String> onlineWifiMacs})>[];

  @override
  Future<MacFilterData> setInstantPrivacy({
    required bool on,
    required List<String> onlineWifiMacs,
  }) async {
    instantPrivacy.add((on: on, onlineWifiMacs: onlineWifiMacs));
    filter = macFilterWithInstantPrivacy(filter,
        on: on, onlineWifiMacs: onlineWifiMacs);
    state = AsyncData(filter);
    return filter;
  }
}
