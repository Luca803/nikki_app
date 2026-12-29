import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../crypto/errors.dart';
import '../notes/note_codec.dart';
import '../organizer/organizer_codec.dart';
import '../organizer/organizer_store.dart';
import '../util/atomic_file.dart';
import '../vault/vault_file.dart';
import '../vault/vault_service.dart';
import 'backup_backend.dart';
import 'backup_state.dart';
import 'run_lock.dart';

enum BackupOutcome {
  success,
  failed,
  notConfigured,

  /// Another isolate (the app or the background job) was already running a
  /// backup on this phone. Nothing was uploaded or recorded; that run
  /// uploads the current files, and the next trigger catches anything newer.
  skipped,

  /// A non-forced run found nothing to upload: every local file matches
  /// `backup_state.json`, the destination is unchanged and the last run did
  /// not fail. No connection was made and nothing was recorded.
  upToDate,
}

class BackupResult {
  const BackupResult(
    this.outcome, {
    this.uploaded = 0,
    this.error,
    this.errorKind,
  });

  final BackupOutcome outcome;
  final int uploaded;
  final String? error;

  /// Set for [BackupOutcome.failed].
  final BackupErrorKind? errorKind;
}

class RestoreReport {
  const RestoreReport({required this.restored, required this.skipped});

  final int restored;
  final int skipped;
}

String _hash(List<int> bytes) => sha256.convert(bytes).toString();

/// Another run took the run lock over: stop without writing anything.
class _LockLost implements Exception {
  const _LockLost();
}

/// Incremental ciphertext backup. Never needs the DEK.
class BackupService {
  BackupService({
    required this.root,
    required this.vault,
    required this.openBackend,
    this.configuredDestination,
    this.now = DateTime.now,
  });

  final Directory root;
  final VaultService vault;
  final Future<BackupBackend?> Function() openBackend;

  /// The [BackupBackend.destination] of the saved settings, or null when
  /// none are saved, read without connecting. Lets a non-forced run skip
  /// the connection when nothing is pending. When this is not given, every
  /// run connects.
  final Future<String?> Function()? configuredDestination;
  final DateTime Function() now;

  Future<BackupResult>? _inflight;
  bool _inflightForced = false;
  bool _pending = false;
  bool _pendingForce = false;
  Completer<BackupResult>? _forcedFollowUp;

  Directory get _notesDir =>
      Directory('${root.path}${Platform.pathSeparator}notes');

  /// Single-flight: a call made while a run is active returns that run.
  ///
  /// A call made during a run also marks a follow-up run, so changes made
  /// after that run started are not dropped. Follow-ups coalesce.
  ///
  /// Unless [force] is set, the run first checks locally whether anything
  /// is pending and returns [BackupOutcome.upToDate] without connecting
  /// when nothing is (see [configuredDestination]). A forced call made
  /// during a non-forced run returns the forced follow-up instead.
  Future<BackupResult> runBackup({bool force = false}) {
    final running = _inflight;
    if (running == null) return _start(force);
    _pending = true;
    _pendingForce = _pendingForce || force;
    if (force && !_inflightForced) {
      return (_forcedFollowUp ??= Completer<BackupResult>()).future;
    }
    return running;
  }

  Future<BackupResult> _start(bool force) {
    _inflightForced = force;
    final f = _run(force).whenComplete(() {
      _inflight = null;
      if (_pending) {
        final followUpForced = _pendingForce;
        final waiting = _forcedFollowUp;
        _pending = false;
        _pendingForce = false;
        _forcedFollowUp = null;
        final next = _start(followUpForced);
        waiting?.complete(next);
      }
    });
    return _inflight = f;
  }

  /// Completes when no run or follow-up run is active.
  Future<void> get idle async {
    while (_inflight != null) {
      await _inflight;
    }
  }

  /// Runs under [BackupRunLock], so the app and the background isolate
  /// never back up at the same time; the state is loaded inside the lock.
  Future<BackupResult> _run(bool force) async {
    final BackupRunLock? lock;
    try {
      lock = await BackupRunLock.tryAcquire(root);
    } catch (e) {
      return _fail(null, 0, BackupErrorKind.other, e.toString());
    }
    if (lock == null) return const BackupResult(BackupOutcome.skipped);
    try {
      return await _runLocked(lock, force);
    } finally {
      await lock.release();
    }
  }

