import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:nikki/ui/dates.dart';
import 'package:nikki/ui/preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('it');
  });

  final day = DateTime(2026, 12, 7);

  test('each choice formats 7 Dec 2026', () {
    expect(formatDate(day, DateFormatChoice.dmy), '07/12/2026');
    expect(formatDate(day, DateFormatChoice.mdy), '12/07/2026');
    expect(formatDate(day, DateFormatChoice.ymd), '2026-12-07');
  });

  test('day header has the weekday in the app language', () {
    expect(
      formatDayHeader(day, DateFormatChoice.dmy, 'en'),
      'Monday 07/12/2026',
    );
    expect(
      formatDayHeader(day, DateFormatChoice.dmy, 'it'),
      'lunedì 07/12/2026',
    );
    expect(
      formatDayHeader(day, DateFormatChoice.ymd, 'en'),
      'Monday 2026-12-07',
    );
  });

  test('date and time', () {
    expect(
      formatDateTime(DateTime(2026, 12, 7, 18, 5), DateFormatChoice.mdy, 'en'),
      '12/07/2026, 18:05',
    );
  });

  group('parseDate', () {
    test('reads each format', () {
      expect(parseDate('07/12/2026', DateFormatChoice.dmy), day);
      expect(parseDate('12/07/2026', DateFormatChoice.mdy), day);
      expect(parseDate('2026-12-07', DateFormatChoice.ymd), day);
    });

    test('accepts one-digit days and months', () {
      expect(parseDate('7/2/2026', DateFormatChoice.dmy), DateTime(2026, 2, 7));
    });

    test('refuses days that do not exist and unfinished dates', () {
      for (final text in [
        '31/02/2026', '29/02/2025', '00/01/2026', //
        '01/13/2026', '07/12/26', '07/12', '',
      ]) {
        expect(parseDate(text, DateFormatChoice.dmy), isNull, reason: text);
      }
      expect(
        parseDate('29/02/2024', DateFormatChoice.dmy),
        DateTime(2024, 2, 29),
      );
    });

    test('goes from 1900 to 2100', () {
      DateTime? parse(String s) => parseDate(s, DateFormatChoice.dmy);
      expect(parse('31/12/1899'), isNull);
      expect(parse('01/01/1900'), DateTime(1900));
      expect(parse('31/12/2100'), DateTime(2100, 12, 31));
      expect(parse('01/01/2101'), isNull);
    });
  });

  group('DateInputFormatter', () {
    TextEditingValue at(String text, [int? cursor]) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor ?? text.length),
    );

    /// The field after typing [keys] one by one at the end of [from].
    String type(DateFormatChoice f, String keys, {String from = ''}) {
      var value = at(from);
      for (final k in keys.split('')) {
        value = DateInputFormatter(f)
            .formatEditUpdate(value, at('${value.text}$k'));
        expect(value.selection.baseOffset, value.text.length);
      }
      return value.text;
    }

    test('adds the separators while typing digits', () {
      expect(type(DateFormatChoice.dmy, '07122026'), '07/12/2026');
      expect(type(DateFormatChoice.mdy, '12072026'), '12/07/2026');
      expect(type(DateFormatChoice.ymd, '20261207'), '2026-12-07');
    });

    test('a typed separator ends a one-digit day or month', () {
      expect(type(DateFormatChoice.dmy, '7/2/2026'), '07/02/2026');
      expect(type(DateFormatChoice.dmy, '07/12/2026'), '07/12/2026');
      expect(type(DateFormatChoice.ymd, '2026.2.7'), '2026-02-7');
    });

    test('ignores letters and digits past the year', () {
      expect(type(DateFormatChoice.dmy, '0a7122026999'), '07/12/2026');
    });

    test('formats pasted digits', () {
      expect(
        DateInputFormatter(DateFormatChoice.dmy)
            .formatEditUpdate(at('10/03/2026'), at('07122026'))
            .text,
        '07/12/2026',
      );
    });

    test('backspace removes a separator and does not add it back', () {
      expect(
        DateInputFormatter(DateFormatChoice.dmy)
            .formatEditUpdate(at('07/'), at('07'))
            .text,
        '07',
      );
    });

    test('leaves the rest alone when editing in the middle', () {
      final f = DateInputFormatter(DateFormatChoice.dmy);
      final deleted = f.formatEditUpdate(
        at('10/03/2026', 2),
        at('1/03/2026', 1),
      );
      expect(deleted.text, '1/03/2026');
      expect(
        f.formatEditUpdate(deleted, at('12/03/2026', 2)).text,
        '12/03/2026',
      );
      expect(
        f.formatEditUpdate(at('12/03/2026', 2), at('125/03/2026', 3)).text,
        '12/03/2026',
      );
    });
  });
}
