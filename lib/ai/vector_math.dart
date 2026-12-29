import 'dart:math' as math;
import 'dart:typed_data';

/// Cosine similarity of [a] and [b]; 0 when either is the zero vector.
double cosine(Float32List a, Float32List b) {
  if (a.length != b.length) {
    throw ArgumentError('Vectors differ in length: ${a.length} vs ${b.length}');
  }
  var dot = 0.0, na = 0.0, nb = 0.0;
  for (var i = 0; i < a.length; i++) {
    final x = a[i], y = b[i];
    dot += x * y;
    na += x * x;
    nb += y * y;
  }
  if (na == 0 || nb == 0) return 0;
  return dot / math.sqrt(na * nb);
}

/// The first [dims] values of [v768] (Matryoshka truncation), L2-normalised.
/// A zero head stays zero.
Float32List truncateNormalize(Float32List v768, {int dims = 256}) {
  if (v768.length < dims) {
    throw ArgumentError('Vector has ${v768.length} values, need $dims');
  }
  var s = 0.0;
  for (var i = 0; i < dims; i++) {
    s += v768[i] * v768[i];
  }
  final out = Float32List(dims);
  if (s == 0) return out;
  final inv = 1 / math.sqrt(s);
  for (var i = 0; i < dims; i++) {
    out[i] = v768[i] * inv;
  }
  return out;
}
