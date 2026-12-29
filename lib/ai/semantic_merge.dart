import 'dart:typed_data';

import 'vector_math.dart';

/// Floor for "By meaning" results, calibrated on the 22 spike concept queries
/// (256-d doc vectors, query prompt). The weakest expected note that makes
/// the top 3 scores about 0.675; 0.65 keeps hit@3 at 0.773 (hit@1 0.636) with
/// some margin, while dropping 20% of the other (non-expected) note pairs
/// (256/1285). At 0.68 hit@3 already falls to 0.727. Similarities of this
/// model are compressed (median query-note cosine 0.68), so the floor only
/// removes notes that are clearly off topic.
const semanticMinSimilarity = 0.65;

/// Note ids ranked by their best chunk's similarity to [query], best first
/// (ties by id). Skips ids in [exclude] (the keyword hits), ids failing
/// [passesFilters], notes without chunks and notes under [minSimilarity].
/// A [limit] of 0 or less gives no results.
List<String> semanticResults({
  required Map<String, List<Float32List>> index,
  required Float32List query,
  required Set<String> exclude,
  required bool Function(String id) passesFilters,
  int limit = 20,
  double minSimilarity = semanticMinSimilarity,
}) {
  if (limit <= 0) return const [];
  final scored = <(String, double)>[];
  for (final MapEntry(key: id, value: chunks) in index.entries) {
    if (chunks.isEmpty || exclude.contains(id) || !passesFilters(id)) continue;
    var best = double.negativeInfinity;
    for (final chunk in chunks) {
      final c = cosine(chunk, query);
      if (c > best) best = c;
    }
    if (best >= minSimilarity) scored.add((id, best));
  }
  scored.sort((a, b) {
    final d = b.$2.compareTo(a.$2);
    return d != 0 ? d : a.$1.compareTo(b.$1);
  });
  return [for (final (id, _) in scored.take(limit)) id];
}
