import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// What Live's map offers the components beside it, and nothing more (#2145):
/// what they can ask of it, what they can hear from it, and how it answers.
/// Who asks, and what they do with the answer, is theirs.
///
/// Reached with [maybeOf] from inside Live, and null anywhere else. Live's own
/// search and filter reach the map through it too.
///
/// **Items** are named by what a component knows them by ([LiveTopoItem]):
/// the router, a mesh node by its device id, a device by its MAC. The map's own
/// ids stay the map's.
///
/// **Every call is safe at any time**, during a build or a dispose included;
/// the map takes it up on the next frame.
abstract interface class LiveTopoApi {
  /// The map above [context], or null outside Live. Read without depending on
  /// it: a component asks it from its own events.
  static LiveTopoApi? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LiveTopoScope>()?.api;

  /// What the map draws now, in its own order. Changes as the router's data
  /// does.
  ValueListenable<List<LiveTopoEntry>> get items;

  /// What on the map [query] matches, by what the map draws: an item's name,
  /// the line under it, its MAC or device id. Trimmed and case-folded here; a
  /// query of nothing matches nothing.
  LiveTopoFound find(String query);

  /// Lights [items] on the map, each with the line in [lines] under its name,
  /// until the returned highlight is released.
  ///
  /// - Several held at once stack by [layer], [LiveTopoLayer.active] over
  ///   [LiveTopoLayer.standing], the newest first within a layer: the map
  ///   shows the top one, and as it goes the one under it shows again.
  /// - The top one is shown as it is: one that names nothing lights nothing.
  /// - Items the map does not draw are skipped.
  /// - Not drawn while an item is picked: the pick's path is lit then.
  LiveTopoHighlight highlight(
    Set<LiveTopoItem> items, {
    Map<LiveTopoItem, String> lines = const {},
    LiveTopoLayer layer = LiveTopoLayer.active,
  });

  /// Picks [item] as a tap on the map would: its path lit, framed, and its
  /// details opened. False, and nothing changes, when the map does not draw
  /// [item].
  bool pick(LiveTopoItem item);

  /// Lets go of the pick, if there is one, as Back would.
  void unpick();

  /// What is picked now, whoever picked it, or null. Null once Live has gone.
  ValueListenable<LiveTopoItem?> get picked;
}

/// Where a highlight stacks ([LiveTopoApi.highlight]).
enum LiveTopoLayer {
  /// Held while a setting holds, such as a filter. Under every active one.
  standing,

  /// Held while the user is doing something, such as typing a search or
  /// pointing at a part of a card.
  active,
}

/// One highlight on the map, until it is released.
abstract interface class LiveTopoHighlight {
  /// Lights [items] in its place in the stack, which it keeps.
  void update(Set<LiveTopoItem> items,
      {Map<LiveTopoItem, String> lines = const {}});

  /// Lets it go. Safe more than once, and after Live has gone.
  void release();
}

/// An item on Live's map, by what a component knows it by.
@immutable
sealed class LiveTopoItem {
  const LiveTopoItem._();

  /// The router.
  const factory LiveTopoItem.router() = LiveTopoRouter._;

  /// A mesh node other than the router, by its device id.
  factory LiveTopoItem.node(String deviceId) = LiveTopoNode._;

  /// A device, by its MAC in any case.
  factory LiveTopoItem.device(String mac) = LiveTopoDevice._;
}

final class LiveTopoRouter extends LiveTopoItem {
  const LiveTopoRouter._() : super._();

  @override
  bool operator ==(Object other) => other is LiveTopoRouter;

  @override
  int get hashCode => (LiveTopoRouter).hashCode;

  @override
  String toString() => 'LiveTopoItem.router()';
}

final class LiveTopoNode extends LiveTopoItem {
  LiveTopoNode._(String deviceId)
      : deviceId = deviceId.trim().toUpperCase(),
        super._();

  /// Upper-cased, as device ids are compared.
  final String deviceId;

  @override
  bool operator ==(Object other) =>
      other is LiveTopoNode && other.deviceId == deviceId;

  @override
  int get hashCode => Object.hash(LiveTopoNode, deviceId);

  @override
  String toString() => 'LiveTopoItem.node($deviceId)';
}

final class LiveTopoDevice extends LiveTopoItem {
  LiveTopoDevice._(String mac)
      : mac = mac.trim().toUpperCase(),
        super._();

  /// Upper-cased, as MACs are compared.
  final String mac;

  @override
  bool operator ==(Object other) => other is LiveTopoDevice && other.mac == mac;

  @override
  int get hashCode => Object.hash(LiveTopoDevice, mac);

  @override
  String toString() => 'LiveTopoItem.device($mac)';
}

/// An item as the map draws it.
@immutable
class LiveTopoEntry {
  const LiveTopoEntry({
    required this.item,
    required this.name,
    required this.subtitle,
    required this.key,
  });

  final LiveTopoItem item;

  /// The name under its disc.
  final String name;

  /// What the map says of it beside the name, as drawn; empty when nothing.
  final String subtitle;

  /// A key of the item's own, stable as the map changes, for a component's
  /// identifiers (constitution Article XVI §16.3). Not for parsing.
  final String key;

  @override
  bool operator ==(Object other) =>
      other is LiveTopoEntry &&
      other.item == item &&
      other.name == name &&
      other.subtitle == subtitle &&
      other.key == key;

  @override
  int get hashCode => Object.hash(item, name, subtitle, key);
}

/// What [LiveTopoApi.find] found.
@immutable
class LiveTopoFound {
  const LiveTopoFound({
    required this.entries,
    required this.best,
    required this.lines,
  });

