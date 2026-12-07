import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/crypto/bip39_wordlist.dart';
import 'package:nikki/crypto/errors.dart';
import 'package:nikki/crypto/recovery_phrase.dart';

void main() {
  test('wordlist has 2048 entries', () {
    expect(bip39English.length, 2048);
    expect(bip39English.first, 'abandon');
    expect(bip39English.last, 'zoo');
  });

  test('all-zero entropy', () {
    expect(entropyToMnemonic(Uint8List(32)).join(' '),
        '${List.filled(23, 'abandon').join(' ')} art');
  });
  test('0x7f entropy', () {
    final e = Uint8List(32)..fillRange(0, 32, 0x7f);
    expect(
        entropyToMnemonic(e).join(' '),
        'legal winner thank year wave sausage worth useful legal winner thank year '
        'wave sausage worth useful legal winner thank year wave sausage worth title');
  });
  test('all-0xff entropy', () {
    final e = Uint8List(32)..fillRange(0, 32, 0xff);
    expect(entropyToMnemonic(e).join(' '),
        '${List.filled(23, 'zoo').join(' ')} vote');
  });
  test('round trip on random entropy', () {
    final rnd = Random(42);
    for (var i = 0; i < 50; i++) {
      final e = Uint8List.fromList(List.generate(32, (_) => rnd.nextInt(256)));
      final words = entropyToMnemonic(e);
      expect(words.length, 24);
      expect(mnemonicToEntropy(words), e);
    }
  });
  test('entropy of wrong length throws ArgumentError', () {
    expect(() => entropyToMnemonic(Uint8List(16)), throwsArgumentError);
  });
  test('normalizePhrase handles case, newlines, extra spaces', () {
    expect(normalizePhrase('  Legal\nWINNER   thank\t'),
        ['legal', 'winner', 'thank']);
  });

  InvalidRecoveryPhrase catchInvalid(List<String> words) {
    try {
      mnemonicToEntropy(words);
    } on InvalidRecoveryPhrase catch (e) {
      return e;
    }
    fail('expected InvalidRecoveryPhrase');
  }

  test('23 words -> wrongWordCount', () {
    final e = catchInvalid(List.filled(23, 'abandon'));
    expect(e.reason, RecoveryPhraseError.wrongWordCount);
  });
  test('unknown word -> unknownWord with word set', () {
    final words = entropyToMnemonic(Uint8List(32));
    words[4] = 'nikki';
    final e = catchInvalid(words);
    expect(e.reason, RecoveryPhraseError.unknownWord);
    expect(e.word, 'nikki');
  });
  test('swapped words -> badChecksum', () {
    final words = [...List.filled(22, 'abandon'), 'art', 'abandon'];
    final e = catchInvalid(words);
    expect(e.reason, RecoveryPhraseError.badChecksum);
  });
}
