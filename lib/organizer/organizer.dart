import 'package:uuid/uuid.dart';

import 'tags.dart';

export 'tags.dart';

/// Number of colors in the album palette; [Album.color] indexes into it.
const albumColorCount = 10;

/// Longest accepted album name, after trimming.
const albumNameMaxLength = 40;

/// A user-defined group of notes. [createdAt] is a UTC instant.
class Album {
  Album({
    required this.id,
    required this.name,
    required this.emoji,
    required this.color,
    required Set<String> noteIds,
    required this.createdAt,
  }) : noteIds = Set.unmodifiable(noteIds);

  factory Album._fromJson(Object? json) {
    final map = _as<Map<dynamic, dynamic>>(json);
    final color = _as<int>(map['color']);
    return Album(
      id: _as<String>(map['id']),
      name: _as<String>(map['name']),
      emoji: _as<String>(map['emoji']),
      color: _checkColor(color),
      noteIds: _idSet(map['noteIds']),
      createdAt: _instant(map['createdAt']),
    );
  }

  final String id;
  final String name;
  final String emoji;
  final int color;
  final Set<String> noteIds;
  final DateTime createdAt;

  Album copyWith({
    String? name,
    String? emoji,
    int? color,
    Set<String>? noteIds,
  }) => Album(
    id: id,
    name: name ?? this.name,
    emoji: emoji ?? this.emoji,
    color: color ?? this.color,
    noteIds: noteIds ?? this.noteIds,
    createdAt: createdAt,
  );

  Map<String, dynamic> _toJson() => {
    'id': id,
    'name': name,
    'emoji': emoji,
    'color': color,
    'noteIds': noteIds.toList()..sort(),
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}

/// Favorites, albums and tags. Immutable: every operation returns a new
/// instance. Only [touched] changes [updatedAt]. Operations on an unknown album
/// id or tag change nothing.
class Organizer {
  Organizer._({
    required Set<String> favorites,
    required List<Album> albums,
    required List<PersonalTag> personalTags,
    required Map<String, NoteTags> noteTags,
    required this.updatedAt,
  }) : favorites = Set.unmodifiable(favorites),
       albums = List.unmodifiable(albums),
       personalTags = List.unmodifiable(personalTags),
       noteTags = Map.unmodifiable({
         for (final entry in noteTags.entries)
           if (!entry.value.isEmpty) entry.key: entry.value,
       });

  /// Reads version 1, which has no tags, and version 2. Tag keys that are
  /// neither themes nor existing personal tags are dropped.
  ///
  /// Throws [FormatException] on an unsupported version or a missing or
  /// mistyped field.
  factory Organizer.fromJson(Map<dynamic, dynamic> json) {
    final version = json['version'];
    if (version != 1 && version != _jsonVersion) {
      throw const FormatException('unsupported organizer version');
    }
    final personalTags = <String, PersonalTag>{};
    var noteTags = const <String, NoteTags>{};
    if (version == _jsonVersion) {
      for (final item in _as<List<dynamic>>(json['personalTags'])) {
        final tag = _personalTagFromJson(item);
        personalTags.putIfAbsent(tag.id, () => tag);
      }
      noteTags = _noteTagsFromJson(json['noteTags'], personalTags.keys.toSet());
    }
    final albums = <String, Album>{};
    for (final item in _as<List<dynamic>>(json['albums'])) {
      final album = Album._fromJson(item);
      albums.putIfAbsent(album.id, () => album);
    }
    final updatedAt = json['updatedAt'];
    return Organizer._(
      favorites: _idSet(json['favorites']),
      albums: _sorted(albums.values),
      personalTags: _sortedTags(personalTags.values),
      noteTags: noteTags,
      updatedAt: updatedAt == null ? null : _instant(updatedAt),
    );
  }

  static const _jsonVersion = 2;

  static final empty = Organizer._(
    favorites: const {},
    albums: const [],
    personalTags: const [],
    noteTags: const {},
    updatedAt: null,
  );

  final Set<String> favorites;

  /// Ordered by [Album.createdAt], oldest first.
  final List<Album> albums;

  /// Ordered by [PersonalTag.createdAt], oldest first.
  final List<PersonalTag> personalTags;

  /// Tags by note id; a note without any has no entry.
  final Map<String, NoteTags> noteTags;

  final DateTime? updatedAt;

  bool isFavorite(String noteId) => favorites.contains(noteId);

  Album? albumById(String id) {
    for (final album in albums) {
      if (album.id == id) return album;
    }
    return null;
  }

  Organizer setFavorite(Iterable<String> noteIds, bool favorite) => _copy(
    favorites: favorite
        ? favorites.union(noteIds.toSet())
        : favorites.difference(noteIds.toSet()),
  );

