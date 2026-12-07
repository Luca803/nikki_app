import 'dart:math';
import 'dart:typed_data';

/// Returns [length] cryptographically secure random bytes.
Uint8List randomBytes(int length) {
  final rng = Random.secure();
  final out = Uint8List(length);
  for (var i = 0; i < length; i++) {
    out[i] = rng.nextInt(256);
  }
  return out;
}
