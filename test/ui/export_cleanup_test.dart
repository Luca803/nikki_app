import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ui/export_flow.dart';

void main() {
  test('deleteStaleExports removes only nikki-export files', () async {
    final dir = await Directory.systemTemp.createTemp('nikki_cache');
    addTearDown(() => dir.delete(recursive: true));
    final stale = File('${dir.path}/nikki-export-2026-01-01.json123')
      ..writeAsStringSync('x');
    final other = File('${dir.path}/other.tmp')..writeAsStringSync('y');
    await deleteStaleExports(dir);
    expect(stale.existsSync(), isFalse);
    expect(other.existsSync(), isTrue);
  });

  test('deleteStaleExports ignores a missing directory', () async {
    await deleteStaleExports(Directory('/nonexistent/nikki-cache'));
  });
}
