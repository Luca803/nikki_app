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
}
