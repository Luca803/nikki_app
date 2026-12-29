import 'dart:async';

import 'package:flutter/foundation.dart';

import '../notes/note.dart';
import '../notes/note_repository.dart';
import '../organizer/organizer.dart';
import '../organizer/organizer_store.dart';
import 'auto_tagger.dart';
import 'embedder.dart';
import 'model_manager.dart';
import 'semantic_index.dart';
import 'semantic_merge.dart';
import 'semantic_store.dart';

enum AiPhase { off, needsDownload, downloading, indexing, paused, ready, error }

/// Values of [AiStatus.errorKind] besides those of [ModelError].
abstract final class AiError {
  /// The model failed to load or to run.
  static const model = 'model';
}

class AiStatus {
  const AiStatus(
    this.phase, {
    this.indexed = 0,
    this.total = 0,
    this.downloadProgress,
    this.errorKind,
  });

  final AiPhase phase;

  /// Live notes whose current text is in the index, of [total].
  final int indexed;
  final int total;

  /// From 0 to 1, while downloading.
  final double? downloadProgress;

  /// [AiError.model] or one of [ModelError], when [phase] is
  /// [AiPhase.error].
  final String? errorKind;
}

/// The stored settings of the feature.
class AiPrefs {
  const AiPrefs({
    this.enabled = false,
    this.wifiOnly = true,
    this.failures = 0,
  });

  final bool enabled;
  final bool wifiOnly;

  /// Model failures in a row; the retry policy reads it (see [AiService]).
  ///
  /// It is persisted, not kept in memory only, so that the policy also holds
  /// across process deaths (Ruling 10): while a session runs, the stored value
  /// is one more than the real count (an attempt marker). A model that kills
  /// the process (a native crash, an out-of-memory kill) leaves the marker
  /// behind, so the next start counts it as a failure, and after two in a row
  /// the model is not loaded again until Retry: no crash loop at start-up.
  /// The marker is taken back on a clean lock, and the count is reset when a
  /// batch of notes or a whole pass was indexed.
  final int failures;

  AiPrefs copyWith({bool? enabled, bool? wifiOnly, int? failures}) => AiPrefs(
    enabled: enabled ?? this.enabled,
    wifiOnly: wifiOnly ?? this.wifiOnly,
    failures: failures ?? this.failures,
  );
}

abstract interface class AiPrefsStore {
  /// Never throws; defaults when nothing usable is stored.
  Future<AiPrefs> load();

  Future<void> save(AiPrefs prefs);
}

/// Smart search and theme tags: runs the model while the app is unlocked,
/// keeps the semantic index in step with the notes and writes the model's
/// tags (`auto`) to the organizer.
///
/// Nothing here can break the rest of the app: no public method throws, and
/// a model failure only moves [current] to [AiPhase.error]. After a failure
/// the next unlock tries once more; after two in a row it waits for [retry].
///
/// [onLocked] must be called in the same synchronous turn as the vault lock:
/// it stops the model and drops the index and every note text it holds.
///
/// While the organizer did not load cleanly ([OrganizerStore.loadedCleanly]:
/// a damaged file set aside, or an unexpected error), the user's favorites
/// and albums may exist only in the backup, so nothing here writes the
/// organizer or queues a backup: search by meaning still works, but no tag is
/// written and the index is not saved, so that the next clean session embeds
/// those notes again and writes their tags. That holds even after the user's
/// own change in that session (which saves as in 1.3); the next unlock loads
/// the user's file cleanly.
class AiService {
  AiService({
    required this.notes,
    required this.organizer,
    required this.semanticStore,
    required this.modelManager,
    required this.embedder,
    required this.prefs,
    required this.notifyBackup,
    this.saveDebounce = const Duration(seconds: 2),
    this.flushEvery = 20,
  }) {
    modelManager.status.listen((_) {
      if (_session == null) _emit(_idleStatus());
    });
  }

