import 'dart:convert';

import 'note.dart';
import 'reading_order.dart';

String _two(int v) => v.toString().padLeft(2, '0');

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

/// The plaintext export of [notes]: live notes oldest first, pretty-printed.
/// [now] is recorded (as UTC) in `exportedAt`. The result is not encrypted.
String exportJson(Iterable<Note> notes, DateTime now) {
  final map = <String, Object>{
    'app': 'nikki',
    'format': 1,
    'exportedAt': now.toUtc().toIso8601String(),
    'notes': [
      for (final n in readingOrder(notes))
        {
          'id': n.id,
          'date': _day(n.entryDate),
          'createdAt': n.createdAt.toUtc().toIso8601String(),
          'updatedAt': n.updatedAt.toUtc().toIso8601String(),
          'title': n.title,
          'body': n.body,
        },
    ],
  };
  return const JsonEncoder.withIndent('  ').convert(map);
}

/// `nikki-export-YYYY-MM-DD.json` for the local date of [now].
String exportFileName(DateTime now) =>
    'nikki-export-${_day(now.toLocal())}.json';
