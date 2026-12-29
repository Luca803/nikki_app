import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ai/chunker.dart';
import 'package:nikki/ai/embedder.dart';
import 'package:nikki/ai/theme_labels.dart';
import 'package:nikki/organizer/tags.dart';

int _words(String s) =>
    s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

double _norm(Float32List v) => math.sqrt(v.fold(0.0, (s, x) => s + x * x));

/// Invented text of [sentences] sentences of ten words each.
String _longText(int sentences) => List.generate(
  sentences,
  (i) => 'Oggi ho camminato a lungo nel parco numero $i con calma.',
).join(' ');

/// Backend that records model inputs (decoded back from the fake ids).
class _RecordingBackend implements EmbeddingBackend {
  final inputs = <List<int>>[];
  bool closed = false;

  @override
  List<int> tokenize(String text, {required bool special}) {
    final ids = [for (final w in text.split(RegExp(r'\s+'))) w.length + 10];
    return special ? [2, ...ids, 1] : ids;
  }

  @override
  Future<Float32List> run(List<int> ids) async {
    inputs.add(ids);
    return Float32List(768)..[0] = ids.length.toDouble();
  }

  @override
  Future<void> close() async => closed = true;
}

void main() {
  group('EmbeddingPipeline', () {
    test('prompts follow the EmbeddingGemma templates', () {
      expect(documentInput('ciao'), 'title: none | text: ciao');
      expect(queryInput('litigio'), 'task: search result | query: litigio');
      expect(
        themeLabelInput(ThemeTag.sonno),
        'task: search result | query: ${themeLabelPrompts[ThemeTag.sonno]}',
      );
    });

    test(
      'a long document is chunked to the token limit, one vector each',
      () async {
        final backend = _RecordingBackend();
        final p = EmbeddingPipeline(backend);
        // 120 sentences of 11 fake tokens: well over 400 tokens.
        final v = await p.document(_longText(120));
        expect(v.length, greaterThan(3));
        expect(backend.inputs.length, v.length);
        for (final ids in backend.inputs) {
          // Prompt adds 5 words, specials 2: chunk text itself <= 400.
          expect(ids.length, lessThanOrEqualTo(embedderChunkTokens + 7));
          expect(ids.first, 2);
          expect(ids.last, 1);
        }
        for (final x in v) {
          expect(x.length, 256);
          expect(_norm(x), closeTo(1, 1e-5));
        }
      },
    );

    test('blank documents have no vectors', () async {
      final backend = _RecordingBackend();
      expect(await EmbeddingPipeline(backend).document(' \n '), isEmpty);
      expect(backend.inputs, isEmpty);
    });

    test(
      'input over the model limit is cut, keeping the final token',
      () async {
        final backend = _RecordingBackend();
        // One "word" never splits under the fake tokenizer: chunking cannot
        // bring it under the limit, so the defensive cut must.
        final q = List.filled(embedderMaxInputTokens + 50, 'x').join(' ');
        await EmbeddingPipeline(backend).query(q);
        final ids = backend.inputs.single;
        expect(ids.length, embedderMaxInputTokens);
        expect(ids.first, 2);
        expect(ids.last, 1);
      },
    );

    test('labels embed every theme with the label template', () async {
      final backend = _RecordingBackend();
      final labels = await EmbeddingPipeline(backend).labels();
      expect(labels.keys.toSet(), ThemeTag.values.toSet());
      expect(backend.inputs.length, ThemeTag.values.length);
    });
  });

  group('FakeEmbedder contract', () {
    test('long text gives one normalised 256-d vector per chunk', () async {
      final e = FakeEmbedder();
      await e.start();
      final text = _longText(120);
      final v = await e.embedDocument(text);
      expect(v.length, greaterThan(3));
      expect(
        v.length,
        // The fake's tokens are words.
        chunkText(text, tokenCount: _words).length,
        reason: 'one vector per chunkText chunk',
      );
      for (final x in v) {
        expect(x.length, 256);
        expect(_norm(x), closeTo(1, 1e-5));
      }
      expect(await e.embedDocument('Una nota breve.'), hasLength(1));
    });

    test('vectors are deterministic and differ between texts', () async {
      final a = FakeEmbedder(), b = FakeEmbedder();
      await a.start();
      await b.start();
      final x = await a.embedQuery('sonno');
      expect(await b.embedQuery('sonno'), x);
      expect(await a.embedQuery('lavoro'), isNot(x));
      // A query and a document of the same text use different prompts.
      expect((await a.embedDocument('sonno')).single, isNot(x));
    });

    test('labelVectors covers every theme', () async {
      final e = FakeEmbedder();
      await e.start();
      final l = await e.labelVectors();
      expect(l.keys.toSet(), ThemeTag.values.toSet());
      expect(l.values.every((v) => v.length == 256), isTrue);
    });

    test('calls before start or after stop throw EmbedderException', () async {
      final e = FakeEmbedder();
      await expectLater(e.embedQuery('x'), throwsA(isA<EmbedderException>()));
      await e.start();
      await e.stop();
      await expectLater(
        e.embedDocument('x'),
        throwsA(isA<EmbedderException>()),
      );
      await expectLater(e.labelVectors(), throwsA(isA<EmbedderException>()));
    });

    test('start and stop are idempotent; restart works', () async {
      final e = FakeEmbedder();
      await e.stop();
      await e.start();
      await e.start();
      expect(e.isRunning, isTrue);
      await e.stop();
      await e.stop();
      expect(e.isRunning, isFalse);
      expect(e.stopCount, 3, reason: 'every call is counted');
      await e.start();
      expect(await e.embedQuery('ancora'), hasLength(256));
    });

    test(
      'an injected failure surfaces as EmbedderException and stops it',
      () async {
        final e = FakeEmbedder(failWhen: (input) => input.contains('rompi'));
        await e.start();
        await expectLater(
          e.embedDocument('Questa frase rompi tutto.'),
          throwsA(isA<EmbedderException>()),
        );
        expect(e.isRunning, isFalse);
        await expectLater(
          e.embedQuery('ok'),
          throwsA(isA<EmbedderException>()),
        );
        await e.start();
        expect(await e.embedQuery('ok'), hasLength(256));
      },
    );

    test(
      'a failing start throws EmbedderException and leaves it stopped',
      () async {
        final e = FakeEmbedder(failStart: true);
        await expectLater(e.start(), throwsA(isA<EmbedderException>()));
        expect(e.isRunning, isFalse);
      },
    );

    test('the exception message carries no input text', () async {
      final e = FakeEmbedder(failWhen: (_) => true);
      await e.start();
      try {
        await e.embedQuery('segreto personale');
        fail('expected EmbedderException');
      } on EmbedderException catch (error) {
        expect(error.toString(), isNot(contains('segreto')));
      }
    });
  });
}
