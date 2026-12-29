import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../crypto/aead.dart';
import '../crypto/errors.dart';
import '../notes/note.dart';

const _magic = [0x4e, 0x49, 0x4b, 0x4b]; // 'NIKK'
const _version = 0x01;
const _headerLength = 5;
const _aad = 'nikki-semantic:v1';

/// The embeddings of the notes, as produced by one model.
class SemanticIndex {
  SemanticIndex({
    required this.modelId,
    required this.dims,
    required this.notes,
  });

  final String modelId;

  /// Length of every vector.
  final int dims;

  /// By note id.
  final Map<String, IndexedNote> notes;
}

class IndexedNote {
  IndexedNote({required this.contentHash, required this.chunks});

  /// [contentHashOf] the note the vectors were computed from.
  final String contentHash;

  /// One vector per chunk of the note.
  final List<Float32List> chunks;
}

/// Hex SHA-256 of title, NUL, body.
String contentHashOf(Note n) =>
    sha256.convert(utf8.encode('${n.title}\u0000${n.body}')).toString();

/// Encrypts [index] as `'NIKK' || 0x01 || seal(payload)`. The payload is the
/// header length (uint32), a JSON header, then the vectors as float32, in
/// header order; numbers are little-endian. [index] is read before the first
/// asynchronous gap, so later changes to it are not included.
Future<Uint8List> encodeSemanticIndex(
  SemanticIndex index,
  Uint8List dek,
) async {
  final sealed = await seal(key: dek, plaintext: _payload(index), aad: _aad);
  final out = Uint8List(_headerLength + sealed.length);
  out.setRange(0, 4, _magic);
  out[4] = _version;
  out.setRange(_headerLength, out.length, sealed);
  return out;
}

/// Decrypts an index file. Throws [DecryptionFailed] on a bad header, MAC, or
/// content that is not an index.
Future<SemanticIndex> decodeSemanticIndex(
  Uint8List bytes,
  Uint8List dek,
) async {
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
    return _parse(plain);
  } catch (_) {
    throw const DecryptionFailed();
  }
}

Uint8List _payload(SemanticIndex index) {
  var floats = 0;
  for (final note in index.notes.values) {
    for (final chunk in note.chunks) {
      if (chunk.length != index.dims) {
        throw ArgumentError('Vector of ${chunk.length}, not ${index.dims}');
      }
      floats += chunk.length;
    }
  }
  final header = utf8.encode(
    jsonEncode({
      'modelId': index.modelId,
      'dims': index.dims,
      'notes': [
        for (final MapEntry(key: id, value: note) in index.notes.entries)
          [id, note.contentHash, note.chunks.length],
      ],
    }),
  );
  final out = Uint8List(4 + header.length + floats * 4);
  final data = ByteData.sublistView(out);
  data.setUint32(0, header.length, Endian.little);
  out.setRange(4, 4 + header.length, header);
  var offset = 4 + header.length;
  for (final note in index.notes.values) {
    for (final chunk in note.chunks) {
      for (final value in chunk) {
        data.setFloat32(offset, value, Endian.little);
        offset += 4;
      }
    }
  }
  return out;
}

SemanticIndex _parse(Uint8List plain) {
  final data = ByteData.sublistView(plain);
  var offset = 4 + data.getUint32(0, Endian.little);
  final header =
      jsonDecode(utf8.decode(Uint8List.sublistView(plain, 4, offset))) as Map;
  final dims = header['dims'] as int;
  if (dims < 1) throw const FormatException('dims');
  Float32List vector() {
    final v = Float32List(dims);
    for (var i = 0; i < dims; i++, offset += 4) {
      v[i] = data.getFloat32(offset, Endian.little);
    }
    return v;
  }

  final notes = <String, IndexedNote>{};
  for (final note in header['notes'] as List) {
    final [id as String, hash as String, count as int] = note as List;
    notes[id] = IndexedNote(
      contentHash: hash,
      chunks: [for (var i = 0; i < count; i++) vector()],
    );
  }
  if (offset != plain.length) throw const FormatException('length');
  return SemanticIndex(
    modelId: header['modelId'] as String,
    dims: dims,
    notes: notes,
  );
}
