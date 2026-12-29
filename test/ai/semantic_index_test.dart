import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ai/semantic_index.dart';
import 'package:nikki/crypto/aead.dart';
import 'package:nikki/crypto/errors.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/notes/note_codec.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/organizer/organizer_codec.dart';

void main() {
  final dek = Uint8List.fromList(List.generate(32, (i) => i + 1));

  Note note() => Note.create().copyWith(
    title: 'Quarterly gardening plan',
    body: 'Plant the invented tomatoes.',
  );

  SemanticIndex sample(Note n) => SemanticIndex(
    modelId: 'model-a',
    dims: 3,
    notes: {
      n.id: IndexedNote(
        contentHash: contentHashOf(n),
        chunks: [
          Float32List.fromList([0.5, -0.25, 1]),
          Float32List.fromList([0, 0.125, -1]),
        ],
      ),
      'no-chunks': IndexedNote(contentHash: 'abc', chunks: []),
    },
  );

  bool contains(Uint8List haystack, List<int> needle) {
    for (var i = 0; i + needle.length <= haystack.length; i++) {
      var j = 0;
      while (j < needle.length && haystack[i + j] == needle[j]) {
        j++;
      }
      if (j == needle.length) return true;
    }
    return false;
  }

  test('contentHashOf is SHA-256 of title, NUL, body in hex', () {
    final n = Note.create().copyWith(title: 'a', body: 'b');
    // sha256 of the three bytes 61 00 62.
    expect(
      contentHashOf(n),
      '59b271ae1bbcb1d31d41929817f4b16fb439eb4f31520b5ad1d5ce98920a7138',
    );
    expect(
      contentHashOf(n),
      isNot(contentHashOf(n.copyWith(title: 'ab', body: ''))),
    );
  });

  test('round trip keeps model, dims, hashes and vectors', () async {
    final n = note();
    final decoded = await decodeSemanticIndex(
      await encodeSemanticIndex(sample(n), dek),
      dek,
    );
    expect(decoded.modelId, 'model-a');
    expect(decoded.dims, 3);
    expect(decoded.notes.keys, [n.id, 'no-chunks']);
    expect(decoded.notes[n.id]!.contentHash, contentHashOf(n));
    expect(decoded.notes[n.id]!.chunks, [
      [0.5, -0.25, 1],
      [0, 0.125, -1],
    ]);
    expect(decoded.notes['no-chunks']!.chunks, isEmpty);
  });

  test('envelope is NIKK, version 1, sealed with its own AAD', () async {
    final bytes = await encodeSemanticIndex(sample(note()), dek);
    expect(bytes.sublist(0, 5), [0x4e, 0x49, 0x4b, 0x4b, 0x01]);
    await open(
      key: dek,
      sealed: Uint8List.sublistView(bytes, 5),
      aad: 'nikki-semantic:v1',
    );
  });

  test(
    'tampering, a bad header, truncation or a wrong key are rejected',
    () async {
      final bytes = await encodeSemanticIndex(sample(note()), dek);
      Future<void> rejects(Uint8List b, [Uint8List? key]) => expectLater(
        decodeSemanticIndex(b, key ?? dek),
        throwsA(isA<DecryptionFailed>()),
      );
      for (final i in [0, 4, 5, bytes.length - 1, bytes.length ~/ 2]) {
        await rejects(Uint8List.fromList(bytes)..[i] ^= 1);
      }
      await rejects(Uint8List.sublistView(bytes, 0, 3));
      await rejects(bytes, Uint8List(32));
    },
  );

  test('an authentic but malformed payload is rejected', () async {
    final sealed = await seal(
      key: dek,
      plaintext: Uint8List.fromList(utf8.encode('garbage payload')),
      aad: 'nikki-semantic:v1',
    );
    await expectLater(
      decodeSemanticIndex(
        Uint8List.fromList([0x4e, 0x49, 0x4b, 0x4b, 1, ...sealed]),
        dek,
      ),
      throwsA(isA<DecryptionFailed>()),
    );
  });

  test('note and organizer files do not decode as an index', () async {
    await expectLater(
      decodeSemanticIndex(await encodeNote(note(), dek), dek),
      throwsA(isA<DecryptionFailed>()),
    );
    await expectLater(
      decodeSemanticIndex(await encodeOrganizer(Organizer.empty, dek), dek),
      throwsA(isA<DecryptionFailed>()),
    );
  });

  test('neither the file nor its payload holds note text', () async {
    final n = note();
    final bytes = await encodeSemanticIndex(sample(n), dek);
    final payload = await open(
      key: dek,
      sealed: Uint8List.sublistView(bytes, 5),
      aad: 'nikki-semantic:v1',
    );
    for (final text in [n.title, n.body]) {
      expect(contains(bytes, utf8.encode(text)), isFalse);
      expect(contains(payload, utf8.encode(text)), isFalse);
    }
    // The id is in the payload, so the search above does find what is there.
    expect(contains(payload, utf8.encode(n.id)), isTrue);
    expect(contains(bytes, utf8.encode(n.id)), isFalse);
  });
}