  final NoteRepository notes;
  final OrganizerStore organizer;
  final SemanticStore semanticStore;
  final ModelManager modelManager;
  final Embedder embedder;
  final AiPrefsStore prefs;

  /// Queues a backup; called once per organizer write.
  final void Function() notifyBackup;

  final Duration saveDebounce;

  /// Notes indexed between two saves of the index.
  final int flushEvery;

  final _status = StreamController<AiStatus>.broadcast();
  AiStatus _current = const AiStatus(AiPhase.off);

  AiPrefs _prefs = const AiPrefs();
  Future<void>? _prefsLoaded;

  /// The prefs last written or loaded.
  AiPrefs? _stored;
  Future<void> _prefsWrite = Future.value();

  bool _unlocked = false;
  bool _paused = false;

  /// A download is running ([_prepareModel]).
  bool _downloading = false;

  /// A lock cancelled a download; the next unlock resumes it.
  bool _resumeDownload = false;

  /// Bumped by [onLocked], [disable] and failures: work started before is
  /// dropped.
  int _gen = 0;
  _Session? _session;

  /// The last [Embedder.stop], and the last [Embedder.start] with the stop
  /// that may follow it; a start waits for both, so that two models are never
  /// loaded.
  Future<void> _lastStop = Future.value();
  Future<void> _lastStart = Future.value();

  /// Embedder calls, one at a time.
  Future<void> _queue = Future.value();

  final Map<String, Timer> _saveTimers = {};
  int _inFlight = 0;

  Stream<AiStatus> get status => _status.stream;

  AiStatus get current => _current;

  bool get enabled => _prefs.enabled;

  bool get wifiOnly => _prefs.wifiOnly;

  /// Whether anything computed from the notes is in memory (for tests).
  @visibleForTesting
  bool get holdsNoteData =>
      _session != null ||
      _saveTimers.isNotEmpty ||
      semanticStore.current != null;

