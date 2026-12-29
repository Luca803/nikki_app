import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/notes/note.dart';
import 'package:nikki/ui/preferences.dart';
import 'package:nikki/ui/screens/favorites_screen.dart';
import 'package:nikki/ui/screens/note_editor_screen.dart';
import 'package:nikki/ui/theme.dart';

import 'flow_helpers.dart';

Note noteAt(DateTime local, {String title = '', String body = ''}) =>
    Note.create(now: local).copyWith(title: title, body: body);

DateTime get today {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

DateTime daysAgo(int n) => DateTime(today.year, today.month, today.day - n);

String dayKey(DateTime d) =>
    'heatmap-day-${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

final statsScreen = find.byKey(const ValueKey('stats'));

Future<void> openStats(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('nav-stats')));
  await tester.pumpAndSettle();
}

Finder tileValue(String key, String value) =>
    find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(value));

/// Three notes: today and yesterday (a two-day streak) and ten days ago.
/// Nine words in all; the longest is today's.
List<Note> fixture() => [
  noteAt(
    daysAgo(0).add(const Duration(hours: 9)),
    title: 'Today note',
    body: 'one **two** three four',
  ),
  noteAt(
    daysAgo(1).add(const Duration(hours: 20)),
    title: 'Yesterday',
    body: '- five',
  ),
  noteAt(daysAgo(10).add(const Duration(hours: 7)), title: 'Old'),
];

void main() {
  setUpAll(initializeDateFormatting);

  testWidgets('summary tiles show the numbers of the diary', (tester) async {
    await startUnlocked(tester, notes: fixture());
    await openStats(tester);
    expect(statsScreen, findsOneWidget);
    expect(tileValue('stat-notes', '3'), findsOneWidget);
    expect(tileValue('stat-words', '9'), findsOneWidget);
    expect(tileValue('stat-average', '3'), findsOneWidget);
    expect(tileValue('stat-days', '3'), findsOneWidget);
    expect(tileValue('stat-current-streak', '2 days'), findsOneWidget);
    expect(tileValue('stat-longest-streak', '2 days'), findsOneWidget);
    expect(find.text('Notes per month'), findsOneWidget);
  });

  testWidgets('an empty diary shows the empty state', (tester) async {
    await startUnlocked(tester);
    await openStats(tester);
    expect(
      find.text(
        'No statistics yet. Write your first note and they will appear here.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('stat-notes')), findsNothing);
  });

  testWidgets('the heatmap has a summary for screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    await startUnlocked(tester, notes: fixture());
    await openStats(tester);
    expect(
      find.bySemanticsLabel('3 days written in the last 12 months'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('tapping a heatmap day opens the diary at that day', (
    tester,
  ) async {
    await startUnlocked(
      tester,
      notes: [
        for (var i = 0; i < 30; i++)
          noteAt(today.add(Duration(minutes: i)), title: 'Today $i'),
        noteAt(daysAgo(40).add(const Duration(hours: 9)), title: 'Older'),
      ],
    );
    expect(find.text('Older'), findsNothing);
    await openStats(tester);

    // A day without notes does nothing.
    final empty = find.byKey(ValueKey(dayKey(daysAgo(39))));
    await tester.ensureVisible(empty);
    await tester.pumpAndSettle();
    await tester.tap(empty);
    await tester.pumpAndSettle();
    expect(statsScreen, findsOneWidget);

    final day = find.byKey(ValueKey(dayKey(daysAgo(40))));
    await tester.ensureVisible(day);
    await tester.pumpAndSettle();
    await tester.tap(day);
    await tester.pumpAndSettle();
    expect(statsScreen, findsNothing);
    expect(timeline(), findsOneWidget);
    expect(find.text('Older'), findsOneWidget);
  });

  testWidgets('the year switcher shows an earlier year', (tester) async {
    final lastYear = today.year - 1;
    await startUnlocked(
      tester,
      notes: [
        ...fixture(),
        noteAt(DateTime(lastYear, 3, 3, 9), title: 'Long ago'),
      ],
    );
    await openStats(tester);
    expect(find.byTooltip('Next year'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous year'));
    await tester.pumpAndSettle();
    expect(find.text('$lastYear'), findsOneWidget);
    expect(find.text('1 day written in $lastYear'), findsOneWidget);
    expect(
      find.byKey(ValueKey(dayKey(DateTime(lastYear, 3, 3)))),
      findsOneWidget,
    );
  });

  testWidgets('tapping the longest note opens it in the editor', (
    tester,
  ) async {
    final notes = fixture();
    await startUnlocked(tester, notes: notes);
    await openStats(tester);
    final row = find.byKey(const ValueKey('curiosity-longest'));
    expect(
      find.descendant(of: row, matching: find.textContaining('Today note')),
      findsOneWidget,
    );
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    final editor = find.byType(NoteEditorScreen);
    expect(editor, findsOneWidget);
    expect(tester.widget<NoteEditorScreen>(editor).id, notes.first.id);
  });

  testWidgets('the favorites row opens Favorites', (tester) async {
    final notes = fixture();
    await startUnlocked(
      tester,
      notes: notes,
      prepare: (s) async {
        await s.notes.loadAll();
        await s.organizer.load();
        await s.organizer.update(
          (o) => o.setFavorite([notes.first.id, 'dangling'], true),
        );
      },
    );
    await openStats(tester);
    final row = find.byKey(const ValueKey('curiosity-favorites'));
    expect(
      find.descendant(of: row, matching: find.text('1 note')),
      findsOneWidget,
    );
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(FavoritesScreen), findsOneWidget);
  });

  testWidgets('Italian strings render', (tester) async {
    await startUnlocked(
      tester,
      notes: fixture(),
      prefs: const DisplayPrefs(language: AppLanguage.italian),
    );
    await openStats(tester);
    expect(find.text('Statistiche'), findsWidgets);
    expect(tileValue('stat-current-streak', '2 giorni'), findsOneWidget);
    expect(find.text('Serie più lunga'), findsOneWidget);
    expect(find.text('Note per mese'), findsOneWidget);
    expect(find.text('Mattina'), findsOneWidget);
    expect(find.text('Pomeriggio'), findsOneWidget);
    expect(find.text('lun'), findsOneWidget);
    expect(find.text('Curiosità'), findsOneWidget);
    expect(
      find.text('Hai scritto in 3 giorni negli ultimi 12 mesi'),
      findsOneWidget,
    );
  });

  testWidgets('texts contrast at least 4.5:1 with their card', (tester) async {
    await startUnlocked(tester, notes: fixture());
    await openStats(tester);
    for (final text in ['Notes per month', 'Words per note', '9', 'Morning']) {
      expect(
        contrastRatio(
          paintedTextColor(tester, find.text(text)),
          NikkiColors.surface,
        ),
        greaterThanOrEqualTo(4.5),
        reason: text,
      );
    }
  });

  testWidgets('no overflow on a 360dp phone at text scale 2', (tester) async {
    await startUnlocked(tester, notes: fixture());
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openStats(tester);
    final scroll = find.byKey(const ValueKey('stats-scroll'));
    for (var i = 0; i < 12; i++) {
      await tester.drag(scroll, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('curiosity-first')), findsOneWidget);
  });
}
