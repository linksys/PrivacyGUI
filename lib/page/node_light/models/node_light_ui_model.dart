import 'package:equatable/equatable.dart';
import 'package:privacy_gui/framework/diagnostic_loggable.dart';
import 'package:privacy_gui/page/_shared/models/node_entity.dart';

/// What the router's `Device.LEDs` holds, as blink and night mode read it
/// (#1898).
///
/// Built by `UspNodeLightService.fetch()`. It names each row by the node it
/// belongs to ([LedRowKey]), never by its `LED.{i}` instance number: the
/// firmware renumbers the table on every read, so a caller that writes reads
/// the table again first (#897, "Rows").
///
/// A router without `Device.LEDs` — any image without ledsmngr — reads as
/// [NodeLightsUIModel.unsupported]: a state, not an error, so nothing retries
/// it and no error is shown.
class NodeLightsUIModel extends Equatable with DiagnosticLoggable {
  const NodeLightsUIModel({
    required this.identifyLights,
    this.nightMode,
  });

  /// A router without `Device.LEDs`.
  const NodeLightsUIModel.unsupported()
      : identifyLights = const [],
        nightMode = null;

  /// One key per node the firmware lists an `Identified_LED` row for: the
  /// nodes that can blink.
  final List<LedRowKey> identifyLights;

  /// The controller's `night_mode_LED` row, or null when the router has none.
  final NightModeLightUIModel? nightMode;

  /// Whether the router serves `Device.LEDs` at all. ledsmngr always lists the
  /// controller, so a table with no row means the router does not have it.
  bool get isSupported => identifyLights.isNotEmpty || nightMode != null;

  /// Whether [node] has an `Identified_LED` row, which is what offers the
  /// blink action on it (REQ-9a).
  bool canBlink(NodeLightTarget node) =>
      identifyLights.any((key) => key.matches(node));

  @override
  Map<String, Object?> get namedProps => {
        'identifyLights': identifyLights,
        'nightMode': nightMode,
      };
}

/// The controller's `night_mode_LED` row: the switch and its schedule.
class NightModeLightUIModel extends Equatable with DiagnosticLoggable {
  const NightModeLightUIModel({
    required this.enabled,
    required this.ranges,
  });

  /// The night mode switch (`Enable`). It does not say whether the lights are
  /// dark right now; the firmware does not report that.
  final bool enabled;

  /// The schedule's ranges in their `Order`, running from 00:00.
  final List<NightModeRangeUIModel> ranges;

  @override
  Map<String, Object?> get namedProps => {
        'enabled': enabled,
        'ranges': ranges,
      };
}

/// One range of the night mode schedule (`CycleElement.{i}`).
class NightModeRangeUIModel extends Equatable with DiagnosticLoggable {
  const NightModeRangeUIModel({
    required this.isDark,
    required this.durationMs,
  });

  /// `Color` `000000`. The firmware treats every other colour as lit, and
  /// accepts only `FFFFFF` for it.
  final bool isDark;

  /// `Duration`, in milliseconds: a whole number of hours above 0 on any
  /// schedule the firmware accepted.
  final int durationMs;

  @override
  Map<String, Object?> get namedProps => {
        'isDark': isDark,
        'durationMs': durationMs,
      };
}

/// The two kinds of row ledsmngr serves (linksys/feed_usp#81).
enum LedRowKind {
  /// `Identified_LED`: one per node, blinks it for 20 s.
  identify('Identified_LED'),

  /// `night_mode_LED`: the controller's only, the network's night mode.
  nightMode('night_mode_LED');

  const LedRowKind(this.suffix);

  /// The type both `Alias` and `Name` end with.
  final String suffix;
}

/// Which node an LED row belongs to, read from its `Alias` and `Name`.
///
/// `Alias` is `cpe-<AL-MAC>-<type>`, where `<AL-MAC>` is the node's
/// DataElements `Device.{i}.ID`; that is the key. `Name` is
/// `Device.WiFi.DataElements.Network.Device.<n>-<type>`, the fallback when the
/// Alias does not parse. Neither is an `LED.{i}` instance number, so a key
/// still names the same node after the table is renumbered.
class LedRowKey extends Equatable with DiagnosticLoggable {
  const LedRowKey({
    required this.kind,
    this.alMac,
    this.dataElementsPath,
  });

  final LedRowKind kind;

  /// The AL-MAC from `Alias`, upper case; null when the Alias does not parse.
  final String? alMac;

