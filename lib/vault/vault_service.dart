import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../crypto/aead.dart';
import '../crypto/argon2_native.dart';
import '../crypto/errors.dart';
import '../crypto/kdf.dart';
import '../crypto/random.dart';
import '../crypto/recovery_phrase.dart';
import '../util/atomic_file.dart';
import 'pin_policy.dart';
import 'secret_store.dart';
import 'vault_file.dart';

const _kDeviceSecret = 'nikki.device_secret';
const _kPinFailures = 'nikki.pin_failures';
const _kPinLockedUntil = 'nikki.pin_locked_until';

const _aadPin = 'nikki-wrap:pin';
const _aadRecovery = 'nikki-wrap:recovery';
const _aadPhrase = 'nikki-wrap:phrase';

const _dekLength = 32;
const _entropyLength = 32;
const _saltLength = 16;
const _deviceSecretLength = 32;

/// Result of [VaultService.unlock].
sealed class UnlockResult {
  const UnlockResult();
}

class Unlocked extends UnlockResult {
  const Unlocked();
}

/// The PIN was wrong. [failures] is the consecutive failure count and
/// [retryAfter] the lockout now in force ([Duration.zero] if none).
class WrongPin extends UnlockResult {
  const WrongPin({required this.failures, required this.retryAfter});

  final int failures;
  final Duration retryAfter;
}

/// A lockout is in force; no PIN was checked.
class LockedOut extends UnlockResult {
  const LockedOut({required this.until});

  final DateTime until;
}

/// The PIN was correct, but [VaultService.lock] was called while the unlock
/// was in progress, so the vault stays locked. The failure counter is reset
/// as for a correct PIN.
class UnlockCancelled extends UnlockResult {
  const UnlockCancelled();
}

/// vault.json exists but this phone's device secret is gone (for example
/// after the Keystore was reset), so no PIN can open the vault. No PIN was
/// checked and no failure was counted; only the recovery phrase can help.
class DeviceSecretMissing extends UnlockResult {
  const DeviceSecretMissing();
}

/// Thrown by [VaultService.changePin] and [VaultService.revealPhrase] when the
/// device secret is missing (see [DeviceSecretMissing]).
class DeviceSecretMissingError implements Exception {
  const DeviceSecretMissingError();

  @override
  String toString() => 'DeviceSecretMissingError';
}

/// Thrown by [VaultService.changePin] and [VaultService.revealPhrase] when the
/// PIN is wrong or a lockout is in force.
class IncorrectPin implements Exception {
  const IncorrectPin();

  @override
  String toString() => 'IncorrectPin';
}

/// Thrown when a well-formed recovery phrase does not open this vault.
class WrongRecoveryPhrase implements Exception {
  const WrongRecoveryPhrase();

  @override
  String toString() => 'WrongRecoveryPhrase';
}

/// Owns the data-encryption key (DEK): creation, PIN and recovery-phrase
/// wrapping, PIN lockout, and restore from a remote vault.
class VaultService {
  VaultService({
    required this._root,
    required this._secrets,
    this._kdf = KdfParams.standard,
    this._fallbackKdf = KdfParams.dartFallback,
    this._nativeKdfAvailable = nativeArgon2Available,
    this._now = DateTime.now,
    this._writeFile = writeAtomic,
  });

  final Directory _root;
  final SecretStore _secrets;

  /// Parameters for new PIN wraps, and the target of the upgrade on unlock,
  /// when native Argon2id is available.
  final KdfParams _kdf;

  /// Parameters for new PIN wraps when native Argon2id is unavailable.
  final KdfParams _fallbackKdf;

  /// Whether libsodium's Argon2id can be used. Injectable for tests.
  final Future<bool> Function() _nativeKdfAvailable;
  final DateTime Function() _now;

  /// Writes vault.json. Always [writeAtomic] outside tests, which inject
  /// failures here.
  final Future<void> Function(File file, List<int> bytes) _writeFile;

  Uint8List? _dek;

  /// Bumped by [lock]. Operations that would set the DEK record it when
  /// called and give up the DEK if a [lock] happened in between.
  int _lockGeneration = 0;
  Future<void> _tail = Future.value();

