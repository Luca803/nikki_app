import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ui/editor/markdown_styler.dart';

const _p = MarkdownPalette(
  text: Color(0xFFFFFFFF),
  dim: Color(0xFF111111),
  accent: Color(0xFF222222),
);
const _base = TextStyle(fontSize: 10, color: Color(0xFFFFFFFF));

TextSpan _style(String t) => styleMarkdown(t, _base, _p);

List<TextSpan> _leaves(TextSpan s) => [
  for (final c in s.children ?? const <InlineSpan>[]) c as TextSpan,
];

TextSpan _find(TextSpan s, String text) =>
    _leaves(s).firstWhere((l) => l.text == text);

void main() {
  test('plain text identity for mixed markdown', () {
    const t =
        '# H\r\n## h2\n### h3\n- a **b** *c* _d_ ~~e~~\n1. x\n'
        '- [ ] t\n  - [X] done\n* star\nsnake_case_word\n\n\n';
    expect(_style(t).toPlainText(), t);
    expect(_style('').toPlainText(), '');
    expect(_style('\n').toPlainText(), '\n');
  });

  test('heading line is bold and larger; "# " marker uses dim color', () {
    final s = _style('# Title');
    final marker = _find(s, '# ');
    expect(marker.style!.color, _p.dim);
    expect(marker.style!.fontSize, 15);
    final body = _find(s, 'Title');
    expect(body.style!.fontWeight, FontWeight.bold);
    expect(body.style!.fontSize, 15);
    expect(_find(_style('## T'), 'T').style!.fontSize, 12.5);
  });

  test('### and indented headings stay plain', () {
    expect(_leaves(_style('### x')).single.style, _base);
    expect(_leaves(_style(' # x')).single.style, _base);
  });

  test('**bold** inner span is FontWeight.bold, markers dim', () {
    final s = _style('a **b** c');
    expect(_find(s, 'b').style!.fontWeight, FontWeight.bold);
    final markers = _leaves(s).where((l) => l.text == '**').toList();
    expect(markers.length, 2);
    expect(markers.every((m) => m.style!.color == _p.dim), isTrue);
  });

  test('italics, underscore rules and strikethrough', () {
    expect(_find(_style('*i*'), 'i').style!.fontStyle, FontStyle.italic);
    expect(_find(_style('a _i_ b'), 'i').style!.fontStyle, FontStyle.italic);
    expect(
      _find(_style('~~s~~'), 's').style!.decoration,
      TextDecoration.lineThrough,
    );
    final snake = _style('snake_case_words');
    expect(_leaves(snake).single.style!.fontStyle, isNull);
  });

  test('list prefixes use accent', () {
    expect(_find(_style('- a'), '- ').style!.color, _p.accent);
    expect(_find(_style('12. a'), '12. ').style!.color, _p.accent);
    expect(_find(_style('- [ ] a'), '- [ ] ').style!.color, _p.accent);
  });

  test('checked item line has lineThrough', () {
    final s = _style('- [x] done');
    expect(_find(s, 'done').style!.decoration, TextDecoration.lineThrough);
    expect(_find(s, 'done').style!.color, _p.dim);
  });

  test('unclosed ** stays plain', () {
    final s = _style('a **b');
    expect(_leaves(s).every((l) => l.style == _base), isTrue);
    expect(s.toPlainText(), 'a **b');
    expect(_leaves(_style('a * b * c')).every((l) => l.style == _base), isTrue);
  });

  test('inline does not span lines', () {
    final s = _style('**a\nb**');
    expect(
      _leaves(s).where((l) => l.text != '\n').every((l) => l.style == _base),
      isTrue,
    );
  });

  test('5000-line note: identity holds and styling takes < 500 ms', () {
    final b = StringBuffer();
    for (var i = 0; i < 1000; i++) {
      b
        ..writeln('# Heading $i')
        ..writeln('- item **bold** and *it* and _it_ and ~~s~~')
        ..writeln('- [x] done $i with snake_case_word')
        ..writeln('1. numbered *unclosed')
        ..writeln('plain text line with ** stray and ~~ markers');
    }
    final t = b.toString();
    expect('\n'.allMatches(t).length, 5000);
    var best = 1 << 30;
    late TextSpan span;
    for (var r = 0; r < 3; r++) {
      final sw = Stopwatch()..start();
      span = _style(t);
      best = best < sw.elapsedMilliseconds ? best : sw.elapsedMilliseconds;
    }
    // ignore: avoid_print
    print('styleMarkdown 5000 lines best of 3: $best ms');
    expect(span.toPlainText(), t);
    expect(best, lessThan(500));
  });

  test('one huge line of stray markers stays fast and lossless', () {
    final t = '*a ' * 100000 + '_x ' * 100000;
    final sw = Stopwatch()..start();
    final s = _style(t);
    expect(sw.elapsedMilliseconds, lessThan(2000));
    expect(s.toPlainText(), t);
  });
}
