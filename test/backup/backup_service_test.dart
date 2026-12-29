import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ai/semantic_index.dart';
import 'package:nikki/ai/semantic_store.dart';
import 'package:nikki/backup/backup_backend.dart';
import 'package:nikki/backup/backup_service.dart';
import 'package:nikki/backup/backup_state.dart';
import 'package:nikki/backup/run_lock.dart';
import 'package:nikki/crypto/kdf.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/notes/note_repository.dart';
import 'package:nikki/organizer/organizer_store.dart';
import 'package:nikki/vault/secret_store.dart';
import 'package:nikki/vault/vault_file.dart';
import 'package:nikki/vault/vault_service.dart';

import '../support/memory_backend.dart';

const testKdf = KdfParams(memoryKiB: 64, iterations: 1, parallelism: 1);

void main() {
  late Directory root;
  late VaultService vault;
  late NoteRepository repo;
  late MemoryBackend backend;
  late BackupService service;
  late List<String> words;

  Future<Note> addNote(String body) async {
    final n = Note.create().copyWith(title: 't', body: body);
    await repo.save(n);
    return n;
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('nikki_backup_test');
    vault = VaultService(
      root: root,
      secrets: MemorySecretStore(),
      kdf: testKdf,
    );
    words = await vault.create('482913');
    repo = NoteRepository(root: root, dek: () => vault.dek);
    await repo.loadAll();
    backend = MemoryBackend();
    service = BackupService(
      root: root,
      vault: vault,
      openBackend: () async => backend,
    );
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('first run uploads vault.json and every note; remote vault has only '
      'version+recoveryWrap', () async {
    await addNote('a');
    await addNote('b');
    final r = await service.runBackup();
    expect(r.outcome, BackupOutcome.success);
    expect(r.uploaded, 3);
    expect(
      backend.files.keys.where((k) => k.startsWith('notes/')),
      hasLength(2),
    );
    final json = jsonDecode(
      utf8.decode(backend.files['vault.json']!),
    ) as Map<String, dynamic>;
    expect(json.keys.toSet(), {'version', 'recoveryWrap'});
    expect(backend.closed, true);
    final st = await BackupState.load(root);
    expect(st.lastSuccess, isNotNull);
    expect(st.lastError, isNull);
  });

  test('second run without changes uploads 0', () async {
    await addNote('a');
    await service.runBackup();
    final r = await service.runBackup();
    expect(r.outcome, BackupOutcome.success);
    expect(r.uploaded, 0);
  });

  test('editing one note uploads exactly that file', () async {
    final n = await addNote('a');
    await addNote('b');
    await service.runBackup();
    backend.putCount = 0;
    await repo.save(n.copyWith(body: 'changed'));
    final r = await service.runBackup();
    expect(r.uploaded, 1);
    expect(backend.putCount, 1);
  });

  test('deleting a note uploads the tombstone', () async {
    final n = await addNote('a');
    await service.runBackup();
    final before = backend.files['notes/${n.id}.nikki']!;
    await repo.delete(n.id);
    final r = await service.runBackup();
    expect(r.uploaded, 1);
    expect(backend.files['notes/${n.id}.nikki'], isNot(before));
  });

  test('failure on 2nd put -> failed, lastError set; next run uploads only '
      'the remaining files', () async {
    await addNote('a');
    await addNote('b');
    backend.failOnPut(2);
    final r = await service.runBackup();
    expect(r.outcome, BackupOutcome.failed);
    expect(r.error, 'simulated');
    var st = await BackupState.load(root);
    expect(st.lastError, 'simulated');
    expect(st.lastErrorKind, BackupErrorKind.network);
    expect(st.uploaded, hasLength(1));
    expect(backend.closed, true);

    backend.putCount = 0;
    final r2 = await service.runBackup();
    expect(r2.outcome, BackupOutcome.success);
    expect(r2.uploaded, 2);
    expect(backend.putCount, 2);
    expect(backend.files, hasLength(3));
    st = await BackupState.load(root);
    expect(st.lastError, isNull);
    expect(st.lastErrorKind, isNull);
  });

  test(
    'openBackend returning null -> notConfigured, state untouched',
    () async {
      final s = BackupService(
        root: root,
        vault: vault,
        openBackend: () async => null,
      );
      final r = await s.runBackup();
      expect(r.outcome, BackupOutcome.notConfigured);
      expect(File('${root.path}/backup_state.json').existsSync(), false);
    },
  );

  test('ignores directories and tmp files in notes/', () async {
    await addNote('a');
    Directory('${root.path}/notes/sub.nikki').createSync();
    File('${root.path}/notes/x.nikki.abc.tmp').writeAsBytesSync([1]);
    final r = await service.runBackup();
    expect(r.outcome, BackupOutcome.success);
    expect(r.uploaded, 2);
  });

  test(
    'the semantic index is never uploaded and does not make a run pending',
    () async {
      await addNote('a');
      // The service root is the application support directory.
      final index = SemanticStore(root: root, dek: () => vault.dek);
      await index.load(modelId: 'm', dims: 2);
      Future<void> writeIndex(String hash) async {
        await index.put(
          'n',
          IndexedNote(contentHash: hash, chunks: [Float32List(2)]),
        );
        await index.flush();
      }

      await writeIndex('1');
      expect(
        File('${root.path}/${SemanticStore.fileName}').existsSync(),
        isTrue,
      );
      var r = await service.runBackup();
      expect(r.uploaded, 2);
      await writeIndex('2');
      r = await service.runBackup();
      expect(r.uploaded, 0);
      expect(
        backend.files.keys,
        isNot(contains(contains(SemanticStore.fileName))),
      );
    },
  );

  test('two concurrent runBackup calls put each file once', () async {
    await addNote('a');
    await addNote('b');
    final f1 = service.runBackup();
    final f2 = service.runBackup();
    expect(identical(f1, f2), true);
    await Future.wait([f1, f2]);
    // The second call also queued a follow-up run; let it finish before
    // tearDown deletes the root under it.
    await service.idle;
    expect(backend.putCount, 3);
  });

  test('restoreNotes copies bytes, skips an undecryptable remote file, next '
      'backup uploads 0', () async {
    final a = await addNote('a');
    await addNote('b');
    await service.runBackup();
    final dek = Uint8List.fromList(vault.dek);
    backend.files['notes/garbage.nikki'] = Uint8List.fromList(
      List.filled(80, 7),
    );
    final remoteBytes = backend.files['notes/${a.id}.nikki']!;

    // Fresh device: new root, same remote.
    final root2 = await Directory.systemTemp.createTemp('nikki_backup_test2');
    addTearDown(() => root2.delete(recursive: true));
    final vault2 = VaultService(
      root: root2,
      secrets: MemorySecretStore(),
      kdf: testKdf,
    );
    final s2 = BackupService(
      root: root2,
      vault: vault2,
      openBackend: () async => backend,
    );
    await vault2.restore(
      await s2.fetchRemoteVault(backend),
      words.join(' '),
      '123456',
    );
    final progress = <int>[];
    final report = await s2.restoreNotes(
      backend,
      () => dek,
      onProgress: (d, t) => progress.add(d * 100 + t),
    );
    expect(report.restored, 2);
    expect(report.skipped, 1);
    // Local and remote are identical: that counts as a backup.
    final st2 = await BackupState.load(root2);
    expect(st2.lastSuccess, isNotNull);
    expect(st2.destination, backend.destination);
    expect(progress, [103, 203, 303]);
    expect(
      File('${root2.path}/notes/${a.id}.nikki').readAsBytesSync(),
      remoteBytes,
    );
    expect(File('${root2.path}/notes/garbage.nikki').existsSync(), false);

    backend.putCount = 0;
    final r = await s2.runBackup();
    expect(r.outcome, BackupOutcome.success);
    expect(r.uploaded, 0);
    expect(backend.putCount, 0);
  });

  test(
    'openBackend throwing BackupException is recorded, not rethrown',
    () async {
      await addNote('a');
      await service.runBackup();
      final s = BackupService(
        root: root,
        vault: vault,
        openBackend: () async =>
            throw const BackupException(BackupErrorKind.auth, 'x'),
      );
      final r = await s.runBackup();
      expect(r.outcome, BackupOutcome.failed);
      expect(r.error, 'x');
      final st = await BackupState.load(root);
      expect(st.lastErrorKind, BackupErrorKind.auth);
      expect(st.lastError, 'x');
      expect(st.uploaded, hasLength(2)); // previous hashes kept
    },
  );

  test('openBackend throwing another error is recorded as other', () async {
    final s = BackupService(
      root: root,
      vault: vault,
      openBackend: () async => throw StateError('boom'),
    );
    final r = await s.runBackup();
    expect(r.outcome, BackupOutcome.failed);
    final st = await BackupState.load(root);
    expect(st.lastErrorKind, BackupErrorKind.other);
    expect(st.lastError, contains('boom'));
  });

  test(
    'a call during a run triggers one follow-up that uploads the change',
    () async {
      final n = await addNote('a');
      final gate = Completer<void>();
      var calls = 0;
      backend.onPut = () async {
        if (++calls == 2) {
          await gate.future;
        }
      };
      final f1 = service
          .runBackup(); // blocks on the note put, after reading it
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await repo.save(n.copyWith(body: 'changed'));
      final f2 = service.runBackup();
      expect(identical(f1, f2), true);
      gate.complete();
      await service.idle;
      final remote = await File('${root.path}/notes/${n.id}.nikki')
          .readAsBytes();
      expect(backend.files['notes/${n.id}.nikki'], remote);
    },
  );

  group('skip idle runs', () {
    late int opens;
    late String? configured;
    late BackupService idle;

    setUp(() {
      opens = 0;
      configured = backend.destination;
      idle = BackupService(
        root: root,
        vault: vault,
        openBackend: () async {
          opens++;
          return backend;
        },
        configuredDestination: () async => configured,
      );
    });

    String stateText() =>
        File('${root.path}/backup_state.json').readAsStringSync();

    Future<void> backedUp() async {
      expect(
        (await idle.runBackup(force: true)).outcome,
        BackupOutcome.success,
      );
      opens = 0;
    }

    test(
      'nothing pending: upToDate without connecting, state unchanged',
      () async {
        await addNote('a');
        await backedUp();
        final before = stateText();
        final r = await idle.runBackup();
        expect(r.outcome, BackupOutcome.upToDate);
        expect(r.uploaded, 0);
        expect(opens, 0);
        expect(stateText(), before);
      },
    );

    test('not configured: notConfigured without connecting', () async {
      configured = null;
      await addNote('a');
      final r = await idle.runBackup();
      expect(r.outcome, BackupOutcome.notConfigured);
      expect(opens, 0);
      expect(File('${root.path}/backup_state.json').existsSync(), false);
    });

    test('a forced run connects even when up to date', () async {
      await addNote('a');
      await backedUp();
      final r = await idle.runBackup(force: true);
      expect(r.outcome, BackupOutcome.success);
      expect(opens, 1);
    });

    test('never backed up: connects', () async {
      await addNote('a');
      final r = await idle.runBackup();
      expect(r.outcome, BackupOutcome.success);
      expect(r.uploaded, 2);
      expect(opens, 1);
    });

    test('a changed note: connects', () async {
      final n = await addNote('a');
      await backedUp();
      await repo.save(n.copyWith(body: 'changed'));
      final r = await idle.runBackup();
      expect(r.outcome, BackupOutcome.success);
      expect(r.uploaded, 1);
      expect(opens, 1);
    });

    test('a new note: connects', () async {
      await addNote('a');
      await backedUp();
      await addNote('b');
      final r = await idle.runBackup();
      expect(r.uploaded, 1);
      expect(opens, 1);
    });

    test('a changed vault.json: connects', () async {
      await addNote('a');
      await backedUp();
      final st = await BackupState.load(root);
      st.uploaded['vault.json'] = 'old';
      await st.save(root);
      final r = await idle.runBackup();
      expect(r.outcome, BackupOutcome.success);
      expect(opens, 1);
    });

    test('destination changed in the config: connects', () async {
      await addNote('a');
      await backedUp();
      configured = 'sftp://bob@new:23/nikki';
      final r = await idle.runBackup();
      expect(r.outcome, isNot(BackupOutcome.upToDate));
      expect(opens, 1);
    });

    test('the last run failed: connects', () async {
      await addNote('a');
      await backedUp();
      final st = await BackupState.load(root);
      st
        ..lastError = 'x'
        ..lastErrorKind = BackupErrorKind.network;
      await st.save(root);
      final r = await idle.runBackup();
      expect(r.outcome, BackupOutcome.success);
      expect(opens, 1);
      expect((await BackupState.load(root)).lastError, isNull);
    });

    test('a forced call during an idle-check run gets a forced run', () async {
      await addNote('a');
      await backedUp();
      final f1 = idle.runBackup();
      final f2 = idle.runBackup(force: true);
      expect((await f1).outcome, BackupOutcome.upToDate);
      expect((await f2).outcome, BackupOutcome.success);
      expect(opens, 1);
      await idle.idle;
    });
  });

  test('a failure result carries the error kind', () async {
    await addNote('a');
    backend.failOnPut(1);
    final r = await service.runBackup();
    expect(r.outcome, BackupOutcome.failed);
    expect(r.errorKind, BackupErrorKind.network);
  });

  group('destination identity', () {
    test('a run to another destination uploads everything again', () async {
      await addNote('a');
      await service.runBackup();
      final other = MemoryBackend(destination: 'sftp://bob@new:23/nikki');
      final s2 = BackupService(
        root: root,
        vault: vault,
        openBackend: () async => other,
      );
      final r = await s2.runBackup();
      expect(r.outcome, BackupOutcome.success);
      expect(r.uploaded, 2);
      expect(other.files.keys, contains('vault.json'));
      final st = await BackupState.load(root);
      expect(st.destination, 'sftp://bob@new:23/nikki');
    });

    test('state recorded for another destination by a stale writer is '
        'ignored', () async {
      await addNote('a');
      await service.runBackup();
      // Another isolate saved hashes that belong to the old server.
      final st = await BackupState.load(root);
      st.destination = 'sftp://old@old:23/nikki';
      await st.save(root);
      backend.putCount = 0;
      final r = await service.runBackup();
      // The note again; vault.json is found to be ours and only recorded.
      expect(r.uploaded, 1);
      expect((await BackupState.load(root)).destination, 'memory');
      expect((await BackupState.load(root)).uploaded, hasLength(2));
    });
  });

  group('cross-isolate run lock', () {
    test('a run while another holder has the lock is skipped and records '
        'nothing', () async {
      await addNote('a');
      final held = await BackupRunLock.tryAcquire(root);
      expect(held, isNotNull);
      var opened = false;
      final s2 = BackupService(
        root: root,
        vault: vault,
        openBackend: () async {
          opened = true;
          return backend;
        },
      );
      final r = await s2.runBackup();
      expect(r.outcome, BackupOutcome.skipped);
      expect(opened, isFalse);
      expect(backend.putCount, 0);
      expect(File('${root.path}/backup_state.json').existsSync(), isFalse);

      await held!.release();
      final r2 = await s2.runBackup();
      expect(r2.outcome, BackupOutcome.success);
      expect(File('${root.path}/backup.lock').existsSync(), isFalse);
    });

    test('two services on one root (two isolates) never run at once', () async {
      await addNote('a');
      final gate = Completer<void>();
      backend.onPut = () => gate.future;
      final first = service.runBackup();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final other = BackupService(
        root: root,
        vault: vault,
        openBackend: () async => MemoryBackend(),
      );
      expect((await other.runBackup()).outcome, BackupOutcome.skipped);
      gate.complete();
      expect((await first).outcome, BackupOutcome.success);
    });

    test('a lock left by a dead process is taken over', () async {
      File('${root.path}/backup.lock').writeAsStringSync('999999999 x');
      expect((await service.runBackup()).outcome, BackupOutcome.success);
    });

    test('a lock not refreshed for a long time is taken over', () async {
      final f = File('${root.path}/backup.lock')..writeAsStringSync('$pid x');
      f.setLastModifiedSync(DateTime.now().subtract(const Duration(hours: 1)));
      expect((await service.runBackup()).outcome, BackupOutcome.success);
    });

    test('a run whose lock was taken over stops before the next put and '
        'saves nothing', () async {
      await addNote('a');
      await addNote('b');
      final lockFile = File('${root.path}/backup.lock');
      backend.onPut = () async {
        // Another run took the stale lock over (the phone slept) while
        // this put was in flight.
        if (backend.putCount == 0) lockFile.writeAsStringSync('$pid other');
      };
      final r = await service.runBackup();
      expect(r.outcome, BackupOutcome.skipped);
      expect(backend.putCount, 1);
      expect(File('${root.path}/backup_state.json').existsSync(), isFalse);
      expect(lockFile.readAsStringSync(), '$pid other');
    });

    test('a failure after the lock was taken over is not recorded', () async {
      await addNote('a');
      final lockFile = File('${root.path}/backup.lock');
      backend.onPut = () async => lockFile.writeAsStringSync('$pid other');
      backend.failOnPut(1);
      final r = await service.runBackup();
      expect(r.outcome, BackupOutcome.skipped);
      expect(File('${root.path}/backup_state.json').existsSync(), isFalse);
    });

    test('a fresh lock from this process is respected', () async {
      File('${root.path}/backup.lock').writeAsStringSync('$pid other');
      expect((await service.runBackup()).outcome, BackupOutcome.skipped);
    });
  });

  group('foreign backup', () {
    Uint8List foreignVault() => Uint8List.fromList(
      utf8.encode(
        RemoteVault(recoveryWrap: Uint8List.fromList(List.filled(72, 3)))
            .toJsonString(),
      ),
    );

    test('a folder holding another diary is never overwritten', () async {
      await addNote('a');
      final theirs = foreignVault();
      backend.files['vault.json'] = theirs;
      backend.files['notes/old.nikki'] = Uint8List.fromList([1, 2, 3]);
      final r = await service.runBackup();
      expect(r.outcome, BackupOutcome.failed);
      expect(r.uploaded, 0);
      expect(backend.putCount, 0);
      expect(backend.files['vault.json'], theirs);
      expect(backend.files.keys.toSet(), {'vault.json', 'notes/old.nikki'});
      final st = await BackupState.load(root);
      expect(st.lastErrorKind, BackupErrorKind.foreignBackup);
      expect(
        st.lastError,
        "This folder already holds a different diary's "
        'backup.',
      );
      expect(st.uploaded, isEmpty);

      // Still refused on the next run.
      expect((await service.runBackup()).outcome, BackupOutcome.failed);
      expect(backend.files['vault.json'], theirs);
    });

    test('an unreadable remote vault.json is not overwritten either', () async {
      backend.files['vault.json'] = Uint8List.fromList(utf8.encode('junk'));
      final r = await service.runBackup();
      expect(r.outcome, BackupOutcome.failed);
      expect(utf8.decode(backend.files['vault.json']!), 'junk');
    });

    test('the same diary already on the server is accepted', () async {
      await addNote('a');
      await service.runBackup();
      // Lost local state: the remote vault.json is ours.
      File('${root.path}/backup_state.json').deleteSync();
      final r = await service.runBackup();
      expect(r.outcome, BackupOutcome.success);
    });

    test('checkRemoteVault: missing passes, foreign throws', () async {
      await service.checkRemoteVault(backend);
      backend.files['vault.json'] = foreignVault();
      await expectLater(
        service.checkRemoteVault(backend),
        throwsA(
          isA<BackupException>().having(
            (e) => e.kind,
            'kind',
            BackupErrorKind.foreignBackup,
          ),
        ),
      );
    });
  });

  group('resumable restore', () {
    test('the restore marker can be set, read and cleared', () async {
      expect(await service.isRestorePending(), isFalse);
      await service.markRestorePending();
      expect(await service.isRestorePending(), isTrue);
      expect(File('${root.path}/restore_pending').existsSync(), isTrue);
      await service.clearRestorePending();
      expect(await service.isRestorePending(), isFalse);
      await service.clearRestorePending();
    });

    test('restoreNotes keeps notes that already exist locally', () async {
      final n = await addNote('remote version');
      final other = await addNote('only remote');
      await service.runBackup();
      final remote = Uint8List.fromList(backend.files['notes/${n.id}.nikki']!);
      // Not downloaded yet when the restore was interrupted.
      File('${root.path}/notes/${other.id}.nikki').deleteSync();
      // Edited locally after the interrupted restore, not yet backed up.
      await repo.save(n.copyWith(body: 'newer local edit'));
      final local = File('${root.path}/notes/${n.id}.nikki').readAsBytesSync();
      expect(local, isNot(remote));

      final report = await service.restoreNotes(backend, () => vault.dek);
      expect(report.restored, 1);
      expect(File('${root.path}/notes/${n.id}.nikki').readAsBytesSync(), local);
      expect(File('${root.path}/notes/${other.id}.nikki').existsSync(), true);

      // The local edit is still uploaded by the next run.
      await service.runBackup();
      expect(backend.files['notes/${n.id}.nikki'], local);
    });
  });

  group('organizer', () {
    const key = 'organizer.nikki';

    OrganizerStore storeAt(
      Directory dir,
      Uint8List Function() dek,
      Set<String> Function() ids,
    ) => OrganizerStore(root: dir, dek: dek, liveNoteIds: ids);

    Future<OrganizerStore> addAlbum(String name) async {
      final store = storeAt(root, () => vault.dek, () => {});
      await store.load();
      await store.update((o) => o.addAlbum(name: name, emoji: '🌊', color: 1));
      return store;
    }

    /// A fresh device restored from [backend] with the same phrase.
    Future<(Directory, VaultService, BackupService)> freshDevice() async {
      final dir = await Directory.systemTemp.createTemp('nikki_restore_test');
      addTearDown(() => dir.delete(recursive: true));
      final v = VaultService(
        root: dir,
        secrets: MemorySecretStore(),
        kdf: testKdf,
      );
      final s = BackupService(
        root: dir,
        vault: v,
        openBackend: () async => backend,
      );
      await v.restore(
        await s.fetchRemoteVault(backend),
        words.join(' '),
        '123456',
      );
      return (dir, v, s);
    }

    test(
      'backup uploads organizer.nikki once and again only after a change',
      () async {
        await addNote('a');
        final store = await addAlbum('Trips');
        final puts = <int>[];
        Future<void> run() async {
          final before = backend.files[key];
          await service.runBackup();
          puts.add(identical(before, backend.files[key]) ? 0 : 1);
        }

        await run();
        // After vault.json and the notes.
        expect(backend.files.keys.first, 'vault.json');
        expect(backend.files.keys.last, key);
        expect(backend.files.keys, hasLength(3));
        await run();
        await store.update(
          (o) => o.addAlbum(name: 'Home', emoji: '🏠', color: 2),
        );
        await run();
        expect(puts, [1, 0, 1]);
        expect(backend.files[key], File('${root.path}/$key').readAsBytesSync());
      },
    );

    test(
      'no local organizer uploads nothing and keeps a remote copy',
      () async {
        await addNote('a');
        backend.files[key] = Uint8List.fromList([1, 2, 3]);
        final r = await service.runBackup();
        expect(r.outcome, BackupOutcome.success);
        expect(r.uploaded, 2);
        expect(backend.files[key], [1, 2, 3]);
      },
    );

    test('restore brings back the organizer', () async {
      await addNote('a');
      await addAlbum('Trips');
      await service.runBackup();

      final (dir, v, s) = await freshDevice();
      final report = await s.restoreNotes(backend, () => v.dek);
      expect(report.restored, 1);
      expect(report.skipped, 0);
      expect(File('${dir.path}/$key').readAsBytesSync(), backend.files[key]);
      final store = storeAt(dir, () => v.dek, () => {});
      await store.load();
      expect(store.current.albums.map((a) => a.name), ['Trips']);

      // The restored file counts as already backed up.
      backend.putCount = 0;
      await s.runBackup();
      expect(backend.putCount, 0);
    });

    test('restore from a 1.1-style backup without organizer restores all '
        'notes', () async {
      await addNote('a');
      await addNote('b');
      await service.runBackup();
      expect(backend.files, isNot(contains(key)));

      final (dir, v, s) = await freshDevice();
      final report = await s.restoreNotes(backend, () => v.dek);
      expect(report.restored, 2);
      expect(report.skipped, 0);
      expect(File('${dir.path}/$key').existsSync(), false);
      expect((await BackupState.load(dir)).lastSuccess, isNotNull);
    });

    test('restore replaces a local organizer with the remote one', () async {
      await addNote('a');
      await addAlbum('Remote');
      await service.runBackup();
      final (dir, v, s) = await freshDevice();
      final store = storeAt(dir, () => v.dek, () => {});
      await store.update(
        (o) => o.addAlbum(name: 'Local', emoji: '🏠', color: 2),
      );

      await s.restoreNotes(backend, () => v.dek);
      expect(File('${dir.path}/$key').readAsBytesSync(), backend.files[key]);
      await store.load();
      expect(store.current.albums.map((a) => a.name), ['Remote']);
      backend.putCount = 0;
      await s.runBackup();
      expect(backend.putCount, 0);
    });

    test(
      'restore succeeds when the remote organizer does not decrypt',
      () async {
        await addNote('a');
        await service.runBackup();
        backend.files[key] = Uint8List.fromList(List.filled(80, 7));

        final (dir, v, s) = await freshDevice();
        final report = await s.restoreNotes(backend, () => v.dek);
        expect(report.restored, 1);
        expect(report.skipped, 0);
        expect(File('${dir.path}/$key').existsSync(), false);
        expect((await BackupState.load(dir)).uploaded, isNot(contains(key)));
      },
    );

    test('restore fails when downloading the organizer fails, and can be '
        'resumed', () async {
      await addNote('a');
      await addAlbum('Trips');
      await service.runBackup();
      final (dir, v, s) = await freshDevice();
      backend.onGet = (path) async {
        if (path == key) {
          throw const BackupException(BackupErrorKind.network, 'simulated');
        }
      };

      await expectLater(
        s.restoreNotes(backend, () => v.dek),
        throwsA(
          isA<BackupException>().having(
            (e) => e.kind,
            'kind',
            BackupErrorKind.network,
          ),
        ),
      );
      expect(File('${dir.path}/$key').existsSync(), false);
      expect((await BackupState.load(dir)).lastSuccess, isNull);

      backend.onGet = null;
      await s.restoreNotes(backend, () => v.dek);
      final store = storeAt(dir, () => v.dek, () => {});
      await store.load();
      expect(store.current.albums.map((a) => a.name), ['Trips']);
      expect((await BackupState.load(dir)).lastSuccess, isNotNull);
    });

    test('a failure writing the organizer fails the restore', () async {
      await addNote('a');
      await addAlbum('Trips');
      await service.runBackup();
      final (dir, v, s) = await freshDevice();
      // A directory in the way of the file.
      Directory('${dir.path}/$key').createSync();

      await expectLater(
        s.restoreNotes(backend, () => v.dek),
        throwsA(isA<FileSystemException>()),
      );
      expect((await BackupState.load(dir)).lastSuccess, isNull);
    });

    test('the organizer is not uploaded while a restore is pending', () async {
      await addNote('a');
      await service.runBackup();
      await addAlbum('Local');
      backend.files[key] = Uint8List.fromList([1, 2, 3]);
      await service.markRestorePending();

      final r = await service.runBackup();
      expect(r.outcome, BackupOutcome.success);
      expect(r.uploaded, 0);
      expect(backend.files[key], [1, 2, 3]);
      // Nor does it count as something to upload.
      final idle = BackupService(
        root: root,
        vault: vault,
        openBackend: () async => backend,
        configuredDestination: () async => backend.destination,
      );
      expect((await idle.runBackup()).outcome, BackupOutcome.upToDate);

      await service.clearRestorePending();
      expect((await idle.runBackup()).uploaded, 1);
      expect(backend.files[key], File('${root.path}/$key').readAsBytesSync());
    });
  });
}
