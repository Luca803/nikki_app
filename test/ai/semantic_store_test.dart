import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ai/semantic_index.dart';
import 'package:nikki/ai/semantic_store.dart';

void main() {
  late Directory root;
  late Uint8List dek;

  File file() => File('${root.path}/${SemanticStore.fileName}');
  SemanticStore store() => SemanticStore(root: root, dek: () => dek);
  IndexedNote entry([String hash = 'h', int dims = 2]) =>
      IndexedNote(contentHash: hash, chunks: [Float32List(dims)..[0] = 1]);
  Future<SemanticStore> loaded([String model = 'm', int dims = 2]) async {
    final s = store();
    await s.load(modelId: model, dims: dims);
    return s;
  }

  /// A saved index with the single note 'a'.
  Future<Uint8List> saved() async {
    final s = await loaded();
    await s.put('a', entry());
    await s.flush();
    return file().readAsBytes();
  }

  // As a lock does: the DEK buffer is zero-filled, then the store cleared.
  void lock(SemanticStore s) {
    dek.fillRange(0, dek.length, 0);
    s.clear();
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('nikki_semantic_');
    dek = Uint8List.fromList(List.generate(32, (i) => i + 1));
  });

  tearDown(() => root.delete(recursive: true));

  test('absent file loads an empty index and writes nothing', () async {
    final s = store();
    expect(s.current, isNull);
    await s.load(modelId: 'm', dims: 2);
    expect(s.current!.modelId, 'm');
    expect(s.current!.dims, 2);
    expect(s.current!.notes, isEmpty);
    await s.flush();
    expect(await file().exists(), isFalse);
  });

  test('put and remove reach the file only on flush', () async {
    final s = await loaded();
    await s.put('a', entry('ha'));
    await s.put('b', entry('hb'));
    expect(await file().exists(), isFalse);
    await s.flush();
    expect((await loaded()).current!.notes.keys, ['a', 'b']);

    await s.remove('a');
    expect(s.current!.notes.keys, ['b']);
    await s.flush();
    final other = await loaded();
    expect(other.current!.notes.keys, ['b']);
    expect(other.current!.notes['b']!.contentHash, 'hb');
  });

  test('flush without changes does not rewrite the file', () async {
    final bytes = await saved();
    final s = await loaded();
    await s.remove('absent');
    await s.flush();
    // A rewrite would use a new nonce.
    expect(await file().readAsBytes(), bytes);
  });

  test('put rejects a vector of the wrong length', () async {
    final s = await loaded();
    await expectLater(s.put('a', entry('h', 3)), throwsArgumentError);
    expect(s.current!.notes, isEmpty);
    await s.flush();
    expect(await file().exists(), isFalse);
  });

  for (final (name, model, dims) in [('model', 'n', 2), ('dims', 'm', 4)]) {
    test('$name mismatch loads empty and deletes the file', () async {
      await saved();
      final s = await loaded(model, dims);
      expect(s.current!.notes, isEmpty);
      expect(s.current!.modelId, model);
      expect(s.current!.dims, dims);
      expect(await file().exists(), isFalse);
    });
  }

  test(
    'an unreadable file loads empty and is deleted without a copy',
    () async {
      await file().writeAsBytes(List.generate(80, (i) => i));
      final s = await loaded();
      expect(s.current!.notes, isEmpty);
      expect(root.listSync(), isEmpty);
    },
  );

  test(
    'load does not throw on a directory in the way or a locked DEK',
    () async {
      await Directory(file().path).create();
      expect((await loaded()).current!.notes, isEmpty);
      await Directory(file().path).delete();

      final bytes = await saved();
      final s = SemanticStore(
        root: root,
        dek: () => throw StateError('locked'),
      );
      await s.load(modelId: 'm', dims: 2);
      expect(s.current, isNull);
      expect(await file().readAsBytes(), bytes);
    },
  );

  test('a failed flush keeps the changes for the next one', () async {
    final s = await loaded();
    await s.put('a', entry());
    await Directory(file().path).create();
    await expectLater(s.flush(), throwsA(isA<FileSystemException>()));
    await Directory(file().path).delete();
    await s.flush();
    expect((await loaded()).current!.notes.keys, ['a']);
  });

  test('a change made during a flush is written by the next one', () async {
    late Future<void> put;
    late SemanticStore target;
    target = SemanticStore(
      root: root,
      dek: () {
        scheduleMicrotask(() => put = target.put('b', entry()));
        return dek;
      },
    );
    await target.load(modelId: 'm', dims: 2);
    await target.put('a', entry());
    await target.flush();
    await put;
    await target.flush();
    expect((await loaded()).current!.notes.keys, ['a', 'b']);
  });

  test(
    'clear forgets the index, keeps the file and ignores later changes',
    () async {
      final bytes = await saved();
      final s = await loaded();
      await s.put('b', entry());
      s.clear();
      expect(s.current, isNull);
      await s.put('c', entry());
      await s.remove('a');
      await s.flush();
      expect(s.current, isNull);
      expect(await file().readAsBytes(), bytes);
    },
  );

  test(
    'clear during a load neither fills memory nor deletes the file',
    () async {
      final bytes = await saved();
      final s = store();
      final pending = s.load(modelId: 'm', dims: 2);
      lock(s);
      await pending;
      expect(s.current, isNull);
      expect(await file().readAsBytes(), bytes);
    },
  );

  test('clear while a load is decrypting keeps the file', () async {
    final bytes = await saved();
    late SemanticStore s;
    s = SemanticStore(
      root: root,
      dek: () {
        final key = dek;
        scheduleMicrotask(() => lock(s));
        return key;
      },
    );
    await s.load(modelId: 'm', dims: 2);
    expect(s.current, isNull);
    expect(await file().readAsBytes(), bytes);
  });

  test('clear before a queued flush writes nothing', () async {
    final bytes = await saved();
    final s = await loaded();
    await s.put('b', entry());
    final pending = s.flush();
    lock(s);
    await pending;
    expect(await file().readAsBytes(), bytes);
  });

  test('clear while a flush is encrypting writes nothing', () async {
    final bytes = await saved();
    var locking = false;
    late SemanticStore s;
    s = SemanticStore(
      root: root,
      dek: () {
        final key = dek;
        if (locking) scheduleMicrotask(() => lock(s));
        return key;
      },
    );
    await s.load(modelId: 'm', dims: 2);
    await s.put('b', entry());
    locking = true;
    await s.flush();
    expect(s.current, isNull);
    expect(await file().readAsBytes(), bytes);
  });

  test(
    'deleteFile empties memory and no pending flush brings the file back',
    () async {
      await saved();
      final s = await loaded();
      await s.put('b', entry());
      final flushing = s.flush();
      await s.deleteFile();
      await flushing;
      expect(s.current, isNull);
      expect(await file().exists(), isFalse);
      await s.flush();
      expect(await file().exists(), isFalse);
      await s.deleteFile();
    },
  );
}
