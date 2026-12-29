import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../ai/ai_service.dart';
import '../ai/embedder.dart';
import '../ai/model_manager.dart';
import '../ai/model_spec.dart';
import '../ai/onnx_embedder.dart';
import '../ai/semantic_store.dart';
import '../backup/background.dart';
import '../backup/backup_backend.dart';
import '../backup/backup_scheduler.dart';
import '../backup/backup_service.dart';
import '../backup/sftp_backend.dart';
import '../backup/sftp_config.dart';
import '../crypto/kdf.dart';
import '../notes/note.dart';
import '../notes/note_repository.dart';
import '../organizer/organizer.dart';
import '../organizer/organizer_store.dart';
import '../vault/secret_store.dart';
import '../vault/vault_service.dart';
import 'preferences.dart';

/// Opens a backend for an explicit [config] (used before the config is saved,
/// for example by the restore screen). [onFirstFingerprint] receives the host
/// key fingerprint when [config] has none pinned yet.
typedef ConnectBackend = Future<BackupBackend> Function(
  SftpConfig config, {
  required Future<void> Function(String fingerprint) onFirstFingerprint,
});

/// Every long-lived service of the app, built once per process.
class AppServices {
  AppServices._({
    required this.root,
    required this.secrets,
    required this.vault,
    required this.notes,
    required this.organizer,
    required this.backup,
    required this.scheduler,
    required this.sftp,
    required this.connectBackend,
    required this.modelManager,
    required this.semanticStore,
    required this.ai,
  });

  /// The smart-search services default to the real ones on [root]: the
  /// EmbeddingGemma files under `models/`, `semantic.nikki`, the ONNX
  /// embedder (or [embedder]) and the prefs in [secrets].
  factory AppServices({
    required Directory root,
    required SecretStore secrets,
    required VaultService vault,
    required NoteRepository notes,
    required OrganizerStore organizer,
    required BackupService backup,
    required BackupScheduler scheduler,
    required SftpConfigStore sftp,
    required ConnectBackend connectBackend,
    ModelManager? modelManager,
    SemanticStore? semanticStore,
    Embedder? embedder,
  }) {
    final models =
        modelManager ?? ModelManager(root: root, spec: embeddingGemma2Q4);
    final semantic =
        semanticStore ?? SemanticStore(root: root, dek: () => vault.dek);
    return AppServices._(
      root: root,
      secrets: secrets,
      vault: vault,
      notes: notes,
      organizer: organizer,
      backup: backup,
      scheduler: scheduler,
      sftp: sftp,
      connectBackend: connectBackend,
      modelManager: models,
      semanticStore: semantic,
      ai: AiService(
        notes: notes,
        organizer: organizer,
        semanticStore: semantic,
        modelManager: models,
        embedder: embedder ?? OnnxEmbedder(modelDir: models.modelDir),
        prefs: SecretAiPrefsStore(secrets),
        notifyBackup: scheduler.notifyChanged,
      ),
    );
  }

  /// Real services: app support directory (the same root the background
  /// backup uses), Keystore-backed secrets and SFTP.
  static Future<AppServices> production() async {
    final root = await getApplicationSupportDirectory();
    final secrets = SecureSecretStore();
    final sftp = SftpConfigStore(secrets);
    final vault = VaultService(root: root, secrets: secrets);
    final notes = NoteRepository(root: root, dek: () => vault.dek);
    final backup = BackupService(
      root: root,
      vault: vault,
      openBackend: () => openConfiguredBackend(sftp),
      configuredDestination: () => configuredDestination(sftp),
    );
    return AppServices(
      root: root,
      secrets: secrets,
      vault: vault,
      notes: notes,
      organizer: _organizerStore(root, vault, notes),
      backup: backup,
      scheduler: BackupScheduler(
        run: backup.runBackup,
        onChangeQueued: enqueuePendingBackup,
      ),
      sftp: sftp,
      connectBackend: (config, {required onFirstFingerprint}) =>
          SftpBackend.connect(config, onFirstFingerprint: onFirstFingerprint),
    );
  }

