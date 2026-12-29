import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ai/semantic_merge.dart';

Float32List v(double x, double y) => Float32List.fromList([x, y]);

void main() {
  final query = v(1, 0);
  // cosines to the query: a 1.0 (2nd chunk), b 0.8, c 0.6, d 0.0
  final index = {
    'd': [v(0, 1)],
    'c': [v(0.6, 0.8)],
    'a': [v(0, 1), v(1, 0)],
    'b': [v(0.8, 0.6)],
    'empty': <Float32List>[],
  };

  List<String> run({
    Set<String> exclude = const {},
    bool Function(String)? filter,
    int limit = 20,
    double minSimilarity = -1,
  }) => semanticResults(
    index: index,
    query: query,
    exclude: exclude,
    passesFilters: filter ?? (_) => true,
    limit: limit,
    minSimilarity: minSimilarity,
  );

  test('ranks by the best chunk', () {
    expect(run(), ['a', 'b', 'c', 'd']);
  });

  test('drops notes already in the keyword results', () {
    expect(run(exclude: {'a', 'c'}), ['b', 'd']);
  });

  test('applies the filters', () {
    expect(run(filter: (id) => id != 'b'), ['a', 'c', 'd']);
  });

  test('applies the limit', () {
    expect(run(limit: 2), ['a', 'b']);
  });

  test('drops notes under the minimum similarity', () {
    expect(run(minSimilarity: 0.7), ['a', 'b']);
  });

  test('a zero or negative limit gives nothing', () {
    expect(run(limit: 0), isEmpty);
    expect(run(limit: -1), isEmpty);
  });

  test('equal scores are ordered by id', () {
    final r = semanticResults(
      index: {
        'z': [v(1, 0)],
        'm': [v(2, 0)],
      },
      query: query,
      exclude: const {},
      passesFilters: (_) => true,
    );
    expect(r, ['m', 'z']);
  });

  test('the default floor is the calibrated constant', () {
    expect(semanticMinSimilarity, 0.65);
    final r = semanticResults(
      index: {
        'far': [v(0.5, 0.866)],
        'near': [v(0.9, 0.1)],
      },
      query: query,
      exclude: const {},
      passesFilters: (_) => true,
    );
    expect(r, ['near']);
  });
}
