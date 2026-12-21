import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/admin/providers/system_info_data_provider.dart';
import 'package:privacy_gui/page/dashboard/models/live_tags.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'package:privacy_gui/page/dashboard/models/live_tags.dart';

/// The user's tags on Live, and the mark it shows (#2153).
///
/// Kept in this browser's local storage, not on the router (decided
/// 2026-12-21): they are the user's own arrangement, as the dashboard's layout
/// is. Keyed by the router's serial number, as device analytics already is
/// (`device_analytics_persistence.dart`), so a tag made on one router does not
/// show on another. Unlike there, an unknown serial keeps nothing rather than
/// falling back to a key every router would share.
final liveTagsProvider = AsyncNotifierProvider<LiveTagsNotifier, LiveTagsState>(
    LiveTagsNotifier.new);

class LiveTagsNotifier extends AsyncNotifier<LiveTagsState> {
  /// The router these tags belong to, or null when it is not known.
  String? _serial;

  static const _keyPrefix = 'live_tags';

  String _key(String serial) => '${_keyPrefix}_$serial';

  @override
  Future<LiveTagsState> build() async {
    final info = await ref.watch(systemInfoDataProvider.future);
    final serial = info.model.serialNumber;
    _serial = serial.isEmpty ? null : serial;
    final key = _serial;
    if (key == null) return const LiveTagsState();
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_key(key));
    return stored == null
        ? const LiveTagsState()
        : LiveTagsState.fromJsonString(stored);
  }

  LiveTagsState get _current => state.valueOrNull ?? const LiveTagsState();

  Future<void> _save(LiveTagsState next) async {
    final serial = _serial;
    if (serial == null) return;
    state = AsyncData(next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(serial), next.toJsonString());
  }

  /// A name the user can tell from every other tag's, or null.
  String? _usableName(String name, {String? except}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final taken = _current.tags.any(
        (t) => t.id != except && t.name.toLowerCase() == trimmed.toLowerCase());
    return taken ? null : trimmed;
  }

  /// Makes a tag and returns its id, or null when the name is empty, is
  /// already a tag's, or there is no router to keep it for.
  Future<String?> create(String name) async {
    if (_serial == null) return null;
    final usable = _usableName(name);
    if (usable == null) return null;
    final ids = _current.tags
        .map((t) => int.tryParse(t.id.replaceFirst('tag-', '')) ?? 0);
    final id = 'tag-${ids.fold(0, (a, b) => a > b ? a : b) + 1}';
    await _save(_current
        .copyWith(tags: [..._current.tags, LiveTag(id: id, name: usable)]));
    return id;
  }

  /// Renames a tag; false when the name is not usable.
  Future<bool> rename(String id, String name) async {
    final usable = _usableName(name, except: id);
    if (usable == null) return false;
    await _save(_current.copyWith(tags: [
      for (final tag in _current.tags)
        tag.id == id ? LiveTag(id: id, name: usable) : tag,
    ]));
    return true;
  }

  /// Deletes a tag, and takes it off every device. A mark on it goes too.
  Future<void> delete(String id) async {
    final next = _current.copyWith(
      tags: [..._current.tags.where((t) => t.id != id)],
      devices: {..._current.devices}..remove(id),
    );
    await _save(next.activeMark == id ? next.withActiveMark(null) : next);
  }

  Future<void> assign(String tagId, String mac) async {
    final key = mac.toUpperCase();
    await _save(_current.copyWith(devices: {
      ..._current.devices,
      tagId: {..._current.devicesOf(tagId), key},
    }));
  }

  Future<void> unassign(String tagId, String mac) async {
    final key = mac.toUpperCase();
    await _save(_current.copyWith(devices: {
      ..._current.devices,
      tagId: {..._current.devicesOf(tagId)}..remove(key),
    }));
  }

  /// Which mark is on: a derived mark's id or a tag's, or null for none.
  Future<void> setActiveMark(String? id) => _save(_current.withActiveMark(id));
}
