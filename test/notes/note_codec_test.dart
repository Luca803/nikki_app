import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/crypto/errors.dart';
import 'package:nikki/crypto/random.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/notes/note_codec.dart';

void main() {
  final dek = randomBytes(32);

  test('round trip; header NIKK + 0x01; plaintext not present', () async {
    final n = Note.create().copyWith(title: 'Hello', body: 'secret-body-xyz');
    final bytes = await encodeNote(n, dek);
    expect(bytes.sublist(0, 5), [0x4e, 0x49, 0x4b, 0x4b, 0x01]);
    expect(
      latin1.decode(bytes, allowInvalid: true).contains('secret-body-xyz'),
      false,
    );
    final back = await decodeNote(bytes, n.id, dek);
    expect(back.body, 'secret-body-xyz');
    expect(back.title, 'Hello');
  });

  test('decode with another id throws DecryptionFailed', () async {
    final n = Note.create();
    final bytes = await encodeNote(n, dek);
    expect(decodeNote(bytes, 'other', dek), throwsA(isA<DecryptionFailed>()));
  });

  test('bad magic, bad version, wrong key throw DecryptionFailed', () async {
    final n = Note.create();
    final bytes = await encodeNote(n, dek);
    final badMagic = Uint8List.fromList(bytes)..[0] = 0;
    final badVer = Uint8List.fromList(bytes)..[4] = 2;
    expect(decodeNote(badMagic, n.id, dek), throwsA(isA<DecryptionFailed>()));
    expect(decodeNote(badVer, n.id, dek), throwsA(isA<DecryptionFailed>()));
    expect(
      decodeNote(bytes, n.id, randomBytes(32)),
      throwsA(isA<DecryptionFailed>()),
    );
    expect(
      decodeNote(Uint8List(2), n.id, dek),
      throwsA(isA<DecryptionFailed>()),
    );
  });
}
