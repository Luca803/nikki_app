import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/organizer/organizer_codec.dart';
import 'package:nikki/organizer/organizer_store.dart';

void main() {
  late Directory root;
  late Uint8List dek;
  late Set<String> live;

  File file() => File('${root.path}/${OrganizerStore.fileName}');
  File badFile() => File('${root.path}/${OrganizerStore.badFileName}');
  OrganizerStore store() =>
      OrganizerStore(root: root, dek: () => dek, liveNoteIds: () => live);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('nikki_organizer_');
    dek = Uint8List.fromList(List.generate(32, (i) => i + 1));
    live = {'a', 'b'};
  });

  tearDown(() => root.delete(recursive: true));

  test('absent file loads empty', () async {
    final s = store();
    await s.load();
    expect(s.current, same(Organizer.empty));
    expect(await file().exists(), isFalse);
    expect(await badFile().exists(), isFalse);
  });

  test('update persists and reloads', () async {
    final s = store();
    await s.load();
    var events = 0;
    s.changes.listen((_) => events++);
    await s.update((o) => o.setFavorite(['a'], true));
    await pumpEventQueue();
    expect(events, 1);
    expect(s.current.favorites, {'a'});
    expect(s.current.updatedAt, isNotNull);

    final other = store();
    await other.load();
    expect(other.current.favorites, {'a'});
    expect(other.current.updatedAt, s.current.updatedAt);
  });

  test('corrupt file loads empty and is moved to .bad', () async {
    final garbage = List.generate(80, (i) => i);
    await file().writeAsBytes(garbage);
    await badFile().writeAsString('older');
    final s = store();
    await s.load();
    expect(s.current, same(Organizer.empty));
    expect(await file().exists(), isFalse);
    expect(await badFile().readAsBytes(), garbage);
  });

  test('unknown version is treated as corrupt', () async {
    final bytes = await encodeOrganizer(Organizer.empty, dek);
    bytes[4] = 2;
    await file().writeAsBytes(bytes);
    final s = store();
    await s.load();
    expect(s.current, same(Organizer.empty));
    expect(await file().exists(), isFalse);
    expect(await badFile().readAsBytes(), bytes);
  });

  test('update prunes ids of notes that are not live', () async {
    final s = store();
    await s.update((o) => o.setFavorite(['a', 'b', 'gone'], true));
    expect(s.current.favorites, {'a', 'b'});
    live = {'b'};
    await s.update((o) => o);
    expect(s.current.favorites, {'b'});
  });

  test('failed write keeps current state', () async {
    final s = store();
    await s.update((o) => o.setFavorite(['a'], true));
    final before = s.current;
    // A directory in the way makes the final rename fail.
    await file().delete();
    await Directory(file().path).create();
    var events = 0;
    s.changes.listen((_) => events++);

    await expectLater(
      s.update((o) => o.setFavorite(['b'], true)),
      throwsA(isA<FileSystemException>()),
    );
    await pumpEventQueue();
    expect(s.current, same(before));
    expect(events, 0);

    await Directory(file().path).delete();
    await s.update((o) => o.setFavorite(['b'], true));
    expect(s.current.favorites, {'a', 'b'});
  });

  test('concurrent updates are all kept', () async {
    final s = store();
    await Future.wait([
      s.update((o) => o.setFavorite(['a'], true)),
      s.update((o) => o.setFavorite(['b'], true)),
    ]);
    expect(s.current.favorites, {'a', 'b'});
    final other = store();
    await other.load();
    expect(other.current.favorites, {'a', 'b'});
  });

  test('clear empties memory, emits and keeps the file', () async {
    final s = store();
    await s.update((o) => o.setFavorite(['a'], true));
    var events = 0;
    s.changes.listen((_) => events++);
    s.clear();
    await pumpEventQueue();
    expect(s.current, same(Organizer.empty));
    expect(events, 1);
    expect(await file().exists(), isTrue);
  });

  test('clear during a load neither fills memory nor moves the file', () async {
    await store().update((o) => o.setFavorite(['a'], true));
    final bytes = await file().readAsBytes();
    final s = store();
    final pending = s.load();
    // As a lock does: the DEK buffer is zero-filled, then the store cleared.
    dek.fillRange(0, dek.length, 0);
    s.clear();
    await pending;
    expect(s.current, same(Organizer.empty));
    expect(await badFile().exists(), isFalse);
    expect(await file().readAsBytes(), bytes);
  });

  test('clear cancels updates that have not been written', () async {
    await store().update((o) => o.setFavorite(['a'], true));
    final bytes = await file().readAsBytes();
    final s = store();
    await s.load();
    final first = expectLater(
      s.update((o) => o.setFavorite(['b'], true)),
      throwsStateError,
    );
    final queued = expectLater(
      s.update((o) => o.setFavorite(['b'], true)),
      throwsStateError,
    );
    s.clear();
    await first;
    await queued;
    expect(s.current, same(Organizer.empty));
    expect(await file().readAsBytes(), bytes);
  });

  group('loadedCleanly', () {
    test('false before any load', () {
      expect(store().loadedCleanly, isFalse);
    });

    test('an absent file with nothing set aside is clean', () async {
      final s = store();
      await s.load();
      expect(s.loadedCleanly, isTrue);
    });

    test('a decoded file is clean', () async {
      await file().writeAsBytes(
        await encodeOrganizer(Organizer.empty.setFavorite(['a'], true), dek),
      );
      final s = store();
      await s.load();
      expect(s.loadedCleanly, isTrue);
    });

    test('a corrupt file is not clean', () async {
      await file().writeAsBytes(List.generate(80, (i) => i));
      final s = store();
      await s.load();
      expect(s.loadedCleanly, isFalse);
    });

    test('an absent file after a set-aside is not clean', () async {
      await badFile().writeAsString('set aside earlier');
      final s = store();
      await s.load();
      expect(s.loadedCleanly, isFalse);
    });

    test('an unexpected error is not clean', () async {
      await file().writeAsString('untouched');
      final s = OrganizerStore(
        root: root,
        dek: () => throw UnsupportedError('unexpected'),
        liveNoteIds: () => live,
      );
      await expectLater(s.load(), throwsUnsupportedError);
      expect(s.loadedCleanly, isFalse);
    });

    test('clear is not clean; a user update does not make it clean', () async {
      final s = store();
      await s.load();
      s.clear();
      expect(s.loadedCleanly, isFalse);

      await file().writeAsBytes(List.generate(80, (i) => i));
      await s.load();
      await s.update((o) => o.setFavorite(['a'], true));
      expect(s.loadedCleanly, isFalse);
      // The user's own change is the next session's clean file.
      final next = store();
      await next.load();
      expect(next.loadedCleanly, isTrue);
      expect(next.current.favorites, {'a'});
    });
  });
}
