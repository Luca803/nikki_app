import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:dart_sentencepiece_tokenizer/dart_sentencepiece_tokenizer.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import '../organizer/tags.dart';
import 'embedder.dart';

/// Loads an [EmbeddingBackend] from a model directory. Runs inside the
/// embedder's isolate, so it must be a top-level or static function.
typedef BackendLoader = Future<EmbeddingBackend> Function(String modelDir);

/// [Embedder] running EmbeddingGemma 2 (ONNX Runtime, 4 threads) and its
/// tokenizer in a background isolate. Text goes in and vectors come out by
/// message; the isolate keeps nothing after answering.
///
/// Any error in the isolate (load, tokenizer, runtime, the isolate dying)
/// fails the call with [EmbedderException] and tears the isolate down, as
/// [stop] does; [start] may be called again afterwards.
class OnnxEmbedder implements Embedder {
  OnnxEmbedder({
    required this.modelDir,
    @visibleForTesting this._loader = OrtBackend.load,
    @visibleForTesting this._closeTimeout = const Duration(seconds: 3),
    @visibleForTesting this._loadTimeout = const Duration(seconds: 30),
  });

  /// Holds `model.onnx`, `model.onnx_data` and `tokenizer.json`
  /// ([ModelManager.modelDir]).
  final Directory modelDir;

  final BackendLoader _loader;
  final Duration _closeTimeout;
  final Duration _loadTimeout;

  _Worker? _worker;
  _Worker? _startingWorker;

  /// The last isolate started; a new one waits until it is gone, so two
  /// models are never loaded at once.
  _Worker? _last;
  Future<void>? _starting;
  int _startingStops = 0;

  /// Bumped by [stop], to cancel a start in progress.
  int _stops = 0;

  bool get isRunning => _worker?.alive ?? false;

  @override
  Future<void> start() {
    if (isRunning) return Future.value();
    final starting = _starting;
    // A start that a stop has cancelled is not joined: a new one begins.
    if (starting != null && _startingStops == _stops) return starting;
    _startingStops = _stops;
    late final Future<void> started;
    started = _start().whenComplete(() {
      if (identical(_starting, started)) _starting = null;
    });
    return _starting = started;
  }

  Future<void> _start() async {
    final stops = _stops;
    final previous = _last;
    final worker = _last = _startingWorker = _Worker(
      _closeTimeout,
      onDead: _forget,
      loadTimeout: _loadTimeout,
    );
    try {
      // Not running (start returns early otherwise), so it is shutting down.
      await previous?.done;
      if (stops != _stops) throw const EmbedderException('stopped');
      await worker.spawn(
        _Init(
          modelDir: modelDir.path,
          loader: _loader,
          token: RootIsolateToken.instance,
        ),
      );
    } on EmbedderException {
      await worker.shutDown();
      rethrow;
    } finally {
      if (identical(_startingWorker, worker)) _startingWorker = null;
    }
    if (stops != _stops) {
      await worker.shutDown();
      throw const EmbedderException('stopped while starting');
    }
    _worker = worker;
  }

  void _forget(_Worker worker) {
    if (identical(_worker, worker)) _worker = null;
  }

  @override
  Future<void> stop() async {
    _stops++;
    final worker = _worker, starting = _startingWorker;
    _worker = _startingWorker = null;
    await Future.wait([?worker?.shutDown(), ?starting?.shutDown()]);
  }

  @override
  Future<List<Float32List>> embedDocument(String text) async =>
      (await _call(_Kind.document, text) as List).cast<Float32List>();

  @override
  Future<Float32List> embedQuery(String query) async =>
      await _call(_Kind.query, query) as Float32List;

  @override
  Future<Map<ThemeTag, Float32List>> labelVectors() async =>
      (await _call(_Kind.labels, '') as Map).cast<ThemeTag, Float32List>();

  Future<Object?> _call(_Kind kind, String text) {
    final worker = _worker;
    if (worker == null || !worker.alive) {
      return Future.error(const EmbedderException('not running'));
    }
    return worker.request(kind, text);
  }
}

/// One isolate and its pending calls.
class _Worker {
  _Worker(
    this._closeTimeout, {
    required this.onDead,
    required this._loadTimeout,
  }) {
    // Awaited by spawn, which may come after a shutdown failed it.
    _ready.future.ignore();
  }

  final Duration _closeTimeout;
  final Duration _loadTimeout;
  final void Function(_Worker) onDead;

  final _port = RawReceivePort();
  Isolate? _isolate;
  SendPort? _inbox;
  final _ready = Completer<void>();

  /// Completed when loading has ended, however it ended.
  final _loaded = Completer<void>();
  final _closed = Completer<void>();
  bool _killed = false;
  bool _spawned = false;
  final _done = Completer<void>();

