import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/crypto/aead.dart';
import 'package:nikki/ai/ai_service.dart';
import 'package:nikki/ai/embedder.dart';
import 'package:nikki/ai/model_manager.dart';
import 'package:nikki/ai/model_spec.dart';
import 'package:nikki/ai/semantic_index.dart';
import 'package:nikki/ai/semantic_store.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/notes/note_repository.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/organizer/organizer_codec.dart';
import 'package:nikki/organizer/organizer_store.dart';

const _dims = 256;

/// Invented model files; only their hashes matter.
final _modelFiles = <String, Uint8List>{
  'model.onnx': Uint8List.fromList(List.generate(64, (i) => i)),
  'model.onnx_data': Uint8List.fromList(List.generate(128, (i) => 255 - i)),
  'tokenizer.json': Uint8List.fromList(List.generate(32, (i) => i * 3 & 0xff)),
};

ModelSpec _spec(String id, {String base = 'https://127.0.0.1'}) => ModelSpec(
  id: id,
  dims: _dims,
  files: [
    for (final MapEntry(key: name, value: bytes) in _modelFiles.entries)
      ModelFile(
        name: name,
        url: '$base/$name',
        size: bytes.length,
        sha256: sha256.convert(bytes).toString(),
      ),
  ],
);

/// Words that make [_ThemeEmbedder] put a document on a theme's axis.
const _v1Words = {
  'ufficio': ThemeTag.lavoro,
  'medico': ThemeTag.salute,
  'mamma': ThemeTag.famiglia,
  'dormire': ThemeTag.sonno,
  'amici': ThemeTag.amicizia,
  'partner': ThemeTag.amore,
  'scadenze': ThemeTag.stress,
};

Float32List _axis(int i) => Float32List(_dims)..[i] = 1;

/// Label of theme i is axis i; a document or query is the axis of the
/// first theme word it contains, else an axis no label uses. Records what
/// it is asked and can hold a document or query until released (or until
/// stopped, when it fails as a stopped model does). Failures are tested with
/// [FakeEmbedder].
class _ThemeEmbedder implements Embedder {
  _ThemeEmbedder({
    this.words = _v1Words,
    this.startDelay = Duration.zero,
    this.stopDelay = Duration.zero,
  });

  final Map<String, ThemeTag> words;
  final Duration startDelay;
  final Duration stopDelay;

  bool running = false;
  int startCount = 0;
  int stopCount = 0;

  /// Starts that began while a stop was still in flight.
  int startsDuringStop = 0;
  int _stopsInFlight = 0;

  /// Texts embedded, in order (invented test data).
  final docs = <String>[];

  /// Documents containing a key wait for its completer.
  final holds = <String, Completer<void>>{};

  /// Completes when a held document has been reached.
  final reached = <String, Completer<void>>{};

  Completer<void> _stopped = Completer<void>();

  /// A held document still returns its vectors after [stop].
  bool finishAfterStop = false;

  Completer<void> hold(String key) {
    reached[key] = Completer<void>();
    return holds[key] = Completer<void>();
  }

  @override
  Future<void> start() async {
    startCount++;
    if (_stopsInFlight > 0) startsDuringStop++;
    if (startDelay > Duration.zero) await Future<void>.delayed(startDelay);
    if (running) return;
    _stopped = Completer<void>();
    running = true;
  }

  @override
  Future<void> stop() async {
    stopCount++;
    running = false;
    if (!_stopped.isCompleted) _stopped.complete();
    _stopsInFlight++;
    try {
      if (stopDelay > Duration.zero) await Future<void>.delayed(stopDelay);
    } finally {
      _stopsInFlight--;
    }
  }

  void _check() {
    if (!running) throw const EmbedderException('not running');
  }

  Float32List _vector(String text) {
    for (final w in text.toLowerCase().split(RegExp(r'\W+'))) {
      final t = words[w];
      if (t != null) return _axis(t.index);
    }
    return _axis(200);
  }

  @override
  Future<List<Float32List>> embedDocument(String text) async {
    _check();
    docs.add(text);
    for (final MapEntry(key: key, value: gate) in holds.entries) {
      if (!text.contains(key)) continue;
      final r = reached[key]!;
      if (!r.isCompleted) r.complete();
      if (finishAfterStop) {
        // Like a native run that ends after the stop.
        await gate.future;
        continue;
      }
      await Future.any([gate.future, _stopped.future]);
      _check();
    }
    if (text.trim().isEmpty) return [];
    return [_vector(text)];
  }

  @override
  Future<Float32List> embedQuery(String query) async {
    _check();
    for (final MapEntry(key: key, value: gate) in holds.entries) {
      if (!query.contains(key)) continue;
      final r = reached[key]!;
      if (!r.isCompleted) r.complete();
      await Future.any([gate.future, _stopped.future]);
      _check();
    }
    return _vector(query);
  }

  @override
  Future<Map<ThemeTag, Float32List>> labelVectors() async {
    _check();
    return {for (final t in ThemeTag.values) t: _axis(t.index)};
  }
}

class _MemoryPrefs implements AiPrefsStore {
  AiPrefs value = const AiPrefs(enabled: true, wifiOnly: true);
  int writes = 0;

  /// While set and not completed, saves wait for it.
  Completer<void>? gate;

  @override
  Future<AiPrefs> load() async => value;