  /// Throws [ArgumentError] if the trimmed [name] is empty or too long.
  Organizer addAlbum({
    required String name,
    required String emoji,
    required int color,
    DateTime? now,
  }) => _copy(
    albums: _sorted([
      ...albums,
      Album(
        id: const Uuid().v4(),
        name: _checkName(name),
        emoji: emoji,
        color: _checkColor(color),
        noteIds: const {},
        createdAt: (now ?? DateTime.now()).toUtc(),
      ),
    ]),
  );

  /// Throws [ArgumentError] if the trimmed [name] is empty or too long.
  Organizer updateAlbum(String id, {String? name, String? emoji, int? color}) {
    final checked = name == null ? null : _checkName(name);
    return _mapAlbum(
      id,
      (a) => a.copyWith(
        name: checked,
        emoji: emoji,
        color: color == null ? null : _checkColor(color),
      ),
    );
  }

  Organizer deleteAlbum(String id) => _copy(
    albums: [
      for (final a in albums)
        if (a.id != id) a,
    ],
  );

  Organizer addToAlbum(String albumId, Iterable<String> noteIds) => _mapAlbum(
    albumId,
    (a) => a.copyWith(noteIds: a.noteIds.union(noteIds.toSet())),
  );

  Organizer removeFromAlbum(String albumId, Iterable<String> noteIds) =>
      _mapAlbum(
        albumId,
        (a) => a.copyWith(noteIds: a.noteIds.difference(noteIds.toSet())),
      );

  /// The tag keys shown on a note.
  Set<String> visibleTags(String noteId) => noteTags[noteId]?.visible ?? {};

  /// Replaces the model's tags of a note; the user's choices are kept.
  ///
  /// Throws [ArgumentError] if an id is not a [ThemeTag] id.
  Organizer setAutoTags(String noteId, Set<String> themeIds) {
    if (themeIds.any((id) => ThemeTag.fromId(id) == null)) {
      throw ArgumentError('not a theme id');
    }
    return _mapTags([
      noteId,
    ], (t) => NoteTags(auto: themeIds, added: t.added, removed: t.removed));
  }

  Organizer addTag(Iterable<String> noteIds, String tagKey) {
    if (ThemeTag.fromId(tagKey) == null &&
        !personalTags.any((t) => t.id == tagKey)) {
      return this;
    }
    return _mapTags(
      noteIds,
      (t) => NoteTags(
        auto: t.auto,
        added: {...t.added, tagKey},
        removed: t.removed.difference({tagKey}),
      ),
    );
  }

  /// Changes only the notes that show the tag. There, a theme is remembered as
  /// removed, so the model cannot bring it back; a personal tag is only taken
  /// off, as the model never assigns it.
  Organizer removeTag(Iterable<String> noteIds, String tagKey) {
    final isTheme = ThemeTag.fromId(tagKey) != null;
    return _mapTags(noteIds, (t) {
      if (!t.visible.contains(tagKey)) return t;
      return NoteTags(
        auto: t.auto,
        added: t.added.difference({tagKey}),
        removed: isTheme ? {...t.removed, tagKey} : t.removed,
      );
    });
  }

  /// Throws [ArgumentError] if the trimmed [name] is empty, too long or used by
  /// another personal tag, ignoring case. Clashes with theme display names are
  /// checked by the UI, which has them.
  Organizer addPersonalTag({required String name, DateTime? now}) => _copy(
    personalTags: _sortedTags([
      ...personalTags,
      PersonalTag(
        id: const Uuid().v4(),
        name: _checkTagName(name),
        createdAt: (now ?? DateTime.now()).toUtc(),
      ),
    ]),
  );

  /// Same name rules as [addPersonalTag].
  Organizer renamePersonalTag(String id, String name) {
    final checked = _checkTagName(name, exceptId: id);
    return _copy(
      personalTags: [
        for (final t in personalTags)
          t.id == id
              ? PersonalTag(id: id, name: checked, createdAt: t.createdAt)
              : t,
      ],
    );
  }

  /// Also takes the tag off every note.
  Organizer deletePersonalTag(String id) {
    if (!personalTags.any((t) => t.id == id)) return this;
    return _copy(
      personalTags: [
        for (final t in personalTags)
          if (t.id != id) t,
      ],
      noteTags: {
        for (final entry in noteTags.entries)
          entry.key: NoteTags(
            auto: entry.value.auto.difference({id}),
            added: entry.value.added.difference({id}),
            removed: entry.value.removed.difference({id}),
          ),
      },
    );
  }

  /// Forgets every note id not in [liveNoteIds].
  Organizer pruned(Set<String> liveNoteIds) => _copy(
    favorites: favorites.intersection(liveNoteIds),
    albums: [
      for (final a in albums)
        a.copyWith(noteIds: a.noteIds.intersection(liveNoteIds)),
    ],
    noteTags: {
      for (final entry in noteTags.entries)
        if (liveNoteIds.contains(entry.key)) entry.key: entry.value,
    },
  );

