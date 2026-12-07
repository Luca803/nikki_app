import 'package:flutter/services.dart';

final RegExp _sel = RegExp(r'\[([^\]]*)\]');

/// Builds a [TextEditingValue] from a marked-up string.
///
/// * `|` marks a collapsed caret.
/// * `[` ... `]` marks a selection (base at `[`, extent at `]`), used only when
///   the string has no `|`. A bracket pair whose content is exactly one space,
///   `x` or `X` is a literal checkbox and is NOT a selection, so checkbox
///   text like `- [ ] a|` can be written directly.
/// * Markers are removed from the text. With no marker the selection is
///   invalid (-1), as a fresh controller would have.
TextEditingValue parse(String s) {
  final caret = s.indexOf('|');
  if (caret != -1) {
    return TextEditingValue(
      text: s.replaceFirst('|', ''),
      selection: TextSelection.collapsed(offset: caret),
    );
  }
  for (final m in _sel.allMatches(s)) {
    final inner = m.group(1)!;
    if (inner == ' ' || inner == 'x' || inner == 'X') continue;
    final text = s.substring(0, m.start) + inner + s.substring(m.end);
    return TextEditingValue(
      text: text,
      selection: TextSelection(
        baseOffset: m.start,
        extentOffset: m.start + inner.length,
      ),
    );
  }
  return TextEditingValue(text: s);
}
