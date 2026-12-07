import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/ui/screens/note_preview.dart';

void main() {
  group('plainPreview', () {
    test('strips heading, list and checkbox prefixes', () {
      expect(
        plainPreview(
          '# Title\n## Sub\n- item\n* star\n12. num\n- [ ] todo\n'
          '  - [x] done',
        ),
        'Title\nSub\nitem\nstar\nnum\ntodo\ndone',
      );
    });

    test('strips inline markers but keeps snake_case and plain text', () {
      expect(
        plainPreview('**bold** *it* _em_ ~~gone~~ snake_case 3 * 4'),
        'bold it em gone snake_case 3 4',
      );
    });

    test('maxLines stops early on a very long note', () {
      final body = List.filled(200000, '**line**').join('\n');
      final sw = Stopwatch()..start();
      expect(plainPreview(body, maxLines: 2), 'line\nline');
      expect(sw.elapsedMilliseconds, lessThan(100));
    });

    test('drops blank lines and trims', () {
      expect(plainPreview('\n\n  a  \n\n\nb\n'), 'a\nb');
      expect(plainPreview(''), '');
      expect(plainPreview('#\n- \n'), '');
    });
  });

  group('cardText', () {
    Note n(String title, String body) =>
        Note.create().copyWith(title: title, body: body);

    test('uses the title when not blank', () {
      final t = cardText(n('My day', '# Hello\nworld'));
      expect(t.title, 'My day');
      expect(t.preview, 'Hello\nworld');
    });

    test('falls back to the first non-blank body line', () {
      final t = cardText(n('  ', '\n\n# Hello **you**\nworld\n'));
      expect(t.title, 'Hello you');
      expect(t.preview, 'world');
    });

    test('preview is capped at three lines', () {
      final t = cardText(n('T', 'a\nb\nc\nd\ne'));
      expect(t.preview, 'a\nb\nc');
      final u = cardText(n('', 'a\nb\nc\nd\ne'));
      expect(u.title, 'a');
      expect(u.preview, 'b\nc\nd');
    });

    test('empty note', () {
      final t = cardText(n('', ''));
      expect(t.title, isEmpty);
      expect(t.preview, isEmpty);
    });
  });

  group('jumpTargetIndex', () {
    final days = [
      DateTime(2026, 3, 20),
      DateTime(2026, 3, 15),
      DateTime(2026, 3, 10),
    ];
    test('exact day', () {
      expect(jumpTargetIndex(days, DateTime(2026, 3, 15)), 1);
    });
    test('nearest earlier day', () {
      expect(jumpTargetIndex(days, DateTime(2026, 3, 18)), 1);
      expect(jumpTargetIndex(days, DateTime(2026, 4, 1)), 0);
    });
    test('nothing earlier: the oldest day', () {
      expect(jumpTargetIndex(days, DateTime(2026, 1, 1)), 2);
    });
    test('no days', () {
      expect(jumpTargetIndex(const [], DateTime(2026, 1, 1)), isNull);
    });
  });
}
