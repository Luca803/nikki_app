import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/notes/note.dart';

void main() {
  test('Note.create at 00:30 local keeps entryDate on that local day', () {
    final n = Note.create(now: DateTime(2026, 12, 8, 0, 30));
    expect(n.entryDate, DateTime(2026, 12, 8));
    expect(n.createdAt.isUtc, true);
    expect(n.updatedAt, n.createdAt);
    expect(n.isEmpty, true);
    expect(n.deleted, false);
  });

  test(
    'entryDate serialises as yyyy-MM-dd and round-trips without shifting',
    () {
      final j = Note.create(now: DateTime(2026, 12, 7, 23, 59)).toJson();
      expect(j['entryDate'], '2026-12-07');
      expect(Note.fromJson(j).entryDate, DateTime(2026, 12, 7));
      expect(j.keys.toSet(), {
        'id',
        'title',
        'body',
        'entryDate',
        'createdAt',
        'updatedAt',
        'deleted',
      });
    },
  );

  test('json round trip and copyWith', () {
    final n = Note.create().copyWith(title: 'T', body: 'B');
    final r = Note.fromJson(n.toJson());
    expect(r.title, 'T');
    expect(r.body, 'B');
    expect(r.createdAt, n.createdAt);
    expect(r.createdAt.isUtc, true);
    expect(r.isEmpty, false);
  });
}
