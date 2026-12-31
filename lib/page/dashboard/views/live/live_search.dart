import 'package:flutter/foundation.dart';
import 'package:privacy_gui/page/dashboard/views/live/live_topo_api.dart';

/// Live's search on the map (#2153), a component of the map's: it reaches the
/// map through [LiveTopoApi] alone.
///
/// - While the query has text, what it matches is lit on the map, each with
///   why it matched under its name, over a standing highlight such as the
///   filter's.
/// - One match is picked, as the reference's "show on map" pointed at one
///   thing. A wider query, or a cleared one, lets that pick go.
/// - Several matches let go of any pick, whoever made it, and are listed
///   ([results]); the row pointed at is then the one lit.
/// - Enter picks the shallowest match.
///
/// Notifies when [results] may have changed.
class LiveSearch extends ChangeNotifier {
  LiveSearch(this._map, this.query) {
    query.addListener(_onQuery);
    _map.items.addListener(_onItems);
    _map.picked.addListener(_onPicked);
  }

  final LiveTopoApi _map;

  /// What is typed, which the search field writes.
  final ValueListenable<String> query;

  LiveTopoFound _found = LiveTopoFound.none;
  LiveTopoHighlight? _lit;

  /// The item the search picked because it matched it alone, while that pick
  /// lasts.
  LiveTopoItem? _searchPick;

  /// The result the pointer or the keyboard is on, if any.
  LiveTopoItem? _hovered;

  /// What to list under the search: what it matches, in the map's order,
  /// while it matches several and nothing is picked.
  List<LiveTopoEntry> get results =>
      _map.picked.value != null || _found.entries.length < 2
          ? const []
          : _found.entries;

  /// Enter: the shallowest match, picked.
  void submit() {
    if (_found.best case final best?) pickResult(best);
  }

  /// A result tapped, or Enter: the viewer's pick, not the search's.
  void pickResult(LiveTopoItem item) {
    _searchPick = null;
    // The list closes under the pointer as the pick shows, which leaves no
    // row to say the pointer left: the search's mark comes back now, for when
    // the list does.
    _hovered = null;
    _show();
    _map.pick(item);
  }

  /// The result pointed at or focused, or none any more (null).
  void hover(LiveTopoItem? item) {
    if (_hovered == item) return;
    _hovered = item;
    _show();
  }

  void _onQuery() {
    // The results the pointer was on are gone with the query they listed.
    _hovered = null;
    _found = _map.find(query.value);
    _show();
    final matched = _found.entries;
    if (matched.length == 1) {
      final single = matched.single.item;
      _map.pick(single);
      _searchPick = single;
    } else if (matched.length > 1) {
      // The list replaces the pick, whoever made it.
      _searchPick = null;
      _map.unpick();
    } else if (_searchPick != null) {
      // The query no longer singles out what it picked: the pick goes, and
      // the results come back.
      if (_map.picked.value == _searchPick) _map.unpick();
      _searchPick = null;
    }
    notifyListeners();
  }

  /// A new graph can change what the query matches.
  void _onItems() {
    _found = _map.find(query.value);
    _show();
    notifyListeners();
  }

  void _onPicked() {
    // Another item picked is the viewer's pick, not the search's.
    if (_map.picked.value != _searchPick) _searchPick = null;
    // A pick hides the list, and back from it the list shows with no row
    // pointed at yet: a row the pointer was on went without saying so.
    if (_hovered != null) {
      _hovered = null;
      _show();
    }
    notifyListeners();
  }

  /// The search's highlight: what it matches, or the one result pointed at,
  /// while the query has text; none without.
  void _show() {
    if (query.value.trim().isEmpty) {
      _lit?.release();
      _lit = null;
      return;
    }
    final hovered = _hovered;
    final items = hovered != null && _found.items.contains(hovered)
        ? {hovered}
        : _found.items;
    final lines = {
      for (final item in items)
        if (_found.lines[item] case final line?) item: line,
    };
    if (_lit case final lit?) {
      lit.update(items, lines: lines);
    } else {
      _lit = _map.highlight(items, lines: lines);
    }
  }

  @override
  void dispose() {
    query.removeListener(_onQuery);
    _map.items.removeListener(_onItems);
    _map.picked.removeListener(_onPicked);
    _lit?.release();
    super.dispose();
  }
}
