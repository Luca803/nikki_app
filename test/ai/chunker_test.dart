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
}
