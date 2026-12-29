import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ai/vector_math.dart';

Float32List v(List<double> xs) => Float32List.fromList(xs);

double norm(Float32List x) {
  var s = 0.0;
  for (final e in x) {
    s += e * e;
  }
  return math.sqrt(s);
}

void main() {
  group('cosine', () {
    test('same direction is 1, opposite is -1, orthogonal is 0', () {
      expect(cosine(v([1, 2, 3]), v([2, 4, 6])), closeTo(1, 1e-6));
      expect(cosine(v([1, 2, 3]), v([-1, -2, -3])), closeTo(-1, 1e-6));
      expect(cosine(v([1, 0]), v([0, 5])), closeTo(0, 1e-9));
    });

    test('does not assume unit vectors', () {
      expect(cosine(v([3, 4]), v([4, 3])), closeTo(24 / 25, 1e-6));
    });

    test('a zero vector gives 0', () {
      expect(cosine(v([0, 0]), v([1, 1])), 0);
    });

    test('different lengths are rejected', () {
      expect(() => cosine(v([1, 2]), v([1, 2, 3])), throwsArgumentError);
    });
  });

  group('truncateNormalize', () {
    test('keeps the first dims and has unit length', () {
      final full = Float32List(768);
      for (var i = 0; i < full.length; i++) {
        full[i] = (i % 7) - 3.0;
      }
      final t = truncateNormalize(full);
      expect(t.length, 256);
      expect(norm(t), closeTo(1, 1e-5));
      final head = Float32List.sublistView(full, 0, 256);
      expect(cosine(t, head), closeTo(1, 1e-5));
    });

    test('custom dims', () {
      final t = truncateNormalize(v([3, 4, 100]), dims: 2);
      expect(t, [closeTo(0.6, 1e-6), closeTo(0.8, 1e-6)]);
    });

    test('a zero head stays zero instead of NaN', () {
      final t = truncateNormalize(v([0, 0, 1]), dims: 2);
      expect(t, [0, 0]);
    });

    test('a vector shorter than dims is rejected', () {
      expect(() => truncateNormalize(v([1, 2])), throwsArgumentError);
    });
  });
}