  static const none = LiveTopoFound(entries: [], best: null, lines: {});

  /// What matched, in the map's order.
  final List<LiveTopoEntry> entries;

  /// The one to take a viewer to: the shallowest, by name between equals.
  final LiveTopoItem? best;

  /// Why each matched, where its name does not say: the part of what the map
  /// draws that matched.
  final Map<LiveTopoItem, String> lines;

  Set<LiveTopoItem> get items => {for (final entry in entries) entry.item};
}

/// Puts [api] within reach of what Live holds ([LiveTopoApi.maybeOf]).
class LiveTopoScope extends InheritedWidget {
  const LiveTopoScope({super.key, required this.api, required super.child});

  final LiveTopoApi api;

  @override
  bool updateShouldNotify(LiveTopoScope oldWidget) => api != oldWidget.api;
}

/// Live's side of [LiveTopoApi]: it holds the highlights and tells Live when
/// the one to show has changed. Not for components, which hold a
/// [LiveTopoApi].
class LiveTopoHost implements LiveTopoApi {
  LiveTopoHost({
    required this.onHighlightChanged,
    required this.isDrawn,
    required this.onPick,
    required this.onUnpick,
    required this.onFind,
  });

  /// The highlight to show ([shown]) has changed. Called after a frame.
  final VoidCallback onHighlightChanged;

  /// Whether the map draws the item now.
  final bool Function(LiveTopoItem item) isDrawn;

  /// Picks the item, which the map draws.
  final void Function(LiveTopoItem item) onPick;
  final VoidCallback onUnpick;
  final LiveTopoFound Function(String query) onFind;

  final _items = ValueNotifier<List<LiveTopoEntry>>(const []);
  final _picked = ValueNotifier<LiveTopoItem?>(null);
  final _held = <_Held>[];
  bool _gone = false;
  bool _changeScheduled = false;

  @override
  ValueListenable<List<LiveTopoEntry>> get items => _items;

  @override
  ValueListenable<LiveTopoItem?> get picked => _picked;

  /// The highlight to show: the newest active one, else the newest standing
  /// one, else none.
  ({Set<LiveTopoItem> items, Map<LiveTopoItem, String> lines})? get shown {
    for (final layer in const [LiveTopoLayer.active, LiveTopoLayer.standing]) {
      final top = _held.lastWhereOrNull((held) => held.layer == layer);
      if (top != null) return (items: top.items, lines: top.lines);
    }
    return null;
  }

  /// What the map draws now. Live sets it after the frame that drew it.
  void showItems(List<LiveTopoEntry> entries) {
    if (_gone || listEquals(entries, _items.value)) return;
    _items.value = List.unmodifiable(entries);
  }

  /// What is picked now, as Live has it.
  void showPicked(LiveTopoItem? item) {
    if (_gone) return;
    _picked.value = item;
  }

  @override
  LiveTopoFound find(String query) =>
      _gone ? LiveTopoFound.none : onFind(query);

  @override
  LiveTopoHighlight highlight(
    Set<LiveTopoItem> items, {
    Map<LiveTopoItem, String> lines = const {},
    LiveTopoLayer layer = LiveTopoLayer.active,
  }) {
    final held = _Held(this, layer, items, lines);
    if (_gone) return held..released = true;
    _held.add(held);
    _changed();
    return held;
  }

  @override
  bool pick(LiveTopoItem item) {
    if (_gone || !isDrawn(item)) return false;
    _whenSafe(() => onPick(item));
    return true;
  }

  @override
  void unpick() {
    if (_gone) return;
    _whenSafe(onUnpick);
  }

  /// Live has gone: every highlight with it, and the pick.
  void dispose() {
    if (_gone) return;
    _gone = true;
    for (final held in _held) {
      held.released = true;
    }
    _held.clear();
    _picked.value = null;
  }

  void _update(_Held held) {
    if (!held.released) _changed();
  }

  void _release(_Held held) {
    if (held.released) return;
    held.released = true;
    if (_held.remove(held)) _changed();
  }

  /// Tells Live after the frame: a call may come while a tree is being built
  /// or torn down, when Live may not rebuild. Several in one frame make one.
  void _changed() {
    if (_changeScheduled) return;
    _changeScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _changeScheduled = false;
      if (!_gone) onHighlightChanged();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// [action] now, or after the frame when a frame is being built.
  void _whenSafe(VoidCallback action) {
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      action();
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!_gone) action();
    });
  }
}

class _Held implements LiveTopoHighlight {
  _Held(this._host, this.layer, Set<LiveTopoItem> items,
      Map<LiveTopoItem, String> lines)
      : items = Set.unmodifiable(items),
        lines = Map.unmodifiable(lines);

  final LiveTopoHost _host;
  final LiveTopoLayer layer;
  Set<LiveTopoItem> items;
  Map<LiveTopoItem, String> lines;
  bool released = false;

  @override
  void update(Set<LiveTopoItem> items,
      {Map<LiveTopoItem, String> lines = const {}}) {
    if (released) return;
    // The same again changes nothing, and asks the map for no frame.
    if (setEquals(items, this.items) && mapEquals(lines, this.lines)) return;
    this.items = Set.unmodifiable(items);
    this.lines = Map.unmodifiable(lines);
    _host._update(this);
  }

  @override
  void release() => _host._release(this);
}

extension<T> on List<T> {
  T? lastWhereOrNull(bool Function(T element) test) {
    for (var i = length - 1; i >= 0; i--) {
      if (test(this[i])) return this[i];
    }
    return null;
  }
}
