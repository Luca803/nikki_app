import 'dart:convert';
import 'dart:typed_data';

import '../crypto/aead.dart';
import '../crypto/errors.dart';
import 'note.dart';

const _magic = [0x4e, 0x49, 0x4b, 0x4b]; // 'NIKK'
const _version = 0x01;
const _headerLength = 5;

String _aad(String id) => 'nikki-note:v1:$id';

/// Encrypts [note] as `'NIKK' || 0x01 || seal(json)`.
Future<Uint8List> encodeNote(Note note, Uint8List dek) async {
  final sealed = await seal(
    key: dek,
    plaintext: Uint8List.fromList(utf8.encode(jsonEncode(note.toJson()))),
    aad: _aad(note.id),
  );
  final out = Uint8List(_headerLength + sealed.length);
  out.setRange(0, 4, _magic);
  out[4] = _version;
  out.setRange(_headerLength, out.length, sealed);
  return out;
}

/// Decrypts a note file. Throws [DecryptionFailed] on a bad header, MAC, or
/// when the decoded id differs from [id].
Future<Note> decodeNote(Uint8List bytes, String id, Uint8List dek) async {
  if (bytes.length < _headerLength) throw const DecryptionFailed();
  for (var i = 0; i < 4; i++) {
    if (bytes[i] != _magic[i]) throw const DecryptionFailed();
  }
  if (bytes[4] != _version) throw const DecryptionFailed();
  final plain = await open(
    key: dek,
    sealed: Uint8List.sublistView(bytes, _headerLength),
    aad: _aad(id),
  );
  try {
    final note = Note.fromJson(jsonDecode(utf8.decode(plain)) as Map);
    if (note.id != id) throw const DecryptionFailed();
    return note;
  } on DecryptionFailed {
    rethrow;
  } catch (_) {
    throw const DecryptionFailed();
  }
}
