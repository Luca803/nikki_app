import 'note.dart';

class DayGroup {
  const DayGroup({required this.date, required this.notes});

  final DateTime date;
  final List<Note> notes;
}

/// Groups non-deleted notes by entry day: days newest first, notes within a
/// day by creation time ascending.
List<DayGroup> groupByEntryDate(Iterable<Note> notes) {
  final byDay = <DateTime, List<Note>>{};
  for (final n in notes) {
    if (n.deleted) continue;
    final d = DateTime(n.entryDate.year, n.entryDate.month, n.entryDate.day);
    (byDay[d] ??= []).add(n);
  }
  final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final d in days)
      DayGroup(
        date: d,
        notes: byDay[d]!..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
      ),
  ];
}
