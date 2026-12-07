import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/notes/reading_order.dart';

Note n(String id, DateTime created, {DateTime? day, bool deleted = false}) =>
    Note(
      id: id,
      title: '',
      body: '',
      entryDate: day ?? DateTime(created.year, created.month, created.day),
      createdAt: created.toUtc(),
      updatedAt: created.toUtc(),
      deleted: deleted,
    );

void main() {
  final a = n('a', DateTime(2026, 3, 10, 8));
  final b = n('b', DateTime(2026, 3, 12, 7));
  final c = n('c', DateTime(2026, 3, 12, 18));

  test('oldest first: by day, then creation time', () {
    expect(readingOrder([c, a, b]).map((x) => x.id), ['a', 'b', 'c']);
  });

  test('newest first reverses', () {
    expect(readingOrder([c, a, b], newestFirst: true).map((x) => x.id), [
      'c',
      'b',
      'a',
    ]);
  });

  test('deleted notes are excluded', () {
    final d = n('d', DateTime(2026, 3, 11), deleted: true);
    expect(readingOrder([a, d, b]).map((x) => x.id), ['a', 'b']);
  });

  test('entryDate wins over creation time; id breaks ties', () {
    final moved = n('m', DateTime(2026, 3, 20), day: DateTime(2026, 3, 9));
    final t1 = n('x1', DateTime(2026, 3, 15, 9));
    final t2 = n('x2', DateTime(2026, 3, 15, 9));
    expect(readingOrder([t2, t1, moved]).map((x) => x.id), ['m', 'x1', 'x2']);
  });
}
