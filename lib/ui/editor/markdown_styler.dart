import 'package:flutter/painting.dart';

/// Colors used by the Markdown styler. Passed in as data.
class MarkdownPalette {
  const MarkdownPalette({
    required this.text,
    required this.dim,
    required this.accent,
  });

  final Color text, dim, accent;
}

// Compiled once. Applied to a single line only, never to the whole document.
final RegExp _checkboxLine = RegExp(r'^( *)(- \[[ xX]\] )');
final RegExp _listLine = RegExp(r'^( *)([-*] |\d+\. )');

const double _defaultFontSize = 16;

/// Styles [text] as live Markdown: markers stay visible but dimmed.
///
/// Works line by line; the concatenated plain text of the result equals
/// [text] exactly (including `\r` and trailing newlines).
TextSpan styleMarkdown(String text, TextStyle base, MarkdownPalette palette) {
  if (text.isEmpty) return TextSpan(text: '', style: base);
  final children = <InlineSpan>[];
  var start = 0;
  while (start <= text.length) {
    var end = text.indexOf('\n', start);
    final hasNewline = end != -1;
    if (!hasNewline) end = text.length;
    _styleLine(text.substring(start, end), base, palette, children);
    if (hasNewline) children.add(const TextSpan(text: '\n'));
    start = end + 1;
  }
  return TextSpan(style: base, children: children);
}

void _styleLine(
  String line,
  TextStyle base,
  MarkdownPalette p,
  List<InlineSpan> out,
) {
  if (line.isEmpty) return;
  TextStyle dim(TextStyle s) => s.copyWith(color: p.dim);

  // Headings: "# " and "## " only, no indentation.
  final level = line.startsWith('## ') ? 2 : (line.startsWith('# ') ? 1 : 0);
  if (level > 0) {
    final size =
        (base.fontSize ?? _defaultFontSize) * (level == 1 ? 1.5 : 1.25);
    final style = base.copyWith(fontSize: size, fontWeight: FontWeight.bold);
    final markerLen = level + 1;
    out.add(TextSpan(text: line.substring(0, markerLen), style: dim(style)));
    _inline(line.substring(markerLen), style, p, out, 0);
    return;
  }

  final cb = _checkboxLine.firstMatch(line);
  if (cb != null) {
    final checked = line[cb.group(1)!.length + 3] != ' ';
    final lineStyle = checked
        ? base.copyWith(
            color: p.dim,
            decoration: TextDecoration.lineThrough,
            decorationColor: p.dim,
          )
        : base;
    final prefixStyle = lineStyle.copyWith(color: p.accent);
    final indent = cb.group(1)!;
    if (indent.isNotEmpty) out.add(TextSpan(text: indent, style: lineStyle));
    out.add(TextSpan(text: cb.group(2), style: prefixStyle));
    _inline(line.substring(cb.end), lineStyle, p, out, 0);
    return;
  }

  final li = _listLine.firstMatch(line);
  if (li != null) {
    final indent = li.group(1)!;
    if (indent.isNotEmpty) out.add(TextSpan(text: indent, style: base));
    out.add(
      TextSpan(
        text: li.group(2),
        style: base.copyWith(color: p.accent),
      ),
    );
    _inline(line.substring(li.end), base, p, out, 0);
    return;
  }

  _inline(line, base, p, out, 0);
}

bool _isWordChar(int c) =>
    (c >= 0x30 && c <= 0x39) ||
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    c == 0x5F ||
    c > 0x7F;

/// Index of the closing `*` for an italic opened at [open], or -1.
int _closeStar(String s, int open) {
  for (
    var k = open + 2 > s.length ? -1 : s.indexOf('*', open + 2);
    k != -1;
    k = s.indexOf('*', k + 1)
  ) {
    final prev = s.codeUnitAt(k - 1);
    if (prev == 0x20 || prev == 0x2A) continue;
    if (k + 1 < s.length && s.codeUnitAt(k + 1) == 0x2A) continue;
    return k;
  }
  return -1;
}