  Future<BackupResult> _runLocked(BackupRunLock lock, bool force) async {
    BackupBackend? backend;
    BackupState? state;
    var count = 0;
    try {
      final configured = configuredDestination;
      if (!force && configured != null) {
        final destination = await configured();
        if (destination == null) {
          return const BackupResult(BackupOutcome.notConfigured);
        }
        final st = await BackupState.load(root);
        if (!await _isPending(st, destination)) {
          return const BackupResult(BackupOutcome.upToDate);
        }
      }
      backend = await openBackend();
      if (backend == null) {
        return const BackupResult(BackupOutcome.notConfigured);
      }
      final b = backend;
      final st = state = await BackupState.load(root);
      if (st.destination != b.destination) {
        // Nothing recorded so far is known to be on this destination.
        st
          ..uploaded.clear()
          ..lastSuccess = null
          ..destination = b.destination;
      }
      await b.ensureLayout();

      // Another run may take the lock over while this one is alive (see
      // BackupRunLock.stillHeld): check before every put and state save.
      Future<void> ensureHeld() async {
        if (!await lock.stillHeld()) throw const _LockLost();
      }

      Future<void> save() async {
        await ensureHeld();
        await st.save(root);
      }

      Future<void> upload(String key, Uint8List bytes) async {
        final h = _hash(bytes);
        if (st.uploaded[key] == h) return;
        if (key == 'vault.json') {
          // Never replace another diary's backup (only its recovery wrap can
          // open the notes stored next to it).
          if (await checkRemoteVault(b)) {
            st.uploaded[key] = h;
            await save();
            return;
          }
        }
        await ensureHeld();
        await b.put(key, bytes);
        st.uploaded[key] = h;
        count++;
        await save();
        await lock.touch();
      }

      await for (final (key, bytes) in _localFiles()) {
        await upload(key, bytes);
      }

      st
        ..lastSuccess = now().toUtc()
        ..lastError = null
        ..lastErrorKind = null;
      await save();
      return BackupResult(BackupOutcome.success, uploaded: count);
    } on _LockLost {
      // The run that took over uploads the current files.
      return BackupResult(BackupOutcome.skipped, uploaded: count);
    } on BackupException catch (e) {
      return _fail(state, count, e.kind, e.message, lock: lock);
    } catch (e) {
      return _fail(
        state,
        count,
        BackupErrorKind.other,
        e.toString(),
        lock: lock,
      );
    } finally {
      try {
        await backend?.close();
      } catch (_) {}
    }
  }

  File get _organizerFile =>
      File('${root.path}${Platform.pathSeparator}${OrganizerStore.fileName}');

  /// The files a run uploads, as (remote key, bytes): `vault.json` first,
  /// then every note in name order, then the organizer if there is one.
  /// Each file is read when it is reached.
  ///
  /// The organizer is left out while a restore is pending: the one on this
  /// phone must not replace the backed-up one before that was restored.
  Stream<(String, Uint8List)> _localFiles() async* {
    final remote = await vault.readRemoteVault();
    yield (
      'vault.json',
      Uint8List.fromList(utf8.encode(remote.toJsonString())),
    );

    final names = <String>[];
    final dir = _notesDir;
    if (await dir.exists()) {
      await for (final e in dir.list(followLinks: false)) {
        if (e is File && e.path.endsWith('.nikki')) {
          names.add(e.uri.pathSegments.last);
        }
      }
    }
    names.sort();
    for (final name in names) {
      final bytes = await File('${dir.path}${Platform.pathSeparator}$name')
          .readAsBytes();
      yield ('notes/$name', bytes);
    }

    final organizer = _organizerFile;
    if (!await isRestorePending() && await organizer.exists()) {
      yield (OrganizerStore.fileName, await organizer.readAsBytes());
    }
  }

  /// Whether a run to [destination] would have anything to do, decided
  /// from local files and [st] only.
  Future<bool> _isPending(BackupState st, String destination) async {
    if (st.destination != destination) return true;
    if (st.lastError != null || st.lastSuccess == null) return true;
    await for (final (key, bytes) in _localFiles()) {
      if (st.uploaded[key] != _hash(bytes)) return true;
    }
    return false;
  }

  Future<BackupResult> _fail(
    BackupState? loaded,
    int count,
    BackupErrorKind kind,
    String message, {
    BackupRunLock? lock,
  }) async {
    if (lock != null && !await lock.stillHeld()) {
      // Not this run's to record any more.
      return BackupResult(BackupOutcome.skipped, uploaded: count);
    }
    final state = loaded ?? await BackupState.load(root);
    state
      ..lastError = message
      ..lastErrorKind = kind;
    try {
      await state.save(root);
    } catch (_) {}
    return BackupResult(
      BackupOutcome.failed,
      uploaded: count,
      error: message,
      errorKind: kind,
    );
  }