  File get _file => File('${_root.path}${Platform.pathSeparator}vault.json');

  bool get isUnlocked => _dek != null;

  /// The DEK. Throws [StateError] while locked. The returned buffer is
  /// zero-filled by [lock].
  Uint8List get dek {
    final d = _dek;
    if (d == null) throw StateError('vault is locked');
    return d;
  }

  /// Zero-fills the DEK and drops it.
  ///
  /// Also cancels the unlocking effect of any create/unlock/recover/restore
  /// call already in flight: it completes its persistent writes but leaves
  /// the vault locked.
  void lock() {
    _lockGeneration++;
    _dek?.fillRange(0, _dek!.length, 0);
    _dek = null;
  }

  Future<bool> exists() => _file.exists();

  /// Creates a new vault protected by [pin]. Returns the 24-word recovery
  /// phrase and leaves the vault unlocked (unless [lock] is called before it
  /// completes). Throws [ArgumentError] on an invalid PIN.
  Future<List<String>> create(String pin) {
    final gen = _lockGeneration;
    return _serial(() async {
      _requireValidPin(pin, 'pin');
      final dek = randomBytes(_dekLength);
      final entropy = randomBytes(_entropyLength);
      try {
        final rk = await hkdfSha256(entropy, 'nikki-recovery');
        final Uint8List recoveryWrap;
        try {
          recoveryWrap = await seal(key: rk, plaintext: dek, aad: _aadRecovery);
        } finally {
          _wipe(rk);
        }
        final phraseWrap = await seal(
          key: dek,
          plaintext: entropy,
          aad: _aadPhrase,
        );
        final deviceSecret = await _deviceSecretOrCreate();
        await _writePinWrapped(
          dek: dek,
          pin: pin,
          deviceSecret: deviceSecret,
          recoveryWrap: recoveryWrap,
          phraseWrap: phraseWrap,
        );
        await _resetFailures();
        final words = entropyToMnemonic(entropy);
        _setDek(dek, gen);
        return words;
      } catch (_) {
        _wipe(dek);
        rethrow;
      } finally {
        _wipe(entropy);
      }
    });
  }

  /// Tries to unlock with [pin]. During a lockout returns [LockedOut]
  /// without checking the PIN. Returns [DeviceSecretMissing] (never creating
  /// a secret) if the device secret is gone. Returns [UnlockCancelled] if
  /// [lock] is called before the unlock completes.
  ///
  /// If vault.json was written with KDF parameters other than the service's,
  /// a correct PIN also re-wraps the same DEK under the current parameters
  /// with a fresh salt (notes are not touched), but only when native
  /// Argon2id is available: in pure Dart the current parameters would make
  /// every later unlock slow. A failed or skipped upgrade leaves the old
  /// vault.json in place and is retried on the next unlock.
  Future<UnlockResult> unlock(String pin) {
    final gen = _lockGeneration;
    return _serial(() async {
      final until = await _lockedUntil();
      if (until != null) return LockedOut(until: until);
      final vault = await _readLocal();
      final deviceSecret = await _readDeviceSecret();
      if (deviceSecret == null) return const DeviceSecretMissing();
      final dek = await _tryOpenPinWrap(vault, pin, deviceSecret);
      if (dek == null) {
        final failures = await _recordFailure();
        return WrongPin(failures: failures, retryAfter: lockoutFor(failures));
      }
      await _resetFailures();
      if (vault.kdf != _kdf) {
        await _upgradePinWrap(vault, dek, pin, deviceSecret);
      }
      return _setDek(dek, gen) ? const Unlocked() : const UnlockCancelled();
    });
  }

