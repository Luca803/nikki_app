import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import 'argon2_native.dart';

/// An Argon2id implementation: 32 bytes from [password] and [salt].
typedef Argon2Fn = Future<Uint8List> Function(
  String password,
  Uint8List salt,
  KdfParams params,
);

/// Argon2id cost parameters.
class KdfParams {
  final int memoryKiB;
  final int iterations;
  final int parallelism;

  const KdfParams({
    required this.memoryKiB,
    required this.iterations,
    required this.parallelism,
  });

  /// 64 MiB, 3 passes, 1 lane, computed by libsodium. Vaults made with
  /// older parameters (1.0 used 19 MiB, 2 passes) are re-wrapped with these
  /// on the next correct PIN (see `VaultService.unlock`).
  static const standard = KdfParams(
    memoryKiB: 65536,
    iterations: 3,
    parallelism: 1,
  );

  /// 19 MiB, 2 passes, 1 lane: the parameters of 1.0. New PIN wraps use
  /// these instead of [standard] when libsodium is unavailable, because
  /// [standard] in pure Dart would make every unlock take several seconds.
  static const dartFallback = KdfParams(
    memoryKiB: 19456,
    iterations: 2,
    parallelism: 1,
  );

  @override
  bool operator ==(Object other) =>
      other is KdfParams &&
      other.memoryKiB == memoryKiB &&
      other.iterations == iterations &&
      other.parallelism == parallelism;

  @override
  int get hashCode => Object.hash(memoryKiB, iterations, parallelism);

  @override
  String toString() =>
      'KdfParams(memoryKiB: $memoryKiB, iterations: $iterations, '
      'parallelism: $parallelism)';

  Map<String, dynamic> toJson() => {
    'memoryKiB': memoryKiB,
    'iterations': iterations,
    'parallelism': parallelism,
  };

  /// Parallelism must be 1: [argon2idNative] (libsodium) supports only one
  /// lane, and every vault so far was written with 1.
  factory KdfParams.fromJson(Map json) => KdfParams(
    memoryKiB: json['memoryKiB'] as int,
    iterations: json['iterations'] as int,
    parallelism: json['parallelism'] as int,
  );
}

/// Derives a 32-byte key from [password] and [salt] with Argon2id.
///
/// Uses libsodium ([argon2idNative]) and falls back to [argon2idDart] only
/// when libsodium cannot be loaded or initialised. Any other error, including
/// an unsupported [KdfParams.parallelism], is rethrown: both engines give the
/// same bytes, so there is never a reason to retry with the other one.
Future<Uint8List> argon2id(
  String password,
  Uint8List salt,
  KdfParams params, {
  SodiumLoader loadSodium = loadBundledSodium,
}) async {
  try {
    return await argon2idNative(password, salt, params, loadSodium: loadSodium);
  } on SodiumUnavailableException catch (e) {
    // Debug builds only; names the failure type, never inputs or outputs.
    assert(() {
      developer.log(
        'libsodium unavailable (${e.cause.runtimeType}); '
        'using Dart Argon2id',
        name: 'nikki.kdf',
      );
      return true;
    }());
    return argon2idDart(password, salt, params);
  }
}

/// Argon2id in pure Dart (package:cryptography), the engine of 1.0.
Future<Uint8List> argon2idDart(
  String password,
  Uint8List salt,
  KdfParams params,
) async {
  final algo = Argon2id(
    parallelism: params.parallelism,
    memory: params.memoryKiB,
    iterations: params.iterations,
    hashLength: 32,
  );
  final key = await algo.deriveKeyFromPassword(password: password, nonce: salt);
  return Uint8List.fromList(await key.extractBytes());
}

/// HKDF-SHA256 with an empty salt.
///
/// Always computed in pure Dart: the platform plugin's native HMAC rejects
/// the empty key that HKDF-Extract uses with an empty salt (RFC 5869).
Future<Uint8List> hkdfSha256(
  List<int> ikm,
  String info, {
  int length = 32,
}) async {
  final hkdf = DartHkdf(hmac: DartHmac(const DartSha256()), outputLength: length);
  final key = await hkdf.deriveKey(
    secretKey: SecretKey(ikm),
    nonce: const <int>[],
    info: utf8.encode(info),
  );
  return Uint8List.fromList(await key.extractBytes());
}