  @override
  Future<void> save(AiPrefs prefs) async {
    writes++;
    final g = gate;
    if (g != null) await g.future;
    value = prefs;
  }
}

/// Serves [_modelFiles]; the first request sends half of model.onnx and
/// then nothing, until the client goes away.
class _StallingServer {
  _StallingServer._(this._server) {
    _server.listen((r) => _handle(r).catchError((Object _) {}));
  }

  static Future<_StallingServer> start() async =>
      _StallingServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  final requests = <String>[];
  final ranges = <String>[];
  final stalled = Completer<void>();
  final _release = Completer<void>();

  String get base => 'http://127.0.0.1:${_server.port}';

  Future<void> close() async {
    if (!_release.isCompleted) _release.complete();
    await _server.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final name = request.uri.pathSegments.last;
    requests.add(name);
    final range = request.headers.value(HttpHeaders.rangeHeader);
    if (range != null) ranges.add(range);
    final body = _modelFiles[name]!;
    final response = request.response;
    if (!stalled.isCompleted) {
      response.bufferOutput = false;
      response.contentLength = body.length;
      response.add(body.sublist(0, body.length ~/ 2));
      await response.flush();
      stalled.complete();
      await _release.future;
      return;
    }
    var start = 0;
    if (range != null) {
      start = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
      response.statusCode = HttpStatus.partialContent;
      response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-${body.length - 1}/${body.length}',
      );
    }
    response.add(body.sublist(start));
    await response.close();
  }
}

