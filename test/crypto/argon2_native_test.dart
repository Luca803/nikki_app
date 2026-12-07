import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/crypto/argon2_native.dart';
import 'package:nikki/crypto/kdf.dart';
import 'package:sodium/sodium_sumo.dart';

import 'argon2_kat.dart';

/// The native engine must produce the same bytes as the Dart engine, or
/// existing diaries would no longer open.
void main() {
  // libsodium comes from the sodium package's build hook (native assets),
  // the same library the app ships. Skip rather than fail if it cannot be
  // built or loaded on this host.
  String? skip;
  try {
    SodiumSumoInit.init();
  } on Object catch (e) {
    skip = 'libsodium cannot be loaded on this host: $e';
  }

  test('native matches the pinned 1.0 known answer', () async {
    expect(
      toHex(await argon2idNative(katPassword, katSalt, katParams)),
      katHex,
    );
  }, skip: skip);

  test('native matches Dart for (65536 KiB, 3, 1)', () async {
    const p = KdfParams(memoryKiB: 65536, iterations: 3, parallelism: 1);
    expect(
      await argon2idNative(katPassword, katSalt, p),
      equals(await argon2idDart(katPassword, katSalt, p)),
    );
  }, skip: skip);

  test('native matches Dart for a non-ASCII password (UTF-8)', () async {
    const p = KdfParams(memoryKiB: 64, iterations: 1, parallelism: 1);
    final salt = Uint8List.fromList(List.filled(16, 7));
    expect(
      await argon2idNative('pïn€1234', salt, p),
      equals(await argon2idDart('pïn€1234', salt, p)),
    );
  }, skip: skip);

  test('argon2id uses libsodium inside Isolate.run', () async {
    final salt = Uint8List.fromList(katSalt);
    final out = await Isolate.run(
      () => argon2idNative(katPassword, salt, katParams),
    );
    expect(toHex(out), katHex);
    expect(
      toHex(await Isolate.run(() => argon2id(katPassword, salt, katParams))),
      katHex,
    );
  }, skip: skip);

  test('nativeArgon2Available reports true when libsodium loads', () async {
    expect(await nativeArgon2Available(), isTrue);
  }, skip: skip);

  test('native rejects parallelism other than 1', () {
    const p = KdfParams(memoryKiB: 64, iterations: 1, parallelism: 2);
    expect(() => argon2idNative(katPassword, katSalt, p), throwsArgumentError);
  });

  test('a loader failure is reported as SodiumUnavailableException', () {
    expect(
      () => argon2idNative(
        katPassword,
        katSalt,
        katParams,
        loadSodium: () => throw ArgumentError('no libsodium'),
      ),
      throwsA(isA<SodiumUnavailableException>()),
    );
  });
}