  /// Services for tests and screenshots: [MemorySecretStore], cheap KDF
  /// parameters and an injected backend.
  ///
  /// [onChangeQueued] is passed to the [BackupScheduler] (tests count it).
  ///
  /// [openBackend] (default: none configured) supplies the backend for both
  /// the backup service and [connectBackend]; the latter ignores the form's
  /// config and throws a network [BackupException] when [openBackend]
  /// returns null.
  ///
  /// With [serverFingerprint], connections behave like SFTP host key
  /// checks: a config without a pin reports [serverFingerprint] as first
  /// seen, a different pin fails with [BackupErrorKind.hostKeyMismatch],
  /// and the backup service connects only with a saved config.
  ///
  /// Smart search uses [embedder] (default: a [FakeEmbedder]) and
  /// [modelManager] (default: the real model's files under [root]).
  factory AppServices.inMemory({
    required Directory root,
    KdfParams kdf = const KdfParams(
      memoryKiB: 64,
      iterations: 1,
      parallelism: 1,
    ),
    Future<BackupBackend?> Function()? openBackend,
    String? serverFingerprint,
    Future<void> Function()? onChangeQueued,
    Embedder? embedder,
    ModelManager? modelManager,
  }) {
    final open = openBackend ?? () async => null;
    final secrets = MemorySecretStore();
    final sftp = SftpConfigStore(secrets);
    final vault = VaultService(
      root: root,
      secrets: secrets,
      kdf: kdf,
      fallbackKdf: kdf,
    );
    Future<BackupBackend> connect(
      SftpConfig config, {
      required Future<void> Function(String fingerprint) onFirstFingerprint,
    }) async {
      final fp = serverFingerprint;
      if (fp != null) {
        final pinned = config.hostKeyFingerprint;
        if (pinned == null) {
          await onFirstFingerprint(fp);
        } else if (pinned != fp) {
          throw BackupException(
            BackupErrorKind.hostKeyMismatch,
            'Server host key changed',
            presentedFingerprint: fp,
          );
        }
      }
      final b = await open();
      if (b == null) {
        throw const BackupException(BackupErrorKind.network, 'no backend');
      }
      return b;
    }

    final notes = NoteRepository(root: root, dek: () => vault.dek);
    final backup = BackupService(
      root: root,
      vault: vault,
      openBackend: serverFingerprint == null
          ? open
          : () => openConfiguredBackend(sftp, connect: connect),
    );
    return AppServices(
      root: root,
      secrets: secrets,
      vault: vault,
      notes: notes,
      organizer: _organizerStore(root, vault, notes),
      backup: backup,
      scheduler: BackupScheduler(
        run: backup.runBackup,
        onChangeQueued: onChangeQueued,
      ),
      sftp: sftp,
      connectBackend: connect,
      modelManager: modelManager,
      embedder: embedder ?? FakeEmbedder(),
    );
  }

  static OrganizerStore _organizerStore(
    Directory root,
    VaultService vault,
    NoteRepository notes,
  ) => OrganizerStore(
    root: root,
    dek: () => vault.dek,
    // An unreadable note is still there: keep its heart and albums.
    liveNoteIds: () => {
      ...notes.notes.map((n) => n.id),
      ...notes.unreadableIds,
    },
  );

  final Directory root;
  final SecretStore secrets;
  final VaultService vault;
  final NoteRepository notes;
  final OrganizerStore organizer;
  final BackupService backup;
  final BackupScheduler scheduler;
  final SftpConfigStore sftp;
  final ConnectBackend connectBackend;
  final ModelManager modelManager;

  /// Local only, never backed up.
  final SemanticStore semanticStore;
  final AiService ai;
}

/// Overridden in `main` and in tests.
final appServicesProvider = Provider<AppServices>(
  (ref) => throw UnimplementedError('appServicesProvider must be overridden'),
);

enum LockState { noVault, locked, unlocked }

/// Whether a vault exists and whether it is unlocked. Starts as
/// [LockState.locked]; call [refresh] once at start-up.
class LockController extends Notifier<LockState> {
  AppServices get _services => ref.read(appServicesProvider);

  @override
  LockState build() => LockState.locked;

  /// Re-reads the state from the vault, and whether a restore was
  /// interrupted ([restoreStatusProvider]).
  Future<void> refresh() async {
    final s = _services;
    final restore = ref.read(restoreStatusProvider.notifier);
    if (!await s.vault.exists()) {
      // Killed before the vault was restored: start over from Welcome.
      try {
        await s.backup.clearRestorePending();
      } catch (_) {}
      restore.set(RestoreStatus.none);
      state = LockState.noVault;
    } else {
      restore.set(
        await s.backup.isRestorePending()
            ? RestoreStatus.pending
            : RestoreStatus.none,
      );
      state = s.vault.isUnlocked ? LockState.unlocked : LockState.locked;
    }
  }

  /// Bumped by [lock]; lets [markUnlocked] detect a lock that raced it.
  int _generation = 0;

  /// Loads the notes and the organizer, then switches to
  /// [LockState.unlocked]. Call after the vault was unlocked by setup, unlock,
  /// recovery or restore.
  ///
  /// If [lock] runs while they load, or the vault is no longer unlocked
  /// when they finish, the loaded data is dropped and the state becomes
  /// [LockState.locked], never [LockState.unlocked].
  Future<void> markUnlocked() async {
    final s = _services;
    final generation = _generation;
    bool stale() => generation != _generation || !s.vault.isUnlocked;
    try {
      await s.notes.loadAll();
      try {
        await s.organizer.load();
      } catch (_) {
        // Never fails the unlock. The file is left as it is.
        s.organizer.clear();
      }
    } catch (_) {
      if (!stale()) rethrow;
    }
    if (stale()) {
      // A vault exists: it was just created, unlocked, recovered or restored.
      s.notes.clear();
      s.organizer.clear();
      state = LockState.locked;
      return;
    }
    state = LockState.unlocked;
    // In the background; never fails or delays the unlock.
    unawaited(s.ai.onUnlocked());
  }

