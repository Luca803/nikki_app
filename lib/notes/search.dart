import 'note.dart';

/// Case-insensitive substring match on title or body. Deleted notes are
/// excluded; a blank query returns every non-deleted note.
List<Note> searchNotes(Iterable<Note> notes, String query) {
  final q = query.trim().toLowerCase();
  return [
    for (final n in notes)
      if (!n.deleted &&
          (q.isEmpty ||
              n.title.toLowerCase().contains(q) ||
              n.body.toLowerCase().contains(q)))
        n,
  ];
}
