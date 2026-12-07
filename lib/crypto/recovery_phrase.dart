import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

import 'bip39_wordlist.dart';
import 'errors.dart';

const int _entropyBytes = 32;
const int _wordCount = 24;

final Map<String, int> _wordIndex = {
  for (var i = 0; i < bip39English.length; i++) bip39English[i]: i,
};

/// Lowercases [input], splits on any whitespace and drops empty items.
List<String> normalizePhrase(String input) => input
    .toLowerCase()
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .toList();

/// Encodes 32 bytes of entropy as a 24-word BIP39 phrase.
List<String> entropyToMnemonic(Uint8List entropy) {
  if (entropy.length != _entropyBytes) {
    throw ArgumentError.value(
        entropy.length, 'entropy.length', 'must be $_entropyBytes bytes');
  }
  final checksum = crypto.sha256.convert(entropy).bytes[0];
  final bits = Uint8List(_entropyBytes + 1)
    ..setRange(0, _entropyBytes, entropy)
    ..[_entropyBytes] = checksum;
  final words = <String>[];
  for (var i = 0; i < _wordCount; i++) {
    var index = 0;
    for (var b = 0; b < 11; b++) {
      final pos = i * 11 + b;
      final bit = (bits[pos >> 3] >> (7 - (pos & 7))) & 1;
      index = (index << 1) | bit;
    }
    words.add(bip39English[index]);
  }
  return words;
}

/// Decodes a 24-word phrase (already normalised) back to 32 bytes of entropy.
/// Checks, in order: word count, unknown word, checksum.
Uint8List mnemonicToEntropy(List<String> words) {
  if (words.length != _wordCount) {
    throw const InvalidRecoveryPhrase(RecoveryPhraseError.wrongWordCount);
  }
  final indices = <int>[];
  for (final w in words) {
    final idx = _wordIndex[w];
    if (idx == null) {
      throw InvalidRecoveryPhrase(RecoveryPhraseError.unknownWord, word: w);
    }
    indices.add(idx);
  }
  final bits = Uint8List(_entropyBytes + 1);
  for (var i = 0; i < _wordCount; i++) {
    for (var b = 0; b < 11; b++) {
      if ((indices[i] >> (10 - b)) & 1 == 1) {
        final pos = i * 11 + b;
        bits[pos >> 3] |= 1 << (7 - (pos & 7));
      }
    }
  }
  final entropy = Uint8List.fromList(bits.sublist(0, _entropyBytes));
  if (crypto.sha256.convert(entropy).bytes[0] != bits[_entropyBytes]) {
    throw const InvalidRecoveryPhrase(RecoveryPhraseError.badChecksum);
  }
  return entropy;
}
