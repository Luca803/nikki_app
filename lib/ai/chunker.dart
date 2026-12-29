/// Splits [text] into chunks for embedding, each with
/// `tokenCount(chunk) <= maxTokens`.
///
/// Chunks break at paragraph (blank line) and sentence ends (including the
/// CJK `。！？`). A sentence longer than [maxTokens] is split between words;
/// a word longer than that (text without spaces, a long emoji run) is split
/// between characters, never inside a UTF-16 surrogate pair. Each chunk after
/// the first starts with the trailing sentences (or words) of the previous
/// one, up to [overlapTokens] (capped at half of [maxTokens]). Chunks are
/// trimmed slices of the original text. Text that fits is one chunk; blank
/// text has none. The limit holds as long as one character is at most
/// [maxTokens] tokens.
///
/// Cost: [tokenCount] runs once per sentence (once per word of an over-long
/// sentence, a few times per piece of an over-long word) plus once per chunk
/// to check the joined text.
List<String> chunkText(
  String text, {
  required int Function(String) tokenCount,
  int maxTokens = 400,
  int overlapTokens = 50,
}) {
  if (maxTokens < 1) throw ArgumentError.value(maxTokens, 'maxTokens');
  final trimmed = text.trim();
  if (trimmed.isEmpty) return const [];
  if (tokenCount(trimmed) <= maxTokens) return [trimmed];
  final overlapLimit = overlapTokens.clamp(0, maxTokens ~/ 2);

  final units = <_Span>[];
  for (final sentence in _sentences(text)) {
    final tokens = tokenCount(text.substring(sentence.start, sentence.end));
    if (tokens <= maxTokens) {
      units.add(_Span(sentence.start, sentence.end, tokens));
      continue;
    }
    final body = text.substring(sentence.start, sentence.end);
    for (final w in _word.allMatches(body)) {
      final start = sentence.start + w.start, end = sentence.start + w.end;
      final wordTokens = tokenCount(w[0]!);
      if (wordTokens <= maxTokens) {
        units.add(_Span(start, end, wordTokens));
      } else {
        units.addAll(_splitWord(text, start, end, tokenCount, maxTokens));
      }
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
    // Summed counts ignore what joining adds (whitespace, merges): check the
    // real slice and give back units until it fits. One unit always fits.
    while (end - start > 1 &&
        tokenCount(text.substring(units[start].start, units[end - 1].end)) >
            maxTokens) {
      end--;
    }
    chunks.add(text.substring(units[start].start, units[end - 1].end));
    if (end == units.length) break;
    // Step back over trailing units for the overlap, leaving room for the
    // next unit and always moving forward.
    var next = end;
    var overlap = 0;
    while (next - 1 > start &&
        overlap + units[next - 1].tokens <= overlapLimit &&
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

final _paragraphBreak = RegExp(r'\r?\n[ \t\r]*\n');
final _sentenceEnd = RegExp(
  '[.!?\u2026]+["\'\u00bb\u201d\u2019)\\]]*(?=\\s|\$)|[\u3002\uff01\uff1f]+',
);
final _word = RegExp(r'\S+');
final _space = RegExp(r'\s');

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
  while (start < end && _space.hasMatch(text[start])) {
    start++;
  }
  while (end > start && _space.hasMatch(text[end - 1])) {
    end--;
  }
  return start < end ? _Span(start, end) : null;
}

/// Splits text[start, end) into the longest pieces that fit [maxTokens],
/// cutting only at code point boundaries (binary search per piece).
List<_Span> _splitWord(
  String text,
  int start,
  int end,
  int Function(String) tokenCount,
  int maxTokens,
) {
  final cuts = <int>[start];
  for (var i = start; i < end;) {
    final c = text.codeUnitAt(i);
    final pair =
        c >= 0xD800 &&
        c <= 0xDBFF &&
        i + 1 < end &&
        (text.codeUnitAt(i + 1) & 0xFC00) == 0xDC00;
    i += pair ? 2 : 1;
    cuts.add(i);
  }
  final pieces = <_Span>[];
  var from = 0;
  while (from < cuts.length - 1) {
    // Largest `to` with the piece within the limit; at least one character.
    var lo = from + 1, hi = cuts.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      if (tokenCount(text.substring(cuts[from], cuts[mid])) <= maxTokens) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    pieces.add(
      _Span(
        cuts[from],
        cuts[lo],
        tokenCount(text.substring(cuts[from], cuts[lo])),
      ),
    );
    from = lo;
  }
  return pieces;
}
