import 'dart:convert';
import 'dart:typed_data';

import '../crypto/aead.dart';
import '../crypto/errors.dart';
import 'organizer.dart';

const _magic = [0x4e, 0x49, 0x4b, 0x4b]; // 'NIKK'
const _version = 0x01;
const _headerLength = 5;
const _aad = 'nikki-organizer:v1';

/// Encrypts [organizer] as `'NIKK' || 0x01 || seal(json)`.
Future<Uint8List> encodeOrganizer(Organizer organizer, Uint8List dek) async {
  final sealed = await seal(
    key: dek,
    plaintext: Uint8List.fromList(utf8.encode(jsonEncode(organizer.toJson()))),
    aad: _aad,
  );
  final out = Uint8List(_headerLength + sealed.length);
  out.setRange(0, 4, _magic);
  out[4] = _version;
  out.setRange(_headerLength, out.length, sealed);
  return out;
}

/// Decrypts an organizer file. Throws [DecryptionFailed] on a bad header, MAC,
/// or content that is not a supported organizer.
Future<Organizer> decodeOrganizer(Uint8List bytes, Uint8List dek) async {
  if (bytes.length < _headerLength) throw const DecryptionFailed();
  for (var i = 0; i < 4; i++) {
    if (bytes[i] != _magic[i]) throw const DecryptionFailed();
  }
  if (bytes[4] != _version) throw const DecryptionFailed();
  final plain = await open(
    key: dek,
    sealed: Uint8List.sublistView(bytes, _headerLength),
    aad: _aad,
  );
  try {
    return Organizer.fromJson(jsonDecode(utf8.decode(plain)) as Map);
  } catch (_) {
    throw const DecryptionFailed();
  }
}