  /// "Forgot PIN": unwraps the DEK with the recovery phrase, sets [newPin],
  /// resets the failure counter and leaves the vault unlocked.
  /// Throws [InvalidRecoveryPhrase], [WrongRecoveryPhrase] or [ArgumentError]
  /// (invalid [newPin]).
  Future<void> recover(String phrase, String newPin) {
    final gen = _lockGeneration;
    return _serial(() async {
      _requireValidPin(newPin, 'newPin');
      final entropy = mnemonicToEntropy(normalizePhrase(phrase));
      try {
        final vault = await _readLocal();
        final dek = await _openRecoveryWrap(vault.recoveryWrap, entropy);
        try {
          // A lost device secret is replaced here: the phrase proves the
          // owner, and a new PIN wrap is written with the new secret.
          final deviceSecret = await _deviceSecretOrCreate();
          await _writePinWrapped(
            dek: dek,
            pin: newPin,
            deviceSecret: deviceSecret,
            recoveryWrap: vault.recoveryWrap,
            phraseWrap: vault.phraseWrap,
          );
          await _resetFailures();
        } catch (_) {
          _wipe(dek);
          rethrow;
        }
        _setDek(dek, gen);
      } finally {
        _wipe(entropy);
      }
    });
  }

  /// Re-wraps the DEK under [newPin]. Notes are not re-encrypted. A wrong
  /// [currentPin] counts as a failed attempt and throws [IncorrectPin], as
  /// does any call during a lockout. Throws [DeviceSecretMissingError] if
  /// the device secret is gone. Does not change the lock state.
  Future<void> changePin({
    required String currentPin,
    required String newPin,
  }) => _serial(() async {
    _requireValidPin(newPin, 'newPin');
    final (vault, dek, deviceSecret) = await _verifyPin(currentPin);
    try {
      await _writePinWrapped(
        dek: dek,
        pin: newPin,
        deviceSecret: deviceSecret,
        recoveryWrap: vault.recoveryWrap,
        phraseWrap: vault.phraseWrap,
      );
    } finally {
      _wipe(dek);
    }
  });

  /// Returns the recovery phrase. A wrong [pin] counts as a failed attempt
  /// and throws [IncorrectPin], as does any call during a lockout. Throws
  /// [DeviceSecretMissingError] if the device secret is gone. Does not
  /// change the lock state.
  Future<List<String>> revealPhrase(String pin) => _serial(() async {
    final (vault, dek, _) = await _verifyPin(pin);
    try {
      final entropy = await open(
        key: dek,
        sealed: vault.phraseWrap,
        aad: _aadPhrase,
      );
      try {
        return entropyToMnemonic(entropy);
      } finally {
        _wipe(entropy);
      }
    } finally {
      _wipe(dek);
    }
  });

  /// Checks [pin], for actions that need it again (such as exporting the
  /// notes). A wrong [pin] counts as a failed attempt and throws
  /// [IncorrectPin], as does any call during a lockout. Throws
  /// [DeviceSecretMissingError] if the device secret is gone. Does not
  /// change the lock state.
  Future<void> verifyPin(String pin) => _serial(() async {
    final (_, dek, _) = await _verifyPin(pin);
    _wipe(dek);
  });

  /// The remote copy of the vault, built from the local file. Needs no DEK.
  Future<RemoteVault> readRemoteVault() async {
    final vault = await _readLocal();
    return RemoteVault(recoveryWrap: vault.recoveryWrap);
  }

  /// Sets up this device from a remote vault: unwraps the DEK with the
  /// recovery phrase, creates a fresh device secret and PIN wrap, resets the
  /// failure counter and leaves the vault unlocked. Nothing is written if the
  /// phrase is wrong. Throws [InvalidRecoveryPhrase], [WrongRecoveryPhrase] or
  /// [ArgumentError] (invalid [newPin]).
  Future<void> restore(RemoteVault remote, String phrase, String newPin) {
    final gen = _lockGeneration;
    return _serial(() async {
      _requireValidPin(newPin, 'newPin');
      final entropy = mnemonicToEntropy(normalizePhrase(phrase));
      try {
        final dek = await _openRecoveryWrap(remote.recoveryWrap, entropy);
        try {
          final phraseWrap = await seal(
            key: dek,
            plaintext: entropy,
            aad: _aadPhrase,
          );
          final deviceSecret = randomBytes(_deviceSecretLength);
          await _secrets.write(_kDeviceSecret, base64.encode(deviceSecret));
          await _writePinWrapped(
            dek: dek,
            pin: newPin,
            deviceSecret: deviceSecret,
            recoveryWrap: Uint8List.fromList(remote.recoveryWrap),
            phraseWrap: phraseWrap,
          );
          await _resetFailures();
        } catch (_) {
          _wipe(dek);
          rethrow;
        }
        _setDek(dek, gen);
      } finally {
        _wipe(entropy);
      }
    });
  }

