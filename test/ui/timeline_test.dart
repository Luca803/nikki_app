import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/notes/note.dart';
import 'package:table_calendar/table_calendar.dart';

import 'flow_helpers.dart';

String header(DateTime d) =>
    '${DateFormat('EEEE').format(d)} ${DateFormat('dd/MM/yyyy').format(d)}';

Note noteAt(DateTime local, {String title = '', String body = ''}) =>
    Note.create(now: local).copyWith(title: title, body: body);

void main() {
  testWidgets('timeline groups notes under day headers, newest day first', (
    tester,
  ) async {
    await startUnlocked(
      tester,
      notes: [
        noteAt(DateTime(2026, 3, 10, 8), title: 'Old day'),
        noteAt(DateTime(2026, 3, 12, 18), title: 'Evening'),
        noteAt(DateTime(2026, 3, 12, 7), title: 'Morning'),
      ],
    );
    final newer = find.text(header(DateTime(2026, 3, 12)));
    final older = find.text(header(DateTime(2026, 3, 10)));
    expect(newer, findsOneWidget);
    expect(older, findsOneWidget);
    double y(Finder f) => tester.getTopLeft(f).dy;
    expect(y(newer), lessThan(y(find.text('Morning'))));
    expect(y(find.text('Morning')), lessThan(y(find.text('Evening'))));
    expect(y(find.text('Evening')), lessThan(y(older)));
    expect(y(older), lessThan(y(find.text('Old day'))));
    // Times are shown on the cards.
    expect(find.text('07:00'), findsOneWidget);
    expect(find.text('18:00'), findsOneWidget);
  });

  testWidgets('empty state text shown when no notes', (tester) async {
    await startUnlocked(tester);
    expect(
      find.text('Your diary is empty. Tap + to write your first note.'),
      findsOneWidget,
    );
  });

  testWidgets('card shows the first body line as title and a stripped '
      'preview', (tester) async {
    await startUnlocked(
      tester,
      notes: [
        noteAt(
          DateTime(2026, 3, 12, 9),
          body: '\n# Trip **notes**\n- [x] packed *bags*\n',
        ),
      ],
    );
    expect(find.text('Trip notes'), findsOneWidget);
    expect(find.text('packed bags'), findsOneWidget);
  });

  testWidgets('a card is announced as a button', (tester) async {
    final handle = tester.ensureSemantics();
    final note = noteAt(DateTime(2026, 3, 12, 9), body: 'Hello');
    await startUnlocked(tester, notes: [note]);
    expect(
      tester.getSemantics(find.byKey(ValueKey('note-${note.id}'))),
      isSemantics(isButton: true, hasTapAction: true),
    );
    handle.dispose();
  });

  testWidgets('search filters by body text', (tester) async {
    await startUnlocked(
      tester,
      notes: [
        noteAt(DateTime(2026, 3, 10, 8), title: 'Alpha', body: 'pancakes'),
        noteAt(DateTime(2026, 3, 11, 8), title: 'Beta', body: 'salad'),
      ],
    );
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('search-field')), 'pan');
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('search-field')), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsNothing);
    expect(find.text('No notes match.'), findsOneWidget);

    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsOneWidget);
  });

  testWidgets('calendar marks days with notes and jumps to the chosen day', (
    tester,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = DateTime(now.year, now.month, 1);
    await startUnlocked(
      tester,
      notes: [
        for (var i = 0; i < 30; i++)
          noteAt(today.add(Duration(minutes: i)), title: 'Today $i'),
        noteAt(first.add(const Duration(hours: 9)), title: 'First of month'),
      ],
    );
    expect(find.text('First of month'), findsNothing);

    await tester.tap(find.byTooltip('Calendar'));
    await tester.pumpAndSettle();
    expect(find.byType(TableCalendar<Note>), findsOneWidget);
    expect(find.byKey(const ValueKey('calendar-dot')), findsWidgets);

    await tester.tap(
      find
          .descendant(
            of: find.byType(TableCalendar<Note>),
            matching: find.text('1'),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(TableCalendar<Note>), findsNothing);
    expect(find.text(header(first)), findsOneWidget);
    expect(find.text('First of month'), findsOneWidget);
  }, skip: DateTime.now().day == 1);
}
