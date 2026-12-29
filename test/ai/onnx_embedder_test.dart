// OnnxEmbedder's isolate plumbing, with stand-in backends loaded inside the
// isolate (the ONNX plugin does not run under `flutter test`), and the real
// tokenizer when the model files of the spike are on disk.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ai/embedder.dart';
import 'package:nikki/ai/onnx_embedder.dart';
import 'package:nikki/organizer/tags.dart';

/// Words are tokens; `boom` makes [run] throw, `slow` takes 500 ms,
/// `exit` ends the isolate.
class _StubBackend implements EmbeddingBackend {
  _StubBackend(this.dir, {this.hangOnClose = false});

  final String dir;
  final bool hangOnClose;

  static const _boom = 900001, _slow = 900002, _exit = 900003;

  @override
  List<int> tokenize(String text, {required bool special}) {
    final ids = [
      for (final w in text.split(RegExp(r'\s+')))
        if (w.isNotEmpty)
          switch (w) {
            'boom' => _boom,
            'slow' => _slow,
            'exit' => _exit,
            _ => 10 + w.length,
          },
    ];
    return special ? [2, ...ids, 1] : ids;
  }

  @override
  Future<Float32List> run(List<int> ids) async {
    if (ids.contains(_boom)) throw StateError('runtime failure');
    if (ids.contains(_slow)) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (ids.contains(_exit)) Isolate.exit();
    final r = math.Random(ids.fold<int>(0, (a, b) => (a * 31 + b) & 0xffffff));
    return Float32List.fromList([for (var i = 0; i < 768; i++) r.nextDouble()]);
  }

  @override
  Future<void> close() async {
    if (hangOnClose) {
      // A heartbeat that only a killed isolate stops.
      Timer.periodic(const Duration(milliseconds: 20), (_) {
        File('$dir/alive').writeAsStringSync('1');
      });
      await Completer<void>().future;
    }
    File('$dir/closed').writeAsStringSync('1');
  }
}

Future<EmbeddingBackend> _stub(String dir) async => _StubBackend(dir);

Future<EmbeddingBackend> _stubHangingClose(String dir) async =>
    _StubBackend(dir, hangOnClose: true);

Future<EmbeddingBackend> _failingLoad(String dir) async =>
    throw const FileSystemException('model.onnx missing');

Future<EmbeddingBackend> _slowLoad(String dir) async {
  await Future<void>.delayed(const Duration(milliseconds: 300));
  return _StubBackend(dir);
}

