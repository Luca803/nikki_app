import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/notes/export.dart';
import 'package:nikki/notes/note.dart';

Note n(
  String id, {
  required DateTime day,
  required DateTime created,
  DateTime? updated,
  String title = '',
  String body = '',
  bool deleted = false,
}) => Note(
  id: id,
  title: title,
  body: body,
  entryDate: day,
  createdAt: created,
  updatedAt: updated ?? created,
  deleted: deleted,
);

void main() {
  final now = DateTime.utc(2026, 12, 7, 18, 5);

  test('an empty diary exports the header and no notes', () {
    final text = exportJson(const [], now);
    expect(jsonDecode(text), {
      'app': 'nikki',
      'format': 1,
      'exportedAt': '2026-12-07T18:05:00.000Z',
      'notes': <Object>[],
    });
  });

  test('exportedAt is UTC even for a local now', () {
    final local = DateTime(2026, 12, 7, 19, 5);
    final map = jsonDecode(exportJson(const [], local)) as Map;
    expect(map['exportedAt'], local.toUtc().toIso8601String());
    expect(map['exportedAt'], endsWith('Z'));
  });

  test('each note has exactly id, date, createdAt, updatedAt, title, body', () {
    final note = n(
      'id-1',
      day: DateTime(2026, 3, 4),
      created: DateTime.utc(2026, 12, 7, 17, 1),
      updated: DateTime.utc(2026, 12, 7, 17, 30),
      title: 'Title',
      body: '# Heading\n\n**bold**',
    );
    final map = jsonDecode(exportJson([note], now)) as Map;
    expect(map['notes'], [
      {
        'id': 'id-1',
        'date': '2026-03-04',
        'createdAt': '2026-12-07T17:01:00.000Z',
        'updatedAt': '2026-12-07T17:30:00.000Z',
        'title': 'Title',
        'body': '# Heading\n\n**bold**',
      },
    ]);
  });

  test('deleted notes are excluded', () {
    final live = n(
      'live',
      day: DateTime(2026, 1, 1),
      created: DateTime.utc(2026, 1, 1),
    );
    final gone = n(
      'gone',
      day: DateTime(2026, 1, 2),
      created: DateTime.utc(2026, 1, 2),
      title: 'secret',
      deleted: true,
    );
    final text = exportJson([gone, live], now);
    final notes = (jsonDecode(text) as Map)['notes'] as List;
    expect(notes.map((e) => (e as Map)['id']), ['live']);
    expect(text, isNot(contains('gone')));
  });

  test('notes are oldest first: by date, then creation time', () {
    final a = n(
      'a',
      day: DateTime(2026, 3, 10),
      created: DateTime.utc(2026, 3, 20),
    );
    final b = n(
      'b',
      day: DateTime(2026, 3, 12),
      created: DateTime.utc(2026, 3, 12, 7),
    );
    final c = n(
      'c',
      day: DateTime(2026, 3, 12),
      created: DateTime.utc(2026, 3, 12, 18),
    );
    final notes =
        (jsonDecode(exportJson([c, b, a], now)) as Map)['notes'] as List;
    expect(notes.map((e) => (e as Map)['id']), ['a', 'b', 'c']);
  });

  test('emoji and accented text round-trip', () {
    const title = 'Perché così? 😀';
    const body = 'Città, caffè, naïve — 日本 🇮🇹👨‍👩‍👧';
    final note = n(
      'x',
      day: DateTime(2026, 5, 1),
      created: DateTime.utc(2026, 5, 1),
      title: title,
      body: body,
    );
    final text = exportJson([note], now);
    final bytes = utf8.encode(text);
    final back = jsonDecode(utf8.decode(bytes)) as Map;
    final m = (back['notes'] as List).single as Map;
    expect(m['title'], title);
    expect(m['body'], body);
  });

  test('the output is pretty-printed', () {
    final text = exportJson(const [], now);
    expect(text, startsWith('{\n  "app": "nikki",\n'));
  });

  test('file name uses the local date of now', () {
    expect(
      exportFileName(DateTime(2026, 1, 5, 23, 59)),
      'nikki-export-2026-01-05.json',
    );
    final utc = DateTime.utc(2026, 12, 7, 12);
    final l = utc.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    expect(
      exportFileName(utc),
      'nikki-export-${l.year}-${two(l.month)}-${two(l.day)}.json',
    );
  });
}
