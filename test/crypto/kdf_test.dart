import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/crypto/kdf.dart';

import 'argon2_kat.dart';

void main() {
  hkdfTests();
  const p = KdfParams(memoryKiB: 64, iterations: 1, parallelism: 1);
  final salt = Uint8List.fromList(List.generate(16, (i) => i));
  final salt2 = Uint8List.fromList(List.generate(16, (i) => i + 1));

  test('argon2id is deterministic and 32 bytes', () async {
    final a = await argon2id('1234', salt, p);
    final b = await argon2id('1234', salt, p);
    expect(a.length, 32);
    expect(a, equals(b));
  });
  test('argon2id differs by salt and by password', () async {
    final a = await argon2id('1234', salt, p);
    expect(await argon2id('1234', salt2, p), isNot(equals(a)));
    expect(await argon2id('12345', salt, p), isNot(equals(a)));
  });
  test('argon2idDart matches the pinned 1.0 known answer', () async {
    expect(toHex(await argon2idDart(katPassword, katSalt, katParams)), katHex);
  });
  test('argon2id falls back to Dart only when libsodium cannot load', () async {
    final out = await argon2id(
      '1234',
      salt,
      p,
      loadSodium: () => throw ArgumentError('no libsodium'),
    );
    expect(out, equals(await argon2idDart('1234', salt, p)));
  });
  test('argon2id does not fall back on other errors', () {
    const p2 = KdfParams(memoryKiB: 64, iterations: 1, parallelism: 2);
    expect(() => argon2id('1234', salt, p2), throwsArgumentError);
    expect(
      () => argon2id(
        '1234',
        salt,
        p2,
        loadSodium: () => throw ArgumentError('no libsodium'),
      ),
      throwsArgumentError,
    );
  });
  test('KdfParams json round trip', () {
    final j = p.toJson();
    expect(jsonEncode(j), '{"memoryKiB":64,"iterations":1,"parallelism":1}');
    final r = KdfParams.fromJson(j);
    expect(r.memoryKiB, 64);
    expect(r.iterations, 1);
    expect(r.parallelism, 1);
  });
  test('hkdf differs by info and is 32 bytes by default', () async {
    final ikm = List<int>.filled(32, 1);
    final a = await hkdfSha256(ikm, 'nikki-pin');
    final b = await hkdfSha256(ikm, 'nikki-recovery');
    expect(a.length, 32);
    expect(a, isNot(equals(b)));
  });
}

/// Stands in for the platform plugin (cryptography_flutter), whose native
/// HMAC rejects the empty key HKDF-Extract uses with an empty salt.
class _NoPlatformHmac extends DartCryptography {
  @override
  Hmac hmac(HashAlgorithm hashAlgorithm) =>
      throw StateError('platform HMAC must not be used');
}

void hkdfTests() {
  test('hkdfSha256 matches RFC 5869 test case 3 (empty salt and info)',
      () async {
    final okm = await hkdfSha256(List.filled(22, 0x0b), '', length: 42);
    expect(
      okm.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
      '8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d'
      '9d201395faa4b61a96c8',
    );
  });
  test('hkdfSha256 never uses the platform HMAC', () async {
    final saved = Cryptography.instance;
    Cryptography.instance = _NoPlatformHmac();
    addTearDown(() => Cryptography.instance = saved);
    expect((await hkdfSha256(List.filled(32, 1), 'nikki-recovery')).length, 32);
  });
}