  /// Completes once no indexing, save or debounce is pending (for tests).
  @visibleForTesting
  Future<void> idle() async {
    while (_saveTimers.isNotEmpty ||
        _inFlight > 0 ||
        (_session?.passRunning ?? false)) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  /// Turns the feature on, downloads the model if needed (only on Wi-Fi with
  /// [wifiOnly]) and, while unlocked, starts indexing.
  Future<void> enable({required bool wifiOnly}) async {
    try {
      await _loadPrefs();
      _prefs = _prefs.copyWith(enabled: true, wifiOnly: wifiOnly, failures: 0);
      _writePrefs();
      await _prepareModel();
    } catch (_) {
      // Reported through the model's status.
    }
  }

  /// Turns the feature off. With [deleteModel], also deletes the model files
  /// and the index. Tags are left as they are.
  Future<void> disable({required bool deleteModel}) async {
    try {
      await _loadPrefs();
      _endSession();
      semanticStore.clear();
      _resumeDownload = false;
      _prefs = _prefs.copyWith(enabled: false, failures: 0);
      _writePrefs();
      modelManager.cancel();
      _paused = false;
      _emit(const AiStatus(AiPhase.off));
      if (deleteModel) {
        await modelManager.delete();
        await semanticStore.deleteFile();
      }
    } catch (_) {}
  }

  /// After a failure: tries again now, downloading the model again if it is
  /// missing.
  Future<void> retry() async {
    try {
      await _loadPrefs();
      if (!_prefs.enabled) return;
      _prefs = _prefs.copyWith(failures: 0);
      _writePrefs();
      await _prepareModel();
    } catch (_) {}
  }

  void pauseIndexing() {
    _paused = true;
    final session = _session;
    if (session != null) _emitCounts(session);
  }

  void resumeIndexing() {
    _paused = false;
    final session = _session;
    if (session == null) {
      _emit(_idleStatus());
    } else if (session.labels != null) {
      _kickPass(session);
    }
  }

  /// Call once the notes and the organizer are loaded. Does not delay the
  /// unlock: the model is loaded and the notes are indexed in the
  /// background. Called again while running (after a restore reloaded the
  /// notes), it indexes what changed.
  Future<void> onUnlocked() async {
    _unlocked = true;
    final gen = _gen;
    bool stale() => gen != _gen || !_unlocked;
    try {
      await _loadPrefs();
      if (stale()) return;
      if (!_prefs.enabled) {
        _emit(const AiStatus(AiPhase.off));
        return;
      }
      final running = _session;
      if (running != null) {
        if (running.labels != null) _kickPass(running);
        return;
      }
      await modelManager.refresh();
      if (stale()) return;
      if (_resumeDownload && modelManager.current.state != ModelState.ready) {
        _resumeDownload = false;
        await _prepareModel();
        return;
      }
      _resumeDownload = false;
      if (modelManager.current.state != ModelState.ready ||
          _prefs.failures >= 2) {
        _emit(_idleStatus());
        return;
      }
      await _startSession(gen);
    } catch (_) {
      // Never fails the unlock.
    }
  }

  /// Stops the model and drops the index and any note text. Synchronous: the
  /// caller locks the vault in the same turn.
  void onLocked() {
    _unlocked = false;
    if (_downloading) {
      // Nothing runs while locked; the partial file is kept.
      _resumeDownload = true;
      modelManager.cancel();
    }
    final hadSession = _session != null;
    _endSession();
    semanticStore.clear();
    // Nothing failed: the session's marker is taken back.
    if (hadSession) _writePrefs();
    _emit(_idleStatus());
  }

  /// After [n] was saved: re-embeds it [saveDebounce] after the last save,
  /// then updates its auto tags.
  void onNoteSaved(Note n) {
    final session = _session;
    if (session == null) return;
    _saveTimers.remove(n.id)?.cancel();
    _saveTimers[n.id] = Timer(saveDebounce, () {
      _saveTimers.remove(n.id);
      unawaited(_reembed(session, n.id));
    });
  }

  /// After the note [id] was deleted: drops it from the index. Its tags go
  /// with the organizer's pruning.
  void onNoteDeleted(String id) {
    _saveTimers.remove(id)?.cancel();
    final session = _session;
    if (session == null) return;
    unawaited(semanticStore.remove(id));
    if (organizer.loadedCleanly) {
      unawaited(semanticStore.flush().catchError((Object _) {}));
    }
    if (!session.passRunning) {
      _recount(session);
      _emitCounts(session);
    }
  }

  /// Notes close in meaning to [query], best first, at most 20; see
  /// [semanticResults]. Empty while the model is not running.
  Future<List<String>> searchByMeaning(
    String query, {
    required Set<String> exclude,
    required bool Function(String) passesFilters,
  }) async {
    final session = _session;
    if (session == null || session.labels == null) return const [];
    final gen = session.gen;
    try {
      final vector = await _embed(gen, () => embedder.embedQuery(query));
      final index = semanticStore.current;
      if (gen != _gen || index == null) return const [];
      return semanticResults(
        index: {
          for (final MapEntry(key: id, value: note) in index.notes.entries)
            id: note.chunks,
        },
        query: vector,
        exclude: exclude,
        passesFilters: (id) => notes.byId(id) != null && passesFilters(id),
      );
    } catch (_) {
      _fail(gen);
      return const [];
    }
  }

  Future<void> _loadPrefs() {
    return _prefsLoaded ??= () async {
      try {
        _prefs = await prefs.load();
        _stored = _prefs;
      } catch (_) {}
    }();
  }

  /// Stores [_prefs], with the failure marker while a session runs.
  void _writePrefs() {
    final failures = _prefs.failures + (_session?.armed ?? false ? 1 : 0);
    final value = _prefs.copyWith(failures: failures);
    final last = _stored;
    if (last != null &&
        last.enabled == value.enabled &&
        last.wifiOnly == value.wifiOnly &&
        last.failures == value.failures) {
      return;
    }
    _stored = value;
    _prefsWrite = _prefsWrite
        .then((_) => prefs.save(value))
        .catchError((Object _) {});
  }

  /// Refreshes the model, downloads it if missing and starts a session if
  /// unlocked.
  Future<void> _prepareModel() async {
    final gen = _gen;
    if (_session != null) return;
    _emit(_idleStatus());
    // Set before the refresh: a lock from here on asks the next unlock to
    // resume, and no download starts while locked.
    _downloading = true;
    try {
      await modelManager.refresh();
      if (modelManager.current.state != ModelState.ready) {
        if (!_unlocked || gen != _gen) return;
        await modelManager.download(wifiOnly: _prefs.wifiOnly);
      }
    } finally {
      _downloading = false;
    }
    if (!_prefs.enabled) return;
    if (modelManager.current.state == ModelState.ready &&
        _unlocked &&
        gen == _gen) {
      await _startSession(gen);
    } else {
      _emit(_idleStatus());
    }
  }

  Future<void> _startSession(int gen) async {
    if (_session != null || gen != _gen) return;
    final session = _Session(gen)..armed = true;
    _session = session;
    _writePrefs();
    _emit(AiStatus(_paused ? AiPhase.paused : AiPhase.indexing));
    bool stale() => gen != _gen;
    try {
      // The attempt marker must be stored before the model can crash the
      // process.
      await _prefsWrite;
      if (stale()) return;
      await _embedderSettled();
      if (stale()) return;
      final started = Completer<void>();
      _lastStart = started.future;
      try {
        await embedder.start();
      } finally {
        // A lock came during the load: its stop may have run before the
        // model was up.
        if (stale()) _stopEmbedder();
        started.complete();
      }
      if (stale()) return;
      final spec = modelManager.spec;
      await semanticStore.load(modelId: spec.id, dims: spec.dims);
      if (stale()) return;
      if (semanticStore.current == null) {
        // No DEK: locked meanwhile.
        _endSession();
        return;
      }
      final labels = await _embed(gen, embedder.labelVectors);
      if (stale()) return;
      session.labels = labels;
    } catch (_) {
      _fail(gen);
      return;
    }
    _kickPass(session);
  }

  /// Waits until no start or stop of the embedder is in flight.
  Future<void> _embedderSettled() async {
    while (true) {
      final start = _lastStart;
      final stop = _lastStop;
      await start;
      await stop;
      if (identical(start, _lastStart) && identical(stop, _lastStop)) return;
    }
  }

  void _kickPass(_Session session) {
    if (session.passRunning) {
      session.rerun = true;
      return;
    }
    unawaited(_pass(session));
  }

  Future<void> _pass(_Session session) async {
    session.passRunning = true;
    try {
      do {
        session.rerun = false;
        await _indexAll(session);
      } while (session.rerun && session.gen == _gen && !_paused);
    } catch (_) {
      _fail(session.gen);
    } finally {
      session.passRunning = false;
    }
  }

  /// Embeds every live note whose text is not in the index, newest first,
  /// saving every [flushEvery] notes.
  Future<void> _indexAll(_Session session) async {
    final gen = session.gen;
    final index = semanticStore.current;
    if (gen != _gen || index == null) return;
    final live = notes.notes;
    final keep = {...live.map((n) => n.id), ...notes.unreadableIds};
    for (final id in index.notes.keys.toList()) {
      if (!keep.contains(id)) await semanticStore.remove(id);
    }
    final pending = [
      for (final n in live)
        if (index.notes[n.id]?.contentHash != contentHashOf(n)) n,
    ]..sort(_newestFirst);
    session
      ..total = live.length
      ..indexed = live.length - pending.length;
    _emitCounts(session);
    final batch = <String, _Tagged>{};
    try {
      for (final n in pending) {
        if (gen != _gen || _paused) break;
        final tags = await _embedNote(session, n.id);
        if (gen != _gen) return;
        if (tags != null) {
          batch[n.id] = tags;
          session.indexed++;
        }
        _emitCounts(session, inPass: true);
        if (batch.length >= flushEvery) {
          await _save(session, batch);
          if (gen != _gen) return;
          // The model works: a failure later starts the count again.
          _resetFailures();
        }
      }
    } finally {
      if (gen == _gen) await _save(session, batch);
    }
    if (gen != _gen) return;
    _recount(session);
    if (_paused) {
      _emitCounts(session);
      return;
    }
    // Everything is indexed: the session no longer counts as an attempt.
    session.armed = false;
    _resetFailures();
    _emitCounts(session);
  }

  void _resetFailures() {
    _prefs = _prefs.copyWith(failures: 0);
    _writePrefs();
  }

  /// Live notes, and how many of them are in the index.
  void _recount(_Session session) {
    final index = semanticStore.current;
    final live = notes.notes;
    session
      ..total = live.length
      ..indexed = index == null
          ? 0
          : live.where((n) => index.notes.containsKey(n.id)).length;
  }

  /// Embeds the current text of note [id] and puts it in the index; returns
  /// its auto tags with the hash they were computed from. Null if the note is
  /// gone or changed meanwhile.
  Future<_Tagged?> _embedNote(_Session session, String id) async {
    final note = notes.byId(id);
    if (note == null) return null;
    final hash = contentHashOf(note);
    final text = _textOf(note);
    final chunks = await _embed(
      session.gen,
      () => embedder.embedDocument(text),
    );
    final now = notes.byId(id);
    if (session.gen != _gen || now == null || contentHashOf(now) != hash) {
      return null;
    }
    await semanticStore.put(id, IndexedNote(contentHash: hash, chunks: chunks));
    return (
      hash: hash,
      tags: {
        for (final t in autoTags(
          noteChunks: chunks,
          labelVectors: session.labels!,
          wordCount: _wordCount(text),
        ))
          t.id,
      },
    );
  }

  Future<void> _reembed(_Session session, String id) async {
    if (session.gen != _gen) return;
    if (session.labels == null) {
      // Still starting: the first pass picks the note up.
      return;
    }
    _inFlight++;
    try {
      final tags = await _embedNote(session, id);
      if (tags != null) await _save(session, {id: tags});
      if (session.gen == _gen && !session.passRunning) {
        _recount(session);
        _emitCounts(session);
      }
    } catch (_) {
      _fail(session.gen);
    } finally {
      _inFlight--;
    }
  }

  /// Writes the auto tags in [batch], then the index, and empties [batch].
  /// One organizer write and one backup notice per call.
  ///
  /// An entry whose hash is no longer the index's for that note is skipped:
  /// the note was re-embedded meanwhile (an edit during the initial pass),
  /// and its newer tags are already written or on their way.
  ///
  /// Writes nothing while the organizer did not load cleanly (see
  /// [AiService]): the index stays in memory only.
  Future<void> _save(_Session session, Map<String, _Tagged> batch) async {
    if (batch.isEmpty) return;
    final changes = Map.of(batch);
    batch.clear();
    if (!organizer.loadedCleanly) return;
    bool current(String id) =>
        semanticStore.current?.notes[id]?.contentHash == changes[id]!.hash;
    final tagsNow = organizer.current;
    final differ = {
      for (final MapEntry(key: id, value: entry) in changes.entries)
        if (current(id) &&
            !setEquals(tagsNow.noteTags[id]?.auto ?? const {}, entry.tags))
          id,
    };
    if (differ.isNotEmpty) {
      try {
        await organizer.update((o) {
          var next = o;
          for (final id in differ) {
            // Checked again: updates run after the ones queued before.
            if (current(id)) next = next.setAutoTags(id, changes[id]!.tags);
          }
          return next;
        });
        notifyBackup();
      } catch (_) {
        if (session.gen != _gen) return;
        // Not saved: indexed again next time, so the tags are recomputed.
        for (final id in differ) {
          if (current(id)) await semanticStore.remove(id);
        }
      }
    }
    if (session.gen != _gen) return;
    try {
      await semanticStore.flush();
    } catch (_) {
      // Kept in memory for the next flush; the index can be rebuilt.
    }
  }

  /// Runs [call] after the embedder calls queued before it; fails if the
  /// session [gen] ended meanwhile.
  Future<T> _embed<T>(int gen, Future<T> Function() call) {
    final result = _queue.then((_) {
      if (gen != _gen) throw const _Stale();
      return call();
    });
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result.then((value) {
      if (gen != _gen) throw const _Stale();
      return value;
    });
  }

  /// A model failure in session [gen]: stop and report, unless the session
  /// already ended (a stop makes waiting calls fail too).
  void _fail(int gen) {
    if (gen != _gen || _session == null) return;
    _endSession();
    semanticStore.clear();
    _prefs = _prefs.copyWith(failures: _prefs.failures + 1);
    _writePrefs();
    _emit(const AiStatus(AiPhase.error, errorKind: AiError.model));
  }

  /// Cancels the session's work and stops the model; the index stays.
  void _endSession() {
    _gen++;
    final hadSession = _session != null;
    _session = null;
    for (final t in _saveTimers.values) {
      t.cancel();
    }
    _saveTimers.clear();
    // Without a session the model is not running.
    if (hadSession) _stopEmbedder();
  }

  void _stopEmbedder() {
    Future<void> stop;
    try {
      stop = embedder.stop();
    } catch (_) {
      stop = Future.value();
    }
    _lastStop = stop.catchError((Object _) {});
  }

  AiStatus _idleStatus() {
    if (!_prefs.enabled) return const AiStatus(AiPhase.off);
    final model = modelManager.current;
    switch (model.state) {
      case ModelState.downloading:
      case ModelState.verifying:
        return AiStatus(AiPhase.downloading, downloadProgress: model.progress);
      case ModelState.error:
        return AiStatus(AiPhase.error, errorKind: model.errorKind);
      case ModelState.absent:
        return const AiStatus(AiPhase.needsDownload);
      case ModelState.ready:
        if (_prefs.failures > 0) {
          return const AiStatus(AiPhase.error, errorKind: AiError.model);
        }
        return AiStatus(_paused ? AiPhase.paused : AiPhase.ready);
    }
  }

  /// [inPass]: while a pass runs, which is not [AiPhase.ready] yet even
  /// when the counts are equal.
  void _emitCounts(_Session session, {bool inPass = false}) {
    if (session.gen != _gen) return;
    final AiPhase phase;
    if (session.labels == null || inPass || session.indexed < session.total) {
      phase = _paused ? AiPhase.paused : AiPhase.indexing;
    } else {
      phase = AiPhase.ready;
    }
    _emit(AiStatus(phase, indexed: session.indexed, total: session.total));
  }

  void _emit(AiStatus status) {
    _current = status;
    _status.add(status);
  }
}

class _Session {
  _Session(this.gen);

  final int gen;

  /// The theme label vectors; null while the model is starting.
  Map<ThemeTag, Float32List>? labels;

  /// Whether the stored failure count includes this session.
  bool armed = false;

  bool passRunning = false;
  bool rerun = false;
  int indexed = 0;
  int total = 0;
}

/// Auto tags of a note and the content hash they were computed from.
typedef _Tagged = ({String hash, Set<String> tags});

class _Stale implements Exception {
  const _Stale();
}

int _newestFirst(Note a, Note b) {
  final byDay = b.entryDate.compareTo(a.entryDate);
  if (byDay != 0) return byDay;
  final byUpdate = b.updatedAt.compareTo(a.updatedAt);
  return byUpdate != 0 ? byUpdate : a.id.compareTo(b.id);
}

String _textOf(Note n) => [
  if (n.title.trim().isNotEmpty) n.title,
  if (n.body.trim().isNotEmpty) n.body,
].join('\n\n');

int _wordCount(String text) =>
    text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
