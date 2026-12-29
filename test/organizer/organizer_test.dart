import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/organizer/organizer.dart';

void main() {
  final t0 = DateTime.utc(2026, 1, 1);
  final t1 = DateTime.utc(2026, 1, 2);

  Organizer two() => Organizer.empty
      .addAlbum(name: 'Viaggi', emoji: '🌊', color: 3, now: t0)
      .addAlbum(name: 'Casa', emoji: '🏠', color: 1, now: t1);

  Map<String, dynamic> album(String id, {Object? color = 0}) => {
    'id': id,
    'name': 'Viaggi',
    'emoji': '🌊',
    'color': color,
    'noteIds': ['n1', 'n1'],
    'createdAt': t0.toIso8601String(),
  };

  test('setFavorite adds and removes', () {
    final added = Organizer.empty.setFavorite(['a', 'b'], true);
    expect(added.favorites, {'a', 'b'});
    expect(added.isFavorite('a'), true);
    final removed = added.setFavorite(['a'], false);
    expect(removed.favorites, {'b'});
    expect(removed.isFavorite('a'), false);
    expect(added.favorites, {'a', 'b'});
    expect(() => added.favorites.add('c'), throwsUnsupportedError);
  });

  test('a note can be in several albums', () {
    var o = two();
    for (final a in o.albums) {
      o = o.addToAlbum(a.id, ['n1', 'n2']);
    }
    expect(o.albums.map((a) => a.noteIds), [
      {'n1', 'n2'},
      {'n1', 'n2'},
    ]);
    o = o.removeFromAlbum(o.albums.first.id, ['n1']);
    expect(o.albums.first.noteIds, {'n2'});
    expect(o.albums.last.noteIds, {'n1', 'n2'});
  });

  test('addAlbum trims, assigns ids and orders by createdAt', () {
    final o = two().addAlbum(
      name: '  Prima  ',
      emoji: '📚',
      color: 2,
      now: DateTime.utc(2025),
    );
    expect(o.albums.map((a) => a.name), ['Prima', 'Viaggi', 'Casa']);
    expect(o.albums.map((a) => a.id).toSet(), hasLength(3));
    expect(o.albumById(o.albums.first.id)?.name, 'Prima');
    expect(o.albumById('missing'), isNull);
  });

  test('updateAlbum changes only the target album', () {
    final o = two();
    final u = o.updateAlbum(o.albums.first.id, name: ' Mare ', color: 5);
    expect(u.albums.first.name, 'Mare');
    expect(u.albums.first.color, 5);
    expect(u.albums.first.emoji, '🌊');
    expect(u.albums.last.name, 'Casa');
  });

  test('deleteAlbum keeps other albums and favorites', () {
    final o = two().setFavorite(['n1'], true);
    final d = o.deleteAlbum(o.albums.first.id);
    expect(d.albums.map((a) => a.name), ['Casa']);
    expect(d.favorites, {'n1'});
  });

  test('pruned drops unknown ids from favorites and albums', () {
    var o = two().setFavorite(['n1', 'gone'], true);
    o = o.addToAlbum(o.albums.first.id, ['n1', 'gone']);
    final p = o.pruned({'n1'});
    expect(p.favorites, {'n1'});
    expect(p.albums.first.noteIds, {'n1'});
    expect(p.albums, hasLength(2));
  });

  test('addAlbum rejects blank and 41-char names', () {
    for (final name in ['', '   ', 'x' * 41]) {
      expect(
        () => Organizer.empty.addAlbum(name: name, emoji: '🌊', color: 0),
        throwsArgumentError,
      );
      final o = two();
      expect(
        () => o.updateAlbum(o.albums.first.id, name: name),
        throwsArgumentError,
      );
    }
    expect(
      Organizer.empty.addAlbum(name: 'x' * 40, emoji: '🌊', color: 0).albums,
      hasLength(1),
    );
  });

  Map<String, dynamic> v2({Object? personalTags, Object? noteTags}) => {
    'version': 2,
    'favorites': <Object>[],
    'albums': <Object>[],
    'personalTags': personalTags ?? <Object>[],
    'noteTags': noteTags ?? <String, Object>{},
    'updatedAt': null,
  };

  Map<String, dynamic> personal(String id, [String name = 'Uni']) => {
    'id': id,
    'name': name,
    'createdAt': t0.toIso8601String(),
  };

  test('fromJson rejects unsupported versions', () {
    for (final version in [0, 3, '2', null]) {
      expect(
        () => Organizer.fromJson(v2()..['version'] = version),
        throwsFormatException,
        reason: '$version',
      );
    }
  });

  test('fromJson reads version 1 with empty tags', () {
    final o = Organizer.fromJson({
      'version': 1,
      'favorites': ['f'],
      'albums': [album('a')],
      'updatedAt': null,
    });
    expect(o.favorites, {'f'});
    expect(o.personalTags, isEmpty);
    expect(o.noteTags, isEmpty);
    expect(o.toJson()['version'], 2);
  });

  test('version 2 round trip is stable', () {
    var o = two()
        .addPersonalTag(name: 'Uni', now: t0)
        .addPersonalTag(name: 'Orto', now: t1);
    final id = o.personalTags.first.id;
    o = o
        .setAutoTags('b', {'stress', 'lavoro'})
        .removeTag(['b'], 'stress')
        .addTag(['b', 'a'], id)
        .addTag(['b'], 'amore');
    final first = jsonEncode(o.toJson());
    final back = Organizer.fromJson(jsonDecode(first) as Map);
    expect(jsonEncode(back.toJson()), first);
    final json = o.toJson();
    expect((json['noteTags'] as Map).keys, ['a', 'b']);
    expect((json['noteTags'] as Map)['b'], {
      'auto': ['lavoro', 'stress'],
      'added': [id, 'amore']..sort(),
      'removed': ['stress'],
    });
    expect((json['personalTags'] as List).first, {
      'id': id,
      'name': 'Uni',
      'createdAt': t0.toIso8601String(),
    });
  });

  test('fromJson drops unknown tag keys and empty entries', () {
    final o = Organizer.fromJson(
      v2(
        personalTags: [personal('p'), personal('p', 'Other')],
        noteTags: {
          'n1': {
            'auto': ['lavoro', 'p', 'gone'],
            'added': ['p', 'amore', 'gone'],
            'removed': ['stress', 'gone'],
          },
          'n2': {
            'auto': <Object>[],
            'added': ['gone'],
            'removed': <Object>[],
          },
        },
      ),
    );
    expect(o.personalTags.map((t) => t.name), ['Uni']);
    expect(o.noteTags.keys, ['n1']);
    expect(o.noteTags['n1']!.auto, {'lavoro'});
    expect(o.noteTags['n1']!.added, {'p', 'amore'});
    expect(o.noteTags['n1']!.removed, {'stress'});
  });

  test('fromJson rejects wrong tag types', () {
    Map<String, Object> entry(Object auto) => {
      'auto': auto,
      'added': <Object>[],
      'removed': <Object>[],
    };
    for (final bad in [
      v2()..remove('personalTags'),
      v2()..remove('noteTags'),
      v2(personalTags: 'x'),
      v2(personalTags: [1]),
      v2(personalTags: [personal('p')..['name'] = 1]),
      v2(personalTags: [personal('p')..['createdAt'] = 'yesterday']),
      v2(noteTags: <Object>[]),
      v2(noteTags: {'n': 1}),
      v2(noteTags: {'n': entry('lavoro')}),
      v2(
        noteTags: {
          'n': entry([1]),
        },
      ),
      v2(noteTags: {'n': entry(<Object>[])..remove('removed')}),
    ]) {
      expect(() => Organizer.fromJson(bad), throwsFormatException);
    }
  });

  test('fromJson rejects wrong types', () {
    Map<String, dynamic> base() => {
      'version': 1,
      'favorites': <Object>[],
      'albums': <Object>[],
    };
    for (final bad in [
      base()..remove('favorites'),
      base()..['favorites'] = [1],
      base()..['albums'] = 'x',
      base()..['albums'] = [1],
      base()..['albums'] = [album('a', color: '3')],
      base()..['albums'] = [album('a')..['createdAt'] = 'yesterday'],
      base()..['updatedAt'] = 5,
    ]) {
      expect(() => Organizer.fromJson(bad), throwsFormatException);
    }
  });

  test('fromJson drops duplicates and clamps color 99 to 0', () {
    final o = Organizer.fromJson({
      'version': 1,
      'favorites': ['f', 'f'],
      'albums': [album('a', color: 99), album('a'), album('b', color: -1)],
      'updatedAt': null,
      'unknown': true,
    });
    expect(o.favorites, {'f'});
    expect(o.albums.map((a) => a.id), ['a', 'b']);
    expect(o.albums.map((a) => a.color), [0, 0]);
    expect(o.albums.first.noteIds, {'n1'});
    expect(o.updatedAt, isNull);
  });

  test('toJson round trip is stable (same JSON twice)', () {
    var o = two().setFavorite(['b', 'a'], true).touched(DateTime(2026, 3, 1));
    o = o.addToAlbum(o.albums.first.id, ['z', 'y']);
    final json = o.toJson();
    expect(json['version'], 2);
    expect(json['favorites'], ['a', 'b']);
    expect((json['albums'] as List).first['noteIds'], ['y', 'z']);
    expect(json['updatedAt'], endsWith('Z'));
    final first = jsonEncode(json);
    final back = Organizer.fromJson(jsonDecode(first) as Map);
    expect(jsonEncode(back.toJson()), first);
  });

  test('addAlbum and updateAlbum turn an out-of-range color into 0', () {
    for (final color in [-1, albumColorCount]) {
      final added = Organizer.empty.addAlbum(
        name: 'Viaggi',
        emoji: '🌊',
        color: color,
      );
      expect(added.albums.single.color, 0, reason: 'add $color');
      final updated = two().updateAlbum(two().albums.first.id, color: 2);
      final id = updated.albums.first.id;
      expect(
        updated.updateAlbum(id, color: color).albums.first.color,
        0,
        reason: 'update $color',
      );
    }
  });
}
