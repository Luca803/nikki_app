import 'dart:typed_data';

import '../organizer/tags.dart';
import 'theme_labels.dart';
import 'vector_math.dart';

/// The theme tags for a note from its chunk vectors (see theme_labels.dart
/// for the rule and its calibration). Each label scores its best chunk.
/// At most [maxAutoTags]; none when [wordCount] < [minWordsForAutoTags].
/// [means] and [thresholds] default to the shipped constants.
Set<ThemeTag> autoTags({
  required List<Float32List> noteChunks,
  required Map<ThemeTag, Float32List> labelVectors,
  required int wordCount,
  Map<ThemeTag, double> means = themeMeans,
  Map<ThemeTag, double> thresholds = themeThresholds,
}) {
  if (wordCount < minWordsForAutoTags || noteChunks.isEmpty) return {};
  final scores = <ThemeTag, double>{};
  for (final MapEntry(key: theme, value: label) in labelVectors.entries) {
    var best = double.negativeInfinity;
    for (final chunk in noteChunks) {
      final c = cosine(chunk, label);
      if (c > best) best = c;
    }
    scores[theme] = best - (means[theme] ?? 0);
  }
  if (scores.isEmpty) return {};
  final ranked = scores.keys.toList()
    ..sort((a, b) {
      final d = scores[b]!.compareTo(scores[a]!);
      return d != 0 ? d : a.index.compareTo(b.index);
    });
  final top = scores[ranked.first]!;
  return {
    for (final theme in ranked.take(maxAutoTags))
      if (top - scores[theme]! <= themeWithinTop &&
          scores[theme]! >= (thresholds[theme] ?? double.infinity))
        theme,
  };
}
