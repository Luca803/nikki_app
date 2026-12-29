// Quality check on the invented spike corpus (60 notes, 22 concept queries),
// with the vectors the host model produced, cut to 256 dims and rounded.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ai/auto_tagger.dart';
import 'package:nikki/ai/semantic_merge.dart';
import 'package:nikki/ai/theme_labels.dart';
import 'package:nikki/ai/vector_math.dart';
import 'package:nikki/organizer/tags.dart';

void main() {
  final data = jsonDecode(
    File('test/fixtures/ai/spike_dataset.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final raw = jsonDecode(
    File('test/fixtures/ai/spike_embeddings_256.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  Float32List vec(String key) => truncateNormalize(
    Float32List.fromList([
      for (final x in raw[key] as List) (x as num).toDouble(),
    ]),
  );

  final notes = (data['notes'] as List).cast<Map<String, dynamic>>();
  final noteVectors = {
    for (final n in notes) n['id'] as String: [vec('doc:${n['id']}')],
  };

  test('the fixture labels use the runtime label prompt', () {
    expect(data['labelKeyPrefix'], 'lab:desc:query:');
    expect(data['noteKeyPrefix'], 'doc:');
    expect(themeLabelPromptPrefix, 'task: search result | query: ');
    expect(themeLabelInput(ThemeTag.sonno), startsWith(themeLabelPromptPrefix));
  });

  test('theme F1 on the spike corpus is at least 0.55', () {
    final labels = {
      for (final t in ThemeTag.values)
        t: vec('${data['labelKeyPrefix']}${t.id.replaceAll('_', ' ')}'),
    };
    var tp = 0, fp = 0, fn = 0;
    for (final n in notes) {
      final gold = {
        for (final id in (n['themes'] as List).cast<String>())
          ThemeTag.fromId(id)!,
      };
      final pred = autoTags(
        noteChunks: noteVectors[n['id']]!,
        labelVectors: labels,
        wordCount: n['words'] as int,
      );
      expect(pred.length, lessThanOrEqualTo(3));
      tp += pred.intersection(gold).length;
      fp += pred.difference(gold).length;
      fn += gold.difference(pred).length;
    }
    final f1 = 2 * tp / (2 * tp + fp + fn);
    // ignore: avoid_print
    print('theme F1 ${f1.toStringAsFixed(3)} (tp $tp fp $fp fn $fn)');
    expect(f1, greaterThanOrEqualTo(0.55));
  });

  test('search hit@3 on the concept queries is at least 0.7', () {
    final queries = (data['queries'] as List).cast<Map<String, dynamic>>();
    var hit1 = 0, hit3 = 0;
    for (final q in queries) {
      final expected = (q['expected'] as List).cast<String>().toSet();
      final r = semanticResults(
        index: noteVectors,
        query: vec(q['key'] as String),
        exclude: const {},
        passesFilters: (_) => true,
      );
      if (r.isNotEmpty && expected.contains(r.first)) hit1++;
      if (r.take(3).any(expected.contains)) hit3++;
    }
    // ignore: avoid_print
    print(
      'hit@1 ${(hit1 / queries.length).toStringAsFixed(3)} '
      'hit@3 ${(hit3 / queries.length).toStringAsFixed(3)}',
    );
    expect(hit3 / queries.length, greaterThanOrEqualTo(0.7));
  });
}
