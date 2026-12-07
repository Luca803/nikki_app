import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ui/editor/markdown_controller.dart';
import 'package:nikki/ui/editor/markdown_styler.dart';

void main() {
  testWidgets('buildTextSpan styles markdown and keeps text', (tester) async {
    final c = MarkdownEditingController(
      text: '# a\n**b**',
      palette: const MarkdownPalette(
        text: Color(0xFFFFFFFF),
        dim: Color(0xFF111111),
        accent: Color(0xFF222222),
      ),
    );
    late BuildContext ctx;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          ctx = context;
          return const SizedBox();
        },
      ),
    );
    final span = c.buildTextSpan(
      context: ctx,
      style: const TextStyle(fontSize: 10),
      withComposing: false,
    );
    expect(span.toPlainText(), '# a\n**b**');
    expect(
      identical(
        span,
        c.buildTextSpan(
          context: ctx,
          style: const TextStyle(fontSize: 10),
          withComposing: false,
        ),
      ),
      isTrue,
    );
    c.value = const TextEditingValue(
      text: '**b** word',
      composing: TextRange(start: 6, end: 10),
    );
    final comp = c.buildTextSpan(
      context: ctx,
      style: const TextStyle(fontSize: 10),
      withComposing: true,
    );
    expect(comp.toPlainText(), '**b** word');
    final leaves = comp.children!.cast<TextSpan>();
    expect(
      leaves.firstWhere((l) => l.text == 'b').style!.fontWeight,
      FontWeight.bold,
    );
    final w = leaves.firstWhere((l) => l.text == 'word');
    expect(w.style!.decoration, TextDecoration.underline);
    expect(leaves.firstWhere((l) => l.text == 'b').style!.decoration, isNull);
    c.dispose();
  });
}
