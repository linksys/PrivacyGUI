import 'package:flutter/foundation.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_topo_api.dart';

/// A [LiveTopoApi] for testing a component of Live's map without Live: it
/// records what is asked of it, answers [find] from [found], and lets a test
/// say what the map draws ([items]) and what is picked ([picked]).
class FakeLiveTopoApi implements LiveTopoApi {
  /// What [find] answers, by query; [LiveTopoFound.none] for any other.
  final found = <String, LiveTopoFound>{};

  /// Every highlight asked for, in order, released ones included.
  final highlights = <FakeLiveTopoHighlight>[];

  /// Every item [pick] was asked for, in order.
  final picks = <LiveTopoItem>[];

  /// How many times [unpick] was called.
  int unpicks = 0;

  @override
  final ValueNotifier<List<LiveTopoEntry>> items = ValueNotifier(const []);

  @override
  final ValueNotifier<LiveTopoItem?> picked = ValueNotifier(null);

  /// The highlights still held.
  List<FakeLiveTopoHighlight> get held => [
        for (final h in highlights)
          if (!h.released) h
      ];

  @override
  LiveTopoFound find(String query) => found[query] ?? LiveTopoFound.none;

  @override
  LiveTopoHighlight highlight(
    Set<LiveTopoItem> items, {
    Map<LiveTopoItem, String> lines = const {},
    LiveTopoLayer layer = LiveTopoLayer.active,
  }) {
    final h = FakeLiveTopoHighlight._(layer, items, lines);
    highlights.add(h);
    return h;
  }

  /// Picks [item], as the map would report it.
  @override
  bool pick(LiveTopoItem item) {
    picks.add(item);
    picked.value = item;
    return true;
  }

  @override
  void unpick() {
    unpicks++;
    picked.value = null;
  }
}

class FakeLiveTopoHighlight implements LiveTopoHighlight {
  FakeLiveTopoHighlight._(this.layer, this.items, this.lines);

  final LiveTopoLayer layer;
  Set<LiveTopoItem> items;
  Map<LiveTopoItem, String> lines;
  bool released = false;

  @override
  void update(Set<LiveTopoItem> items,
      {Map<LiveTopoItem, String> lines = const {}}) {
    this.items = items;
    this.lines = lines;
  }

  @override
  void release() => released = true;
}
