import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ai/auto_tagger.dart';
import 'package:nikki/ai/theme_labels.dart';
import 'package:nikki/organizer/tags.dart';

/// Labels are unit basis vectors in 9-d; a chunk with components [a] has
/// cosine a[j] to label j (the 9th component pads it to unit length).
final labels = {
  for (final t in ThemeTag.values) t: Float32List(9)..[t.index] = 1,
};

Float32List chunk(Map<ThemeTag, double> a) {
  final v = Float32List(9);
  var s = 0.0;
  a.forEach((t, x) {
    v[t.index] = x;
    s += x * x;
  });
  v[8] = math.sqrt(1 - s);
  return v;
}

final zeroMeans = {for (final t in ThemeTag.values) t: 0.0};
final openThresholds = {for (final t in ThemeTag.values) t: -1.0};

Set<ThemeTag> tag(
  List<Float32List> chunks, {
  int wordCount = 50,
  Map<ThemeTag, double>? means,
  Map<ThemeTag, double>? thresholds,
}) => autoTags(
  noteChunks: chunks,
  labelVectors: labels,
  wordCount: wordCount,
  means: means ?? zeroMeans,
  thresholds: thresholds ?? openThresholds,
);

void main() {
  test('top-1 only when nothing else is within 0.02', () {
    expect(
      tag([
        chunk({ThemeTag.lavoro: 0.5, ThemeTag.stress: 0.47}),
      ]),
      {ThemeTag.lavoro},
    );
  });

  test('labels within 0.02 of the top are added', () {
    expect(
      tag([
        chunk({
          ThemeTag.lavoro: 0.5,
          ThemeTag.stress: 0.49,
          ThemeTag.sonno: 0.475,
        }),
      ]),
      {ThemeTag.lavoro, ThemeTag.stress},
    );
  });

  test('at most 3 tags', () {
    final t = tag([
      chunk({
        ThemeTag.lavoro: 0.40,
        ThemeTag.stress: 0.395,
        ThemeTag.sonno: 0.39,
        ThemeTag.salute: 0.385,
      }),
    ]);
    expect(t, {ThemeTag.lavoro, ThemeTag.stress, ThemeTag.sonno});
  });

  test("each label must reach its own threshold", () {
    final thresholds = {...openThresholds, ThemeTag.stress: 0.495};
    final c = chunk({ThemeTag.lavoro: 0.5, ThemeTag.stress: 0.49});
    expect(tag([c], thresholds: thresholds), {ThemeTag.lavoro});
    final high = {...openThresholds, ThemeTag.lavoro: 0.6};
    expect(tag([c], thresholds: high), {ThemeTag.stress});
    final none = {...high, ThemeTag.stress: 0.6};
    expect(tag([c], thresholds: none), isEmpty);
  });

  test(
    'the cap applies before thresholds: a 4th close label is not promoted',
    () {
      final thresholds = {...openThresholds, ThemeTag.stress: 0.9};
      final t = tag([
        chunk({
          ThemeTag.lavoro: 0.40,
          ThemeTag.stress: 0.395,
          ThemeTag.sonno: 0.39,
          ThemeTag.salute: 0.385,
        }),
      ], thresholds: thresholds);
      expect(t, {ThemeTag.lavoro, ThemeTag.sonno});
    },
  );

  test('every theme keeps a gate: scores under the floor are never tagged', () {
    // Top-1 with a -1 threshold, but only 0.01 above its mean.
    final means = {for (final t in ThemeTag.values) t: 0.49};
    final c = chunk({ThemeTag.lavoro: 0.5});
    expect(tag([c], means: means), isEmpty);
    expect(themeThresholdFloor, 0.02);
    for (final t in ThemeTag.values) {
      expect(themeThresholds[t], greaterThanOrEqualTo(themeThresholdFloor));
    }
  });

  test(
    'zero or non-finite vectors give no tags with the shipped constants',
    () {
      final realLabels = {
        for (final t in ThemeTag.values) t: Float32List(9)..[t.index] = 1,
      };
      Set<ThemeTag> shipped(List<Float32List> c) =>
          autoTags(noteChunks: c, labelVectors: realLabels, wordCount: 50);
      expect(shipped([Float32List(9)]), isEmpty);
      expect(shipped([Float32List(9)..[0] = double.nan]), isEmpty);
      expect(shipped([Float32List(9)..[0] = double.infinity]), isEmpty);
      // A bad chunk next to a good one is ignored.
      final good = chunk({ThemeTag.sonno: 0.9});
      expect(shipped([Float32List(9), good]), {ThemeTag.sonno});
      // A bad label vector is ignored.
      final badLabel = {...realLabels, ThemeTag.sonno: Float32List(9)};
      expect(
        autoTags(noteChunks: [good], labelVectors: badLabel, wordCount: 50),
        isNot(contains(ThemeTag.sonno)),
      );
    },
  );

  test('scores are centered by the per-label mean', () {
    final means = {...zeroMeans, ThemeTag.lavoro: 0.2};
    final c = chunk({ThemeTag.lavoro: 0.5, ThemeTag.stress: 0.4});
    expect(tag([c], means: means), {ThemeTag.stress});
  });

  test('a label scores its best chunk', () {
    final t = tag([
      chunk({ThemeTag.lavoro: 0.5, ThemeTag.amore: 0.1}),
      chunk({ThemeTag.lavoro: 0.1, ThemeTag.amore: 0.51}),
    ]);
    expect(t, {ThemeTag.amore, ThemeTag.lavoro});
  });

  test('no tags under 5 words', () {
    final c = chunk({ThemeTag.lavoro: 0.9});
    expect(tag([c], wordCount: 4), isEmpty);
    expect(tag([c], wordCount: 5), {ThemeTag.lavoro});
  });

  test('no chunks or no labels means no tags', () {
    expect(tag([]), isEmpty);
    expect(
      autoTags(
        noteChunks: [
          chunk({ThemeTag.lavoro: 0.9}),
        ],
        labelVectors: const {},
        wordCount: 50,
      ),
      isEmpty,
    );
  });

  test('shipped constants cover every theme', () {
    expect(themeMeans.keys.toSet(), ThemeTag.values.toSet());
    expect(themeThresholds.keys.toSet(), ThemeTag.values.toSet());
  });
}