  /// `Device.WiFi.DataElements.Network.Device.<n>.` from `Name`, with the
  /// trailing dot; null when the Name does not parse.
  final String? dataElementsPath;

  static const _aliasPrefix = 'cpe-';
  static const _dataElementsDevice = 'Device.WiFi.DataElements.Network.Device.';

  /// The key of the row whose `Alias` is [alias] and `Name` is [name], or null
  /// when neither says which kind of row it is.
  static LedRowKey? parse({required String alias, required String name}) {
    for (final kind in LedRowKind.values) {
      final alMac = _alMacOf(alias, kind);
      final dataElementsPath = _dataElementsPathOf(name, kind);
      if (alMac == null && dataElementsPath == null) continue;
      return LedRowKey(
        kind: kind,
        alMac: alMac,
        dataElementsPath: dataElementsPath,
      );
    }
    return null;
  }

  static String? _alMacOf(String alias, LedRowKind kind) {
    final suffix = '-${kind.suffix}';
    if (!alias.startsWith(_aliasPrefix) || !alias.endsWith(suffix)) {
      return null;
    }
    final mac =
        alias.substring(_aliasPrefix.length, alias.length - suffix.length);
    return _isMac(mac) ? mac.toUpperCase() : null;
  }

  static String? _dataElementsPathOf(String name, LedRowKind kind) {
    final suffix = '-${kind.suffix}';
    if (!name.startsWith(_dataElementsDevice) || !name.endsWith(suffix)) {
      return null;
    }
    final instance =
        name.substring(_dataElementsDevice.length, name.length - suffix.length);
    return int.tryParse(instance) == null
        ? null
        : '$_dataElementsDevice$instance.';
  }

  /// Whether this row is [node]'s.
  ///
  /// By AL-MAC when both the row and the node have one, case aside; otherwise
  /// by DataElements instance. Two MACs that differ are two nodes, whatever
  /// the Name says: the instance is only the fallback for a row whose Alias
  /// did not parse, or a node the app knows by no MAC.
  bool matches(NodeLightTarget node) {
    final nodeMac = node.alMac;
    if (alMac != null && nodeMac != null) return alMac == nodeMac;
    return dataElementsPath != null &&
        dataElementsPath == node.dataElementsPath;
  }

  @override
  Map<String, Object?> get namedProps => {
        'kind': kind,
        'alMac': alMac,
        'dataElementsPath': dataElementsPath,
      };
}

/// The node an LED action is for, in the two forms an LED row can name it by
/// ([LedRowKey]).
///
/// Two targets are the same node when their AL-MACs are, whatever their
/// DataElements paths say, as [LedRowKey.matches] decides: a node that
/// rejoins during its blink gets a new `Device.{i}`, and is still the node
/// that blinks. Only a target with no AL-MAC is compared by its path.
class NodeLightTarget extends Equatable with DiagnosticLoggable {
  const NodeLightTarget({this.alMac, this.dataElementsPath});

  /// [node]'s AL-MAC and DataElements instance path, normalised as
  /// [LedRowKey] holds them.
  ///
  /// The AL-MAC is the DataElements ID, else the device ID, whichever is a
  /// MAC first. A node known by neither (a router whose device ID is the
  /// `GATEWAY` placeholder before DataElements answered) has none, and is
  /// matched by its DataElements instance.
  factory NodeLightTarget.of(NodeEntity node) {
    final path = node.instancePath;
    final mac = [node.dataElementsId, node.deviceId]
        .whereType<String>()
        .where(_isMac)
        .firstOrNull;
    return NodeLightTarget(
      alMac: mac?.toUpperCase(),
      dataElementsPath: path == null || path.isEmpty
          ? null
          : (path.endsWith('.') ? path : '$path.'),
    );
  }

  /// Upper case; null when the node is known by no MAC.
  final String? alMac;

  /// With the trailing dot.
  final String? dataElementsPath;

  @override
  List<Object?> get props => alMac != null ? [alMac] : [null, dataElementsPath];

  @override
  Map<String, Object?> get namedProps => {
        'alMac': alMac,
        'dataElementsPath': dataElementsPath,
      };
}

final _macPattern =
    RegExp(r'^[0-9A-F]{2}(:[0-9A-F]{2}){5}$', caseSensitive: false);

bool _isMac(String value) => _macPattern.hasMatch(value);
