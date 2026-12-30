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
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_data_provider.dart';
import 'package:privacy_gui/page/mac_filter/providers/mac_filter_actions_notifier.dart';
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
/// change, or a page's Save: it replaces the value the way the real notifier
/// does. A write's [written] replaces it too, with no settling timer, and a
/// [refresh] is only counted.
class FixedMacFilterDataNotifier extends MacFilterDataNotifier {
  final MacFilterData _fixedData;

  FixedMacFilterDataNotifier(this._fixedData);

  int refreshes = 0;

  @override
  Future<MacFilterData> build() async => _fixedData;

  void push(MacFilterData data) => state = AsyncData(data);

  @override
  void written(MacFilterData data) => state = AsyncData(data);

  @override
  Future<void> refresh() async => refreshes++;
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

/// `macFilterActionsProvider` (#2180) with nothing written to the router. A
/// Block or Unblock is recorded in [applied], and an Instant Privacy switch in
/// [instantPrivacy]; each moves the session's filter (the L1, overridden
/// beside it) by the real rules ([macFilterAfter],
/// [macFilterWithInstantPrivacy]), as the router would.
class RecordingMacFilterActions extends MacFilterActionsNotifier {
  final applied = <(String, MacFilterBlockAction)>[];
  final instantPrivacy = <({bool on, List<String> onlineWifiMacs})>[];

  MacFilterData _now() =>
      ref.read(macFilterDataProvider).valueOrNull ??
      const MacFilterData(mode: MacFilterMode.disabled, macs: []);

  MacFilterData _put(MacFilterData after) {
    ref.read(macFilterDataProvider.notifier).written(after);
    return after;
  }

  @override
  Future<MacFilterData> apply(String mac, MacFilterBlockAction action) async {
    applied.add((mac, action));
    return _put(macFilterAfter(_now(), action, mac));
  }

  @override
  Future<MacFilterData> setInstantPrivacy({
    required bool on,
    required List<String> onlineWifiMacs,
  }) async {
    instantPrivacy.add((on: on, onlineWifiMacs: onlineWifiMacs));
    return _put(macFilterWithInstantPrivacy(_now(),
        on: on, onlineWifiMacs: onlineWifiMacs));
  }
}
