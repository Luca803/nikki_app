/// Splits [text] into chunks of at most [maxTokens] tokens for embedding.
///
/// Chunks break at paragraph (blank line) and sentence ends; a sentence longer
/// than [maxTokens] is split between words, never inside a word (a single
/// word longer than the limit becomes its own chunk). Each chunk after the
/// first starts with the trailing sentences (or words) of the previous one,
/// up to [overlapTokens]. Chunks are trimmed slices of the original text.
/// Text that fits is one chunk; blank text has none. Token counts of the
/// pieces are summed, so [tokenCount] runs once per sentence (and once per
/// word of an over-long sentence), not on every candidate chunk.
List<String> chunkText(
  String text, {
  required int Function(String) tokenCount,
  int maxTokens = 400,
  int overlapTokens = 50,
}) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return const [];
  if (tokenCount(trimmed) <= maxTokens) return [trimmed];

  final units = <_Span>[];
  for (final sentence in _sentences(text)) {
    final tokens = tokenCount(text.substring(sentence.start, sentence.end));
    if (tokens <= maxTokens) {
      units.add(_Span(sentence.start, sentence.end, tokens));
      continue;
    }
    for (final w in _word.allMatches(
      text.substring(sentence.start, sentence.end),
    )) {
      units.add(
        _Span(
          sentence.start + w.start,
          sentence.start + w.end,
          tokenCount(w[0]!),
        ),
      );
    }
  }

  final chunks = <String>[];
  var start = 0;
  while (start < units.length) {
    var end = start + 1;
    var sum = units[start].tokens;
    while (end < units.length && sum + units[end].tokens <= maxTokens) {
      sum += units[end].tokens;
      end++;
    }
    chunks.add(text.substring(units[start].start, units[end - 1].end));
    if (end == units.length) break;
    // Step back over trailing units for the overlap, leaving room for the
    // next unit and always moving forward.
    var next = end;
    var overlap = 0;
    while (next - 1 > start &&
        overlap + units[next - 1].tokens <= overlapTokens &&
        overlap + units[next - 1].tokens + units[end].tokens <= maxTokens) {
      next--;
      overlap += units[next].tokens;
    }
    start = next;
  }
  return chunks;
}

class _Span {
  const _Span(this.start, this.end, [this.tokens = 0]);
  final int start;
  final int end;
  final int tokens;
}

final _paragraphBreak = RegExp(r'\n[ \t]*\n');
final _sentenceEnd = RegExp(
  '[.!?\u2026]+["\'\u00bb\u201d\u2019)\\]]*(?=\\s|\$)',
);
final _word = RegExp(r'\S+');

/// Sentence spans of [text] (offsets into it), trimmed, without empty ones.
Iterable<_Span> _sentences(String text) sync* {
  var paraStart = 0;
  for (final b in [..._paragraphBreak.allMatches(text), null]) {
    final paraEnd = b?.start ?? text.length;
    final para = text.substring(paraStart, paraEnd);
    var s = 0;
    for (final m in [..._sentenceEnd.allMatches(para), null]) {
      final e = m?.end ?? para.length;
      final span = _trim(text, paraStart + s, paraStart + e);
      if (span != null) yield span;
      s = e;
    }
    paraStart = b?.end ?? text.length;
  }
}

_Span? _trim(String text, int start, int end) {
  while (start < end && _isSpace(text.codeUnitAt(start))) {
    start++;
  }
  while (end > start && _isSpace(text.codeUnitAt(end - 1))) {
    end--;
  }
  return start < end ? _Span(start, end) : null;
}

bool _isSpace(int c) =>
    c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0xA0;
