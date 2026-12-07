import 'note.dart';

/// Live notes in reading order: by entry day, then creation time, then id.
/// Oldest first unless [newestFirst].
List<Note> readingOrder(Iterable<Note> notes, {bool newestFirst = false}) {
  final live = [
    for (final n in notes)
      if (!n.deleted) n,
  ];
  live.sort((a, b) {
    final byDay = a.entryDate.compareTo(b.entryDate);
    if (byDay != 0) return byDay;
    final byTime = a.createdAt.compareTo(b.createdAt);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });
  return newestFirst ? live.reversed.toList() : live;
}
