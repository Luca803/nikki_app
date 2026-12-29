import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/crypto/aead.dart';
import 'package:nikki/crypto/errors.dart';
import 'package:nikki/crypto/random.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/notes/note_codec.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/organizer/organizer_codec.dart';

void main() {
  final dek = randomBytes(32);
  const noteId = '11111111-2222-4333-8444-555555555555';

  Organizer sample() {
    final o = Organizer.empty
        .setFavorite([noteId], true)
        .addAlbum(name: 'Viaggi', emoji: '🌊', color: 3);
    final tagged = o
        .addToAlbum(o.albums.first.id, [noteId])
        .addPersonalTag(name: 'Università');
    return tagged.addTag([noteId], tagged.personalTags.single.id);
  }

  final rejected = throwsA(isA<DecryptionFailed>());

  test('round trip', () async {
    final o = sample();
    final bytes = await encodeOrganizer(o, dek);
    expect(bytes.sublist(0, 5), [0x4e, 0x49, 0x4b, 0x4b, 0x01]);
    final back = await decodeOrganizer(bytes, dek);
    expect(back.toJson(), o.toJson());
  });

  test('a version 1 file decodes with empty tags', () async {
    final sealed = await seal(
      key: dek,
      plaintext: Uint8List.fromList(
        utf8.encode('{"version":1,"favorites":["a"],"albums":[]}'),
      ),
      aad: 'nikki-organizer:v1',
    );
    final back = await decodeOrganizer(
      Uint8List.fromList([0x4e, 0x49, 0x4b, 0x4b, 0x01, ...sealed]),
      dek,
    );
    expect(back.favorites, {'a'});
    expect(back.personalTags, isEmpty);
    expect(back.noteTags, isEmpty);
  });

  test('a flipped ciphertext byte is rejected', () async {
    final bytes = await encodeOrganizer(sample(), dek);
    bytes[bytes.length - 1] ^= 1;
    await expectLater(decodeOrganizer(bytes, dek), rejected);
  });

  test('bad header and wrong key are rejected', () async {
    final bytes = await encodeOrganizer(sample(), dek);
    final badMagic = Uint8List.fromList(bytes)..[0] = 0;
    final badVer = Uint8List.fromList(bytes)..[4] = 2;
    await expectLater(decodeOrganizer(badMagic, dek), rejected);
    await expectLater(decodeOrganizer(badVer, dek), rejected);
    await expectLater(decodeOrganizer(Uint8List(2), dek), rejected);
    await expectLater(decodeOrganizer(bytes, randomBytes(32)), rejected);
  });

  test('authentic but unsupported JSON is rejected', () async {
    for (final plain in ['not json', '[]', '{"version":3}']) {
      final sealed = await seal(
        key: dek,
        plaintext: Uint8List.fromList(utf8.encode(plain)),
        aad: 'nikki-organizer:v1',
      );
      final bytes = Uint8List.fromList([
        0x4e, 0x49, 0x4b, 0x4b, 0x01, ...sealed, //
      ]);
      await expectLater(decodeOrganizer(bytes, dek), rejected);
    }
  });

  test('a note file is rejected as organizer', () async {
    final bytes = await encodeNote(Note.create(), dek);
    await expectLater(decodeOrganizer(bytes, dek), rejected);
  });

  test('ciphertext does not contain names, tags or note id', () async {
    final bytes = await encodeOrganizer(sample(), dek);
    final haystack = latin1.decode(bytes);
    for (final secret in ['Viaggi', 'Università', noteId]) {
      expect(haystack.contains(latin1.decode(utf8.encode(secret))), false);
    }
  });
}
