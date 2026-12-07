import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'errors.dart';
import 'random.dart';

const _nonceLength = 24;
const _macLength = 16;

final _cipher = Xchacha20.poly1305Aead();

/// Encrypts [plaintext] with XChaCha20-Poly1305.
/// Output layout: nonce(24) || ciphertext || mac(16).
Future<Uint8List> seal({
  required Uint8List key,
  required Uint8List plaintext,
  required String aad,
}) async {
  final box = await _cipher.encrypt(
    plaintext,
    secretKey: SecretKey(key),
    nonce: randomBytes(_nonceLength),
    aad: utf8.encode(aad),
  );
  return Uint8List.fromList(box.concatenation());
}

/// Decrypts data produced by [seal]. Throws [DecryptionFailed] on a MAC
/// failure or when [sealed] is too short.
Future<Uint8List> open({
  required Uint8List key,
  required Uint8List sealed,
  required String aad,
}) async {
  if (sealed.length < _nonceLength + _macLength) {
    throw const DecryptionFailed();
  }
  try {
    final box = SecretBox.fromConcatenation(
      sealed,
      nonceLength: _nonceLength,
      macLength: _macLength,
    );
    final clear = await _cipher.decrypt(
      box,
      secretKey: SecretKey(key),
      aad: utf8.encode(aad),
    );
    return Uint8List.fromList(clear);
  } on SecretBoxAuthenticationError {
    throw const DecryptionFailed();
  }
}
