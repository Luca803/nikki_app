import 'dart:math' as math;
import 'dart:typed_data';

import '../organizer/tags.dart';
import 'theme_labels.dart';
import 'vector_math.dart';

/// The theme tags for a note from its chunk vectors (see theme_labels.dart
/// for the rule and its calibration). Each label scores its best chunk.
/// At most [maxAutoTags]; none when [wordCount] < [minWordsForAutoTags].
/// [means] and [thresholds] default to the shipped constants; no threshold
/// counts as lower than [themeThresholdFloor]. Zero or non-finite vectors
/// (chunks or labels) are ignored, so a note with only such chunks gets none.
Set<ThemeTag> autoTags({
  required List<Float32List> noteChunks,
  required Map<ThemeTag, Float32List> labelVectors,
  required int wordCount,
  Map<ThemeTag, double> means = themeMeans,
  Map<ThemeTag, double> thresholds = themeThresholds,
}) {
  if (wordCount < minWordsForAutoTags) return {};
  final chunks = noteChunks.where(_usable).toList();
  if (chunks.isEmpty) return {};
  final scores = <ThemeTag, double>{};
  for (final MapEntry(key: theme, value: label) in labelVectors.entries) {
    if (!_usable(label)) continue;
    var best = double.negativeInfinity;
    for (final chunk in chunks) {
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
          scores[theme]! >=
              math.max(
                thresholds[theme] ?? double.infinity,
                themeThresholdFloor,
              ))
        theme,
  };
}

/// A vector that can be compared: finite values, not all zero.
bool _usable(Float32List v) {
  var any = false;
  for (final x in v) {
    if (!x.isFinite) return false;
    if (x != 0) any = true;
  }
  return any;
}
