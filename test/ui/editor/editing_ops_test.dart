import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ui/editor/editing_ops.dart';

import 'editing_test_utils.dart';

void main() {
  group('toggleInline', () {
    test(
      'wraps selection',
      () => expect(toggleInline(parse('a[bc]d'), '**'), parse('a**[bc]**d')),
    );
    test(
      'unwraps when already wrapped',
      () => expect(toggleInline(parse('a**[bc]**d'), '**'), parse('a[bc]d')),
    );
    test(
      'unwraps when markers are inside the selection',
      () => expect(toggleInline(parse('a[**bc**]d'), '**'), parse('a[bc]d')),
    );
    test(
      'caret inserts pair',
      () => expect(toggleInline(parse('ab|'), '*'), parse('ab*|*')),
    );
    test(
      'italic on bold-wrapped text wraps instead of unwrapping',
      () => expect(toggleInline(parse('**[a]**'), '*'), parse('***[a]***')),
    );
    test(
      'strikethrough',
      () => expect(toggleInline(parse('[a]'), '~~'), parse('~~[a]~~')),
    );
  });

  group('toggleLinePrefix', () {
    test(
      'adds bullet',
      () => expect(
        toggleLinePrefix(parse('he|llo'), LinePrefix.bullet),
        parse('- he|llo'),
      ),
    );
    test(
      'removes same prefix',
      () => expect(
        toggleLinePrefix(parse('- he|llo'), LinePrefix.bullet),
        parse('he|llo'),
      ),
    );
    test(
      'replaces other prefix',
      () => expect(
        toggleLinePrefix(parse('# a|'), LinePrefix.checkbox),
        parse('- [ ] a|'),
      ),
    );
    test('applies to every selected line', () {
      final r = toggleLinePrefix(parse('[a\nb\nc]'), LinePrefix.bullet);
      expect(r.text, '- a\n- b\n- c');
      expect(r.selection, const TextSelection(baseOffset: 0, extentOffset: 11));
    });
    test('numbered numbers lines 1,2,3 and removal works on any number', () {
      final r = toggleLinePrefix(parse('[a\nb\nc]'), LinePrefix.numbered);
      expect(r.text, '1. a\n2. b\n3. c');
      expect(
        toggleLinePrefix(parse('[7. a\n9. b]'), LinePrefix.numbered).text,
        'a\nb',
      );
    });
    test('leaves lines outside the selection alone', () {
      expect(
        toggleLinePrefix(parse('x\na|\ny'), LinePrefix.heading1).text,
        'x\n# a\ny',
      );
    });
    test(
      'checkbox with checked box is replaced/removed',
      () => expect(
        toggleLinePrefix(parse('- [x] a|'), LinePrefix.checkbox),
        parse('a|'),
      ),
    );
    test('caret inside removed prefix lands at line start', () {
      final r = toggleLinePrefix(parse('-| a'), LinePrefix.bullet);
      expect(r.text, 'a');
      expect(r.selection, const TextSelection.collapsed(offset: 0));
    });
    test('caret at line start lands after the new prefix', () {
      expect(toggleLinePrefix(parse('|'), LinePrefix.bullet), parse('- |'));
      expect(
        toggleLinePrefix(parse('a\n|'), LinePrefix.checkbox),
        parse('a\n- [ ] |'),
      );
      expect(
        toggleLinePrefix(parse('|hello'), LinePrefix.heading1),
        parse('# |hello'),
      );
      expect(toggleLinePrefix(parse('- |'), LinePrefix.bullet), parse('|'));
    });
    test(
      'indentation preserved for list kinds',
      () => expect(
        toggleLinePrefix(parse('  - a|'), LinePrefix.numbered),
        parse('  1. a|'),
      ),
    );
  });

  group('continueList', () {
    test(
      'bullet',
      () => expect(
        continueList(parse('- a|'), parse('- a\n|')),
        parse('- a\n- |'),
      ),
    );
    test(
      'numbered increments',
      () => expect(
        continueList(parse('2. a|'), parse('2. a\n|')),
        parse('2. a\n3. |'),
      ),
    );
    test(
      'checkbox gives unchecked box',
      () => expect(
        continueList(parse('- [x] a|'), parse('- [x] a\n|')),
        parse('- [x] a\n- [ ] |'),
      ),
    );
    test(
      'keeps indentation',
      () => expect(
        continueList(parse('  * a|'), parse('  * a\n|')),
        parse('  * a\n  * |'),
      ),
    );
    test(
      'empty item exits list',
      () => expect(
        continueList(parse('- a\n- |'), parse('- a\n- \n|')),
        parse('- a\n|'),
      ),
    );
    test('returns null for non-newline edits', () {
      expect(continueList(parse('- a|'), parse('- ab|')), isNull);
      expect(continueList(parse('- a|'), parse('- a\n\n|')), isNull);
      expect(continueList(parse('- a|'), parse('- a|')), isNull);
      expect(continueList(parse('- a|'), parse('- a\n[x]')), isNull);
    });
    test(
      'returns null on non-list line',
      () => expect(continueList(parse('abc|'), parse('abc\n|')), isNull),
    );
    test(
      'returns null for non-collapsed selection',
      () => expect(continueList(parse('- [a]'), parse('- \n|')), isNull),
    );
  });

  group('toggleCheckboxAt', () {
    test('flips unchecked and checked', () {
      expect(toggleCheckboxAt(parse('- [ ] a|'), 3), parse('- [x] a|'));
      expect(toggleCheckboxAt(parse('- [x] a|'), 4), parse('- [ ] a|'));
      expect(toggleCheckboxAt(parse('- [X] a'), 2)!.text, '- [ ] a');
    });
    test('works on later lines and indentation', () {
      final r = toggleCheckboxAt(parse('x\n  - [ ] a'), 7)!;
      expect(r.text, 'x\n  - [x] a');
    });
    test('null outside the brackets or on non-checkbox lines', () {
      final v = parse('- [ ] a|');
      expect(toggleCheckboxAt(v, 1), isNull);
      expect(toggleCheckboxAt(v, 5), isNull);
      expect(toggleCheckboxAt(v, 99), isNull);
      expect(toggleCheckboxAt(parse('x [ ] a'), 3), isNull);
    });
    test('keeps selection unchanged', () {
      final v = parse('- [ ] a|');
      expect(toggleCheckboxAt(v, 3)!.selection, v.selection);
    });
  });
}
