import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/crypto/errors.dart';
import 'package:nikki/crypto/kdf.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/notes/note_repository.dart';
import 'package:nikki/util/atomic_file.dart';
import 'package:nikki/vault/secret_store.dart';
import 'package:nikki/vault/vault_file.dart';
import 'package:nikki/vault/vault_service.dart';

const testKdf = KdfParams(memoryKiB: 64, iterations: 1, parallelism: 1);

/// A valid 24-word phrase (all-zero entropy) that belongs to no test vault.
const otherPhrase =
    'abandon abandon abandon abandon abandon abandon abandon abandon '
    'abandon abandon abandon abandon abandon abandon abandon abandon '
    'abandon abandon abandon abandon abandon abandon abandon art';

void main() {
  late Directory root;
  late MemorySecretStore secrets;
  late DateTime clock;

  VaultService makeService({Directory? dir, SecretStore? store}) =>
      VaultService(
        root: dir ?? root,
        secrets: store ?? secrets,
        kdf: testKdf,
        nativeKdfAvailable: () async => true,
        now: () => clock,
      );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('nikki_vault_test');
    secrets = MemorySecretStore();
    clock = DateTime(2026, 12, 7, 10);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test(
    'create returns 24 words, unlocks, writes vault.json without the pin',
    () async {
      final v = makeService();
      expect(await v.exists(), false);
      final words = await v.create('482913');
      expect(words, hasLength(24));
      expect(v.isUnlocked, true);
      expect(v.dek, hasLength(32));
      expect(await v.exists(), true);

      final raw = await File('${root.path}/vault.json').readAsString();
      expect(raw.contains('482913'), false);
      expect(raw.contains(words.first), false);
      expect(raw.contains(base64.encode(v.dek)), false);
      final json = jsonDecode(raw) as Map<String, dynamic>;
      expect(json['version'], 1);
      expect(json['kdf'], testKdf.toJson());
      expect(base64.decode(json['saltPin'] as String), hasLength(16));
      for (final k in ['pinWrap', 'recoveryWrap', 'phraseWrap']) {
        expect(json[k], isA<String>());
      }
      expect(await secrets.read('nikki.device_secret'), isNotNull);
      expect(
        base64.decode((await secrets.read('nikki.device_secret'))!),
        hasLength(32),
      );
    },
  );

  test('lock then unlock with correct pin yields the same dek', () async {
    final v = makeService();
    await v.create('123456');
    final dek = Uint8List.fromList(v.dek);
    v.lock();
    expect(v.isUnlocked, false);

    final v2 = makeService();
    expect(await v2.unlock('123456'), isA<Unlocked>());
    expect(v2.dek, equals(dek));
  });

  test('unlock uses the kdf params stored in vault.json', () async {
    final v = makeService();
    await v.create('123456');
    final dek = Uint8List.fromList(v.dek);
    final other = VaultService(
      root: root,
      secrets: secrets,
      kdf: const KdfParams(memoryKiB: 128, iterations: 2, parallelism: 1),
      now: () => clock,
    );
    expect(await other.unlock('123456'), isA<Unlocked>());
    expect(other.dek, equals(dek));
  });

  test('wrong pin x4 -> WrongPin(retryAfter zero); 5th -> WrongPin(failures 5, 30s)', () async {
    final v = makeService();
    await v.create('123456');
    v.lock();
    for (var i = 1; i <= 4; i++) {
      final r = await v.unlock('999999');
      expect(r, isA<WrongPin>());
      r as WrongPin;
      expect(r.failures, i);
      expect(r.retryAfter, Duration.zero);
    }
    final r5 = await v.unlock('999999') as WrongPin;
    expect(r5.failures, 5);
    expect(r5.retryAfter, const Duration(seconds: 30));
    expect(v.isUnlocked, false);
    expect(await secrets.read('nikki.pin_failures'), '5');
    expect(
      DateTime.parse((await secrets.read('nikki.pin_locked_until'))!),
      clock.add(const Duration(seconds: 30)),
    );
  });

  test('during lockout even the correct pin returns LockedOut; '
      'after 30s it unlocks and resets failures', () async {
    final v = makeService();
    await v.create('123456');
    v.lock();
    for (var i = 0; i < 5; i++) {
      await v.unlock('000000');
    }
    final until = clock.add(const Duration(seconds: 30));

    clock = clock.add(const Duration(seconds: 29));
    final r = await v.unlock('123456');
    expect(r, isA<LockedOut>());
    expect((r as LockedOut).until, until);
    expect(v.isUnlocked, false);

    clock = clock.add(const Duration(seconds: 1));
    expect(await v.unlock('123456'), isA<Unlocked>());
    expect(v.isUnlocked, true);
    v.lock();

    final again = await v.unlock('000000') as WrongPin;
    expect(again.failures, 1);
    expect(again.retryAfter, Duration.zero);
  });

  test('vault.json copied to a device with another device secret cannot be unlocked', () async {
    final v = makeService();
    await v.create('123456');
    final otherRoot = await Directory.systemTemp.createTemp('nikki_vault_b');
    addTearDown(() => otherRoot.delete(recursive: true));
    await File('${root.path}/vault.json').copy('${otherRoot.path}/vault.json');

    final otherStore = MemorySecretStore();
    await otherStore.write(
      'nikki.device_secret',
      base64.encode(List.filled(32, 9)),
    );
    final v2 = makeService(dir: otherRoot, store: otherStore);
    final r = await v2.unlock('123456');
    expect(r, isA<WrongPin>());
    expect(v2.isUnlocked, false);
  });

  test(
    'recover with phrase sets new pin; old pin fails; dek unchanged',
    () async {
      final v = makeService();
      final words = await v.create('123456');
      final dek = Uint8List.fromList(v.dek);
      v.lock();
      // Some failures beforehand: recover must reset them.
      for (var i = 0; i < 5; i++) {
        await v.unlock('000000');
      }

      // Imperfectly typed phrase: uppercase, extra spaces, newline.
      final typed =
          '  ${words.take(12).join('  ').toUpperCase()}\n'
          '${words.skip(12).join(' ')} ';
      await v.recover(typed, '567856');
      expect(v.isUnlocked, true);
      expect(v.dek, equals(dek));
      expect(await secrets.read('nikki.pin_failures'), anyOf(isNull, '0'));
      expect(await secrets.read('nikki.pin_locked_until'), isNull);

      v.lock();
      final old = await v.unlock('123456');
      expect(old, isA<WrongPin>());
      expect(await v.unlock('567856'), isA<Unlocked>());
      expect(v.dek, equals(dek));
      // The phrase wrap still works after recovery.
      expect(await v.revealPhrase('567856'), words);
    },
  );

  test(
    'recover with a different valid phrase throws WrongRecoveryPhrase',
    () async {
      final v = makeService();
      await v.create('123456');
      v.lock();
      await expectLater(
        v.recover(otherPhrase, '567856'),
        throwsA(isA<WrongRecoveryPhrase>()),
      );
      expect(v.isUnlocked, false);
      expect(await v.unlock('123456'), isA<Unlocked>());
    },
  );

  test('recover with an invalid phrase throws InvalidRecoveryPhrase', () async {
    final v = makeService();
    await v.create('123456');
    v.lock();
    await expectLater(
      v.recover('abandon abandon', '567856'),
      throwsA(
        isA<InvalidRecoveryPhrase>().having(
          (e) => e.reason,
          'reason',
          RecoveryPhraseError.wrongWordCount,
        ),
      ),
    );
  });

  test('changePin with wrong current pin throws IncorrectPin; '
      'with right one switches pins, dek unchanged', () async {
    final v = makeService();
    await v.create('123456');
    final dek = Uint8List.fromList(v.dek);

    await expectLater(
      v.changePin(currentPin: '000000', newPin: '567856'),
      throwsA(isA<IncorrectPin>()),
    );
    expect(await secrets.read('nikki.pin_failures'), '1');

    await v.changePin(currentPin: '123456', newPin: '567856');
    expect(await secrets.read('nikki.pin_failures'), anyOf(isNull, '0'));
    v.lock();
    expect(await v.unlock('123456'), isA<WrongPin>());
    expect(await v.unlock('567856'), isA<Unlocked>());
    expect(v.dek, equals(dek));
  });

  test('create, recover and changePin reject a 5-digit PIN', () async {
    final v = makeService();
    await expectLater(v.create('12345'), throwsArgumentError);
    final words = await v.create('123456');
    await expectLater(
      v.changePin(currentPin: '123456', newPin: '12345'),
      throwsArgumentError,
    );
    await expectLater(v.recover(words.join(' '), '12345'), throwsArgumentError);
    expect(await v.unlock('123456'), isA<Unlocked>());
  });

  test('changePin with an invalid new pin throws ArgumentError', () async {
    final v = makeService();
    await v.create('123456');
    await expectLater(
      v.changePin(currentPin: '123456', newPin: '12'),
      throwsArgumentError,
    );
    v.lock();
    expect(await v.unlock('123456'), isA<Unlocked>());
  });

  test('wrong pins in changePin and revealPhrase share the unlock counter '
      'and lockout', () async {
    final v = makeService();
    await v.create('123456');
    v.lock();
    for (var i = 0; i < 2; i++) {
      await v.unlock('000000');
    }
    for (var i = 0; i < 2; i++) {
      await expectLater(
        v.changePin(currentPin: '000000', newPin: '567856'),
        throwsA(isA<IncorrectPin>()),
      );
    }
    await expectLater(v.revealPhrase('000000'), throwsA(isA<IncorrectPin>()));
    expect(await secrets.read('nikki.pin_failures'), '5');
    // Locked out: even the correct pin is refused everywhere.
    await expectLater(v.revealPhrase('123456'), throwsA(isA<IncorrectPin>()));
    await expectLater(
      v.changePin(currentPin: '123456', newPin: '567856'),
      throwsA(isA<IncorrectPin>()),
    );
    expect(await v.unlock('123456'), isA<LockedOut>());
    expect(await secrets.read('nikki.pin_failures'), '5');

    clock = clock.add(const Duration(seconds: 30));
    expect(await v.revealPhrase('123456'), hasLength(24));
    expect(await secrets.read('nikki.pin_failures'), anyOf(isNull, '0'));
  });

  test('revealPhrase returns the words from create', () async {
    final v = makeService();
    final words = await v.create('123456');
    expect(await v.revealPhrase('123456'), words);
    v.lock();
    expect(await v.revealPhrase('123456'), words);
    expect(v.isUnlocked, false);
  });

  test('revealPhrase with a wrong pin throws IncorrectPin', () async {
    final v = makeService();
    await v.create('123456');
    await expectLater(v.revealPhrase('432156'), throwsA(isA<IncorrectPin>()));
    expect(await secrets.read('nikki.pin_failures'), '1');
  });

  test('verifyPin accepts the correct pin and keeps the lock state', () async {
    final v = makeService();
    await v.create('123456');
    await v.verifyPin('123456');
    expect(v.isUnlocked, true);
    v.lock();
    await v.verifyPin('123456');
    expect(v.isUnlocked, false);
    expect(await secrets.read('nikki.pin_failures'), anyOf(isNull, '0'));
  });

  test(
    'verifyPin with a wrong pin throws IncorrectPin and counts a failure',
    () async {
      final v = makeService();
      await v.create('123456');
      await expectLater(v.verifyPin('432156'), throwsA(isA<IncorrectPin>()));
      expect(await secrets.read('nikki.pin_failures'), '1');
      await v.verifyPin('123456');
      expect(await secrets.read('nikki.pin_failures'), anyOf(isNull, '0'));
    },
  );

  test('verifyPin during a lockout refuses even the correct pin', () async {
    final v = makeService();
    await v.create('123456');
    for (var i = 0; i < 5; i++) {
      await expectLater(v.verifyPin('000000'), throwsA(isA<IncorrectPin>()));
    }
    expect(await secrets.read('nikki.pin_failures'), '5');
    await expectLater(v.verifyPin('123456'), throwsA(isA<IncorrectPin>()));
    expect(await secrets.read('nikki.pin_failures'), '5');

    clock = clock.add(const Duration(seconds: 30));
    await v.verifyPin('123456');
    expect(await secrets.read('nikki.pin_failures'), anyOf(isNull, '0'));
  });

  test('readRemoteVault json has exactly keys version, recoveryWrap', () async {
    final v = makeService();
    await v.create('123456');
    v.lock();
    final remote = await v.readRemoteVault();
    final s = remote.toJsonString();
    final json = jsonDecode(s) as Map<String, dynamic>;
    expect(json.keys.toList(), ['version', 'recoveryWrap']);
    expect(json['version'], 1);
    final local = LocalVault.fromJson(
      jsonDecode(await File('${root.path}/vault.json').readAsString())
          as Map<String, dynamic>,
    );
    expect(
      base64.decode(json['recoveryWrap'] as String),
      equals(local.recoveryWrap),
    );
    final parsed = RemoteVault.parse(s);
    expect(parsed.version, 1);
    expect(parsed.recoveryWrap, equals(local.recoveryWrap));
  });

  test('RemoteVault.parse rejects malformed input', () {
    expect(() => RemoteVault.parse('not json'), throwsFormatException);
    expect(() => RemoteVault.parse('{"version":1}'), throwsFormatException);
    expect(() => RemoteVault.parse('[]'), throwsFormatException);
  });

  test('restore on a fresh root+store yields the original dek and unlocks with new pin', () async {
    final v = makeService();
    final words = await v.create('123456');
    final dek = Uint8List.fromList(v.dek);
    final remote = RemoteVault.parse(
      (await v.readRemoteVault()).toJsonString(),
    );

    final freshRoot = await Directory.systemTemp.createTemp('nikki_vault_r');
    addTearDown(() => freshRoot.delete(recursive: true));
    final freshStore = MemorySecretStore();
    final v2 = makeService(dir: freshRoot, store: freshStore);
    expect(await v2.exists(), false);
    await v2.restore(remote, words.join(' '), '246856');
    expect(v2.isUnlocked, true);
    expect(v2.dek, equals(dek));
    expect(await v2.exists(), true);
    expect(await freshStore.read('nikki.device_secret'), isNotNull);
    expect(
      await freshStore.read('nikki.device_secret'),
      isNot(await secrets.read('nikki.device_secret')),
    );

    v2.lock();
    expect(await v2.unlock('246856'), isA<Unlocked>());
    expect(v2.dek, equals(dek));
    expect(await v2.revealPhrase('246856'), words);
    expect(
      (await v2.readRemoteVault()).recoveryWrap,
      equals(remote.recoveryWrap),
    );
  });

  test(
    'restore overwrites a stale device secret and resets failures',
    () async {
      final v = makeService();
      final words = await v.create('123456');
      final dek = Uint8List.fromList(v.dek);
      final remote = await v.readRemoteVault();

      final freshRoot = await Directory.systemTemp.createTemp('nikki_vault_s');
      addTearDown(() => freshRoot.delete(recursive: true));
      final store = MemorySecretStore();
      await store.write(
        'nikki.device_secret',
        base64.encode(List.filled(32, 7)),
      );
      await store.write('nikki.pin_failures', '9');
      await store.write(
        'nikki.pin_locked_until',
        clock.add(const Duration(hours: 1)).toIso8601String(),
      );
      final v2 = makeService(dir: freshRoot, store: store);
      await v2.restore(remote, words.join(' '), '246856');
      expect(
        await store.read('nikki.device_secret'),
        isNot(base64.encode(List.filled(32, 7))),
      );
      expect(await store.read('nikki.pin_failures'), anyOf(isNull, '0'));
      expect(await store.read('nikki.pin_locked_until'), isNull);
      v2.lock();
      expect(await v2.unlock('246856'), isA<Unlocked>());
      expect(v2.dek, equals(dek));
    },
  );

  test(
    'restore with a wrong phrase throws WrongRecoveryPhrase and writes nothing',
    () async {
      final v = makeService();
      await v.create('123456');
      final remote = await v.readRemoteVault();
      final freshRoot = await Directory.systemTemp.createTemp('nikki_vault_w');
      addTearDown(() => freshRoot.delete(recursive: true));
      final v2 = makeService(dir: freshRoot, store: MemorySecretStore());
      await expectLater(
        v2.restore(remote, otherPhrase, '246856'),
        throwsA(isA<WrongRecoveryPhrase>()),
      );
      expect(await v2.exists(), false);
      expect(v2.isUnlocked, false);
    },
  );

  test('create with pin 123 throws ArgumentError', () async {
    final v = makeService();
    await expectLater(v.create('123'), throwsArgumentError);
    expect(await v.exists(), false);
    expect(v.isUnlocked, false);
  });

  test('lock zero-fills: dek getter throws StateError', () async {
    final v = makeService();
    expect(() => v.dek, throwsStateError);
    await v.create('123456');
    final held = v.dek;
    expect(held.any((b) => b != 0), true);
    v.lock();
    expect(held.every((b) => b == 0), true);
    expect(() => v.dek, throwsStateError);
    expect(v.isUnlocked, false);
  });

  group('lock() racing an in-flight operation keeps the vault locked', () {
    for (final delayed in [false, true]) {
      final when = delayed ? 'mid-derivation' : 'right after the call';
      test('unlock with correct pin, lock $when', () async {
        final v = makeService();
        await v.create('123456');
        v.lock();
        final pending = v.unlock('123456');
        if (delayed) await Future<void>.delayed(Duration.zero);
        v.lock();
        final r = await pending;
        expect(r, isA<UnlockCancelled>());
        expect(v.isUnlocked, false);
        expect(() => v.dek, throwsStateError);
        // A later unlock still works.
        expect(await v.unlock('123456'), isA<Unlocked>());
      });

      test('recover, lock $when', () async {
        final v = makeService();
        final words = await v.create('123456');
        v.lock();
        final pending = v.recover(words.join(' '), '567856');
        if (delayed) await Future<void>.delayed(Duration.zero);
        v.lock();
        await pending;
        expect(v.isUnlocked, false);
        expect(() => v.dek, throwsStateError);
        // The new pin was persisted.
        expect(await v.unlock('567856'), isA<Unlocked>());
      });
    }

    test('restore, lock right after the call', () async {
      final v = makeService();
      final words = await v.create('123456');
      final remote = await v.readRemoteVault();
      final freshRoot = await Directory.systemTemp.createTemp('nikki_vault_l');
      addTearDown(() => freshRoot.delete(recursive: true));
      final v2 = makeService(dir: freshRoot, store: MemorySecretStore());
      final pending = v2.restore(remote, words.join(' '), '246856');
      v2.lock();
      await pending;
      expect(v2.isUnlocked, false);
      expect(() => v2.dek, throwsStateError);
      expect(await v2.unlock('246856'), isA<Unlocked>());
    });

    test('create, lock right after the call', () async {
      final v = makeService();
      final pending = v.create('123456');
      v.lock();
      expect(await pending, hasLength(24));
      expect(v.isUnlocked, false);
      expect(() => v.dek, throwsStateError);
      expect(await v.unlock('123456'), isA<Unlocked>());
    });
  });

  test('LocalVault json round trip', () {
    final lv = LocalVault(
      version: 1,
      kdf: testKdf,
      saltPin: Uint8List.fromList(List.generate(16, (i) => i)),
      pinWrap: Uint8List.fromList([1, 2, 3]),
      recoveryWrap: Uint8List.fromList([4, 5]),
      phraseWrap: Uint8List.fromList([6]),
    );
    final back = LocalVault.fromJson(
      jsonDecode(jsonEncode(lv.toJson())) as Map<String, dynamic>,
    );
    expect(back.version, 1);
    expect(back.kdf.toJson(), testKdf.toJson());
    expect(back.saltPin, lv.saltPin);
    expect(back.pinWrap, lv.pinWrap);
    expect(back.recoveryWrap, lv.recoveryWrap);
    expect(back.phraseWrap, lv.phraseWrap);
  });

  test('MemorySecretStore read/write/delete', () async {
    final s = MemorySecretStore();
    expect(await s.read('nikki.x'), isNull);
    await s.write('nikki.x', 'a');
    expect(await s.read('nikki.x'), 'a');
    await s.delete('nikki.x');
    expect(await s.read('nikki.x'), isNull);
  });

  group('missing device secret', () {
    Future<VaultService> lockedWithoutSecret() async {
      final v = makeService();
      await v.create('123456');
      v.lock();
      await secrets.delete('nikki.device_secret');
      return v;
    }

    test('unlock returns DeviceSecretMissing, counts no failure and creates '
        'no secret', () async {
      final v = await lockedWithoutSecret();
      expect(await v.unlock('123456'), isA<DeviceSecretMissing>());
      expect(v.isUnlocked, false);
      expect(await secrets.read('nikki.device_secret'), isNull);
      expect(await secrets.read('nikki.pin_failures'), isNull);
    });

    test('changePin and revealPhrase throw DeviceSecretMissingError without '
        'creating a secret or counting a failure', () async {
      final v = await lockedWithoutSecret();
      await expectLater(
        v.changePin(currentPin: '123456', newPin: '567856'),
        throwsA(isA<DeviceSecretMissingError>()),
      );
      await expectLater(
        v.revealPhrase('123456'),
        throwsA(isA<DeviceSecretMissingError>()),
      );
      expect(await secrets.read('nikki.device_secret'), isNull);
      expect(await secrets.read('nikki.pin_failures'), isNull);
    });

    test('recover creates a new secret; the new PIN then unlocks', () async {
      final v = makeService();
      final words = await v.create('123456');
      v.lock();
      await secrets.delete('nikki.device_secret');
      await v.recover(words.join(' '), '567856');
      expect(await secrets.read('nikki.device_secret'), isNotNull);
      v.lock();
      expect(await v.unlock('567856'), isA<Unlocked>());
    });
  });

  group('KDF upgrade on unlock', () {
    const oldKdf = KdfParams(memoryKiB: 8, iterations: 1, parallelism: 1);
    const newKdf = KdfParams(memoryKiB: 16, iterations: 1, parallelism: 1);

    File vaultFile() => File('${root.path}/vault.json');
    Future<LocalVault> readVault() async => LocalVault.fromJson(
      jsonDecode(await vaultFile().readAsString()) as Map<String, dynamic>,
    );

    VaultService service(
      KdfParams kdf, {
      Future<void> Function(File, List<int>) writeFile = writeAtomic,
      bool native = true,
    }) => VaultService(
      root: root,
      secrets: secrets,
      kdf: kdf,
      nativeKdfAvailable: () async => native,
      now: () => clock,
      writeFile: writeFile,
    );

    /// Creates a vault at [oldKdf], locks it and returns its DEK.
    Future<Uint8List> oldVault() async {
      final v = service(oldKdf);
      await v.create('123456');
      final dek = Uint8List.fromList(v.dek);
      v.lock();
      return dek;
    }

    test('KdfParams has value equality', () {
      expect(
        const KdfParams(memoryKiB: 8, iterations: 1, parallelism: 1),
        equals(KdfParams.fromJson(oldKdf.toJson())),
      );
      expect(KdfParams.fromJson(oldKdf.toJson()).hashCode, oldKdf.hashCode);
      expect(oldKdf == newKdf, false);
      expect(
        oldKdf == const KdfParams(memoryKiB: 8, iterations: 2, parallelism: 1),
        false,
      );
    });

    test('standard parameters are 64 MiB, 3 passes, 1 lane', () {
      expect(
        KdfParams.standard,
        const KdfParams(memoryKiB: 65536, iterations: 3, parallelism: 1),
      );
    });

    test('unlock upgrades an old-parameter vault and keeps the DEK', () async {
      final v0 = service(oldKdf);
      await v0.create('123456');
      final dek = Uint8List.fromList(v0.dek);
      final note = Note(
        id: 'n1',
        title: 'Title',
        body: 'Body',
        entryDate: DateTime(2025, 3, 4),
        createdAt: DateTime.utc(2025, 3, 4, 8, 30),
        updatedAt: DateTime.utc(2025, 3, 5, 9, 15),
        deleted: false,
      );
      await NoteRepository(root: root, dek: () => v0.dek).save(note);
      v0.lock();
      final before = await readVault();
      expect(before.kdf, oldKdf);

      final v = service(newKdf);
      expect(await v.unlock('123456'), isA<Unlocked>());
      expect(v.dek, equals(dek));

      final after = await readVault();
      expect(after.kdf, newKdf);
      expect(after.saltPin, isNot(equals(before.saltPin)));
      expect(after.pinWrap, isNot(equals(before.pinWrap)));
      expect(after.recoveryWrap, equals(before.recoveryWrap));
      expect(after.phraseWrap, equals(before.phraseWrap));
      expect(after.version, before.version);

      final fresh = service(newKdf);
      expect(await fresh.unlock('123456'), isA<Unlocked>());
      expect(fresh.dek, equals(dek));
      final repo = NoteRepository(root: root, dek: () => fresh.dek);
      await repo.loadAll();
      expect(repo.unreadableIds, isEmpty);
      final got = repo.byId('n1')!;
      expect(got.title, note.title);
      expect(got.body, note.body);
      expect(got.entryDate, note.entryDate);
      expect(got.createdAt, note.createdAt);
      expect(got.updatedAt, note.updatedAt);
      expect(await fresh.revealPhrase('123456'), hasLength(24));
    });

    test('a 1.0 vault (19 MiB, 2 passes) upgrades to the standard '
        'parameters', () async {
      const kdf10 = KdfParams(memoryKiB: 19456, iterations: 2, parallelism: 1);
      final v0 = service(kdf10);
      final words = await v0.create('123456');
      final dek = Uint8List.fromList(v0.dek);
      v0.lock();
      final v = service(KdfParams.standard);
      expect(await v.unlock('123456'), isA<Unlocked>());
      expect(v.dek, equals(dek));
      expect((await readVault()).kdf, KdfParams.standard);
      v.lock();
      expect(await v.unlock('123456'), isA<Unlocked>());
      expect(v.dek, equals(dek));
      expect(await v.revealPhrase('123456'), words);
    });

    test('dartFallback parameters are the 1.0 ones: 19 MiB, 2 passes, '
        '1 lane', () {
      expect(
        KdfParams.dartFallback,
        const KdfParams(memoryKiB: 19456, iterations: 2, parallelism: 1),
      );
    });

    test('without native Argon2id, unlock does not upgrade', () async {
      final dek = await oldVault();
      final bytes = await vaultFile().readAsBytes();
      var writes = 0;
      final v = service(
        newKdf,
        native: false,
        writeFile: (file, data) async {
          writes++;
          await writeAtomic(file, data);
        },
      );
      expect(await v.unlock('123456'), isA<Unlocked>());
      expect(v.dek, equals(dek));
      expect(writes, 0);
      expect(await vaultFile().readAsBytes(), equals(bytes));
    });

    test('without native Argon2id, a vault at the current parameters is '
        'not rewritten (no downgrade on unlock)', () async {
      final v0 = service(newKdf);
      await v0.create('123456');
      v0.lock();
      final bytes = await vaultFile().readAsBytes();
      final v = service(newKdf, native: false);
      expect(await v.unlock('123456'), isA<Unlocked>());
      expect(await vaultFile().readAsBytes(), equals(bytes));
    });

    test('without native Argon2id, create, changePin and recover write '
        'dartFallback parameters', () async {
      final v = service(KdfParams.standard, native: false);
      final words = await v.create('123456');
      final dek = Uint8List.fromList(v.dek);
      expect((await readVault()).kdf, KdfParams.dartFallback);

      // Move to the current parameters, then check each writer again.
      v.lock();
      final native = service(newKdf);
      await native.recover(words.join(' '), '123456');
      expect((await readVault()).kdf, newKdf);

      await v.changePin(currentPin: '123456', newPin: '654321');
      expect((await readVault()).kdf, KdfParams.dartFallback);

      await native.recover(words.join(' '), '123456');
      expect((await readVault()).kdf, newKdf);
      await v.recover(words.join(' '), '111111');
      expect((await readVault()).kdf, KdfParams.dartFallback);
      v.lock();
      expect(await v.unlock('111111'), isA<Unlocked>());
      expect(v.dek, equals(dek));

      final remote = await v.readRemoteVault();
      final root2 = await Directory.systemTemp.createTemp('nikki_vault_test');
      addTearDown(() => root2.delete(recursive: true));
      final v2 = VaultService(
        root: root2,
        secrets: MemorySecretStore(),
        nativeKdfAvailable: () async => false,
        now: () => clock,
      );
      await v2.restore(remote, words.join(' '), '222222');
      final restored = LocalVault.fromJson(
        jsonDecode(await File('${root2.path}/vault.json').readAsString())
            as Map<String, dynamic>,
      );
      expect(restored.kdf, KdfParams.dartFallback);
      expect(v2.dek, equals(dek));
    });

    test(
      'with native Argon2id, create writes the service parameters',
      () async {
        final v = service(newKdf);
        await v.create('123456');
        expect((await readVault()).kdf, newKdf);
      },
    );

    test('wrong PIN does not upgrade', () async {
      await oldVault();
      final bytes = await vaultFile().readAsBytes();
      final v = service(newKdf);
      expect(await v.unlock('999999'), isA<WrongPin>());
      expect(await vaultFile().readAsBytes(), equals(bytes));
      expect(await secrets.read('nikki.pin_failures'), '1');
    });

    test('failed upgrade write still unlocks; next unlock retries', () async {
      final dek = await oldVault();
      final bytes = await vaultFile().readAsBytes();
      var fail = true;
      var writes = 0;
      final v = service(
        newKdf,
        writeFile: (file, data) async {
          writes++;
          if (fail) throw const FileSystemException('disk full');
          await writeAtomic(file, data);
        },
      );
      expect(await v.unlock('123456'), isA<Unlocked>());
      expect(v.dek, equals(dek));
      expect(writes, 1);
      expect(await vaultFile().readAsBytes(), equals(bytes));
      expect(await secrets.read('nikki.pin_failures'), isNull);

      v.lock();
      fail = false;
      expect(await v.unlock('123456'), isA<Unlocked>());
      expect(v.dek, equals(dek));
      expect(writes, 2);
      expect((await readVault()).kdf, newKdf);
    });

    test('vault already at current params is not rewritten', () async {
      await oldVault();
      final bytes = await vaultFile().readAsBytes();
      final mtime = await vaultFile().lastModified();
      var writes = 0;
      final v = service(
        oldKdf,
        writeFile: (file, data) async {
          writes++;
          await writeAtomic(file, data);
        },
      );
      expect(await v.unlock('123456'), isA<Unlocked>());
      expect(writes, 0);
      expect(await vaultFile().readAsBytes(), equals(bytes));
      expect(await vaultFile().lastModified(), mtime);
    });

    for (final writeSucceeds in [true, false]) {
      test('lock during upgrade returns UnlockCancelled; file valid '
          '(write ${writeSucceeds ? 'succeeds' : 'fails'})', () async {
        final dek = await oldVault();
        late VaultService v;
        v = service(
          newKdf,
          writeFile: (file, data) async {
            v.lock();
            if (!writeSucceeds) throw const FileSystemException('disk full');
            await writeAtomic(file, data);
          },
        );
        expect(await v.unlock('123456'), isA<UnlockCancelled>());
        expect(v.isUnlocked, false);
        expect(() => v.dek, throwsStateError);
        expect((await readVault()).kdf, writeSucceeds ? newKdf : oldKdf);

        final fresh = service(newKdf);
        expect(await fresh.unlock('123456'), isA<Unlocked>());
        expect(fresh.dek, equals(dek));
      });
    }
  });
}
