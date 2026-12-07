import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/notes/grouping.dart';
import 'package:nikki/notes/note.dart';

void main() {
  test(
    'groupByEntryDate orders days desc, notes asc by createdAt, skips deleted',
    () {
      final a = Note.create(now: DateTime(2026, 12, 6, 9));
      final b = Note.create(now: DateTime(2026, 12, 7, 15));
      final c = Note.create(now: DateTime(2026, 12, 7, 8));
      final d = Note.create(now: DateTime(2026, 12, 7, 20))
          .copyWith(deleted: true);
      final g = groupByEntryDate([a, b, c, d]);
      expect(g.map((x) => x.date), [
        DateTime(2026, 12, 7),
        DateTime(2026, 12, 6),
      ]);
      expect(g[0].notes.map((n) => n.id), [c.id, b.id]);
      expect(g[1].notes.single.id, a.id);
    },
  );
}
