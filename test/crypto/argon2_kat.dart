import 'dart:typed_data';

import 'package:nikki/crypto/kdf.dart';

/// Known answer for Argon2id with the 1.0 default parameters, computed with
/// the pure-Dart engine of 1.0 (package:cryptography) before the native
/// engine existed, and cross-checked against libsodium 1.0.22
/// crypto_pwhash. Every existing diary depends on this staying equal.
const katPassword = '123456';
final katSalt = Uint8List.fromList(List.generate(16, (i) => i));
const katParams = KdfParams(memoryKiB: 19456, iterations: 2, parallelism: 1);
const katHex =
    'c8fa4438a9a3a0d8fa4547bff90291dc8eb77770a9928455152beba8ab3814db';

String toHex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