  /// Completes when the isolate has been killed.
  Future<void> get done => _done.future;
  final _pending = <int, Completer<Object?>>{};
  int _nextId = 0;
  bool alive = false;
  Future<void>? _shutDown;

  Future<void> spawn(_Init init) async {
    _spawned = true;
    _port.handler = _onMessage;
    try {
      _isolate = await Isolate.spawn(
        _isolateMain,
        init.withReply(_port.sendPort),
        onError: _port.sendPort,
        onExit: _port.sendPort,
        errorsAreFatal: true,
        debugName: 'embedder',
      );
    } catch (error) {
      _settle();
      throw EmbedderException('isolate failed to start: ${_describe(error)}');
    }
    // Shut down while spawning: there was no isolate to kill then.
    if (_killed) _isolate!.kill(priority: Isolate.immediate);
    await _ready.future;
    if (_shutDown != null) throw const EmbedderException('stopped');
    alive = true;
  }

  Future<Object?> request(_Kind kind, String text) {
    final id = _nextId++;
    final completer = _pending[id] = Completer<Object?>();
    _inbox!.send(_Request(id, kind, text));
    return completer.future;
  }

  void _onMessage(Object? message) {
    switch (message) {
      case _Ready(:final inbox):
        _inbox = inbox;
        _settle();
        if (!_ready.isCompleted) _ready.complete();
      case _Reply(:final id, :final value):
        _pending.remove(id)?.complete(value);
      case _Failure(:final id, :final message):
        _settle();
        if (id != null) {
          _pending.remove(id)?.completeError(EmbedderException(message));
        }
        _fail(message);
      case _Closed():
        if (!_closed.isCompleted) _closed.complete();
      case null:
        // The isolate exited.
        _settle();
        if (!_closed.isCompleted) _closed.complete();
        _fail('the embedder isolate exited');
      case [_, _]:
        // Uncaught error, fatal for the isolate. Its text is not passed on.
        _fail('uncaught error in the embedder isolate');
    }
  }

  void _settle() {
    if (!_loaded.isCompleted) _loaded.complete();
  }

  /// Fails every call and tears the isolate down.
  void _fail(String message) => unawaited(shutDown(message));

  /// Fails the pending calls, asks the isolate to close the model (an
  /// inference already running finishes first), then kills it. While the
  /// model is loading, waits for the load first: the native session is
  /// created whatever happens to this isolate, and only it can close it.
  Future<void> shutDown([String reason = 'stopped']) => _shutDown ??= () async {
    alive = false;
    onDead(this);
    if (!_ready.isCompleted) _ready.completeError(EmbedderException(reason));
    final pending = [..._pending.values];
    _pending.clear();
    for (final c in pending) {
      c.completeError(EmbedderException(reason));
    }
    if (_spawned) {
      await _loaded.future.timeout(_loadTimeout, onTimeout: () {});
    }
    final inbox = _inbox;
    if (inbox != null && !_closed.isCompleted) {
      inbox.send(const _Close());
      await _closed.future.timeout(_closeTimeout, onTimeout: () {});
    }
    _killed = true;
    _isolate?.kill(priority: Isolate.immediate);
    _port.close();
    _done.complete();
  }();
}

enum _Kind { document, query, labels }

class _Init {
  const _Init({
    required this.modelDir,
    required this.loader,
    required this.token,
    this.reply,
  });

  final String modelDir;
  final BackendLoader loader;
  final RootIsolateToken? token;
  final SendPort? reply;

  _Init withReply(SendPort reply) =>
      _Init(modelDir: modelDir, loader: loader, token: token, reply: reply);
}

class _Request {
  const _Request(this.id, this.kind, this.text);

  final int id;
  final _Kind kind;
  final String text;
}

class _Ready {
  const _Ready(this.inbox);

  final SendPort inbox;
}

class _Reply {
  const _Reply(this.id, this.value);

  final int id;
  final Object? value;
}

class _Failure {
  const _Failure(this.id, this.message);

  /// The failed call, or null when loading failed.
  final int? id;
  final String message;
}

class _Close {
  const _Close();
}

class _Closed {
  const _Closed();
}

