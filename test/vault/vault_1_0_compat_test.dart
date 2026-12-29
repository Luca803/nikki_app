import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/crypto/kdf.dart';
import 'package:nikki/notes/note_repository.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/organizer/organizer_store.dart';
import 'package:nikki/vault/secret_store.dart';
import 'package:nikki/vault/vault_file.dart';
import 'package:nikki/vault/vault_service.dart';

/// A vault and note written by 1.0 itself (test/fixtures/vault_1_0) must
/// open with the same PIN and decode unchanged.
void main() {
  const fixture = 'test/fixtures/vault_1_0';
  const pin = '246810';
  const noteId = '3f2a9c1e-7b4d-4e8a-9c2f-1a6b5d8e0f42';
  const kdf10 = KdfParams(memoryKiB: 19456, iterations: 2, parallelism: 1);

  late Directory root;
  late MemorySecretStore secrets;
  late String phrase;

  File vaultFile() => File('${root.path}/vault.json');
  Future<LocalVault> readVault() async => LocalVault.fromJson(
    jsonDecode(await vaultFile().readAsString()) as Map<String, dynamic>,
  );

  VaultService service({required bool native}) => VaultService(
    root: root,
    secrets: secrets,
    nativeKdfAvailable: () async => native,
  );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('nikki_vault_1_0');
    await Directory('${root.path}/notes').create();
    await File('$fixture/vault.json').copy(vaultFile().path);
    await File('$fixture/notes/$noteId.nikki')
        .copy('${root.path}/notes/$noteId.nikki');
    secrets = MemorySecretStore();
    await secrets.write(
      'nikki.device_secret',
      (await File('$fixture/device_secret.b64').readAsString()).trim(),
    );
    phrase = (await File('$fixture/phrase.txt').readAsString()).trim();
  });

  tearDown(() => root.delete(recursive: true));

  Future<void> expectNote(VaultService v) async {
    final repo = NoteRepository(root: root, dek: () => v.dek);
    await repo.loadAll();
    expect(repo.unreadableIds, isEmpty);
    final note = repo.byId(noteId)!;
    expect(note.title, 'Prima nota');
    expect(
      note.body,
      'Città, perché, già: è così. Caffè ☕ e un fiore 🌸\nSeconda riga.',
    );
    expect(note.entryDate, DateTime(2026, 12, 1));
    expect(note.createdAt, DateTime.utc(2026, 12, 1, 8, 30, 15));
    expect(note.updatedAt, DateTime.utc(2026, 12, 1, 9, 45, 30));
    expect(note.deleted, false);
  }

  test('the fixture is a 1.0 vault', () async {
    expect((await readVault()).kdf, kdf10);
    expect(KdfParams.dartFallback, kdf10);
  });

  test('with native Argon2id: opens with the 1.0 PIN, upgrades the PIN '
      'wrap only, keeps every note and the phrase', () async {
    final before = await readVault();
    final noteBytes = await File('${root.path}/notes/$noteId.nikki')
        .readAsBytes();

    final v = service(native: true);
    expect(await v.unlock(pin), isA<Unlocked>());
    await expectNote(v);

    final after = await readVault();
    expect(after.version, before.version);
    expect(after.kdf, KdfParams.standard);
    expect(after.saltPin, isNot(equals(before.saltPin)));
    expect(after.recoveryWrap, equals(before.recoveryWrap));
    expect(after.phraseWrap, equals(before.phraseWrap));
    expect(
      await File('${root.path}/notes/$noteId.nikki').readAsBytes(),
      equals(noteBytes),
    );

    final fresh = service(native: true);
    expect(await fresh.unlock(pin), isA<Unlocked>());
    expect(fresh.dek, equals(v.dek));
    await expectNote(fresh);
    expect((await fresh.revealPhrase(pin)).join(' '), phrase);
  });

  test('without native Argon2id: opens with the 1.0 PIN and does not '
      'rewrite vault.json', () async {
    final bytes = await vaultFile().readAsBytes();
    final v = service(native: false);
    expect(await v.unlock(pin), isA<Unlocked>());
    await expectNote(v);
    expect(await vaultFile().readAsBytes(), equals(bytes));
    expect((await v.revealPhrase(pin)).join(' '), phrase);
  });

  test('the recovery phrase opens the 1.0 vault', () async {
    final v = service(native: true);
    await v.recover(phrase, '135790');
    await expectNote(v);
  });

  test('a 1.1 diary opens with all notes and an empty organizer', () async {
    final v = service(native: true);
    expect(await v.unlock(pin), isA<Unlocked>());
    await expectNote(v);
    final organizer = OrganizerStore(
      root: root,
      dek: () => v.dek,
      liveNoteIds: () => {noteId},
    );
    await organizer.load();
    expect(organizer.current, same(Organizer.empty));
    expect(
      await File('${root.path}/${OrganizerStore.fileName}').exists(),
      isFalse,
    );
  });
}
