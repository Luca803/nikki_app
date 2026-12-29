import 'dart:math' as math;
import 'dart:typed_data';

import '../organizer/tags.dart';
import 'chunker.dart';
import 'theme_labels.dart';
import 'vector_math.dart';

/// A failure of the embedding model or of the isolate that runs it. The
/// message never contains the text being embedded.
class EmbedderException implements Exception {
  const EmbedderException(this.message);

  final String message;

  @override
  String toString() => 'EmbedderException: $message';
}

/// Turns text into vectors: the first 256 dims of the model output,
/// L2-normalised.
abstract class Embedder {
  /// Loads the model. Does nothing when already running. Throws
  /// [EmbedderException] on failure, leaving the embedder stopped.
  Future<void> start();

  /// One vector per chunk of [text] (see [chunkText]); none for blank text.
  Future<List<Float32List>> embedDocument(String text);

  Future<Float32List> embedQuery(String query);

  /// The vector of every theme's label prompt ([themeLabelInput]).
  Future<Map<ThemeTag, Float32List>> labelVectors();

  // No token counting here: the tokenizer may live in another isolate, and
  // documents are chunked inside [embedDocument].

  /// Unloads the model; calls still waiting fail with [EmbedderException].
  /// Does nothing when already stopped. Callers on the lock path need not
  /// await it: it may take a while (an implementation can have to wait for a
  /// model load or a native run to end before it can free the model).
  Future<void> stop();
}

/// Most tokens of note text in one chunk.
const embedderChunkTokens = 400;

/// The model's input limit (EmbeddingGemma: 2048 tokens).
const embedderMaxInputTokens = 2048;

/// Model input for a document chunk.
String documentInput(String chunk) => 'title: none | text: $chunk';

/// Model input for a search query.
String queryInput(String query) => '$themeLabelPromptPrefix$query';

/// The tokenizer and model behind an [EmbeddingPipeline].
abstract interface class EmbeddingBackend {
  /// Token ids of [text]; with [special], with the model's special tokens
  /// (for EmbeddingGemma, BOS first and EOS last).
  List<int> tokenize(String text, {required bool special});

  /// The model's full output vector (768 values for EmbeddingGemma) for one
  /// input.
  Future<Float32List> run(List<int> ids);

  Future<void> close();
}

/// Prompting, chunking, truncation and pooling, the same for every backend.
class EmbeddingPipeline {
  EmbeddingPipeline(this.backend);

  final EmbeddingBackend backend;

  /// Model tokens in [text], without the special tokens.
  int tokenCount(String text) => backend.tokenize(text, special: false).length;

  Future<List<Float32List>> document(String text) async {
    final chunks = chunkText(
      text,
      tokenCount: tokenCount,
      maxTokens: embedderChunkTokens,
    );
    return [for (final chunk in chunks) await _embed(documentInput(chunk))];
  }

  Future<Float32List> query(String query) => _embed(queryInput(query));

  Future<Map<ThemeTag, Float32List>> labels() async => {
    for (final theme in ThemeTag.values)
      theme: await _embed(themeLabelInput(theme)),
  };

  Future<Float32List> _embed(String input) async {
    var ids = backend.tokenize(input, special: true);
    if (ids.length > embedderMaxInputTokens) {
      // Chunks are well under the limit; this only guards odd tokenizations.
      ids = [...ids.sublist(0, embedderMaxInputTokens - 1), ids.last];
    }
    return truncateNormalize(await backend.run(ids));
  }
}

/// A deterministic [Embedder] for tests: tokens are words, and vectors are
/// pseudo-random, seeded by a hash of the token ids. [failWhen] is called
/// with each model input; when it returns true the call fails like a model
/// error, and the embedder stops.
class FakeEmbedder implements Embedder {
  FakeEmbedder({this.failWhen, this.failStart = false});

  final bool Function(String input)? failWhen;
  final bool failStart;

  late final _backend = _HashBackend(this);
  late final _pipeline = EmbeddingPipeline(_backend);

  bool _running = false;
  int startCount = 0;
  int stopCount = 0;

  bool get isRunning => _running;

  @override
  Future<void> start() async {
    startCount++;
    if (failStart) throw const EmbedderException('model failed to load');
    _running = true;
  }

  @override
  Future<void> stop() async {
    stopCount++;
    _running = false;
  }

  @override
  Future<List<Float32List>> embedDocument(String text) =>
      _guard(() => _pipeline.document(text));

  @override
  Future<Float32List> embedQuery(String query) =>
      _guard(() => _pipeline.query(query));

  @override
  Future<Map<ThemeTag, Float32List>> labelVectors() => _guard(_pipeline.labels);

  Future<T> _guard<T>(Future<T> Function() body) async {
    if (!_running) throw const EmbedderException('not running');
    try {
      return await body();
    } on EmbedderException {
      _running = false;
      rethrow;
    }
  }
}

class _HashBackend implements EmbeddingBackend {
  _HashBackend(this.owner);

  final FakeEmbedder owner;

  /// The last model input: the pipeline runs each one right after
  /// tokenizing it.
  String _lastInput = '';

  @override
  List<int> tokenize(String text, {required bool special}) {
    final ids = [
      for (final w in text.split(RegExp(r'\s+')))
        if (w.isNotEmpty) 3 + _fnv(w.codeUnits) % 100000,
    ];
    if (!special) return ids;
    _lastInput = text;
    return [2, ...ids, 1];
  }

  @override
  Future<Float32List> run(List<int> ids) async {
    if (owner.failWhen?.call(_lastInput) ?? false) {
      throw const EmbedderException('model error');
    }
    final random = math.Random(_fnv(ids));
    return Float32List.fromList([
      for (var i = 0; i < 768; i++) random.nextDouble() * 2 - 1,
    ]);
  }

  @override
  Future<void> close() async {}
}

/// 32-bit FNV-1a: stable across runs, unlike [Object.hashCode].
int _fnv(List<int> values) {
  var h = 0x811c9dc5;
  for (final v in values) {
    h = ((h ^ (v & 0xffffffff)) * 0x01000193) & 0xffffffff;
  }
  return h;
}