  Organizer touched(DateTime now) => _copy(updatedAt: now.toUtc());

  Map<String, dynamic> toJson() => {
    'version': _jsonVersion,
    'favorites': favorites.toList()..sort(),
    'albums': [for (final a in albums) a._toJson()],
    'personalTags': [for (final t in personalTags) _personalTagToJson(t)],
    'noteTags': {
      for (final id in noteTags.keys.toList()..sort())
        id: _noteTagToJson(noteTags[id]!),
    },
    'updatedAt': updatedAt?.toUtc().toIso8601String(),
  };

  Organizer _copy({
    Set<String>? favorites,
    List<Album>? albums,
    List<PersonalTag>? personalTags,
    Map<String, NoteTags>? noteTags,
    DateTime? updatedAt,
  }) => Organizer._(
    favorites: favorites ?? this.favorites,
    albums: albums ?? this.albums,
    personalTags: personalTags ?? this.personalTags,
    noteTags: noteTags ?? this.noteTags,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Organizer _mapAlbum(String id, Album Function(Album) change) =>
      _copy(albums: [for (final a in albums) a.id == id ? change(a) : a]);

  Organizer _mapTags(
    Iterable<String> noteIds,
    NoteTags Function(NoteTags) change,
  ) => _copy(
    noteTags: {
      ...noteTags,
      for (final id in noteIds) id: change(noteTags[id] ?? NoteTags()),
    },
  );

  String _checkTagName(String name, {String? exceptId}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > personalTagNameMaxLength) {
      // The name itself is not attached: it must never reach a log.
      throw ArgumentError('invalid tag name length');
    }
    final lower = trimmed.toLowerCase();
    if (personalTags.any(
      (t) => t.id != exceptId && t.name.toLowerCase() == lower,
    )) {
      throw ArgumentError('tag name already used');
    }
    return trimmed;
  }
}

/// Oldest first; the id breaks ties so the order survives a round trip.
List<Album> _sorted(Iterable<Album> albums) => albums.toList()
  ..sort((a, b) {
    final byDate = a.createdAt.compareTo(b.createdAt);
    return byDate != 0 ? byDate : a.id.compareTo(b.id);
  });

/// Same order as [_sorted].
List<PersonalTag> _sortedTags(Iterable<PersonalTag> tags) =>
    tags.toList()..sort((a, b) {
      final byDate = a.createdAt.compareTo(b.createdAt);
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });

PersonalTag _personalTagFromJson(Object? json) {
  final map = _as<Map<dynamic, dynamic>>(json);
  return PersonalTag(
    id: _as<String>(map['id']),
    name: _as<String>(map['name']),
    createdAt: _instant(map['createdAt']),
  );
}

Map<String, dynamic> _personalTagToJson(PersonalTag tag) => {
  'id': tag.id,
  'name': tag.name,
  'createdAt': tag.createdAt.toUtc().toIso8601String(),
};

/// `auto` keeps only theme ids; `added` and `removed` also [personalIds].
Map<String, NoteTags> _noteTagsFromJson(Object? json, Set<String> personalIds) {
  bool isTheme(String key) => ThemeTag.fromId(key) != null;
  bool isKnown(String key) => isTheme(key) || personalIds.contains(key);
  return _as<Map<dynamic, dynamic>>(json).map((noteId, value) {
    final map = _as<Map<dynamic, dynamic>>(value);
    return MapEntry(
      _as<String>(noteId),
      NoteTags(
        auto: _idSet(map['auto']).where(isTheme).toSet(),
        added: _idSet(map['added']).where(isKnown).toSet(),
        removed: _idSet(map['removed']).where(isKnown).toSet(),
      ),
    );
  });
}

Map<String, dynamic> _noteTagToJson(NoteTags tags) => {
  'auto': tags.auto.toList()..sort(),
  'added': tags.added.toList()..sort(),
  'removed': tags.removed.toList()..sort(),
};

/// [color] if it indexes the palette, else 0.
int _checkColor(int color) => color >= 0 && color < albumColorCount ? color : 0;

String _checkName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty || trimmed.length > albumNameMaxLength) {
    // The name itself is not attached: it must never reach a log.
    throw ArgumentError('invalid album name length');
  }
  return trimmed;
}

T _as<T>(Object? value) {
  if (value is T) return value;
  throw const FormatException('invalid organizer field');
}

Set<String> _idSet(Object? value) => {
  for (final id in _as<List<dynamic>>(value)) _as<String>(id),
};

DateTime _instant(Object? value) => DateTime.parse(_as<String>(value)).toUtc();
