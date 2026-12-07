import 'package:flutter/widgets.dart';

import 'markdown_styler.dart';

/// TextEditingController that renders Markdown live via [styleMarkdown].
class MarkdownEditingController extends TextEditingController {
  MarkdownEditingController({super.text, required this.palette});

  final MarkdownPalette palette;

  // Re-styling a huge note on every frame (caret blink, scroll) would be
  // wasteful, so the last result is reused while text and style are unchanged.
  String? _cachedText;
  TextStyle? _cachedStyle;
  TextSpan? _cachedSpan;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? const TextStyle();
    if (_cachedSpan == null || _cachedText != text || _cachedStyle != base) {
      _cachedSpan = styleMarkdown(text, base, palette);
      _cachedText = text;
      _cachedStyle = base;
    }
    // The whole note stays styled during IME composition; only the composing
    // range additionally gets an underline.
    if (withComposing && value.isComposingRangeValid) {
      final r = value.composing;
      if (!r.isCollapsed) return _underline(_cachedSpan!, r.start, r.end);
    }
    return _cachedSpan!;
  }

  static TextSpan _underline(TextSpan root, int from, int to) {
    final out = <InlineSpan>[];
    var pos = 0;
    void add(String t, TextStyle? st, int a, int b) {
      // Emits t[a, b) with st.
      if (b > a) out.add(TextSpan(text: t.substring(a, b), style: st));
    }

    for (final c in root.children ?? const <InlineSpan>[]) {
      final leaf = c as TextSpan;
      final t = leaf.text ?? '';
      final end = pos + t.length;
      if (end <= from || pos >= to) {
        out.add(leaf);
      } else {
        final a = (from - pos).clamp(0, t.length);
        final b = (to - pos).clamp(0, t.length);
        final st = leaf.style ?? const TextStyle();
        final deco =
            st.decoration == null || st.decoration == TextDecoration.none
            ? TextDecoration.underline
            : TextDecoration.combine([
                st.decoration!,
                TextDecoration.underline,
              ]);
        add(t, leaf.style, 0, a);
        add(t, st.copyWith(decoration: deco), a, b);
        add(t, leaf.style, b, t.length);
      }
      pos = end;
    }
    return TextSpan(style: root.style, children: out);
  }
}
