import 'package:material_ui/material_ui.dart';

import '../../notes/search.dart';
import '../theme.dart';

/// [text] with every occurrence of every term of [query] in [highlightStyle]
/// (accent color and bold by default), cut off with an ellipsis.
class HighlightedText extends StatelessWidget {
  const HighlightedText(
    this.text,
    this.query, {
    super.key,
    this.style,
    this.highlightStyle = const TextStyle(
      color: NikkiColors.accent,
      fontWeight: FontWeight.bold,
    ),
    this.maxLines,
  });

  final String text;
  final String query;
  final TextStyle? style;
  final TextStyle highlightStyle;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final ranges = query.trim().isEmpty
        ? const <(int, int)>[]
        : matchRanges(text, query);
    final spans = <TextSpan>[];
    var done = 0;
    for (final (start, end) in ranges) {
      if (start > done) {
        spans.add(TextSpan(text: text.substring(done, start)));
      }
      spans.add(
        TextSpan(text: text.substring(start, end), style: highlightStyle),
      );
      done = end;
    }
    if (done < text.length) spans.add(TextSpan(text: text.substring(done)));
    return Text.rich(
      TextSpan(children: spans),
      style: style,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}