double _norm(Float32List v) => math.sqrt(v.fold(0.0, (s, x) => s + x * x));

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('nikki_embedder_'));
  tearDown(() => dir.deleteSync(recursive: true));

  OnnxEmbedder make(BackendLoader loader, {Duration? closeTimeout}) =>
      OnnxEmbedder(
        modelDir: dir,
        loader: loader,
        closeTimeout: closeTimeout ?? const Duration(seconds: 3),
      );

  test('embeds in the isolate: documents per chunk, queries, labels', () async {
    final e = make(_stub);
    await e.start();
    expect(e.isRunning, isTrue);
    final q = await e.embedQuery('litigio');
    expect(q.length, 256);
    expect(_norm(q), closeTo(1, 1e-5));
    final long = List.filled(
      150,
      'Una frase inventata di sette parole.',
    ).join(' ');
    final chunks = await e.embedDocument(long);
    expect(chunks.length, greaterThan(1));
    expect(chunks.every((v) => v.length == 256), isTrue);
    expect(await e.embedDocument('  '), isEmpty);
    final labels = await e.labelVectors();
    expect(labels.keys.toSet(), ThemeTag.values.toSet());
    await e.stop();
  });

  test('calls before start throw EmbedderException', () async {
    final e = make(_stub);
    await expectLater(e.embedQuery('x'), throwsA(isA<EmbedderException>()));
  });

  test('a load failure surfaces from start as EmbedderException', () async {
    final e = make(_failingLoad);
    await expectLater(e.start(), throwsA(isA<EmbedderException>()));
    expect(e.isRunning, isFalse);
    await expectLater(e.embedQuery('x'), throwsA(isA<EmbedderException>()));
  });

  test(
    'a runtime error surfaces as EmbedderException and tears down',
    () async {
      final e = make(_stub);
      await e.start();
      final pending = e.embedQuery('dopo');
      await expectLater(
        e.embedDocument('una nota con boom dentro'),
        throwsA(isA<EmbedderException>()),
      );
      expect(e.isRunning, isFalse);
      // Queued behind the failure: either answered first or failed with it.
      await pending.then(
        (_) {},
        onError: (Object err) {
          expect(err, isA<EmbedderException>());
        },
      );
      await expectLater(e.embedQuery('x'), throwsA(isA<EmbedderException>()));
      await e.start();
      expect(await e.embedQuery('di nuovo'), hasLength(256));
      await e.stop();
    },
  );

  test('error messages carry no input text', () async {
    final e = make(_stub);
    await e.start();
    try {
      await e.embedQuery('segreto boom');
      fail('expected EmbedderException');
    } on EmbedderException catch (err) {
      expect(err.toString(), isNot(contains('segreto')));
    }
  });

  test('the isolate dying surfaces as EmbedderException', () async {
    final e = make(_stub);
    await e.start();
    await expectLater(e.embedQuery('exit'), throwsA(isA<EmbedderException>()));
    expect(e.isRunning, isFalse);
  });

  test('stop closes the backend, fails waiting calls, is idempotent', () async {
    final e = make(_stub);
    await e.stop();
    await e.start();
    final slow = e.embedQuery('slow');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final stopped = e.stop();
    final sw = Stopwatch()..start();
    await expectLater(slow, throwsA(isA<EmbedderException>()));
    // Failed at once, not after the run.
    expect(sw.elapsedMilliseconds, lessThan(300));
    await stopped;
    expect(File('${dir.path}/closed').existsSync(), isTrue);
    expect(e.isRunning, isFalse);
    await e.stop();
    await expectLater(e.embedQuery('x'), throwsA(isA<EmbedderException>()));
  });

  test('stop kills the isolate when closing does not finish', () async {
    final e = make(
      _stubHangingClose,
      closeTimeout: const Duration(milliseconds: 200),
    );
    await e.start();
    final sw = Stopwatch()..start();
    await e.stop();
    expect(sw.elapsedMilliseconds, lessThan(2000));
    expect(e.isRunning, isFalse);
    final alive = File('${dir.path}/alive');
    expect(alive.existsSync(), isTrue, reason: 'close was reached');
    alive.deleteSync();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(alive.existsSync(), isFalse, reason: 'the isolate is dead');
  });

  test('stop ends a long document after its current run', () async {
    final e = make(_stub);
    await e.start();
    // Ten chunks of 500 ms each: closing only after all of them would miss
    // the 3 s close timeout, and the session would not be closed.
    final sentence = 'slow ${List.filled(300, 'parola').join(' ')}.';
    final doc = e.embedDocument(List.filled(10, sentence).join(' '));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final sw = Stopwatch()..start();
    await Future.wait([
      e.stop(),
      expectLater(doc, throwsA(isA<EmbedderException>())),
    ]);
    expect(File('${dir.path}/closed').existsSync(), isTrue);
    expect(sw.elapsedMilliseconds, lessThan(2000));
  });

  test('a new start waits for the previous isolate to be gone', () async {
    final e = make(_stub);
    await e.start();
    final slow = e.embedQuery('slow');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    unawaited(e.stop());
    await expectLater(slow, throwsA(isA<EmbedderException>()));
    await e.start();
    // The old session was closed before the new one was loaded.
    expect(File('${dir.path}/closed').existsSync(), isTrue);
    expect(await e.embedQuery('ok'), hasLength(256));
    await e.stop();
  });

  test('stop during start cancels it', () async {
    final e = make(_slowLoad);
    final starting = e.start();
    await e.stop();
    await expectLater(starting, throwsA(isA<EmbedderException>()));
    expect(e.isRunning, isFalse);
    await e.start();
    expect(e.isRunning, isTrue);
    await e.stop();
  });

  test('stop during load closes the model once it has loaded', () async {
    final e = make(_slowLoad);
    final starting = e.start();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await e.stop();
    // The native session cannot be abandoned: it is closed, not leaked.
    expect(File('${dir.path}/closed').existsSync(), isTrue);
    await expectLater(starting, throwsA(isA<EmbedderException>()));
  });

  test('a start after a cancelled one is not joined to it', () async {
    final e = make(_slowLoad);
    final first = e.start();
    unawaited(e.stop());
    final second = e.start();
    await expectLater(first, throwsA(isA<EmbedderException>()));
    await second;
    expect(e.isRunning, isTrue);
    expect(await e.embedQuery('ok'), hasLength(256));
    await e.stop();
  });

  test('concurrent starts share one isolate', () async {
    final e = make(_slowLoad);
    await Future.wait([e.start(), e.start()]);
    expect(await e.embedQuery('uno'), hasLength(256));
    await e.stop();
  });

  // The real tokenizer against ids from the reference (Python) tokenizer.
  const tokenizerPath =
      'docs/superpowers/spike-embeddings/model/tokenizer.json';
  test(
    'the Gemma tokenizer matches the reference ids',
    () async {
      final tok = await GemmaTokenizer.load(File(tokenizerPath));
      final cases = (jsonDecode(
        File('test/fixtures/ai/tokenizer_ids.json').readAsStringSync(),
      ) as List).cast<Map<String, dynamic>>();
      expect(cases, isNotEmpty);
      for (final c in cases) {
        final text = c['text'] as String;
        expect(
          tok.tokenize(text, special: true),
          (c['ids'] as List).cast<int>(),
          reason: c['key'] as String,
        );
        final plain = tok.tokenize(text, special: false);
        expect(plain.length, (c['ids'] as List).length - 2);
      }
    },
    skip: File(tokenizerPath).existsSync()
        ? false
        : 'model files of the spike not on disk',
  );
}
