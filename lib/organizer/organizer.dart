import 'package:uuid/uuid.dart';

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

/// Favorites and albums. Immutable: every operation returns a new instance.
/// Only [touched] changes [updatedAt]. Operations on an unknown album id
/// change nothing.
class Organizer {
  Organizer._({
    required Set<String> favorites,
    required List<Album> albums,
    required this.updatedAt,
  }) : favorites = Set.unmodifiable(favorites),
       albums = List.unmodifiable(albums);

  /// Throws [FormatException] on an unsupported version or a missing or
  /// mistyped field.
  factory Organizer.fromJson(Map<dynamic, dynamic> json) {
    if (json['version'] != _jsonVersion) {
      throw const FormatException('unsupported organizer version');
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
      updatedAt: updatedAt == null ? null : _instant(updatedAt),
    );
  }

  static const _jsonVersion = 1;

  static final empty = Organizer._(
    favorites: const {},
    albums: const [],
    updatedAt: null,
  );

  final Set<String> favorites;

  /// Ordered by [Album.createdAt], oldest first.
  final List<Album> albums;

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

  /// Forgets every note id not in [liveNoteIds].
  Organizer pruned(Set<String> liveNoteIds) => _copy(
    favorites: favorites.intersection(liveNoteIds),
    albums: [
      for (final a in albums)
        a.copyWith(noteIds: a.noteIds.intersection(liveNoteIds)),
    ],
  );

  Organizer touched(DateTime now) => _copy(updatedAt: now.toUtc());

  Map<String, dynamic> toJson() => {
    'version': _jsonVersion,
    'favorites': favorites.toList()..sort(),
    'albums': [for (final a in albums) a._toJson()],
    'updatedAt': updatedAt?.toUtc().toIso8601String(),
  };

  Organizer _copy({
    Set<String>? favorites,
    List<Album>? albums,
    DateTime? updatedAt,
  }) => Organizer._(
    favorites: favorites ?? this.favorites,
    albums: albums ?? this.albums,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Organizer _mapAlbum(String id, Album Function(Album) change) =>
      _copy(albums: [for (final a in albums) a.id == id ? change(a) : a]);
}

/// Oldest first; the id breaks ties so the order survives a round trip.
List<Album> _sorted(Iterable<Album> albums) => albums.toList()
  ..sort((a, b) {
    final byDate = a.createdAt.compareTo(b.createdAt);
    return byDate != 0 ? byDate : a.id.compareTo(b.id);
  });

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
