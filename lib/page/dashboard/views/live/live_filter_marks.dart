import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/dashboard/models/live_filter.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_topo_api.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_state.dart';

/// The device list's filter on Live's map (#2153), a component of the map's:
/// it reaches the map through [LiveTopoApi] alone.
///
/// It holds one standing highlight for as long as it lives, so a search or a
/// part of a card pointed at is always over it, and it marks the devices the
/// filter keeps, each with the values the filter set on it under its name.
/// While no dimension is set it lights nothing.
class LiveFilterMarks {
  LiveFilterMarks(LiveTopoApi map)
      : _lit = map.highlight(const {}, layer: LiveTopoLayer.standing);

  final LiveTopoHighlight _lit;

  /// What [filter] keeps of [devices], lit; [lineOf] says what to write under
  /// each.
  void show({
    required List<ClientDevice> devices,
    required DeviceFilterConfig filter,
    required String? Function(ClientDevice device) lineOf,
  }) {
    final kept = liveFilterDevices(devices, filter);
    _lit.update(
      {for (final device in kept) LiveTopoItem.device(device.mac)},
      lines: {
        for (final device in kept)
          if (lineOf(device) case final line?)
            LiveTopoItem.device(device.mac): line,
      },
    );
  }

  void dispose() => _lit.release();
}
