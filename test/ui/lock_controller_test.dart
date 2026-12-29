import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ai/ai_service.dart';
import 'package:nikki/ai/embedder.dart';
import 'package:nikki/ai/model_manager.dart';
import 'package:nikki/ai/model_spec.dart';
import 'package:nikki/ui/preferences.dart';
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
    Embedder? embedder,
    ModelManager Function(Directory root)? modelManager,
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
      embedder: embedder,
      modelManager: modelManager?.call(mem.root),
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

  group('smart search', () {
    final file = Uint8List.fromList(List.generate(16, (i) => i));
    final spec = ModelSpec(
      id: 'test-model-v1',
      dims: 256,
      files: [
        for (final name in ['model.onnx', 'model.onnx_data', 'tokenizer.json'])
          ModelFile(
            name: name,
            url: 'https://127.0.0.1/$name',
            size: file.length,
            sha256: sha256.convert(file).toString(),
          ),
      ],
    );

    Future<void> setUpAi(Embedder embedder) async {
      await setUpWith(
        (s) => s.notes,
        embedder: embedder,
        modelManager: (root) => ModelManager(root: root, spec: spec),
      );
      final dir = base.modelManager.modelDir;
      await dir.create(recursive: true);
      for (final f in spec.files) {
        await File('${dir.path}/${f.name}').writeAsBytes(file);
      }
      await File('${dir.path}/manifest.json').writeAsString('{}');
      await SecretAiPrefsStore(base.secrets)
          .save(const AiPrefs(enabled: true, wifiOnly: true));
    }

    test('unlock starts indexing; lock stops it in the same turn', () async {
      final embedder = FakeEmbedder();
      await setUpAi(embedder);
      final c = container.read(lockProvider.notifier);
      await c.markUnlocked();
      expect(container.read(lockProvider), LockState.unlocked);
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (base.ai.current.phase != AiPhase.ready) {
        if (DateTime.now().isAfter(deadline)) fail('not indexed');
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(base.semanticStore.current!.notes, hasLength(20));
      expect(embedder.isRunning, isTrue);
      c.lock();
      expect(base.semanticStore.current, isNull);
      expect(embedder.isRunning, isFalse);
    });

    test('a model that fails to load leaves the unlock alone', () async {
      await setUpAi(FakeEmbedder(failStart: true));
      final c = container.read(lockProvider.notifier);
      await c.markUnlocked();
      expect(container.read(lockProvider), LockState.unlocked);
      expect(base.notes.notes, hasLength(20));
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (base.ai.current.phase != AiPhase.error) {
        if (DateTime.now().isAfter(deadline)) fail('no error');
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      c.lock();
      await base.vault.unlock('123456');
      await c.markUnlocked();
      expect(container.read(lockProvider), LockState.unlocked);
      expect(base.notes.notes, hasLength(20));
    });
  });
}
