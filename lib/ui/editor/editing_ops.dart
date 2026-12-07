import 'package:flutter/services.dart';

enum LinePrefix {
  heading1('# '),
  heading2('## '),
  bullet('- '),
  numbered('1. '),
  checkbox('- [ ] ');

  const LinePrefix(this.text);
  final String text;

  bool get isList =>
      this == LinePrefix.bullet ||
      this == LinePrefix.numbered ||
      this == LinePrefix.checkbox;
}

final RegExp _anyPrefix = RegExp(
  r'^(?:(## |# )|( *)(- \[[ xX]\] |[-*] |\d+\. ))',
);
final RegExp _listContinue = RegExp(r'^( *)(- \[[ xX]\] |[-*] |(\d+)\. )');
final RegExp _checkboxLine = RegExp(r'^( *)- (\[[ xX]\]) ');

TextSelection _normSel(TextEditingValue v) {
  final len = v.text.length;
  final s = v.selection;
  if (!s.isValid) return TextSelection.collapsed(offset: len);
  final a = s.start.clamp(0, len), b = s.end.clamp(0, len);
  return TextSelection(baseOffset: a, extentOffset: b);
}

/// Wraps the selection in [marker] (`**`, `*`, `~~`), or unwraps it when it is
/// already wrapped. With a caret, inserts an empty pair and puts the caret
/// between the markers.
TextEditingValue toggleInline(TextEditingValue v, String marker) {
  final sel = _normSel(v);
  final t = v.text;
  final m = marker.length;
  final s = sel.start, e = sel.end;
  if (s == e) {
    final out = t.substring(0, s) + marker + marker + t.substring(s);
    return TextEditingValue(
      text: out,
      selection: TextSelection.collapsed(offset: s + m),
    );
  }
  final before = t.substring(0, s), inner = t.substring(s, e);
  final after = t.substring(e);

  bool isMarkerAt(String str, int at) =>
      at >= 0 &&
      at + m <= str.length &&
      str.substring(at, at + m) == marker &&
      // a single `*` must not match half of a `**` pair
      !(marker == '*' &&
          ((at > 0 && str[at - 1] == '*') ||
              (at + m < str.length && str[at + m] == '*')));

  if (isMarkerAt(t, s - m) && isMarkerAt(t, e)) {
    return TextEditingValue(
      text: t.substring(0, s - m) + inner + t.substring(e + m),
      selection: TextSelection(baseOffset: s - m, extentOffset: e - m),
    );
  }
  if (inner.length >= 2 * m && isMarkerAt(t, s) && isMarkerAt(t, e - m)) {
    return TextEditingValue(
      text: before + inner.substring(m, inner.length - m) + after,
      selection: TextSelection(baseOffset: s, extentOffset: e - 2 * m),
    );
  }
  return TextEditingValue(
    text: before + marker + inner + marker + after,
    selection: TextSelection(baseOffset: s + m, extentOffset: e + m),
  );
}

class _LineEdit {
  _LineEdit(this.start, this.oldLen, this.newText);
  final int start, oldLen;
  final String newText;
}

LinePrefix? _kindOf(String marker) {
  switch (marker) {
    case '# ':
      return LinePrefix.heading1;
    case '## ':
      return LinePrefix.heading2;
  }
  if (marker.startsWith('- [')) return LinePrefix.checkbox;
  if (marker == '- ' || marker == '* ') return LinePrefix.bullet;
  return LinePrefix.numbered;
}

