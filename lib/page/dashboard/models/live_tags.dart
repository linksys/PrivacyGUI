import 'dart:convert';

import 'package:equatable/equatable.dart';

/// A tag the user made on Live (#2153): a name, and the devices that carry it.
class LiveTag extends Equatable {
  const LiveTag({required this.id, required this.name});

  /// `tag-<n>`, which no derived mark's id can be, so a tag and a derived mark
  /// share one "which mark is on" without a second field.
  final String id;
  final String name;

  Map<String, Object?> toJson() => {'id': id, 'name': name};

  static LiveTag? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], name = json['name'];
    if (id is! String || name is! String) return null;
    return LiveTag(id: id, name: name);
  }

  @override
  List<Object?> get props => [id, name];
}

/// The user's tags on one router, and the mark Live shows (#2153).
class LiveTagsState extends Equatable {
  const LiveTagsState({
    this.tags = const [],
    this.devices = const {},
    this.activeMark,
  });

  /// In the order they were made.
  final List<LiveTag> tags;

  /// A tag's devices, by tag id, each by its MAC in upper case.
  final Map<String, Set<String>> devices;

  /// The id of the mark that is on — a derived mark's or a tag's — or null.
  final String? activeMark;

  Set<String> devicesOf(String tagId) => devices[tagId] ?? const {};

  Set<String> tagsOf(String mac) {
    final key = mac.toUpperCase();
    return {
      for (final entry in devices.entries)
        if (entry.value.contains(key)) entry.key,
    };
  }

  LiveTagsState copyWith({
    List<LiveTag>? tags,
    Map<String, Set<String>>? devices,
  }) =>
      LiveTagsState(
        tags: tags ?? this.tags,
        devices: devices ?? this.devices,
        activeMark: activeMark,
      );

  LiveTagsState withActiveMark(String? id) =>
      LiveTagsState(tags: tags, devices: devices, activeMark: id);

  String toJsonString() => jsonEncode({
        'tags': [for (final tag in tags) tag.toJson()],
        'devices': {
          for (final entry in devices.entries) entry.key: entry.value.toList(),
        },
        'activeMark': activeMark,
      });

  /// What was stored, or nothing: a value this cannot read is not the user's
  /// tags, and a page that would not open over it would be worse.
  static LiveTagsState fromJsonString(String source) {
    try {
      final json = jsonDecode(source);
      if (json is! Map) return const LiveTagsState();
      final tags = [
        for (final tag in (json['tags'] as List?) ?? const [])
          if (LiveTag.fromJson(tag) case final LiveTag t) t,
      ];
      final known = {for (final tag in tags) tag.id};
      final devices = <String, Set<String>>{
        for (final entry in ((json['devices'] as Map?) ?? const {}).entries)
          if (known.contains(entry.key) && entry.value is List)
            entry.key as String: {
              for (final mac in entry.value as List)
                if (mac is String) mac.toUpperCase(),
            },
      };
      final active = json['activeMark'];
      return LiveTagsState(
        tags: tags,
        devices: devices,
        activeMark: active is String ? active : null,
      );
    } on FormatException {
      return const LiveTagsState();
    }
  }

  @override
  List<Object?> get props => [tags, devices, activeMark];
}