/// Index of the closing `_` for an italic opened at [open], or -1.
int _closeUnderscore(String s, int open) {
  for (
    var k = open + 2 > s.length ? -1 : s.indexOf('_', open + 2);
    k != -1;
    k = s.indexOf('_', k + 1)
  ) {
    if (s.codeUnitAt(k - 1) == 0x20) continue;
    if (k + 1 < s.length && _isWordChar(s.codeUnitAt(k + 1))) continue;
    return k;
  }
  return -1;
}

/// Inline styling of one line (or part of it). Never spans lines.
void _inline(
  String s,
  TextStyle style,
  MarkdownPalette p,
  List<InlineSpan> out,
  int depth,
) {
  final markerStyle = style.copyWith(color: p.dim);
  final buf = StringBuffer();
  // A marker that failed to find a closer once cannot succeed later in this
  // string, so we remember it: keeps unclosed-marker lines linear.
  var noBold = false, noStrike = false, noStar = false, noUnder = false;

  void flush() {
    if (buf.isEmpty) return;
    out.add(TextSpan(text: buf.toString(), style: style));
    buf.clear();
  }

  void wrap(String marker, int i, int close, TextStyle inner) {
    flush();
    out.add(TextSpan(text: marker, style: markerStyle));
    final content = s.substring(i + marker.length, close);
    if (depth < 2) {
      _inline(content, inner, p, out, depth + 1);
    } else {
      out.add(TextSpan(text: content, style: inner));
    }
    out.add(TextSpan(text: marker, style: markerStyle));
  }

  var i = 0;
  while (i < s.length) {
    final c = s.codeUnitAt(i);
    final next = i + 1 < s.length ? s.codeUnitAt(i + 1) : -1;
    if (c == 0x2A && next == 0x2A) {
      if (!noBold) {
        final close = i + 3 > s.length ? -1 : s.indexOf('**', i + 3);
        if (close != -1 && i + 2 < s.length && s.codeUnitAt(i + 2) != 0x20) {
          wrap('**', i, close, style.copyWith(fontWeight: FontWeight.bold));
          i = close + 2;
          continue;
        }
        if (close == -1) noBold = true;
      }
      buf.write('**');
      i += 2;
      continue;
    }
    if (c == 0x7E && next == 0x7E) {
      if (!noStrike) {
        final close = i + 3 > s.length ? -1 : s.indexOf('~~', i + 3);
        if (close != -1 && i + 2 < s.length && s.codeUnitAt(i + 2) != 0x20) {
          final deco =
              style.decoration == null ||
                  style.decoration == TextDecoration.none
              ? TextDecoration.lineThrough
              : TextDecoration.combine([
                  style.decoration!,
                  TextDecoration.lineThrough,
                ]);
          wrap('~~', i, close, style.copyWith(decoration: deco));
          i = close + 2;
          continue;
        }
        if (close == -1) noStrike = true;
      }
      buf.write('~~');
      i += 2;
      continue;
    }
    if (c == 0x2A && !noStar && next != -1 && next != 0x20 && next != 0x2A) {
      final close = _closeStar(s, i);
      if (close != -1) {
        wrap('*', i, close, style.copyWith(fontStyle: FontStyle.italic));
        i = close + 1;
        continue;
      }
      noStar = true;
    }
    if (c == 0x5F &&
        !noUnder &&
        next != -1 &&
        next != 0x20 &&
        next != 0x5F &&
        (i == 0 || !_isWordChar(s.codeUnitAt(i - 1)))) {
      final close = _closeUnderscore(s, i);
      if (close != -1) {
        wrap('_', i, close, style.copyWith(fontStyle: FontStyle.italic));
        i = close + 1;
        continue;
      }
      noUnder = true;
    }
    buf.writeCharCode(c);
    i++;
  }
  flush();
}
