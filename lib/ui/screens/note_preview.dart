import '../../notes/note.dart';

// Line prefixes: checkbox, heading, bullet, numbered (in that order, so a
// checkbox is not taken for a bullet).
final RegExp _prefix = RegExp(
  r'^\s*(?:[-*+] \[[ xX]\](?:\s+|$)|#{1,6}(?:\s+|$)|[-*+](?:\s+|$)|\d+\.(?:\s+|$))',
);
final RegExp _strongOrStrike = RegExp(r'\*\*|~~');
final RegExp _star = RegExp(r'\*');
// `_` as an emphasis marker only, so snake_case survives.
final RegExp _underscore = RegExp(r'(?<![A-Za-z0-9])_|_(?![A-Za-z0-9])');
final RegExp _spaces = RegExp(r'[ \t]+');

/// [body] as plain text for previews: Markdown line prefixes and inline
/// markers removed, blank lines dropped, spaces collapsed.
///
/// With [maxLines], stops after that many non-blank lines, so a very long
/// note costs no more than its first lines.
String plainPreview(String body, {int? maxLines}) {
  final out = <String>[];
  var start = 0;
  while (start <= body.length && (maxLines == null || out.length < maxLines)) {
    var end = body.indexOf('\n', start);
    if (end == -1) end = body.length;
    final line = body
        .substring(start, end)
        .replaceFirst(_prefix, '')
        .replaceAll(_strongOrStrike, '')
        .replaceAll(_star, '')
        .replaceAll(_underscore, '')
        .replaceAll(_spaces, ' ')
        .trim();
    if (line.isNotEmpty) out.add(line);
    start = end + 1;
  }
  return out.join('\n');
}

/// What a timeline card shows: the title if it is not blank, else the first
/// non-blank body line; [preview] is the rest of the body as plain text.
/// Both are empty for an empty note. The preview holds at most
/// [previewLines] lines.
({String title, String preview}) cardText(Note note, {int previewLines = 3}) {
  final plain = plainPreview(note.body, maxLines: previewLines + 1);
  final title = note.title.trim();
  if (title.isNotEmpty) {
    final lines = plain.split('\n');
    return (title: title, preview: lines.take(previewLines).join('\n'));
  }
  if (plain.isEmpty) return (title: '', preview: '');
  final nl = plain.indexOf('\n');
  return nl == -1
      ? (title: plain, preview: '')
      : (title: plain.substring(0, nl), preview: plain.substring(nl + 1));
}

/// Index in [daysNewestFirst] to jump to for [day]: that day, else the
/// nearest earlier day, else the oldest day; null when there are no days.
int? jumpTargetIndex(List<DateTime> daysNewestFirst, DateTime day) {
  if (daysNewestFirst.isEmpty) return null;
  final target = DateTime(day.year, day.month, day.day);
  for (var i = 0; i < daysNewestFirst.length; i++) {
    if (!daysNewestFirst[i].isAfter(target)) return i;
  }
  return daysNewestFirst.length - 1;
}