/// Polls [condition] until it holds (real async, file IO included).
Future<void> _until(bool Function() condition, {String? reason}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('timed out waiting for ${reason ?? 'condition'}');
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

/// A diary on a temp dir with a ready model, unlocked or locked as a vault
/// does it: locking zero-fills the DEK, then clears the stores.
class _Env {
  _Env._(this.root, this.prefs);

  static Future<_Env> create({_MemoryPrefs? prefs}) async {
    final root = await Directory.systemTemp.createTemp('nikki_ai_');
    final env = _Env._(root, prefs ?? _MemoryPrefs());
    env._dek = Uint8List.fromList(env._key);
    env.notes = NoteRepository(root: root, dek: () => env._dek);
    env.organizer = OrganizerStore(
      root: root,
      dek: () => env._dek,
      liveNoteIds: () => {
        ...env.notes.notes.map((n) => n.id),
        ...env.notes.unreadableIds,
      },
    );
    await env.notes.loadAll();
    await env.organizer.load();
    return env;
  }

  final Directory root;
  final _MemoryPrefs prefs;
  final _key = Uint8List.fromList(List.generate(32, (i) => 7 + i));
  late Uint8List _dek;
  late NoteRepository notes;
  late OrganizerStore organizer;
  late SemanticStore store;
  late ModelManager manager;
  late AiService ai;
  late Embedder embedder;
  int backups = 0;

  /// Builds the service (again, as at an app start) for [spec].
  Future<AiService> service(
    Embedder embedder, {
    String modelId = 'test-model-v1',
    bool installModel = true,
    int flushEvery = 20,
    Duration saveDebounce = const Duration(milliseconds: 20),
    String? serverBase,
  }) async {
    this.embedder = embedder;
    store = SemanticStore(root: root, dek: () => _dek);
    manager = ModelManager(
      root: root,
      spec: serverBase == null
          ? _spec(modelId)
          : _spec(modelId, base: serverBase),
      isOnWifi: () async => false,
      allowLoopbackHttp: serverBase != null,
    );
    if (installModel) await _install(manager);
    return ai = AiService(
      notes: notes,
      organizer: organizer,
      semanticStore: store,
      modelManager: manager,
      embedder: embedder,
      prefs: prefs,
      notifyBackup: () => backups++,
      flushEvery: flushEvery,
      saveDebounce: saveDebounce,
    );
  }

  /// Model files and a manifest that refresh() verifies and rewrites.
  Future<void> _install(ModelManager m) async {
    await m.modelDir.create(recursive: true);
    for (final MapEntry(key: name, value: bytes) in _modelFiles.entries) {
      await File('${m.modelDir.path}/$name').writeAsBytes(bytes);
    }
    await File('${m.modelDir.path}/manifest.json').writeAsString('{}');
  }

  void lock() {
    _dek.fillRange(0, _dek.length, 0);
    notes.clear();
    organizer.clear();
    ai.onLocked();
  }

  Future<void> unlock({bool wait = true}) async {
    _dek = Uint8List.fromList(_key);
    await notes.loadAll();
    await organizer.load();
    final done = ai.onUnlocked();
    if (wait) await done;
  }

  /// As [unlock] and [lock], for the service only (the notes stay loaded).
  void quickUnlock() {
    _dek = Uint8List.fromList(_key);
    unawaited(ai.onUnlocked());
  }

  void quickLock() {
    _dek.fillRange(0, _dek.length, 0);
    ai.onLocked();
  }

  Future<void> ready() =>
      _until(() => ai.current.phase == AiPhase.ready, reason: 'ready');

  Future<Note> addNote(String text, {required DateTime day}) async {
    final n = Note.create().copyWith(body: text, entryDate: day);
    await notes.save(n);
    return n;
  }

  Future<SemanticIndex> savedIndex(String modelId) async {
    final bytes = await File('${root.path}/semantic.nikki').readAsBytes();
    final index = await decodeSemanticIndex(bytes, Uint8List.fromList(_key));
    expect(index.modelId, modelId);
    return index;
  }

  Set<String> visible(String id) => organizer.current.visibleTags(id);

  Future<void> dispose() => root.delete(recursive: true);
}

DateTime _day(int d) => DateTime(2026, 1, 1).add(Duration(days: d));

void main() {
  late _Env env;

  setUp(() async => env = await _Env.create());
  tearDown(() => env.dispose());

  test('disabled: unlocking starts nothing', () async {
    env.prefs.value = const AiPrefs(enabled: false, wifiOnly: true);
    final e = _ThemeEmbedder();
    await env.service(e);
    await env.unlock();
    expect(env.ai.current.phase, AiPhase.off);
    expect(e.startCount, 0);
  });

  test('indexes newest first, flushes in batches and sets auto tags', () async {
    for (var i = 0; i < 25; i++) {
      await env.addNote(
        'nota $i di prova con ufficio e altre parole',
        day: _day(i),
      );
    }
    final latest = await env.addNote(
      'Stasera non riesco a dormire per niente',
      day: _day(40),
    );
    final short = await env.addNote('ufficio breve', day: _day(30));
    final e = _ThemeEmbedder();
    final hold = e.hold('nota 3 ');
    await env.service(e);
    env.lock();
    await env.unlock();
    await e.reached['nota 3 ']!.future;
    // 20 notes done: the first batch is on disk, tags included.
    expect((await env.savedIndex('test-model-v1')).notes.length, 20);
    expect(env.backups, 1);
    expect(env.ai.current.phase, AiPhase.indexing);
    expect(env.ai.current.total, 27);
    hold.complete();
    await env.ready();
    expect(env.ai.current.indexed, 27);
    expect(e.docs.first, contains('dormire'));
    expect(e.docs[1], contains('ufficio breve'));
    expect(e.docs[2], contains('nota 24 '));
    expect(env.visible(latest.id), {'sonno'});
    // Under 5 words: no auto tags.
    expect(env.visible(short.id), isEmpty);
    final any = env.notes.notes.firstWhere((n) => n.body.contains('nota 7 '));
    expect(env.visible(any.id), {'lavoro'});
    expect((await env.savedIndex('test-model-v1')).notes.length, 27);
    expect(env.backups, 2);
  });

  test('a second unlock embeds only what changed', () async {
    for (var i = 0; i < 5; i++) {
      await env.addNote('nota $i scritta in ufficio oggi', day: _day(i));
    }
    final e = _ThemeEmbedder();
    await env.service(e);
    await env.unlock();
    await env.ready();
    expect(e.docs, hasLength(5));
    env.lock();
    await env.unlock();
    await env.ready();
    expect(e.docs, hasLength(5));
    expect(env.ai.current.indexed, 5);
  });

  test(
    'lock mid-indexing stops the model, drops memory, resumes after',
    () async {
      for (var i = 0; i < 10; i++) {
        await env.addNote('nota $i scritta in ufficio oggi', day: _day(i));
      }
      final e = _ThemeEmbedder();
      final hold = e.hold('nota 4 ');
      await env.service(e, flushEvery: 3);
      await env.unlock();
      await e.reached['nota 4 ']!.future;
      final stops = e.stopCount;
      env.lock();
      expect(e.stopCount, stops + 1);
      expect(e.running, isFalse);
      expect(env.store.current, isNull);
      expect(env.ai.holdsNoteData, isFalse);
      hold.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      // Newest first: 9, 8, 7 were flushed; 6 and 5 were only in memory.
      final saved = await env.savedIndex('test-model-v1');
      expect(saved.notes.length, 3);
      expect(env.store.current, isNull);

      e.holds.clear();
      final before = e.docs.length;
      await env.unlock();
      await env.ready();
      // Only the 7 notes not yet on disk are embedded again.
      expect(e.docs.length - before, 7);
      expect((await env.savedIndex('test-model-v1')).notes.length, 10);
    },
  );

  test('lock during a query: no results, no failure, memory dropped', () async {
    await env.addNote('Giornata in ufficio piena di riunioni', day: _day(1));
    final e = _ThemeEmbedder();
    await env.service(e);
    await env.unlock();
    await env.ready();
    e.hold('domanda');
    final hits = env.ai.searchByMeaning(
      'domanda sul mio ufficio',
      exclude: {},
      passesFilters: (_) => true,
    );
    await e.reached['domanda']!.future;
    env.lock();
    expect(await hits, isEmpty);
    expect(e.running, isFalse);
    expect(env.ai.holdsNoteData, isFalse);
    expect(env.ai.current.phase, isNot(AiPhase.error));
    expect(env.prefs.value.failures, 0);
  });

  test('an unreadable index file is rebuilt', () async {
    for (var i = 0; i < 3; i++) {
      await env.addNote('nota $i scritta in ufficio oggi', day: _day(i));
    }
    await File('${env.root.path}/semantic.nikki').writeAsBytes([1, 2, 3, 4]);
    final e = _ThemeEmbedder();
    await env.service(e);
    await env.unlock();
    await env.ready();
    expect(e.docs, hasLength(3));
    expect((await env.savedIndex('test-model-v1')).notes, hasLength(3));
  });

  test('an edit during the initial pass keeps the newer tags', () async {
    final x = await env.addNote(
      'Giornata in ufficio piena di riunioni',
      day: _day(3),
    );
    await env.addNote(
      'Una nota qualsiasi scritta oggi pomeriggio',
      day: _day(2),
    );
    await env.addNote('Altra nota qualsiasi scritta ieri sera', day: _day(1));
    final e = _ThemeEmbedder();
    final hold = e.hold('qualsiasi scritta oggi');
    await env.service(e);
    await env.unlock();
    // X was embedded (lavoro), its tags still in the pass's unsaved batch.
    await e.reached['qualsiasi scritta oggi']!.future;
    final edited = x.copyWith(
      body: 'Oggi sono andato dal medico per un controllo',
    );
    await env.notes.save(edited);
    env.ai.onNoteSaved(edited);
    // The re-embed is queued behind the held document.
    await Future<void>.delayed(const Duration(milliseconds: 60));
    hold.complete();
    await env.ready();
    await env.ai.idle();
    expect(env.organizer.current.noteTags[x.id]!.auto, {'salute'});
    expect(
      (await env.savedIndex('test-model-v1')).notes[x.id]!.contentHash,
      contentHashOf(edited),
    );
  });

  test('a result that arrives after the lock is dropped', () async {
    final first = await env.addNote(
      'Prima nota scritta in ufficio oggi',
      day: _day(2),
    );
    await env.addNote('Seconda nota con il medico stamattina', day: _day(1));
    final e = _ThemeEmbedder()..finishAfterStop = true;
    final hold = e.hold('Seconda');
    await env.service(e, flushEvery: 1);
    await env.unlock();
    await e.reached['Seconda']!.future;
    final backups = env.backups;
    final saved = await File('${env.root.path}/semantic.nikki').readAsBytes();
    env.lock();
    hold.complete();
    await env.ai.idle();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(env.store.current, isNull);
    expect(env.ai.holdsNoteData, isFalse);
    expect(env.backups, backups);
    expect(await File('${env.root.path}/semantic.nikki').readAsBytes(), saved);
    expect(env.prefs.value.failures, 0);
    expect(env.ai.current.phase, isNot(AiPhase.error));
    // Only the first note was saved; the second is embedded again.
    e.holds.clear();
    final before = e.docs.length;
    await env.unlock();
    await env.ready();
    expect(e.docs.length - before, 1);
    expect(env.visible(first.id), {'lavoro'});
  });

  test('lock cancels a download; the next unlock resumes it', () async {
    final server = await _StallingServer.start();
    addTearDown(server.close);
    await env.addNote('Giornata in ufficio piena di riunioni', day: _day(1));
    env.prefs.value = const AiPrefs(enabled: false, wifiOnly: true);
    final e = _ThemeEmbedder();
    await env.service(e, installModel: false, serverBase: server.base);
    await env.unlock();
    final enabling = env.ai.enable(wifiOnly: false);
    await server.stalled.future;
    await _until(
      () => env.ai.current.phase == AiPhase.downloading,
      reason: 'downloading',
    );
    final part = File('${env.manager.modelDir.path}/model.onnx.part');
    await _until(
      () => part.existsSync() && part.lengthSync() > 0,
      reason: 'part',
    );
    env.lock();
    await enabling;
    expect(env.manager.current.state, isNot(ModelState.downloading));
    expect(env.manager.current.state, isNot(ModelState.ready));
    expect(part.existsSync(), isTrue);
    final requests = server.requests.length;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(server.requests.length, requests);
    expect(e.startCount, 0);

    await env.unlock();
    await env.ready();
    expect(env.manager.current.state, ModelState.ready);
    expect(server.requests.length, greaterThan(requests));
    expect(server.ranges, contains(startsWith('bytes=')));
    expect(env.visible(env.notes.notes.single.id), {'lavoro'});
  });

  test(
    'rapid lock/unlock never starts the model while one is stopping',
    () async {
      await env.addNote(
        'nota scritta in ufficio oggi pomeriggio',
        day: _day(1),
      );
      final e = _ThemeEmbedder(
        startDelay: const Duration(milliseconds: 15),
        stopDelay: const Duration(milliseconds: 25),
      );
      await env.service(e);
      await env.unlock();
      for (var i = 0; i < 5; i++) {
        env.quickLock();
        env.quickUnlock();
        await Future<void>.delayed(Duration(milliseconds: 4 * i));
      }
      env.quickLock();
      await env.unlock();
      await env.ready();
      expect(e.startsDuringStop, 0);
      expect(e.running, isTrue);
      env.lock();
      expect(e.running, isFalse);
    },
  );

  test('a removed auto tag stays removed after an edit', () async {
    final n = await env.addNote(
      'Giornata in ufficio piena di riunioni',
      day: _day(1),
    );
    final e = _ThemeEmbedder();
    await env.service(e);
    await env.unlock();
    await env.ready();
    expect(env.visible(n.id), {'lavoro'});
    await env.organizer.update(
      (o) => o.removeTag([n.id], 'lavoro').addTag([n.id], 'amore'),
    );

    final edited = n.copyWith(body: '${n.body} e ancora ufficio dopo cena');
    await env.notes.save(edited);
    env.ai.onNoteSaved(edited);
    await _until(() => e.docs.length == 2, reason: 're-embed');
    await env.ai.idle();
    final tags = env.organizer.current.noteTags[n.id]!;
    expect(tags.auto, {'lavoro'});
    expect(tags.removed, {'lavoro'});
    expect(env.visible(n.id), {'amore'});
    expect(
      (await env.savedIndex('test-model-v1')).notes[n.id]!.contentHash,
      contentHashOf(edited),
    );
  });

  test('saves are debounced per note', () async {
    final n = await env.addNote(
      'Giornata in ufficio piena di riunioni',
      day: _day(1),
    );
    final e = _ThemeEmbedder();
    await env.service(e, saveDebounce: const Duration(milliseconds: 60));
    await env.unlock();
    await env.ready();
    for (var i = 0; i < 4; i++) {
      final edited = n.copyWith(body: '${n.body} $i');
      await env.notes.save(edited);
      env.ai.onNoteSaved(edited);
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await _until(() => e.docs.length == 2);
    await env.ai.idle();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(e.docs, hasLength(2));
    expect(e.docs.last, endsWith(' 3'));
  });

  test(
    'model change rebuilds the index and auto tags, keeps user tags',
    () async {
      final n = await env.addNote(
        'Giornata in ufficio con la mamma oggi',
        day: _day(1),
      );
      await env.service(_ThemeEmbedder());
      await env.unlock();
      await env.ready();
      expect(env.organizer.current.noteTags[n.id]!.auto, {'lavoro'});
      await env.organizer.update(
        (o) => o.addTag([n.id], 'amore').removeTag([n.id], 'lavoro'),
      );
      env.lock();

      // A new app version with another model, which reads the note as stress.
      final e2 = _ThemeEmbedder(words: {'ufficio': ThemeTag.stress});
      await env.service(e2, modelId: 'test-model-v2');
      await env.unlock();
      await env.ready();
      expect(e2.docs, hasLength(1));
      final tags = env.organizer.current.noteTags[n.id]!;
      expect(tags.auto, {'stress'});
      expect(tags.added, {'amore'});
      expect(tags.removed, {'lavoro'});
      expect(env.visible(n.id), {'stress', 'amore'});
      expect((await env.savedIndex('test-model-v2')).notes.keys, [n.id]);
    },
  );

  test('a note deleted while embedded is not resurrected', () async {
    final keep = await env.addNote(
      'Una nota qualsiasi in ufficio oggi',
      day: _day(1),
    );
    final gone = await env.addNote(
      'Nota da cancellare scritta in ufficio',
      day: _day(2),
    );
    final e = _ThemeEmbedder();
    final hold = e.hold('cancellare');
    await env.service(e);
    await env.unlock();
    await e.reached['cancellare']!.future;
    await env.notes.delete(gone.id);
    env.ai.onNoteDeleted(gone.id);
    hold.complete();
    await env.ready();
    await env.ai.idle();
    final saved = await env.savedIndex('test-model-v1');
    expect(saved.notes.keys, [keep.id]);
    expect(env.organizer.current.noteTags.keys, [keep.id]);
    expect(env.ai.current.total, 1);
  });

  test(
    'a note deleted during its on-save embedding is not resurrected',
    () async {
      final n = await env.addNote(
        'Una nota qualsiasi in ufficio oggi',
        day: _day(1),
      );
      final e = _ThemeEmbedder();
      await env.service(e);
      await env.unlock();
      await env.ready();
      final hold = e.hold('cambiata');
      final edited = n.copyWith(body: 'Nota cambiata, ora parla del medico');
      await env.notes.save(edited);
      env.ai.onNoteSaved(edited);
      await e.reached['cambiata']!.future;
      await env.notes.delete(n.id);
      env.ai.onNoteDeleted(n.id);
      final backups = env.backups;
      hold.complete();
      await env.ai.idle();
      expect(env.store.current!.notes, isEmpty);
      expect((await env.savedIndex('test-model-v1')).notes, isEmpty);
      // The new text's tag was never written; the old ones go with the next
      // organizer write, which prunes deleted notes.
      expect(env.organizer.current.noteTags[n.id]!.auto, {'lavoro'});
      expect(env.backups, backups);
      await env.organizer.update((o) => o);
      expect(env.organizer.current.noteTags, isEmpty);
    },
  );

  group('failures', () {
    test('model error mid-indexing: error phase, notes and tags untouched, '
        'retry policy', () async {
      for (var i = 0; i < 4; i++) {
        await env.addNote('nota $i scritta in ufficio oggi', day: _day(i));
      }
      await env.addNote('questa nota guasto rompe il modello', day: _day(10));
      final e = FakeEmbedder(failWhen: (input) => input.contains('guasto'));
      await env.service(e);
      await env.unlock();
      await _until(() => env.ai.current.phase == AiPhase.error);
      expect(env.ai.current.errorKind, AiError.model);
      expect(e.isRunning, isFalse);
      expect(e.stopCount, greaterThan(0));
      // The rest of the app is as before: notes, organizer, search.
      expect(env.notes.notes, hasLength(5));
      await env.organizer.update(
        (o) => o.setFavorite([env.notes.notes.first.id], true),
      );
      expect(
        await env.ai.searchByMeaning(
          'ufficio',
          exclude: {},
          passesFilters: (_) => true,
        ),
        isEmpty,
      );
      expect(e.startCount, 1);

      // The next unlock retries once.
      env.lock();
      await env.unlock();
      await _until(() => env.ai.current.phase == AiPhase.error);
      expect(e.startCount, 2);

      // A second failure in a row: no more tries until Retry.
      env.lock();
      await env.unlock();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(e.startCount, 2);
      expect(env.ai.current.phase, AiPhase.error);

      // Also after an app restart.
      await env.service(e);
      await env.unlock();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(e.startCount, 2);
      expect(env.ai.current.phase, AiPhase.error);

      await env.ai.retry();
      await _until(() => e.startCount == 3);
    });

    test('a model that fails to load: error, unlock unaffected', () async {
      await env.addNote(
        'nota scritta in ufficio oggi pomeriggio',
        day: _day(1),
      );
      final e = FakeEmbedder(failStart: true);
      await env.service(e);
      await env.unlock();
      expect(env.ai.current.phase, AiPhase.error);
      expect(env.notes.notes, hasLength(1));
      expect(env.store.current, isNull);
    });

    test('a crash mid-session counts as a failure at the next start', () async {
      await env.addNote(
        'nota scritta in ufficio oggi pomeriggio',
        day: _day(1),
      );
      final e = _ThemeEmbedder();
      e.hold('ufficio');
      await env.service(e);
      await env.unlock();
      await e.reached['ufficio']!.future;
      // The process dies here: nothing runs on the lock path (the old
      // service is left hanging).
      expect(env.prefs.value.failures, 1);

      // Next start: one more try, then it gives up if that one dies too.
      final e2 = _ThemeEmbedder();
      e2.hold('ufficio');
      await env.service(e2);
      await env.unlock();
      await e2.reached['ufficio']!.future;
      expect(e2.startCount, 1);
      expect(env.prefs.value.failures, 2);

      final e3 = _ThemeEmbedder();
      await env.service(e3);
      await env.unlock();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(e3.startCount, 0);
      expect(env.ai.current.phase, AiPhase.error);
    });

    test('a clean lock mid-indexing is not a failure', () async {
      await env.addNote(
        'nota scritta in ufficio oggi pomeriggio',
        day: _day(1),
      );
      final e = _ThemeEmbedder();
      final hold = e.hold('ufficio');
      await env.service(e);
      for (var i = 0; i < 3; i++) {
        await env.unlock();
        await e.reached['ufficio']!.future;
        e.reached['ufficio'] = Completer<void>();
        env.lock();
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(env.prefs.value.failures, 0);
      hold.complete();
      e.holds.clear();
      await env.unlock();
      await env.ready();
      expect(env.prefs.value.failures, 0);
    });

    test('a corrupt model file: error, model never loaded', () async {
      await env.addNote(
        'nota scritta in ufficio oggi pomeriggio',
        day: _day(1),
      );
      final e = _ThemeEmbedder();
      await env.service(e);
      final data = File('${env.manager.modelDir.path}/model.onnx_data');
      await data.writeAsBytes(Uint8List(10)); // truncated
      await env.unlock();
      expect(e.startCount, 0);
      expect(env.ai.current.phase, AiPhase.error);
      expect(env.ai.current.errorKind, ModelError.corrupt);
      expect(await env.manager.modelDir.exists(), isFalse);
      expect(env.notes.notes, hasLength(1));
      // Retry downloads it again (here: no Wi-Fi).
      await env.ai.retry();
      expect(env.ai.current.errorKind, ModelError.noWifi);
      expect(e.startCount, 0);
      // The next start does not loop on it either.
      env.lock();
      await env.unlock();
      expect(e.startCount, 0);
      expect(env.ai.current.phase, AiPhase.needsDownload);
    });
  });

  test('disable(deleteModel) removes model and index, keeps tags', () async {
    final n = await env.addNote(
      'Giornata in ufficio piena di riunioni',
      day: _day(1),
    );
    final e = _ThemeEmbedder();
    await env.service(e);
    await env.unlock();
    await env.ready();
    await env.ai.disable(deleteModel: true);
    expect(env.ai.current.phase, AiPhase.off);
    expect(e.running, isFalse);
    expect(await env.manager.modelDir.exists(), isFalse);
    expect(await File('${env.root.path}/semantic.nikki').exists(), isFalse);
    expect(env.visible(n.id), {'lavoro'});
    expect(env.prefs.value.enabled, isFalse);
    // Off stays off across unlocks.
    env.lock();
    await env.unlock();
    expect(e.startCount, 1);
    expect(env.ai.current.phase, AiPhase.off);
  });

  test('disable without deleting keeps the files', () async {
    await env.addNote('Giornata in ufficio piena di riunioni', day: _day(1));
    await env.service(_ThemeEmbedder());
    await env.unlock();
    await env.ready();
    await env.ai.disable(deleteModel: false);
    expect(await env.manager.modelDir.exists(), isTrue);
    expect(await File('${env.root.path}/semantic.nikki').exists(), isTrue);
  });

  test('enable with the model present starts indexing', () async {
    env.prefs.value = const AiPrefs(enabled: false, wifiOnly: true);
    final n = await env.addNote(
      'Giornata in ufficio piena di riunioni',
      day: _day(1),
    );
    final e = _ThemeEmbedder();
    await env.service(e);
    await env.unlock();
    expect(env.ai.current.phase, AiPhase.off);
    await env.ai.enable(wifiOnly: false);
    await env.ready();
    expect(env.prefs.value.enabled, isTrue);
    expect(env.prefs.value.wifiOnly, isFalse);
    expect(env.visible(n.id), {'lavoro'});
  });

  test('enable without the model asks for it', () async {
    env.prefs.value = const AiPrefs(enabled: false, wifiOnly: true);
    final e = _ThemeEmbedder();
    await env.service(e, installModel: false);
    await env.unlock();
    // No Wi-Fi in tests (the default check fails): nothing is downloaded.
    await env.ai.enable(wifiOnly: true);
    expect(env.ai.current.phase, AiPhase.error);
    expect(env.ai.current.errorKind, ModelError.noWifi);
    expect(e.startCount, 0);
  });

  test('pause and resume indexing', () async {
    for (var i = 0; i < 6; i++) {
      await env.addNote('nota $i scritta in ufficio oggi', day: _day(i));
    }
    final e = _ThemeEmbedder();
    final hold = e.hold('nota 3 ');
    await env.service(e);
    await env.unlock();
    await e.reached['nota 3 ']!.future;
    env.ai.pauseIndexing();
    expect(env.ai.current.phase, AiPhase.paused);
    hold.complete();
    await env.ai.idle();
    expect(e.docs, hasLength(3));
    expect(env.ai.current.phase, AiPhase.paused);
    expect(env.ai.current.indexed, 3);
    env.ai.resumeIndexing();
    await env.ready();
    expect(e.docs, hasLength(6));
  });

  test(
    'search by meaning: ranked, excluding keyword hits and filters',
    () async {
      final work = await env.addNote(
        'Giornata in ufficio piena di riunioni',
        day: _day(1),
      );
      final work2 = await env.addNote(
        'Altra giornata in ufficio con colleghi',
        day: _day(2),
      );
      final sleep = await env.addNote(
        'Non riesco a dormire da giorni ormai',
        day: _day(3),
      );
      await env.service(_ThemeEmbedder());
      expect(
        await env.ai.searchByMeaning(
          'ufficio',
          exclude: {},
          passesFilters: (_) => true,
        ),
        isEmpty,
      );
      await env.unlock();
      await env.ready();
      final hits = await env.ai.searchByMeaning(
        'il mio ufficio',
        exclude: {work2.id},
        passesFilters: (id) => id != sleep.id,
      );
      expect(hits, [work.id]);
      env.lock();
      expect(
        await env.ai.searchByMeaning(
          'ufficio',
          exclude: {},
          passesFilters: (_) => true,
        ),
        isEmpty,
      );
    },
  );

  group('organizer not loaded cleanly', () {
    File organizerFile() => File('${env.root.path}/${OrganizerStore.fileName}');
    File badFile() => File('${env.root.path}/${OrganizerStore.badFileName}');

    test('a corrupt file: indexed for search, never written or backed up '
        'by the model, this session or the next', () async {
      final work = await env.addNote(
        'Giornata in ufficio piena di riunioni',
        day: _day(1),
      );
      final garbage = List.generate(80, (i) => i);
      await organizerFile().writeAsBytes(garbage);
      await env.service(_ThemeEmbedder());
      await env.unlock();
      await env.ready();
      await env.ai.idle();
      expect(env.organizer.loadedCleanly, isFalse);
      expect(
        await env.ai.searchByMeaning(
          'il mio ufficio',
          exclude: {},
          passesFilters: (_) => true,
        ),
        [work.id],
      );
      expect(await organizerFile().exists(), isFalse);
      expect(await badFile().readAsBytes(), garbage);
      expect(env.backups, 0);
      expect(env.organizer.current.noteTags, isEmpty);

      // An edit re-embeds the note: still no organizer write.
      await env.notes.save(
        work.copyWith(body: 'Altra giornata in ufficio con colleghi'),
      );
      env.ai.onNoteSaved(env.notes.byId(work.id)!);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await env.ai.idle();
      expect(await organizerFile().exists(), isFalse);
      expect(env.backups, 0);

      // Next session: the file is absent but one was set aside.
      env.lock();
      await env.unlock();
      await env.ready();
      await env.ai.idle();
      expect(await organizerFile().exists(), isFalse);
      expect(await badFile().readAsBytes(), garbage);
      expect(env.backups, 0);
    });

    test('a corrupt file: the user\'s own change saves as in 1.3, the model '
        'still writes nothing this session', () async {
      final work = await env.addNote(
        'Giornata in ufficio piena di riunioni',
        day: _day(1),
      );
      await organizerFile().writeAsBytes(List.generate(80, (i) => i));
      await env.service(_ThemeEmbedder());
      await env.unlock();
      await env.ready();
      await env.ai.idle();
      await env.organizer.update((o) => o.setFavorite([work.id], true));
      await env.notes.save(
        work.copyWith(body: 'Altra giornata in ufficio con colleghi'),
      );
      env.ai.onNoteSaved(env.notes.byId(work.id)!);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await env.ai.idle();
      expect(env.backups, 0);
      expect(env.organizer.current.favorites, {work.id});
      expect(env.organizer.current.noteTags, isEmpty);

      // The next session loads the user's file cleanly: tags as usual.
      env.lock();
      await env.unlock();
      await env.ready();
      await env.ai.idle();
      expect(env.organizer.loadedCleanly, isTrue);
      expect(env.visible(work.id), {'lavoro'});
      expect(env.organizer.current.favorites, {work.id});
      expect(env.backups, 1);
    });

    test('an unexpected load error: the file is left alone, no write and '
        'no backup from the model', () async {
      await env.addNote('Giornata in ufficio piena di riunioni', day: _day(1));
      await organizerFile().writeAsString('untouched');
      // Fails once, at the load: later writes would succeed.
      var calls = 0;
      env.organizer = OrganizerStore(
        root: env.root,
        dek: () {
          if (calls++ == 0) throw UnsupportedError('unexpected');
          return env._dek;
        },
        liveNoteIds: () => {...env.notes.notes.map((n) => n.id)},
      );
      await env.service(_ThemeEmbedder());
      // As LockController.markUnlocked does it.
      await env.notes.loadAll();
      try {
        await env.organizer.load();
      } catch (_) {
        env.organizer.clear();
      }
      await env.ai.onUnlocked();
      await env.ready();
      await env.ai.idle();
      expect(await organizerFile().readAsString(), 'untouched');
      expect(await badFile().exists(), isFalse);
      expect(env.backups, 0);
    });

    test('a clean load: auto tags written and backed up', () async {
      final work = await env.addNote(
        'Giornata in ufficio piena di riunioni',
        day: _day(1),
      );
      await organizerFile().writeAsBytes(
        await encodeOrganizer(
          Organizer.empty.setFavorite([work.id], true),
          Uint8List.fromList(env._key),
        ),
      );
      await env.service(_ThemeEmbedder());
      await env.unlock();
      await env.ready();
      await env.ai.idle();
      expect(env.organizer.loadedCleanly, isTrue);
      expect(env.visible(work.id), {'lavoro'});
      expect(env.backups, 1);
    });
  });

  test('upgrade: a v1 organizer keeps favorites and albums, unreadable ids '
      'included, through the first auto-tag write', () async {
    final work = await env.addNote(
      'Giornata in ufficio piena di riunioni',
      day: _day(1),
    );
    final sleep = await env.addNote(
      'Stasera non riesco a dormire per niente',
      day: _day(2),
    );
    const unreadable = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';
    await File('${env.root.path}/notes/$unreadable.nikki')
        .writeAsString('garbage');
    const createdAt = '2026-01-05T10:00:00.000Z';
    final v1 = {
      'version': 1,
      'favorites': [work.id, unreadable],
      'albums': [
        {
          'id': 'album-1',
          'name': 'Viaggi',
          'emoji': '🌊',
          'color': 3,
          'noteIds': [sleep.id, unreadable],
          'createdAt': createdAt,
        },
      ],
    };
    final key = Uint8List.fromList(env._key);
    final sealed = await seal(
      key: key,
      plaintext: Uint8List.fromList(utf8.encode(jsonEncode(v1))),
      aad: 'nikki-organizer:v1',
    );
    final file = File('${env.root.path}/${OrganizerStore.fileName}');
    await file.writeAsBytes([0x4e, 0x49, 0x4b, 0x4b, 0x01, ...sealed]);

    await env.service(_ThemeEmbedder());
    await env.unlock();
    expect(env.notes.unreadableIds, [unreadable]);
    await env.ready();
    await env.ai.idle();
    expect(env.backups, 1);

    final bytes = await file.readAsBytes();
    final json = jsonDecode(
      utf8.decode(
        await open(
          key: key,
          sealed: Uint8List.sublistView(bytes, 5),
          aad: 'nikki-organizer:v1',
        ),
      ),
    ) as Map;
    expect(json['version'], 2);
    final reloaded = OrganizerStore(
      root: env.root,
      dek: () => key,
      liveNoteIds: () => {},
    );
    await reloaded.load();
    final o = reloaded.current;
    expect(o.favorites, {work.id, unreadable});
    final album = o.albums.single;
    expect(album.id, 'album-1');
    expect(album.name, 'Viaggi');
    expect(album.emoji, '🌊');
    expect(album.color, 3);
    expect(album.noteIds, {sleep.id, unreadable});
    expect(album.createdAt, DateTime.parse(createdAt));
    expect(o.visibleTags(work.id), {'lavoro'});
    expect(o.visibleTags(sleep.id), {'sonno'});
  });

  test('a lock while the model is refreshed: no download until the next '
      'unlock', () async {
    final server = await _StallingServer.start();
    addTearDown(server.close);
    // Serves every request in full.
    server.stalled.complete();
    await env.addNote('Giornata in ufficio piena di riunioni', day: _day(1));
    env.prefs.value = const AiPrefs(enabled: false, wifiOnly: true);
    final e = _ThemeEmbedder();
    await env.service(e, installModel: false, serverBase: server.base);
    await env.unlock();
    final enabling = env.ai.enable(wifiOnly: false);
    // enable has loaded the prefs and is in the model refresh.
    await Future<void>.delayed(Duration.zero);
    env.lock();
    // Without the fix the download starts and stalls: do not wait for it.
    await Future.any([
      enabling,
      Future<void>.delayed(const Duration(milliseconds: 300)),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(server.requests, isEmpty);
    expect(e.startCount, 0);

    await env.unlock();
    await env.ready();
    expect(server.requests, isNotEmpty);
    expect(env.visible(env.notes.notes.single.id), {'lavoro'});
  });

  test('the attempt marker is stored before the model loads', () async {
    await env.addNote('Giornata in ufficio piena di riunioni', day: _day(1));
    final e = _ThemeEmbedder();
    await env.service(e);
    final gate = env.prefs.gate = Completer<void>();
    await env.unlock(wait: false);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(env.prefs.writes, greaterThan(0));
    expect(e.startCount, 0);
    gate.complete();
    await env.ready();
    expect(e.startCount, 1);
  });
}