Future<void> _isolateMain(_Init init) async {
  final reply = init.reply!;
  final token = init.token;
  // Lets the ONNX plugin's platform channel work from this isolate.
  if (token != null) BackgroundIsolateBinaryMessenger.ensureInitialized(token);
  final EmbeddingBackend backend;
  try {
    backend = await init.loader(init.modelDir);
  } catch (error) {
    reply.send(_Failure(null, 'model failed to load: ${_describe(error)}'));
    return;
  }
  var closing = false;
  final pipeline = EmbeddingPipeline(_StopsWhenClosing(backend, () => closing));
  final inbox = ReceivePort();
  var queue = Future<void>.value();
  inbox.listen((message) {
    if (message is _Close) {
      if (closing) return;
      closing = true;
      // The request being served stops after its current native run, which
      // cannot be aborted; once it has freed its tensors, the session closes.
      unawaited(() async {
        try {
          await queue;
          await backend.close();
        } catch (_) {}
        reply.send(const _Closed());
        inbox.close();
        Isolate.exit();
      }());
      return;
    }
    final request = message as _Request;
    queue = queue.then((_) async {
      if (closing) return;
      try {
        final Object value = switch (request.kind) {
          _Kind.document => await pipeline.document(request.text),
          _Kind.query => await pipeline.query(request.text),
          _Kind.labels => await pipeline.labels(),
        };
        reply.send(_Reply(request.id, value));
      } catch (error) {
        reply.send(_Failure(request.id, _describe(error)));
      }
    });
  });
  reply.send(_Ready(inbox.sendPort));
}

/// [backend], refusing new runs once [closing] is true.
class _StopsWhenClosing implements EmbeddingBackend {
  _StopsWhenClosing(this.backend, this.closing);

  final EmbeddingBackend backend;
  final bool Function() closing;

  @override
  List<int> tokenize(String text, {required bool special}) =>
      backend.tokenize(text, special: special);

  @override
  Future<Float32List> run(List<int> ids) {
    if (closing()) throw const EmbedderException('stopped');
    return backend.run(ids);
  }

  @override
  Future<void> close() => backend.close();
}

/// What can be said about [error] without risking the text being embedded:
/// native runtime messages and our own, otherwise only the type.
String _describe(Object? error) => switch (error) {
  EmbedderException(:final message) => message,
  PlatformException(:final code, :final message) =>
    'PlatformException($code): ${message ?? ''}',
  FileSystemException(:final message, :final path) =>
    'FileSystemException: $message ${path ?? ''}',
  _ => '${error.runtimeType}',
};

/// The EmbeddingGemma tokenizer (pure Dart, from `tokenizer.json`).
class GemmaTokenizer {
  GemmaTokenizer._(this._tokenizer);

  final SentencePieceTokenizer _tokenizer;

  /// Takes a second or two for the 32 MB file: call it off the UI isolate.
  static Future<GemmaTokenizer> load(File file) async => GemmaTokenizer._(
    await HuggingFaceTokenizerLoader.fromJsonFile(file.path),
  );

  /// With [special], BOS and EOS as `tokenizer.json` configures them.
  List<int> tokenize(String text, {required bool special}) => _tokenizer
      .encode(text, addSpecialTokens: special ? null : false)
      .ids
      .toList();
}

/// ONNX Runtime session plus tokenizer. Pooling as the model exports it:
/// the `sentence_embedding` output (768 values).
class OrtBackend implements EmbeddingBackend {
  OrtBackend._(this._tokenizer, this._session);

  static const threads = 4;
  static const outputName = 'sentence_embedding';
  static const outputDims = 768;

  final GemmaTokenizer _tokenizer;
  final OrtSession _session;

  static Future<EmbeddingBackend> load(String modelDir) async {
    final sep = Platform.pathSeparator;
    final tokenizer = await GemmaTokenizer.load(
      File('$modelDir${sep}tokenizer.json'),
    );
    final session = await OnnxRuntime().createSession(
      '$modelDir${sep}model.onnx',
      options: OrtSessionOptions(intraOpNumThreads: threads),
    );
    return OrtBackend._(tokenizer, session);
  }

  @override
  List<int> tokenize(String text, {required bool special}) =>
      _tokenizer.tokenize(text, special: special);

  @override
  Future<Float32List> run(List<int> ids) async {
    final n = ids.length;
    final values = <OrtValue>[];
    try {
      Future<OrtValue> tensor(Int64List data) async {
        final value = await OrtValue.fromList(data, [1, n]);
        values.add(value);
        return value;
      }

      final inputs = <String, OrtValue>{
        'input_ids': await tensor(Int64List.fromList(ids)),
        'attention_mask': await tensor(Int64List(n)..fillRange(0, n, 1)),
        if (_session.inputNames.contains('token_type_ids'))
          'token_type_ids': await tensor(Int64List(n)),
      };
      final outputs = await _session.run(inputs);
      values.addAll(outputs.values);
      final out = outputs[outputName];
      if (out == null) throw const EmbedderException('no $outputName output');
      final flat = await out.asFlattenedList();
      if (flat.length != outputDims) {
        throw EmbedderException('output has ${flat.length} values');
      }
      return Float32List.fromList([
        for (final x in flat) (x as num).toDouble(),
      ]);
    } finally {
      for (final v in values) {
        await v.dispose();
      }
    }
  }

  @override
  Future<void> close() => _session.close();
}