  /// Checks the `vault.json` on [b] against this diary. Returns false if
  /// there is none and true if it is this diary's. Throws a
  /// [BackupErrorKind.foreignBackup] [BackupException] if it belongs to
  /// another diary or cannot be read.
  Future<bool> checkRemoteVault(BackupBackend b) async {
    final Uint8List theirs;
    try {
      theirs = await b.get('vault.json');
    } on BackupException catch (e) {
      if (e.kind == BackupErrorKind.notFound) return false;
      rethrow;
    }
    final ours = (await vault.readRemoteVault()).recoveryWrap;
    try {
      final wrap = RemoteVault.parse(utf8.decode(theirs)).recoveryWrap;
      if (_sameBytes(wrap, ours)) return true;
    } on FormatException {
      // Unreadable: treat as foreign, never overwrite.
    }
    throw const BackupException(
      BackupErrorKind.foreignBackup,
      foreignBackupMessage,
    );
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<RemoteVault> fetchRemoteVault(BackupBackend b) async =>
      RemoteVault.parse(utf8.decode(await b.get('vault.json')));

  File get _restoreMarker =>
      File('${root.path}${Platform.pathSeparator}restore_pending');

  /// Marks a restore as started: set before the vault is restored, cleared
  /// once every note is downloaded. If it is still there at start-up, the
  /// restore was interrupted and is finished after unlocking.
  Future<void> markRestorePending() async {
    if (!await root.exists()) await root.create(recursive: true);
    await writeAtomic(_restoreMarker, utf8.encode('1'));
  }

  Future<bool> isRestorePending() => _restoreMarker.exists();

  Future<void> clearRestorePending() async {
    try {
      await _restoreMarker.delete();
    } on PathNotFoundException {
      // Already clear.
    }
  }

  /// Downloads every remote note that decrypts with the DEK and writes it
  /// byte-identical to the local notes directory. [dek] is read for each
  /// note, never cached. Notes that already exist locally are kept: when a
  /// restore is resumed they are either already downloaded or newer.
  ///
  /// Then the remote organizer, if there is one that decrypts, replaces any
  /// local one; it is not counted in the report. A missing (a 1.1 backup) or
  /// undecryptable one is skipped. Any other error fails the restore, which
  /// can then be resumed.
  Future<RestoreReport> restoreNotes(
    BackupBackend b,
    Uint8List Function() dek, {
    void Function(int done, int total)? onProgress,
  }) async {
    final names = (await b.list(
      'notes',
    )).where((n) => n.endsWith('.nikki')).toList()..sort();
    final hashes = <String, String>{};
    final dir = _notesDir;
    if (!await dir.exists()) await dir.create(recursive: true);
    var restored = 0;
    var skipped = 0;
    var done = 0;
    for (final name in names) {
      final local = File('${dir.path}${Platform.pathSeparator}$name');
      if (await local.exists()) {
        onProgress?.call(++done, names.length);
        continue;
      }
      final bytes = await b.get('notes/$name');
      final id = name.substring(0, name.length - '.nikki'.length);
      try {
        await decodeNote(bytes, id, dek());
        await writeAtomic(local, bytes);
        hashes['notes/$name'] = _hash(bytes);
        restored++;
      } on DecryptionFailed {
        skipped++;
      }
      onProgress?.call(++done, names.length);
    }
    await _restoreOrganizer(b, dek, hashes);
    final remote = await vault.readRemoteVault();
    hashes['vault.json'] = _hash(utf8.encode(remote.toJsonString()));
    // Loaded late, so a backup run that saved meanwhile is not undone.
    final state = await BackupState.load(root);
    if (state.destination != b.destination) {
      state
        ..uploaded.clear()
        ..lastSuccess = null
        ..destination = b.destination;
    }
    state
      ..uploaded.addAll(hashes)
      // Local and remote now hold the same diary.
      ..lastSuccess = now().toUtc()
      ..lastError = null
      ..lastErrorKind = null;
    await state.save(root);
    return RestoreReport(restored: restored, skipped: skipped);
  }

  /// Writes the remote organizer byte-identical over any local one if it
  /// decrypts, and records its hash in [hashes]. Only a missing or
  /// undecryptable remote organizer is skipped.
  Future<void> _restoreOrganizer(
    BackupBackend b,
    Uint8List Function() dek,
    Map<String, String> hashes,
  ) async {
    final Uint8List bytes;
    try {
      bytes = await b.get(OrganizerStore.fileName);
    } on BackupException catch (e) {
      if (e.kind == BackupErrorKind.notFound) return;
      rethrow;
    }
    try {
      await decodeOrganizer(bytes, dek());
    } on DecryptionFailed {
      return;
    }
    await writeAtomic(_organizerFile, bytes);
    hashes[OrganizerStore.fileName] = _hash(bytes);
  }
}
