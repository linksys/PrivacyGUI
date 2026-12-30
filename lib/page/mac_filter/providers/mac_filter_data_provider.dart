import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/capability/capability_provider.dart';
import 'package:privacy_gui/core/capability/device_capability.dart';
import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/providers/sse_invalidation_provider.dart';
import 'package:privacy_gui/core/utils/logger.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_data.dart';
import 'package:privacy_gui/page/mac_filter/models/mac_filter_mode.dart';
import 'package:privacy_gui/page/mac_filter/services/usp_mac_filter_data_service.dart';

/// L1: the MAC filter as the device has it applied, for the whole session.
///
/// Read by surfaces that only show the mode, such as the menu's Instant Privacy
/// badge. The router pushes a change of the mode (`mac-filter-mode-valuechange`)
/// whoever makes it: a save from either page, or the hardware privacy switch,
/// which writes the filter without the app (PrivacyGUI#1755). A push re-reads
/// the filter here.
///
/// The one copy of the filter outside the two pages (Austin, 2026-12-29): Live
/// reads its list here too, rather than keeping one of its own, which went
/// stale when a page changed it. The list is as of the last read, because a
/// change to the list alone is not pushed. So it is read when first watched,
/// after a page's Save, after a pushed change of the mode, and when a surface
/// that shows the list asks ([refresh]): Live as it opens, and when a device
/// the list keeps off is online. A write from Live puts what it left
/// ([written]) instead of reading it back.
///
/// The Instant Privacy and MAC Filter pages keep their own working copy and
/// read the router when they open; a push never reaches them (constitution
/// Article IV Rule 2). Their save invalidates this provider.
final macFilterDataProvider =
    AsyncNotifierProvider<MacFilterDataNotifier, MacFilterData>(
  MacFilterDataNotifier.new,
);

/// Reads the filter through [UspMacFilterDataService] when first watched, and
/// again 500 ms after the last pushed [InvalidationDomain.macFilter], so a burst
/// of pushes costs one read. A pushed read that fails keeps the value it had.
class MacFilterDataNotifier extends AsyncNotifier<MacFilterData> {
  /// How long a write's Wi‑Fi reload is given before the filter is read
  /// again: a read across a reload can return the values from before the
  /// write (`wifi-settings` #1499), which would put back what was just
  /// changed.
  static const writeSettle = Duration(seconds: 10);

  Timer? _debounce;

  /// Running while a write's reload settles; a read asked for meanwhile is
  /// owed, and made when it ends.
  Timer? _settle;
  bool _readOwed = false;

  /// Bumped by every rebuild and every push read, so a push read that started
  /// earlier and finishes later is discarded instead of overwriting newer data.
  int _pushGeneration = 0;

  @override
  Future<MacFilterData> build() async {
    // A rebuild (the pages' save) supersedes any push read in flight, and a
    // timer armed before it would only re-read what the rebuild just read.
    _pushGeneration++;
    _debounce?.cancel();

    // Firmware without the filter (#1635) has nothing to read, and the
    // orchestrator's retry builds this provider whether or not the menu watches
    // it. No filter is in effect there, which is what Disabled with no list says;
    // the menu is gated on the same capability and never shows it.
    if (!ref
        .watch(deviceCapabilitiesProvider)
        .has(DeviceCapability.wifiMacFilter)) {
      return const MacFilterData(mode: MacFilterMode.disabled, macs: []);
    }

    ref.listen(sseInvalidationProvider, (prev, next) {
      if (next.valueOrNull?.domain == InvalidationDomain.macFilter) {
        _debouncedRefresh();
      }
    });

    ref.onDispose(() {
      _debounce?.cancel();
      _settle?.cancel();
    });

    return _fetch();
  }

  Future<MacFilterData> _fetch({bool fresh = false}) =>
      ref.read(uspMacFilterDataServiceProvider).fetch(fresh: fresh);

  void _debouncedRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () => refresh());
  }

  /// What a write from Live left on the router (#2180), put here as the
  /// filter in force, with no read: one across the write's reload could
  /// return the filter from before it. A read already in flight is discarded,
  /// and one asked for in the next [writeSettle] waits for its end.
  void written(MacFilterData data) {
    _pushGeneration++;
    _debounce?.cancel();
    state = AsyncData(data);
    _settle?.cancel();
    _settle = Timer(writeSettle, () {
      _settle = null;
      if (_readOwed) {
        _readOwed = false;
        _read();
      }
    });
  }

  /// Reads the filter again, past the GET cache, for a surface that shows the
  /// list, which the router does not push. Right after a write it waits out
  /// the reload ([writeSettle]), then reads. A read that fails keeps the value
  /// it had.
  Future<void> refresh() async {
    if (_settle != null) {
      _readOwed = true;
      return;
    }
    await _read();
  }

  Future<void> _read() async {
    final generation = ++_pushGeneration;
    try {
      // Fresh: the change was made on the router, so a cached read from before
      // it would replay the old mode (#1755).
      final data = await _fetch(fresh: true);
      if (generation != _pushGeneration) return;
      state = AsyncData(data);
    } on ServiceError catch (e, st) {
      logger.w('[MacFilter] re-read failed, keeping previous value',
          error: e, stackTrace: st);
    }
  }
}
