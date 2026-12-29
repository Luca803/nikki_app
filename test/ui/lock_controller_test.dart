import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/notes/note_repository.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/organizer/organizer_store.dart';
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

/// Store whose [load] waits on [gate] after loading.
class GatedOrganizerStore extends OrganizerStore {
  GatedOrganizerStore({
    required super.root,
    required super.dek,
    required super.liveNoteIds,
  });

  Completer<void>? gate;
  final loaded = Completer<void>();

  @override
  Future<void> load() async {
    await super.load();
    if (!loaded.isCompleted) loaded.complete();
    await gate?.future;
  }
}

void main() {
  late Directory root;
  late AppServices base;
  late ProviderContainer container;

  Future<void> setUpWith(
    NoteRepository Function(AppServices) repo, {
    OrganizerStore Function(AppServices)? organizer,
  }) async {
    root = await Directory.systemTemp.createTemp('nikki_lock_');
    final mem = AppServices.inMemory(root: root, kdf: testKdf);
    base = AppServices(
      root: mem.root,
      secrets: mem.secrets,
      vault: mem.vault,
      notes: repo(mem),
      organizer: organizer?.call(mem) ?? mem.organizer,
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

  /// Saves a favorite, then forgets everything held in memory.
  Future<void> favoriteOneNote() async {
    await base.notes.loadAll();
    final id = base.notes.notes.first.id;
    await base.organizer.update((o) => o.setFavorite([id], true));
    base.notes.clear();
    base.organizer.clear();
  }

  test('markUnlocked loads the organizer and lock() clears it', () async {
    await setUpWith((s) => s.notes);
    await favoriteOneNote();
    final c = container.read(lockProvider.notifier);
    await c.markUnlocked();
    expect(base.organizer.current.favorites, hasLength(1));
    final sub = container.listen(organizerProvider, (_, _) {});
    final seen = await container.read(organizerProvider.future);
    expect(seen.favorites, hasLength(1));
    c.lock();
    expect(base.organizer.current, same(Organizer.empty));
    await pumpEventQueue();
    expect(sub.read().value, same(Organizer.empty));
  });

  for (final (name, lock) in <(String, void Function())>[
    ('lock()', () => container.read(lockProvider.notifier).lock()),
    ('the vault locking', () => base.vault.lock()),
  ]) {
    test('$name during markUnlocked clears the organizer', () async {
      late GatedOrganizerStore store;
      await setUpWith(
        (s) => s.notes,
        organizer: (s) => store = GatedOrganizerStore(
          root: s.root,
          dek: () => s.vault.dek,
          liveNoteIds: () => {for (final n in s.notes.notes) n.id},
        ),
      );
      await favoriteOneNote();
      store.gate = Completer<void>();
      final pending = container.read(lockProvider.notifier).markUnlocked();
      await store.loaded.future;
      expect(store.current.favorites, hasLength(1));
      lock();
      store.gate!.complete();
      await pending;
      expect(container.read(lockProvider), LockState.locked);
      expect(store.current, same(Organizer.empty));
    });
  }

  test('markUnlocked succeeds with a corrupt organizer file', () async {
    await setUpWith((s) => s.notes);
    final path = '${root.path}/${OrganizerStore.fileName}';
    await File(path).writeAsString('not an organizer');
    await container.read(lockProvider.notifier).markUnlocked();
    expect(container.read(lockProvider), LockState.unlocked);
    expect(base.notes.notes, hasLength(20));
    expect(base.organizer.current, same(Organizer.empty));
    expect(await File(path).exists(), isFalse);
  });

  test('markUnlocked succeeds when loading the organizer throws an '
      'unexpected error, leaving the file alone', () async {
    late OrganizerStore store;
    await setUpWith(
      (s) => s.notes,
      organizer: (s) => store = OrganizerStore(
        root: s.root,
        dek: () => throw UnsupportedError('unexpected'),
        liveNoteIds: () => {},
      ),
    );
    final file = File('${root.path}/${OrganizerStore.fileName}');
    await file.writeAsString('untouched');
    await container.read(lockProvider.notifier).markUnlocked();
    expect(container.read(lockProvider), LockState.unlocked);
    expect(base.notes.notes, hasLength(20));
    expect(store.current, same(Organizer.empty));
    expect(await file.readAsString(), 'untouched');
    expect(
      await File('${root.path}/${OrganizerStore.badFileName}').exists(),
      isFalse,
    );
  });

  test('an unrelated update keeps the ids of unreadable notes', () async {
    await setUpWith((s) => s.notes);
    await base.notes.loadAll();
    final [broken, other, ...] = [for (final n in base.notes.notes) n.id];
    await base.organizer.update(
      (o) => o
          .setFavorite([broken], true)
          .addAlbum(name: 'Trips', emoji: '🌊', color: 0),
    );
    final album = base.organizer.current.albums.single.id;
    await base.organizer.update((o) => o.addToAlbum(album, [broken]));
    base.notes.clear();
    base.organizer.clear();
    await File('${root.path}/notes/$broken.nikki').writeAsString('garbage');

    await container.read(lockProvider.notifier).markUnlocked();
    expect(base.notes.unreadableIds, [broken]);
    await base.organizer.update((o) => o.setFavorite([other], true));

    expect(base.organizer.current.favorites, {broken, other});
    expect(base.organizer.current.albums.single.noteIds, {broken});
  });
}