  final List<Future<void> Function()> _flushHooks = [];

  /// Registers [hook] to run before [lockAfterFlush] locks, for example to
  /// save an open note. Remove it with [removeFlushHook].
  void addFlushHook(Future<void> Function() hook) => _flushHooks.add(hook);

  void removeFlushHook(Future<void> Function() hook) =>
      _flushHooks.remove(hook);

  /// Runs every flush hook, then [lock]s. Locks even if a hook fails, and
  /// after at most [timeout] if a hook does not complete.
  Future<void> lockAfterFlush({
    Duration timeout = const Duration(seconds: 2),
  }) async {
    final hooks = List.of(_flushHooks);
    try {
      await Future.wait([
        for (final h in hooks) Future.sync(h).catchError((Object _) {}),
      ]).timeout(timeout);
    } catch (_) {
      // Timed out: lock anyway.
    }
    lock();
  }

  /// Drops the DEK, the decrypted notes, the organizer and the semantic
  /// index, and stops the model. Safe in any state; also cancels a
  /// [markUnlocked] in progress.
  void lock() {
    _generation++;
    final s = _services;
    s.vault.lock();
    s.notes.clear();
    s.organizer.clear();
    // In the same turn as the vault lock: the stores must not act on the
    // zero-filled DEK.
    s.semanticStore.clear();
    s.ai.onLocked();
    if (state == LockState.unlocked) state = LockState.locked;
  }
}

final lockProvider = NotifierProvider<LockController, LockState>(
  LockController.new,
);

enum RestoreStatus {
  /// No restore is unfinished.
  none,

  /// A restore was interrupted after the vault was set up; the notes still
  /// have to be downloaded. The app shows "Finish restoring" after unlock.
  pending,

  /// As [pending], but the user chose "Not now"; Settings offers it.
  deferred,
}

class RestoreStatusController extends Notifier<RestoreStatus> {
  @override
  RestoreStatus build() => RestoreStatus.none;

  void set(RestoreStatus value) => state = value;
}

final restoreStatusProvider =
    NotifierProvider<RestoreStatusController, RestoreStatus>(
      RestoreStatusController.new,
    );

/// Live notes; re-emits on every repository change and lock-state change.
final notesProvider = StreamProvider<List<Note>>((ref) async* {
  final repo = ref.watch(appServicesProvider).notes;
  ref.watch(lockProvider);
  yield repo.notes;
  await for (final _ in repo.changes) {
    yield repo.notes;
  }
});

/// Favorites and albums; re-emits on every organizer change and lock-state
/// change.
final organizerProvider = StreamProvider<Organizer>((ref) async* {
  final store = ref.watch(appServicesProvider).organizer;
  ref.watch(lockProvider);
  yield store.current;
  await for (final _ in store.changes) {
    yield store.current;
  }
});

/// Smart search, for the UI (tests put a fake here).
final aiServiceProvider = Provider<AiService>(
  (ref) => ref.watch(appServicesProvider).ai,
);

/// Smart search status; re-emits on every change.
final aiStatusProvider = StreamProvider<AiStatus>((ref) {
  final ai = ref.watch(aiServiceProvider);
  final out = StreamController<AiStatus>();
  // Subscribed before reading current, so no change falls in between.
  final sub = ai.status.listen(out.add);
  out.add(ai.current);
  ref.onDispose(() {
    sub.cancel();
    out.close();
  });
  return out.stream;
});

/// Note ids close in meaning to a query, best first; see
/// [AiService.searchByMeaning]. Empty while the model is not ready.
typedef SemanticSearch = Future<List<String>> Function(
  String query, {
  required Set<String> exclude,
  required bool Function(String id) passesFilters,
});

final semanticSearchProvider = Provider<SemanticSearch>(
  (ref) => ref.watch(appServicesProvider).ai.searchByMeaning,
);

/// A day the Diary tab should scroll to, set by another tab (for example a
/// Statistics heatmap day) and cleared by the timeline once it has jumped.
class DiaryJumpController extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void request(DateTime day) => state = DateTime(day.year, day.month, day.day);

  void clear() => state = null;
}

final diaryJumpProvider = NotifierProvider<DiaryJumpController, DateTime?>(
  DiaryJumpController.new,
);

/// The current time. Overridden in tests with a fixed clock.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
