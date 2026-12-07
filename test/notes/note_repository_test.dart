import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/crypto/random.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/notes/note_codec.dart';
import 'package:nikki/notes/note_repository.dart';

void main() {
  late Directory root;
  late Uint8List dek;
  NoteRepository repo() => NoteRepository(root: root, dek: () => dek);

  setUp(() {
    root = Directory.systemTemp.createTempSync('nikki_repo');
    dek = randomBytes(32);
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('save then fresh repository loadAll finds it', () async {
    final n = Note.create().copyWith(title: 't', body: 'b');
    await repo().save(n);
    final r = repo();
    await r.loadAll();
    expect(r.notes.single.id, n.id);
    expect(r.byId(n.id)!.body, 'b');
    expect(() => r.notes.add(n), throwsUnsupportedError);
  });

  test('loadAll creates notes dir and ignores non-.nikki files', () async {
    final r = repo();
    await r.loadAll();
    expect(Directory('${root.path}/notes').existsSync(), true);
    File('${root.path}/notes/x.abc.tmp').writeAsStringSync('junk');
    await r.loadAll();
    expect(r.notes, isEmpty);
    expect(r.unreadableIds, isEmpty);
  });

  test('delete hides note, file remains, tombstone has empty body', () async {
    final n = Note.create().copyWith(title: 't', body: 'secret');
    final r = repo();
    await r.save(n);
    await r.delete(n.id);
    expect(r.notes, isEmpty);
    final f = File('${root.path}/notes/${n.id}.nikki');
    expect(f.existsSync(), true);
    final t = await decodeNote(f.readAsBytesSync(), n.id, dek);
    expect(t.deleted, true);
    expect(t.body, '');
    expect(t.title, '');
    await r.delete('unknown');
  });

  test('corrupt file listed in unreadableIds, others still load', () async {
    final n = Note.create().copyWith(body: 'ok');
    await repo().save(n);
    File('${root.path}/notes/bad.nikki').writeAsBytesSync([1, 2, 3]);
    final r = repo();
    await r.loadAll();
    expect(r.notes.single.id, n.id);
    expect(r.unreadableIds, ['bad']);
    expect(File('${root.path}/notes/bad.nikki').existsSync(), true);
  });

  test(
    'unreadable entry (directory named .nikki) is listed, others load',
    () async {
      final n = Note.create().copyWith(body: 'ok');
      await repo().save(n);
      Directory('${root.path}/notes/baddir.nikki').createSync();
      final r = repo();
      await r.loadAll();
      expect(r.notes.single.id, n.id);
      expect(r.unreadableIds, ['baddir']);
    },
  );

  test('no .tmp files remain after save', () async {
    await repo().save(Note.create());
    final names = Directory('${root.path}/notes')
        .listSync()
        .map((e) => e.path)
        .toList();
    expect(names.where((p) => p.endsWith('.tmp')), isEmpty);
  });

  test('changes emits on save and delete; clear drops notes', () async {
    final r = repo();
    var count = 0;
    r.changes.listen((_) => count++);
    final n = Note.create();
    await r.save(n);
    await r.delete(n.id);
    await Future<void>.delayed(Duration.zero);
    expect(count, 2);
    await r.save(Note.create());
    r.clear();
    expect(r.notes, isEmpty);
  });

  test('uses current dek on every call', () async {
    final r = repo();
    final n = Note.create();
    await r.save(n);
    dek = randomBytes(32);
    final r2 = repo();
    await r2.loadAll();
    expect(r2.unreadableIds, [n.id]);
  });
}