  // ---------------------------------------------------------------------------

  /// Runs [op] after every previously queued operation has finished, so
  /// concurrent calls cannot race on the failure counter or vault.json.
  Future<T> _serial<T>(Future<T> Function() op) {
    final result = _tail.then((_) => op());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Installs [dek] unless [lock] was called since [generation] was taken;
  /// in that case wipes [dek] and returns false.
  bool _setDek(Uint8List dek, int generation) {
    if (generation != _lockGeneration) {
      _wipe(dek);
      return false;
    }
    final old = _dek;
    if (old != null && !identical(old, dek)) _wipe(old);
    _dek = dek;
    return true;
  }

  static void _wipe(Uint8List bytes) => bytes.fillRange(0, bytes.length, 0);

  static void _requireValidPin(String pin, String name) {
    if (!isValidPin(pin)) {
      throw ArgumentError.value(
        '<redacted>',
        name,
        'must be at least $minPinLength digits',
      );
    }
  }

  Future<LocalVault> _readLocal() async {
    final raw = await _file.readAsString();
    return LocalVault.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  /// The stored device secret, or null if there is none. Never creates one.
  Future<Uint8List?> _readDeviceSecret() async {
    final stored = await _secrets.read(_kDeviceSecret);
    return stored == null ? null : base64.decode(stored);
  }

  /// Only for [create] and [recover], which write a new PIN wrap anyway.
  Future<Uint8List> _deviceSecretOrCreate() async {
    final stored = await _readDeviceSecret();
    if (stored != null) return stored;
    final fresh = randomBytes(_deviceSecretLength);
    await _secrets.write(_kDeviceSecret, base64.encode(fresh));
    return fresh;
  }

  /// PK = HKDF-SHA256(Argon2id(pin, salt) || deviceSecret, 'nikki-pin').
  static Future<Uint8List> _pinKey(
    String pin,
    Uint8List salt,
    KdfParams kdf,
    Uint8List deviceSecret,
  ) async {
    final stretched = await _argon2InIsolate(pin, salt, kdf);
    final ikm = Uint8List(stretched.length + deviceSecret.length)
      ..setRange(0, stretched.length, stretched)
      ..setRange(
        stretched.length,
        stretched.length + deviceSecret.length,
        deviceSecret,
      );
    try {
      return await hkdfSha256(ikm, 'nikki-pin');
    } finally {
      _wipe(stretched);
      _wipe(ikm);
    }
  }

  /// The KDF parameters for a new PIN wrap: [_kdf] with native Argon2id,
  /// else [_fallbackKdf].
  Future<KdfParams> _writeKdf() async =>
      await _nativeKdfAvailable() ? _kdf : _fallbackKdf;

  /// Writes a complete vault.json with a fresh salt and a PIN wrap of [dek]
  /// derived with [kdf] (default: [_writeKdf]).
  Future<void> _writePinWrapped({
    required Uint8List dek,
    required String pin,
    required Uint8List deviceSecret,
    required Uint8List recoveryWrap,
    required Uint8List phraseWrap,
    KdfParams? kdf,
  }) async {
    final params = kdf ?? await _writeKdf();
    final salt = randomBytes(_saltLength);
    final pk = await _pinKey(pin, salt, params, deviceSecret);
    final Uint8List pinWrap;
    try {
      pinWrap = await seal(key: pk, plaintext: dek, aad: _aadPin);
    } finally {
      _wipe(pk);
    }
    final vault = LocalVault(
      kdf: params,
      saltPin: salt,
      pinWrap: pinWrap,
      recoveryWrap: recoveryWrap,
      phraseWrap: phraseWrap,
    );
    await _root.create(recursive: true);
    await _writeFile(_file, utf8.encode(jsonEncode(vault.toJson())));
  }

  /// Re-wraps [dek] under [_kdf], keeping the recovery and phrase wraps of
  /// [vault]. Does nothing unless native Argon2id is available. Never
  /// throws: on any error the old vault.json stays (writes are atomic) and
  /// the next unlock tries again. Does not wipe or keep [dek].
  Future<void> _upgradePinWrap(
    LocalVault vault,
    Uint8List dek,
    String pin,
    Uint8List deviceSecret,
  ) async {
    try {
      if (!await _nativeKdfAvailable()) return;
      await _writePinWrapped(
        dek: dek,
        pin: pin,
        deviceSecret: deviceSecret,
        recoveryWrap: vault.recoveryWrap,
        phraseWrap: vault.phraseWrap,
        kdf: _kdf,
      );
    } catch (e) {
      // Deliberately ignored: the old PIN wrap still opens the vault. Debug
      // builds log the error type only.
      assert(() {
        developer.log(
          'PIN wrap upgrade failed (${e.runtimeType})',
          name: 'nikki.vault',
        );
        return true;
      }());
    }
  }

  /// Returns the DEK, or null if [pin] does not open the PIN wrap. Uses the
  /// KDF parameters stored in [vault].
  Future<Uint8List?> _tryOpenPinWrap(
    LocalVault vault,
    String pin,
    Uint8List deviceSecret,
  ) async {
    final pk = await _pinKey(pin, vault.saltPin, vault.kdf, deviceSecret);
    try {
      return await open(key: pk, sealed: vault.pinWrap, aad: _aadPin);
    } on DecryptionFailed {
      return null;
    } finally {
      _wipe(pk);
    }
  }

  /// Checks [pin] under the shared lockout and failure counter. Returns the
  /// vault, a fresh DEK copy the caller must wipe and the device secret.
  Future<(LocalVault, Uint8List, Uint8List)> _verifyPin(String pin) async {
    if (await _lockedUntil() != null) throw const IncorrectPin();
    final vault = await _readLocal();
    final deviceSecret = await _readDeviceSecret();
    if (deviceSecret == null) throw const DeviceSecretMissingError();
    final dek = await _tryOpenPinWrap(vault, pin, deviceSecret);
    if (dek == null) {
      await _recordFailure();
      throw const IncorrectPin();
    }
    await _resetFailures();
    return (vault, dek, deviceSecret);
  }

  Future<Uint8List> _openRecoveryWrap(
    Uint8List recoveryWrap,
    Uint8List entropy,
  ) async {
    final rk = await hkdfSha256(entropy, 'nikki-recovery');
    try {
      return await open(key: rk, sealed: recoveryWrap, aad: _aadRecovery);
    } on DecryptionFailed {
      throw const WrongRecoveryPhrase();
    } finally {
      _wipe(rk);
    }
  }

  /// The stored lockout end if it is still in the future, else null.
  Future<DateTime?> _lockedUntil() async {
    final raw = await _secrets.read(_kPinLockedUntil);
    if (raw == null) return null;
    final until = DateTime.tryParse(raw);
    if (until == null) return null;
    return _now().isBefore(until) ? until : null;
  }

  Future<int> _recordFailure() async {
    final raw = await _secrets.read(_kPinFailures);
    final failures = (int.tryParse(raw ?? '') ?? 0) + 1;
    await _secrets.write(_kPinFailures, '$failures');
    final delay = lockoutFor(failures);
    if (delay > Duration.zero) {
      await _secrets.write(
        _kPinLockedUntil,
        _now().add(delay).toIso8601String(),
      );
    }
    return failures;
  }

  Future<void> _resetFailures() async {
    await _secrets.delete(_kPinFailures);
    await _secrets.delete(_kPinLockedUntil);
  }
}

/// Runs Argon2id on a background isolate. Only plain values cross the
/// isolate boundary. [argon2id] loads libsodium inside the isolate (it is
/// resolved per isolate) and falls back to Dart only if it cannot load.
Future<Uint8List> _argon2InIsolate(String pin, Uint8List salt, KdfParams kdf) {
  final saltCopy = Uint8List.fromList(salt);
  final memoryKiB = kdf.memoryKiB;
  final iterations = kdf.iterations;
  final parallelism = kdf.parallelism;
  return Isolate.run(
    () => argon2id(
      pin,
      saltCopy,
      KdfParams(
        memoryKiB: memoryKiB,
        iterations: iterations,
        parallelism: parallelism,
      ),
    ),
  );
}
