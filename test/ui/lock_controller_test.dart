import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/notes/note_repository.dart';
import 'package:nikki/ui/services.dart';

import 'flow_helpers.dart';

/// Repository whose [loadAll] waits on [gate] after loading, so a test can
/// lock between a successful load and the state switch.
class GatedRepository extends NoteRepository {
  GatedRepository({required super.root, required super.dek});

  Completer<void>? gate;
  final loaded = Completer<void>();

  @override
  Future<void> loadAll() async {
    await super.loadAll();
    if (!loaded.isCompleted) loaded.complete();
    await gate?.future;
  }
}

void main() {
  late Directory root;
  late AppServices base;
  late ProviderContainer container;

  Future<void> setUpWith(NoteRepository Function(AppServices) repo) async {
    root = await Directory.systemTemp.createTemp('nikki_lock_');
    final mem = AppServices.inMemory(root: root, kdf: testKdf);
    base = AppServices(
      root: mem.root,
      secrets: mem.secrets,
      vault: mem.vault,
      notes: repo(mem),
      backup: mem.backup,
      scheduler: mem.scheduler,
      sftp: mem.sftp,
      connectBackend: mem.connectBackend,
    );
    await base.vault.create('123456');
    for (var i = 0; i < 20; i++) {
      await base.notes.save(Note.create().copyWith(title: 'n$i'));
    }
    base.notes.clear();
    container = ProviderContainer(
      overrides: [appServicesProvider.overrideWithValue(base)],
    );
    await container.read(lockProvider.notifier).refresh();
  }

  tearDown(() async {
    container.dispose();
    await root.delete(recursive: true);
  });

  test('lock() during loadAll keeps the app locked with no notes', () async {
    await setUpWith((s) => s.notes);
    final c = container.read(lockProvider.notifier);
    final pending = c.markUnlocked();
    c.lock();
    await pending;
    expect(container.read(lockProvider), LockState.locked);
    expect(base.vault.isUnlocked, isFalse);
    expect(base.notes.notes, isEmpty);
  });

  test(
    'lock() after loadAll but before the switch keeps the app locked',
    () async {
      late GatedRepository repo;
      await setUpWith(
        (s) => repo = GatedRepository(root: s.root, dek: () => s.vault.dek),
      );
      repo.gate = Completer<void>();
      final c = container.read(lockProvider.notifier);
      final pending = c.markUnlocked();
      await repo.loaded.future;
      expect(repo.notes, hasLength(20));
      c.lock();
      repo.gate!.complete();
      await pending;
      expect(container.read(lockProvider), LockState.locked);
      expect(base.notes.notes, isEmpty);
    },
  );

  test('markUnlocked without a race unlocks and loads notes', () async {
    await setUpWith((s) => s.notes);
    await container.read(lockProvider.notifier).markUnlocked();
    expect(container.read(lockProvider), LockState.unlocked);
    expect(base.notes.notes, hasLength(20));
  });
}
