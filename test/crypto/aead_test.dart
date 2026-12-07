import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/crypto/aead.dart';
import 'package:nikki/crypto/errors.dart';

void main() {
  final key = Uint8List(32)..fillRange(0, 32, 7);
  Uint8List pt(String s) => Uint8List.fromList(utf8.encode(s));

  test('seal layout is nonce||ct||mac', () async {
    final s = await seal(key: key, plaintext: pt('hello'), aad: 'a');
    expect(s.length, 24 + 5 + 16);
  });
  test('round trip', () async {
    final s = await seal(key: key, plaintext: pt('hello'), aad: 'a');
    final p = await open(key: key, sealed: s, aad: 'a');
    expect(utf8.decode(p), 'hello');
  });
  test('two seals of same plaintext differ (random nonce)', () async {
    final a = await seal(key: key, plaintext: pt('hello'), aad: 'a');
    final b = await seal(key: key, plaintext: pt('hello'), aad: 'a');
    expect(a, isNot(equals(b)));
  });
  test('wrong aad throws DecryptionFailed', () async {
    final s = await seal(key: key, plaintext: pt('hello'), aad: 'a');
    expect(
      open(key: key, sealed: s, aad: 'b'),
      throwsA(isA<DecryptionFailed>()),
    );
  });
  test('flipped ciphertext byte throws DecryptionFailed', () async {
    final s = await seal(key: key, plaintext: pt('hello'), aad: 'a');
    s[24] ^= 1;
    expect(
      open(key: key, sealed: s, aad: 'a'),
      throwsA(isA<DecryptionFailed>()),
    );
  });
  test('flipped MAC byte throws DecryptionFailed', () async {
    final s = await seal(key: key, plaintext: pt('hello'), aad: 'a');
    s[30] ^= 1;
    expect(
      open(key: key, sealed: s, aad: 'a'),
      throwsA(isA<DecryptionFailed>()),
    );
  });
  test('flipped nonce byte throws DecryptionFailed', () async {
    final s = await seal(key: key, plaintext: pt('hello'), aad: 'a');
    s[0] ^= 1;
    expect(
      open(key: key, sealed: s, aad: 'a'),
      throwsA(isA<DecryptionFailed>()),
    );
  });
  test('wrong key throws DecryptionFailed', () async {
    final s = await seal(key: key, plaintext: pt('hello'), aad: 'a');
    final other = Uint8List(32)..fillRange(0, 32, 8);
    expect(
      open(key: other, sealed: s, aad: 'a'),
      throwsA(isA<DecryptionFailed>()),
    );
  });
  test('input shorter than 40 bytes throws DecryptionFailed', () async {
    expect(
      open(key: key, sealed: Uint8List(39), aad: 'a'),
      throwsA(isA<DecryptionFailed>()),
    );
  });
}
