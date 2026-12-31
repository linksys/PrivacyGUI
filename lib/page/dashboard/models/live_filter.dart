import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_provider.dart';
import 'package:privacy_gui/page/devices/providers/device_filter_state.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// The items on Live's map that the devices filter keeps (#2153).
///
/// The filter is the device list's own, one state for both pages, so what the
/// user narrowed the list to is what lights on the map, and the other way
/// round. Nothing lights while no dimension is set: an unset filter keeps
/// every device, and a map that is all lit marks nothing.
///
/// The filter's search text is left out. It is typed on the device list, and
/// Live shows its own search instead, so keeping it would narrow the map by a
/// word the user cannot see there.
///
/// Read off the map's metadata, so a device the map does not draw is not
/// marked.
Set<String> liveFilterItems({
  required GraphData topology,
  required List<ClientDevice> devices,
  required DeviceFilterConfig filter,
}) {
  final macs = {
    for (final device in liveFilterDevices(devices, filter))
      device.mac.toUpperCase(),
  };
  return {
    for (final node in topology.nodes)
      if (macs.contains(liveNodeMac(node))) node.id,
  };
}

/// The devices the devices filter keeps, for Live (#2153): none while no
/// dimension is set, and the filter's search text left out. See
/// [liveFilterItems] for why.
List<ClientDevice> liveFilterDevices(
  List<ClientDevice> devices,
  DeviceFilterConfig filter,
) {
  if (filter.activeCount == 0) return const [];
  final withoutSearch = filter.copyWith(searchQuery: '');
  return [
    for (final device in devices)
      if (deviceMatchesFilter(device, withoutSearch)) device,
  ];
}

/// The MAC the map put on [node], uppercased as Live keys devices by it, or
/// null for an item with none.
String? liveNodeMac(GraphNode node) =>
    (node.metadata?['mac'] as String?)?.toUpperCase();