/// Adds [p] to every line touched by the selection, replaces a different
/// prefix, or removes it when every such line already has it.
TextEditingValue toggleLinePrefix(TextEditingValue v, LinePrefix p) {
  final sel = _normSel(v);
  final t = v.text;
  final first = sel.start == 0 ? 0 : t.lastIndexOf('\n', sel.start - 1) + 1;
  var lastPos = sel.end;
  if (sel.end > sel.start && t.codeUnitAt(sel.end - 1) == 0x0A) lastPos--;
  var blockEnd = t.indexOf('\n', lastPos);
  if (blockEnd == -1) blockEnd = t.length;

  final lines = <(int, String)>[];
  var pos = first;
  while (true) {
    var end = t.indexOf('\n', pos);
    if (end == -1 || end > blockEnd) end = blockEnd;
    lines.add((pos, t.substring(pos, end)));
    if (end >= blockEnd) break;
    pos = end + 1;
  }

  final kinds = [
    for (final l in lines)
      _anyPrefix.firstMatch(l.$2) == null
          ? null
          : _kindOf(
              _anyPrefix.firstMatch(l.$2)!.group(1) ??
                  _anyPrefix.firstMatch(l.$2)!.group(3)!,
            ),
  ];
  final remove = kinds.every((k) => k == p);

  final edits = <_LineEdit>[];
  var number = 1;
  for (var i = 0; i < lines.length; i++) {
    final (ls, line) = lines[i];
    final m = _anyPrefix.firstMatch(line);
    final indent = m?.group(2) ?? '';
    final oldLen = m?.end ?? 0;
    if (remove) {
      edits.add(_LineEdit(ls, oldLen, indent));
      continue;
    }
    final prefix = p == LinePrefix.numbered ? '${number++}. ' : p.text;
    if (m != null) {
      edits.add(_LineEdit(ls, oldLen, (p.isList ? indent : '') + prefix));
    } else if (p.isList) {
      final sp = line.length - line.trimLeft().length;
      edits.add(_LineEdit(ls, sp, line.substring(0, sp) + prefix));
    } else {
      edits.add(_LineEdit(ls, 0, prefix));
    }
  }

  final sb = StringBuffer(t.substring(0, first));
  var cursor = first;
  for (final e in edits) {
    sb.write(t.substring(cursor, e.start));
    sb.write(e.newText);
    cursor = e.start + e.oldLen;
  }
  sb.write(t.substring(cursor));

  int map(int o) {
    var delta = 0;
    for (final e in edits) {
      if (o == e.start && sel.isCollapsed && !remove) {
        // A caret at a line start moves after the newly inserted prefix.
        return e.start + delta + e.newText.length;
      }
      if (o <= e.start) break;
      final oldEnd = e.start + e.oldLen;
      if (o >= oldEnd) {
        delta += e.newText.length - e.oldLen;
      } else {
        return e.start + delta + e.newText.length;
      }
    }
    return o + delta;
  }

  return TextEditingValue(
    text: sb.toString(),
    selection: TextSelection(
      baseOffset: map(sel.baseOffset),
      extentOffset: map(sel.extentOffset),
    ),
  );
}

/// Called after the user typed Enter. Returns the continued list (or the list
/// exit on an empty item), or null when [after] is not exactly one `\n`
/// inserted at the caret of [before] on a list line.
TextEditingValue? continueList(
  TextEditingValue before,
  TextEditingValue after,
) {
  final bs = before.selection, as_ = after.selection;
  if (!bs.isValid || !bs.isCollapsed || !as_.isValid || !as_.isCollapsed) {
    return null;
  }
  final c = bs.baseOffset;
  final bt = before.text;
  if (c < 0 || c > bt.length) return null;
  if (after.text != '${bt.substring(0, c)}\n${bt.substring(c)}') return null;
  if (as_.baseOffset != c + 1) return null;

  final ls = c == 0 ? 0 : bt.lastIndexOf('\n', c - 1) + 1;
  final head = bt.substring(ls, c);
  final m = _listContinue.firstMatch(head);
  if (m == null) return null;
  var le = bt.indexOf('\n', c);
  if (le == -1) le = bt.length;

  if (m.end == head.length && le == c) {
    // Empty item: drop the prefix and the newline, leaving the list.
    return TextEditingValue(
      text: bt.substring(0, ls) + bt.substring(c),
      selection: TextSelection.collapsed(offset: ls),
    );
  }
  final marker = m.group(2)!;
  final String next;
  if (marker.startsWith('- [')) {
    next = '- [ ] ';
  } else if (m.group(3) != null) {
    next = '${int.parse(m.group(3)!) + 1}. ';
  } else {
    next = marker;
  }
  final ins = '\n${m.group(1)}$next';
  return TextEditingValue(
    text: bt.substring(0, c) + ins + bt.substring(c),
    selection: TextSelection.collapsed(offset: c + ins.length),
  );
}

/// Flips `[ ]` / `[x]` when [offset] lies on one of its three characters
/// (offset in [start, start + 3)); otherwise null. Selection is unchanged.
TextEditingValue? toggleCheckboxAt(TextEditingValue v, int offset) {
  final t = v.text;
  if (offset < 0 || offset > t.length) return null;
  final ls = offset == 0 ? 0 : t.lastIndexOf('\n', offset - 1) + 1;
  var le = t.indexOf('\n', ls);
  if (le == -1) le = t.length;
  final line = t.substring(ls, le);
  final m = _checkboxLine.firstMatch(line);
  if (m == null) return null;
  final bs = ls + m.group(1)!.length + 2;
  if (offset < bs || offset >= bs + 3) return null;
  final checked = t[bs + 1] != ' ';
  return v.copyWith(text: t.replaceRange(bs + 1, bs + 2, checked ? ' ' : 'x'));
}
