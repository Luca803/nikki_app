import '../notes/note.dart';
import '../organizer/organizer.dart';

/// Time-of-day bands, by local creation hour.
enum DayBand {
  /// 0:00–5:59.
  night,

  /// 6:00–11:59.
  morning,

  /// 12:00–17:59.
  afternoon,

  /// 18:00–23:59.
  evening,
}

// Line prefixes: an optional bullet with a checkbox, a heading, a bullet or
// a number (in that order, so a checkbox is not taken for a bullet).
final RegExp _prefix = RegExp(
  r'^\s*(?:(?:[-*+]\s+)?\[[ xX]\](?:\s+|$)|#{1,6}(?:\s+|$)|[-*+](?:\s+|$)|\d+\.(?:\s+|$))',
);
final RegExp _emphasis = RegExp(r'\*\*|~~|\*');
final RegExp _space = RegExp(r'\s+');
final RegExp _wordChar = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// Words in [note]'s title and body: whitespace-separated tokens with a
/// letter or digit, after removing the Markdown line prefixes (headings,
/// bullets, numbers, checkboxes) and the `**`, `*` and `~~` markers.
int countWords(Note note) => _words(note.title) + _words(note.body);

int _words(String text) {
  var count = 0;
  for (final line in text.split('\n')) {
    final plain = line.replaceFirst(_prefix, '').replaceAll(_emphasis, '');
    for (final token in plain.split(_space)) {
      if (_wordChar.hasMatch(token)) count++;
    }
  }
  return count;
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// The calendar day after [d], by y/m/d (safe across DST changes).
DateTime _next(DateTime d) => DateTime(d.year, d.month, d.day + 1);

/// Statistics of a diary, computed in memory; see [computeStats].
class DiaryStats {
  DiaryStats._({
    required this.noteCount,
    required this.wordCount,
    required this.daysWritten,
    required this.currentStreak,
    required this.longestStreak,
    required Map<DateTime, int> notesPerDay,
    required Map<int, List<int>> monthsByYear,
    required List<int> weekdayCounts,
    required List<int> timeOfDayCounts,
    required this.longestNote,
    required this.longestNoteWords,
    required this.firstNote,
    required this.largestAlbum,
    required this.largestAlbumCount,
    required this.favoriteCount,
    required Map<String, int> themeCounts,
  }) : themeCounts = Map.unmodifiable(themeCounts),
       notesPerDay = Map.unmodifiable(notesPerDay),
       _monthsByYear = monthsByYear,
       years = List.unmodifiable(
         monthsByYear.keys.toList()..sort((a, b) => b.compareTo(a)),
       ),
       weekdayCounts = List.unmodifiable(weekdayCounts),
       timeOfDayCounts = List.unmodifiable(timeOfDayCounts);

  final int noteCount;
  final int wordCount;

  /// Distinct entry days.
  final int daysWritten;

  /// Consecutive days with a note ending today, or yesterday if today has
  /// none; else 0.
  final int currentStreak;
  final int longestStreak;

  /// Notes per entry day (date-only keys); days without notes are absent.
  final Map<DateTime, int> notesPerDay;

  final Map<int, List<int>> _monthsByYear;

  /// Years with notes, newest first.
  final List<int> years;

  /// Notes per weekday, Monday first.
  final List<int> weekdayCounts;

  /// Notes per [DayBand], in [DayBand] order.
  final List<int> timeOfDayCounts;

  /// The note with the most words (ties: the earliest created); null when
  /// no note has a word.
  final Note? longestNote;
  final int longestNoteWords;

  /// The earliest note by entry day, then creation time.
  final Note? firstNote;

  /// The album with the most live notes (ties: the oldest); null when every
  /// album is empty.
  final Album? largestAlbum;
  final int largestAlbumCount;

  /// Favorites that are live notes.
  final int favoriteCount;

  /// Live notes showing each tag, by theme id or personal tag id; tags on no
  /// note are absent.
  final Map<String, int> themeCounts;

  /// Words per note, rounded; 0 without notes.
  int get averageWords => noteCount == 0 ? 0 : (wordCount / noteCount).round();

  /// Notes per month of [year] by entry day, January first.
  List<int> notesPerMonth(int year) =>
      List.unmodifiable(_monthsByYear[year] ?? List.filled(12, 0));
}

/// Statistics of the live notes in [notes] (deleted ones are ignored) and of
/// [organizer]'s favorites, albums and tags. [today] is the local date for the
/// current streak.
DiaryStats computeStats(
  Iterable<Note> notes, {
  required DateTime today,
  Organizer? organizer,
}) {
  final o = organizer ?? Organizer.empty;
  final live = [
    for (final n in notes)
      if (!n.deleted) n,
  ];
  final perDay = <DateTime, int>{};
  final months = <int, List<int>>{};
  final weekdays = List.filled(7, 0);
  final bands = List.filled(4, 0);
  var words = 0;
  Note? longest;
  var longestWords = 0;
  Note? first;
  for (final n in live) {
    final day = _day(n.entryDate);
    perDay[day] = (perDay[day] ?? 0) + 1;
    (months[day.year] ??= List.filled(12, 0))[day.month - 1]++;
    weekdays[day.weekday - 1]++;
    bands[n.createdAt.toLocal().hour ~/ 6]++;
    final w = countWords(n);
    words += w;
    if (w > 0 &&
        (longest == null ||
            w > longestWords ||
            (w == longestWords && n.createdAt.isBefore(longest.createdAt)))) {
      longest = n;
      longestWords = w;
    }
    if (first == null) {
      first = n;
    } else {
      final byDay = day.compareTo(_day(first.entryDate));
      if (byDay < 0 || (byDay == 0 && n.createdAt.isBefore(first.createdAt))) {
        first = n;
      }
    }
  }

  // Streaks over the distinct days, oldest first.
  final days = perDay.keys.toList()..sort();
  var longestStreak = 0;
  var run = 0;
  DateTime? previous;
  for (final d in days) {
    run = previous != null && _next(previous) == d ? run + 1 : 1;
    if (run > longestStreak) longestStreak = run;
    previous = d;
  }
  final t = _day(today);
  final yesterday = DateTime(t.year, t.month, t.day - 1);
  var current = 0;
  var cursor = perDay.containsKey(t) ? t : yesterday;
  while (perDay.containsKey(cursor)) {
    current++;
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }

  final liveIds = {for (final n in live) n.id};
  Album? largest;
  var largestCount = 0;
  // Albums are oldest first: a later album must have strictly more notes.
  for (final a in o.albums) {
    final count = a.noteIds.where(liveIds.contains).length;
    if (count > largestCount) {
      largest = a;
      largestCount = count;
    }
  }

  final themes = <String, int>{};
  for (final id in liveIds) {
    for (final tag in o.visibleTags(id)) {
      themes[tag] = (themes[tag] ?? 0) + 1;
    }
  }

  return DiaryStats._(
    noteCount: live.length,
    wordCount: words,
    daysWritten: perDay.length,
    currentStreak: current,
    longestStreak: longestStreak,
    notesPerDay: perDay,
    monthsByYear: months,
    weekdayCounts: weekdays,
    timeOfDayCounts: bands,
    longestNote: longest,
    longestNoteWords: longestWords,
    firstNote: first,
    largestAlbum: largest,
    largestAlbumCount: largestCount,
    favoriteCount: o.favorites.where(liveIds.contains).length,
    themeCounts: themes,
  );
}
