import 'package:collection/collection.dart';
import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/utils/wifi.dart';
import 'package:privacy_gui/core/utils/wifi_channel.dart';
import 'package:privacy_gui/page/_shared/models/client_device.dart';
import 'package:privacy_gui/page/_shared/models/mesh_network.dart';
import 'package:privacy_gui/page/_shared/utils/device_classifier.dart';
import 'package:privacy_gui/page/topology/helpers/node_attention.dart';
import 'package:ui_kit_library/ui_kit.dart';

/// What a Live mark stands for (#2153), in the order the chips show them.
enum LiveMarkKind {
  /// Mesh nodes that are offline or on a weak Wi‑Fi backhaul.
  attention,

  /// Devices that are not online now.
  offlineDevices,

  /// Online Wi‑Fi devices whose signal is poor.
  weakSignal,

  /// Online devices on a cable.
  wired,

  /// Online Wi‑Fi devices on one band. An MLO device is under [mlo] instead.
  band24,
  band5,
  band6,

  /// Online devices on more than one band at once.
  mlo,

  /// Devices of one type, whether online or not. One mark per type.
  deviceType,
}

/// A set of items Live can mark on the map at once: what one chip stands for.
class LiveMark extends Equatable {
  const LiveMark({required this.kind, required this.itemIds, this.category});

  final LiveMarkKind kind;

  /// The type, for a [LiveMarkKind.deviceType] mark.
  final DeviceCategory? category;

  /// The items, by their ids on the map.
  final Set<String> itemIds;

  /// Stable across reads, so a chip that is on stays on as the network moves.
  String get id =>
      category == null ? kind.name : '${kind.name}-${category!.name}';

  @override
  List<Object?> get props => [kind, category, itemIds];
}

/// The marks Live derives from the network, nothing stored (#2153).
///
/// Each names items the map draws, by the ids [topology] gives them: a device
/// is found by its MAC and a node by its device id, both read off the map's own
/// metadata, so a mark cannot name something the map does not have. A mark with
/// no items is left out.
///
/// The rules are the app's own where it has one: a weak signal is
/// [NodeSignalLevel.poor], as the device list's filter grades it; a type is
/// [DeviceClassifier.classifyClient], as the device pages show it; a node that
/// needs attention is [nodeNeedsAttention], as the map draws it. Devices of an
/// unknown type are not a mark: "unknown" is not something to look for.
List<LiveMark> liveDerivedMarks({
  required GraphData topology,
  required MeshNetwork network,
}) {
  String? idWhere(String key, String value) => topology.nodes
      .firstWhereOrNull((n) =>
          (n.metadata?[key] as String?)?.toUpperCase() == value.toUpperCase())
      ?.id;

  final sets = {for (final kind in LiveMarkKind.values) kind: <String>{}};
  final byType = <DeviceCategory, Set<String>>{};

  for (final node in network.slaves) {
    if (!nodeNeedsAttention(node)) continue;
    final id = idWhere('deviceId', node.deviceId);
    if (id != null) sets[LiveMarkKind.attention]!.add(id);
  }

  for (final device in network.allClients) {
    final id = idWhere('mac', device.mac);
    if (id == null) continue;

    final category = DeviceClassifier.classifyClient(device);
    if (category != DeviceCategory.unknown) {
      byType.putIfAbsent(category, () => {}).add(id);
    }

    if (!device.isOnline) {
      sets[LiveMarkKind.offlineDevices]!.add(id);
      continue;
    }
    final connection = _connectionOf(device);
    if (connection != null) sets[connection]!.add(id);
    if (device.isWifi &&
        getWifiSignalLevel(device.signalStrength) == NodeSignalLevel.poor) {
      sets[LiveMarkKind.weakSignal]!.add(id);
    }
  }

  final types = byType.entries.toList()
    ..sort((a, b) => b.value.length != a.value.length
        ? b.value.length.compareTo(a.value.length)
        : a.key.index.compareTo(b.key.index));

  return [
    for (final kind in LiveMarkKind.values)
      if (kind != LiveMarkKind.deviceType && sets[kind]!.isNotEmpty)
        LiveMark(kind: kind, itemIds: sets[kind]!),
    for (final type in types)
      LiveMark(
        kind: LiveMarkKind.deviceType,
        category: type.key,
        itemIds: type.value,
      ),
  ];
}

/// The connection mark an online device is under, if any.
LiveMarkKind? _connectionOf(ClientDevice device) {
  if (device.connectionType == ConnectionType.wired) return LiveMarkKind.wired;
  final mlo = device.wifi?.mloBands;
  if (mlo != null && mlo.isNotEmpty) return LiveMarkKind.mlo;
  final band = device.band;
  if (band == null) return null;
  return switch (normalizeWifiBand(band)) {
    '2.4GHz' => LiveMarkKind.band24,
    '5GHz' => LiveMarkKind.band5,
    '6GHz' => LiveMarkKind.band6,
    _ => null,
  };
}

/// The map's ids for the devices with [macs], upper case (#2153): how a tag,
/// which keeps MACs, becomes a set of items on the map. Read off the map's
/// metadata, as the derived marks are, so a device the map does not draw is
/// not counted.
Set<String> liveItemsForMacs(GraphData topology, Set<String> macs) => {
      for (final node in topology.nodes)
        if (macs.contains((node.metadata?['mac'] as String?)?.toUpperCase()))
          node.id,
    };
