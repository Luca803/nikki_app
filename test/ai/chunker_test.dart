import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ai/chunker.dart';

int words(String s) =>
    s.trim().isEmpty ? 0 : s.trim().split(RegExp(r'\s+')).length;

/// Ten sentences of exactly ten words each: "s0w0 s0w1 ... s0w9."
String tenSentences() => List.generate(
  10,
  (s) => '${List.generate(10, (w) => 's${s}w$w').join(' ')}.',
).join(' ');

void main() {
  test('short text is one trimmed chunk', () {
    final chunks = chunkText(
      '  Oggi è stata una bella giornata.  ',
      tokenCount: words,
    );
    expect(chunks, ['Oggi è stata una bella giornata.']);
  });

  test('blank text has no chunks', () {
    expect(chunkText(' \n\n ', tokenCount: words), isEmpty);
  });

  test('long text splits at sentence ends, within the token limit', () {
    final chunks = chunkText(
      tenSentences(),
      tokenCount: words,
      maxTokens: 35,
      overlapTokens: 10,
    );
    expect(chunks.length, greaterThan(1));
    for (final c in chunks) {
      expect(words(c), lessThanOrEqualTo(35));
      expect(c, endsWith('.'));
      expect(c, matches(RegExp(r'^s\d+w0 ')));
    }
  });

  test('consecutive chunks overlap by whole sentences up to overlapTokens', () {
    final chunks = chunkText(
      tenSentences(),
      tokenCount: words,
      maxTokens: 35,
      overlapTokens: 10,
    );
    for (var i = 1; i < chunks.length; i++) {
      final prevLast = chunks[i - 1]
          .split(' ')
          .sublist(chunks[i - 1].split(' ').length - 10)
          .join(' ');
      expect(chunks[i], startsWith(prevLast));
    }
  });

  test('zero overlap means no shared sentence', () {
    final chunks = chunkText(
      tenSentences(),
      tokenCount: words,
      maxTokens: 30,
      overlapTokens: 0,
    );
    expect(chunks.length, 4);
    expect(chunks.join(' '), tenSentences());
  });

  test('every word is covered, in order', () {
    final chunks = chunkText(
      tenSentences(),
      tokenCount: words,
      maxTokens: 35,
      overlapTokens: 10,
    );
    final seen = <String>{};
    for (final c in chunks) {
      seen.addAll(c.split(' '));
    }
    expect(seen, tenSentences().split(' ').toSet());
  });

  test('paragraph breaks are boundaries even without punctuation', () {
    final para = List.generate(
      3,
      (p) => List.generate(8, (w) => 'p${p}w$w').join(' '),
    ).join('\n\n');
    final chunks = chunkText(
      para,
      tokenCount: words,
      maxTokens: 10,
      overlapTokens: 0,
    );
    expect(chunks, [
      for (var p = 0; p < 3; p++) List.generate(8, (w) => 'p${p}w$w').join(' '),
    ]);
  });

  test('an over-long sentence splits between words, never mid-word', () {
    final text = List.generate(25, (w) => 'parola$w').join(' ');
    final chunks = chunkText(
      text,
      tokenCount: words,
      maxTokens: 10,
      overlapTokens: 3,
    );
    expect(chunks.length, greaterThan(2));
    final vocab = text.split(' ').toSet();
    for (final c in chunks) {
      expect(words(c), lessThanOrEqualTo(10));
      expect(vocab.containsAll(c.split(' ')), isTrue);
    }
    expect(chunks.last, endsWith('parola24'));
  });

  test('keeps the original text of each chunk', () {
    const text = 'Prima frase qui.  Seconda frase\ncon a capo!   Terza? Sì.';
    final chunks = chunkText(
      text,
      tokenCount: words,
      maxTokens: 5,
      overlapTokens: 0,
    );
    expect(chunks, [
      'Prima frase qui.',
      'Seconda frase\ncon a capo!',
      'Terza? Sì.',
    ]);
  });

  group('hard limit', () {
    // About one token per character, like many CJK tokenizers.
    int chars(String s) => s.runes.length;

    test('text without spaces or punctuation splits by characters', () {
      final text = '日本語の文章' * 50; // 300 code points, no spaces
      final chunks = chunkText(
        text,
        tokenCount: chars,
        maxTokens: 40,
        overlapTokens: 0,
      );
      expect(chunks.length, greaterThan(1));
      for (final c in chunks) {
        expect(chars(c), lessThanOrEqualTo(40));
      }
      expect(chunks.join(), text);
    });

    test('CJK sentence ends are boundaries without a following space', () {
      const text = '今日は晴れ。明日は雨！明後日は？';
      final chunks = chunkText(
        text,
        tokenCount: chars,
        maxTokens: 7,
        overlapTokens: 0,
      );
      expect(chunks, ['今日は晴れ。', '明日は雨！', '明後日は？']);
    });

    test('a giant emoji word never splits a surrogate pair', () {
      final text = '😀' * 100; // 200 UTF-16 units
      final chunks = chunkText(
        text,
        tokenCount: chars,
        maxTokens: 9,
        overlapTokens: 2,
      );
      for (final c in chunks) {
        expect(chars(c), lessThanOrEqualTo(9));
        expect(c.runes.every((r) => r == 0x1F600), isTrue);
      }
      expect(chunks.first.runes.length, 9);
    });

    test('the real token count of every chunk is within the limit', () {
      // Counts whitespace too, so summed sentence counts would under-count.
      int withSpaces(String s) => s.split(RegExp(r'(?<=\s)|(?=\s)')).length;
      final text = List.generate(30, (i) => 'a b c.').join('     ');
      final chunks = chunkText(
        text,
        tokenCount: withSpaces,
        maxTokens: 20,
        overlapTokens: 5,
      );
      for (final c in chunks) {
        expect(withSpaces(c), lessThanOrEqualTo(20));
      }
    });

    test('CRLF blank lines are paragraph breaks', () {
      final para = List.generate(
        2,
        (p) => List.generate(8, (w) => 'p${p}w$w').join(' '),
      ).join('\r\n\r\n');
      final chunks = chunkText(
        para,
        tokenCount: words,
        maxTokens: 10,
        overlapTokens: 0,
      );
      expect(chunks, [
        for (var p = 0; p < 2; p++)
          List.generate(8, (w) => 'p${p}w$w').join(' '),
      ]);
    });

    test('Unicode spaces are trimmed from chunks', () {
      const text = 'Uno due tre.\u3000Quattro cinque sei.';
      final chunks = chunkText(
        text,
        tokenCount: words,
        maxTokens: 3,
        overlapTokens: 0,
      );
      expect(chunks, ['Uno due tre.', 'Quattro cinque sei.']);
    });

    test('overlap is capped at half the limit, so chunks keep moving', () {
      final text = List.generate(100, (w) => 'w$w').join(' ');
      final chunks = chunkText(
        text,
        tokenCount: words,
        maxTokens: 10,
        overlapTokens: 50,
      );
      expect(chunks.length, lessThanOrEqualTo(20));
      expect(chunks.last, endsWith('w99'));
    });
  });
}
