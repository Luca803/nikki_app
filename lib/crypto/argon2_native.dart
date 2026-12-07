import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

// The FFI initialiser directly: the platform-neutral export is typed
// FutureOr, but on dart:ffi platforms init is synchronous.
import 'package:sodium/sodium.ffi.dart' show SodiumSumoInit;
import 'package:sodium/sodium_sumo.dart' hide SodiumSumoInit;

import 'kdf.dart';

/// Returns an initialised libsodium. Injectable so tests can simulate a
/// missing library.
typedef SodiumLoader = SodiumSumo Function();

/// libsodium could not be loaded or initialised on this device.
class SodiumUnavailableException implements Exception {
  final Object cause;

  const SodiumUnavailableException(this.cause);

  @override
  String toString() => 'SodiumUnavailableException: $cause';
}

/// The libsodium the sodium package builds and bundles with the app (native
/// assets). Works on any isolate: each call resolves the bundled library and
/// runs sodium_init, which is idempotent.
SodiumSumo loadBundledSodium() => SodiumSumoInit.init();

bool? _nativeArgon2Probed;

/// Whether [loadBundledSodium] works on a background isolate, where
/// `VaultService` runs Argon2id. Any failure counts as unavailable. The
/// answer is cached per isolate; the pending future is not shared, so a
/// caller in another zone (such as a widget test's fake clock) cannot block
/// the others.
Future<bool> nativeArgon2Available() async {
  final cached = _nativeArgon2Probed;
  if (cached != null) return cached;
  bool available;
  try {
    available = await Isolate.run(() {
      try {
        loadBundledSodium();
        return true;
      } on Object {
        return false;
      }
    });
  } on Object {
    available = false;
  }
  return _nativeArgon2Probed = available;
}

/// Argon2id through libsodium's crypto_pwhash (Argon2id v1.3, 32-byte
/// output, password as UTF-8 bytes). Byte-for-byte equal to [argon2idDart]
/// for parallelism 1, the only value libsodium supports.
///
/// Throws [ArgumentError] if `params.parallelism != 1` and
/// [SodiumUnavailableException] if libsodium cannot be loaded.
Future<Uint8List> argon2idNative(
  String password,
  Uint8List salt,
  KdfParams params, {
  SodiumLoader loadSodium = loadBundledSodium,
}) async {
  if (params.parallelism != 1) {
    throw ArgumentError.value(
      params.parallelism,
      'params.parallelism',
      'libsodium only supports parallelism 1',
    );
  }
  final SodiumSumo sodium;
  try {
    sodium = loadSodium();
  } on Object catch (e) {
    throw SodiumUnavailableException(e);
  }
  final key = sodium.crypto.pwhash.callStr(
    outLen: 32,
    password: password,
    passwordEncoding: utf8,
    salt: salt,
    opsLimit: params.iterations,
    memLimit: params.memoryKiB * 1024,
    alg: CryptoPwhashAlgorithm.argon2id13,
  );
  try {
    return key.extractBytes();
  } finally {
    key.dispose();
  }
}
