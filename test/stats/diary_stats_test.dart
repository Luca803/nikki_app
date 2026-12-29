import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/stats/diary_stats.dart';

var _seq = 0;

/// An invented note written on [day] (local) at [hour]:[minute].
Note note(
  DateTime day, {
  int hour = 9,
  int minute = 0,
  String title = '',
  String body = '',
  bool deleted = false,
}) {
  final created = DateTime(day.year, day.month, day.day, hour, minute);
  return Note(
    id: 'n${_seq++}',
    title: title,
    body: body,
    entryDate: DateTime(day.year, day.month, day.day),
    createdAt: created.toUtc(),
    updatedAt: created.toUtc(),
    deleted: deleted,
  );
}

final today = DateTime(2026, 6, 15);

void main() {
  test('an empty diary has zero everywhere', () {
    final s = computeStats(const [], today: today);
    expect(s.noteCount, 0);
    expect(s.wordCount, 0);
    expect(s.averageWords, 0);
    expect(s.daysWritten, 0);
    expect(s.currentStreak, 0);
    expect(s.longestStreak, 0);
    expect(s.notesPerDay, isEmpty);
    expect(s.notesPerMonth(2026), List.filled(12, 0));
    expect(s.years, isEmpty);
    expect(s.weekdayCounts, List.filled(7, 0));
    expect(s.timeOfDayCounts, List.filled(4, 0));
    expect(s.longestNote, isNull);
    expect(s.firstNote, isNull);
    expect(s.largestAlbum, isNull);
    expect(s.favoriteCount, 0);
  });

  test('counts notes, words, average and distinct days', () {
    final s = computeStats([
      note(today, title: 'One two', body: 'three'),
      note(today, hour: 10, body: 'four five six seven'),
      note(DateTime(2026, 6, 1), body: 'eight'),
    ], today: today);
    expect(s.noteCount, 3);
    expect(s.wordCount, 8);
    expect(s.averageWords, 3); // 8 / 3 = 2.67
    expect(s.daysWritten, 2);
    expect(s.notesPerDay, {today: 2, DateTime(2026, 6, 1): 1});
  });

  test('word count strips the Markdown markers', () {
    final n = note(
      today,
      title: '# Title here',
      body:
          '## Heading\n'
          '- item one\n'
          '* item two\n'
          '1. numbered\n'
          '- [ ] open task\n'
          '- [x] done task\n'
          '**bold** *italic* ~~gone~~\n'
          '- -- *** 42 caffè',
    );
    expect(countWords(n), 17);
    expect(computeStats([n], today: today).wordCount, 17);
  });

  group('streaks', () {
    List<Note> days(List<DateTime> ds) => [for (final d in ds) note(d)];

    test('a streak ending today', () {
      final s = computeStats(
        days([
          DateTime(2026, 6, 13),
          DateTime(2026, 6, 14),
          DateTime(2026, 6, 15),
        ]),
        today: today,
      );
      expect(s.currentStreak, 3);
      expect(s.longestStreak, 3);
    });

    test('a streak ending yesterday still counts', () {
      final s = computeStats(
        days([DateTime(2026, 6, 13), DateTime(2026, 6, 14)]),
        today: today,
      );
      expect(s.currentStreak, 2);
    });

    test('a broken streak is zero, the longest run is kept', () {
      final s = computeStats(
        days([
          DateTime(2026, 6, 1),
          DateTime(2026, 6, 2),
          DateTime(2026, 6, 3),
          DateTime(2026, 6, 4),
          DateTime(2026, 6, 13),
        ]),
        today: today,
      );
      expect(s.currentStreak, 0);
      expect(s.longestStreak, 4);
    });

    test('several notes on a day count once', () {
      final s = computeStats([
        note(today),
        note(today, hour: 20),
        note(DateTime(2026, 6, 14)),
      ], today: today);
      expect(s.currentStreak, 2);
    });

    test('across 31 December and 1 January', () {
      final s = computeStats(
        days([
          DateTime(2025, 12, 30),
          DateTime(2025, 12, 31),
          DateTime(2026, 1, 1),
          DateTime(2026, 1, 2),
        ]),
        today: DateTime(2026, 1, 2),
      );
      expect(s.currentStreak, 4);
      expect(s.longestStreak, 4);
    });

    test('across a month end', () {
      final s = computeStats(
        days([
          DateTime(2026, 2, 27),
          DateTime(2026, 2, 28),
          DateTime(2026, 3, 1),
        ]),
        today: DateTime(2026, 3, 1),
      );
      expect(s.currentStreak, 3);
    });

    test('across the daylight saving changes', () {
      // Europe and the US change clocks on these dates in 2026. This only
      // catches 24-hour Duration arithmetic when the tests run in a time
      // zone with DST (e.g. TZ=Europe/Rome); in UTC it always passes.
      final spring = computeStats(
        days([
          DateTime(2026, 3, 7),
          DateTime(2026, 3, 8),
          DateTime(2026, 3, 9),
          DateTime(2026, 3, 28),
          DateTime(2026, 3, 29),
          DateTime(2026, 3, 30),
          DateTime(2026, 3, 31),
        ]),
        today: DateTime(2026, 3, 31),
      );
      expect(spring.currentStreak, 4);
      expect(spring.longestStreak, 4);
      final autumn = computeStats(
        days([
          DateTime(2026, 10, 24),
          DateTime(2026, 10, 25),
          DateTime(2026, 10, 26),
        ]),
        today: DateTime(2026, 10, 27),
      );
      expect(autumn.currentStreak, 3);
      expect(autumn.longestStreak, 3);
    });
  });

  test('notes per month and years', () {
    final s = computeStats([
      note(DateTime(2026, 1, 5)),
      note(DateTime(2026, 1, 20)),
      note(DateTime(2026, 12, 31)),
      note(DateTime(2024, 7, 1)),
    ], today: today);
    expect(s.notesPerMonth(2026), [2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]);
    expect(s.notesPerMonth(2024)[6], 1);
    expect(s.notesPerMonth(2025), List.filled(12, 0));
    expect(s.years, [2026, 2024]);
  });

  test('weekday counts start on Monday', () {
    final s = computeStats([
      note(DateTime(2026, 6, 15)), // Monday
      note(DateTime(2026, 6, 15), hour: 12),
      note(DateTime(2026, 6, 17)), // Wednesday
      note(DateTime(2026, 6, 21)), // Sunday
    ], today: today);
    expect(s.weekdayCounts, [2, 0, 1, 0, 0, 0, 1]);
  });

  test('time-of-day bands by local creation hour', () {
    Note at(int h, int m) => note(today, hour: h, minute: m);
    final s = computeStats([
      at(0, 0), // night
      at(5, 59), // night
      at(6, 0), // morning
      at(11, 59), // morning
      at(12, 0), // afternoon
      at(17, 59), // afternoon
      at(18, 0), // evening
      at(23, 59), // evening
      at(23, 0), // evening
    ], today: today);
    expect(s.timeOfDayCounts, [2, 2, 2, 3]);
  });

  test('deleted notes are ignored everywhere', () {
    final live = note(DateTime(2026, 6, 10), body: 'kept');
    final gone = note(today, body: 'many words were here once', deleted: true);
    final organizer = Organizer.empty
        .setFavorite([live.id, gone.id], true)
        .addAlbum(name: 'A', emoji: '🌊', color: 0, now: DateTime.utc(2026))
        .let((o) => o.addToAlbum(o.albums.single.id, [gone.id]));
    final s = computeStats([live, gone], today: today, organizer: organizer);
    expect(s.noteCount, 1);
    expect(s.wordCount, 1);
    expect(s.daysWritten, 1);
    expect(s.currentStreak, 0);
    expect(s.longestNote, live);
    expect(s.favoriteCount, 1);
    expect(s.largestAlbum, isNull);
  });

  test('longest note: most words, ties go to the earliest', () {
    final a = note(DateTime(2026, 6, 2), body: 'one two three');
    final b = note(DateTime(2026, 6, 1), hour: 20, body: 'four five six');
    final c = note(DateTime(2026, 6, 3), body: 'short');
    final s = computeStats([a, b, c], today: today);
    expect(s.longestNote, b);
    expect(s.longestNoteWords, 3);
  });

  test('first note: earliest day, then earliest creation', () {
    final late = note(DateTime(2026, 1, 1), hour: 22);
    final early = note(DateTime(2026, 1, 1), hour: 7);
    final s = computeStats([
      note(DateTime(2026, 3, 1)),
      late,
      early,
    ], today: today);
    expect(s.firstNote, early);
  });

  group('albums and favorites', () {
    final n1 = note(today, body: 'a');
    final n2 = note(today, body: 'b');
    final n3 = note(today, body: 'c');

    Organizer withAlbums(List<List<String>> contents) {
      var o = Organizer.empty;
      for (final (i, ids) in contents.indexed) {
        o = o.addAlbum(
          name: 'Album $i',
          emoji: '🌊',
          color: 0,
          now: DateTime.utc(2026, 1, 1 + i),
        );
        o = o.addToAlbum(o.albums.last.id, ids);
      }
      return o;
    }

    test('largest album counts only live notes', () {
      final o = withAlbums([
        [n1.id, 'dangling-1', 'dangling-2'],
        [n2.id, n3.id],
      ]);
      final s = computeStats([n1, n2, n3], today: today, organizer: o);
      expect(s.largestAlbum?.name, 'Album 1');
      expect(s.largestAlbumCount, 2);
    });

    test('a tie goes to the oldest album', () {
      final o = withAlbums([
        [n1.id],
        [n2.id],
      ]);
      final s = computeStats([n1, n2, n3], today: today, organizer: o);
      expect(s.largestAlbum?.name, 'Album 0');
    });

    test('no largest album when every album is empty', () {
      final o = withAlbums([
        <String>[],
        ['dangling'],
      ]);
      expect(
        computeStats([n1], today: today, organizer: o).largestAlbum,
        isNull,
      );
    });

    test('favorites count only live notes', () {
      final o = Organizer.empty.setFavorite([n1.id, n2.id, 'dangling'], true);
      expect(
        computeStats([n1, n2, n3], today: today, organizer: o).favoriteCount,
        2,
      );
    });
  });

  test('theme counts are the visible tags of the live notes', () {
    final a = note(today), b = note(today), gone = note(today, deleted: true);
    var o = Organizer.empty.addPersonalTag(name: 'Orto');
    final orto = o.personalTags.single.id;
    o = o
        .setAutoTags(a.id, {'salute', 'sonno'})
        .removeTag([a.id], 'sonno')
        .addTag([a.id, b.id, gone.id, 'dangling'], orto)
        .addTag([b.id], 'salute')
        .addTag([gone.id], 'amore');
    final s = computeStats([a, b, gone], today: today, organizer: o);
    expect(s.themeCounts, {'salute': 2, orto: 2});
    expect(computeStats([a], today: today).themeCounts, isEmpty);
  });
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
