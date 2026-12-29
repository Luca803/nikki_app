import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/notes/note.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/ui/preferences.dart';
import 'package:nikki/ui/screens/favorites_screen.dart';
import 'package:nikki/ui/screens/note_editor_screen.dart';
import 'package:nikki/ui/services.dart';
import 'package:nikki/ui/theme.dart';
import 'package:nikki/ui/widgets/stats/heatmap.dart';
import 'package:nikki/ui/screens/album_screen.dart';

import 'flow_helpers.dart';

Note noteAt(DateTime local, {String title = '', String body = ''}) =>
    Note.create(now: local).copyWith(title: title, body: body);

/// The fixed clock every test runs on (a Monday); tests may move it.
DateTime clockNow = DateTime(2026, 6, 15, 12);

DateTime get today => DateTime(clockNow.year, clockNow.month, clockNow.day);

/// [startUnlocked] with the app clock on [clockNow].
Future<TestApp> startStats(
  WidgetTester tester, {
  List<Note> notes = const [],
  DisplayPrefs prefs = englishPrefs,
  Future<void> Function(AppServices services)? prepare,
}) => startUnlocked(
  tester,
  notes: notes,
  prefs: prefs,
  prepare: prepare,
  overrides: [clockProvider.overrideWithValue(() => clockNow)],
);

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
  setUp(() => clockNow = DateTime(2026, 6, 15, 12));

  testWidgets('summary tiles show the numbers of the diary', (tester) async {
    await startStats(tester, notes: fixture());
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
    await startStats(tester);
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
    await startStats(tester, notes: fixture());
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
    await startStats(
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
    await startStats(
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
    await startStats(tester, notes: notes);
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
    await startStats(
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
    await startStats(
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
    await startStats(tester, notes: fixture());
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

  for (final (name, prefs) in [
    ('English', englishPrefs),
    ('Italian', const DisplayPrefs(language: AppLanguage.italian)),
  ]) {
    testWidgets('no overflow on a 360dp phone at text scale 2 ($name)', (
      tester,
    ) async {
      await startStats(
        tester,
        prefs: prefs,
        notes: [
          ...fixture(),
          // Five-digit word count for the tile value.
          noteAt(daysAgo(3), body: List.filled(12345, 'word').join(' ')),
        ],
      );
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

      // Values and bar labels stay on one line.
      double lines(Finder text) {
        final p = tester.renderObject<RenderParagraph>(text);
        return p.size.height /
            p.text.style!.fontSize! /
            MediaQuery.textScalerOf(tester.element(text)).scale(1);
      }

      final words = prefs == englishPrefs ? '12,354' : '12.354';
      expect(lines(tileValue('stat-words', words)), lessThan(2));
      final afternoon = prefs == englishPrefs ? 'Afternoon' : 'Pomeriggio';
      expect(lines(find.text(afternoon)), lessThan(2));
    });
  }

  testWidgets('tapping a heatmap day in reading view opens that day', (
    tester,
  ) async {
    await startStats(
      tester,
      prefs: const DisplayPrefs(
        language: AppLanguage.english,
        homeView: HomeView.reading,
      ),
      notes: [
        for (var i = 0; i < 30; i++)
          noteAt(today.add(Duration(minutes: i)), title: 'Today $i'),
        noteAt(daysAgo(40).add(const Duration(hours: 9)), title: 'Older'),
      ],
    );
    await openStats(tester);
    final day = find.byKey(ValueKey(dayKey(daysAgo(40))));
    await tester.ensureVisible(day);
    await tester.pumpAndSettle();
    await tester.tap(day);
    await tester.pumpAndSettle();
    expect(timeline(), findsOneWidget);
    expect(find.text('Older'), findsOneWidget);
    expect(find.byTooltip('Calendar'), findsOneWidget); // the day view
  });

  testWidgets('today follows the clock past midnight', (tester) async {
    clockNow = DateTime(2026, 6, 15, 23, 59, 59);
    await startStats(tester, notes: [noteAt(DateTime(2026, 6, 15, 9))]);
    await openStats(tester);
    expect(tileValue('stat-current-streak', '1 day'), findsOneWidget);
    clockNow = DateTime(2026, 6, 17, 0, 0, 5);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(tileValue('stat-current-streak', '0 days'), findsOneWidget);
  });

  testWidgets('the heatmap has weekday labels and a legend', (tester) async {
    await startStats(tester, notes: fixture());
    await openStats(tester);
    expect(find.byKey(const ValueKey('heatmap-weekdays')), findsOneWidget);
    expect(find.text('Less'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);
  });

  testWidgets('Italian heatmap labels and legend', (tester) async {
    await startStats(
      tester,
      notes: fixture(),
      prefs: const DisplayPrefs(language: AppLanguage.italian),
    );
    await openStats(tester);
    final labels = find.byKey(const ValueKey('heatmap-weekdays'));
    for (final l in ['L', 'M', 'V']) {
      expect(
        find.descendant(of: labels, matching: find.text(l)),
        findsOneWidget,
      );
    }
    expect(find.text('Meno'), findsOneWidget);
    expect(find.text('Più'), findsOneWidget);
  });

  testWidgets('no days in the last 12 months says so', (tester) async {
    await startStats(tester, notes: [noteAt(DateTime(2024, 5, 5, 9))]);
    await openStats(tester);
    expect(find.text('No days written in the last 12 months'), findsOneWidget);
  });

  testWidgets('the heatmap ends on a leap day', (tester) async {
    clockNow = DateTime(2028, 2, 29, 12);
    await startStats(tester, notes: [noteAt(DateTime(2028, 2, 29, 9))]);
    await openStats(tester);
    expect(find.byKey(ValueKey(dayKey(DateTime(2028, 2, 29)))), findsOneWidget);
    expect(find.byKey(ValueKey(dayKey(DateTime(2027, 3, 1)))), findsOneWidget);
    expect(find.byKey(ValueKey(dayKey(DateTime(2027, 2, 28)))), findsNothing);
  });

  test('the 12-month window of a leap day starts on 1 March', () {
    final r = heatmapRange(2028, DateTime(2028, 2, 29));
    expect(r.first, DateTime(2027, 3, 1));
    expect(r.last, DateTime(2028, 2, 29));
    expect(
      heatmapRange(2026, DateTime(2026, 6, 15)).first,
      DateTime(2025, 6, 16),
    );
  });

  testWidgets('the first note row opens the first note', (tester) async {
    final notes = fixture();
    await startStats(tester, notes: notes);
    await openStats(tester);
    final row = find.byKey(const ValueKey('curiosity-first'));
    expect(
      find.descendant(of: row, matching: find.text('05/06/2026')),
      findsOneWidget,
    );
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(
      tester.widget<NoteEditorScreen>(find.byType(NoteEditorScreen)).id,
      notes.last.id,
    );
  });

  testWidgets('the largest album row opens the album', (tester) async {
    final notes = fixture();
    await startStats(
      tester,
      notes: notes,
      prepare: (s) async {
        await s.notes.loadAll();
        await s.organizer.load();
        await s.organizer.update(
          (o) => o.addAlbum(name: 'Trips', emoji: '🌊', color: 0),
        );
        final id = s.organizer.current.albums.single.id;
        await s.organizer.update(
          (o) => o.addToAlbum(id, [notes[0].id, notes[1].id]),
        );
      },
    );
    await openStats(tester);
    final row = find.byKey(const ValueKey('curiosity-album'));
    expect(
      find.descendant(of: row, matching: find.text('Trips · 2 notes')),
      findsOneWidget,
    );
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(AlbumScreen), findsOneWidget);
  });

  testWidgets('chart labels shrink together at text scale 2', (tester) async {
    await startStats(
      tester,
      notes: fixture(),
      prefs: const DisplayPrefs(language: AppLanguage.italian),
    );
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openStats(tester);
    // The size the text is painted at, FittedBox transforms included. The
    // chart's labels come after the heatmap's month labels.
    double scale(String text) {
      final f = find.text(text).last;
      final p = tester.renderObject<RenderParagraph>(f);
      return p.textScaler.scale(10) * tester.getRect(f).height / p.size.height;
    }

    for (final group in [
      ['Notte', 'Pomeriggio', 'Sera'],
      ['gen', 'mag', 'nov'],
    ]) {
      final first = scale(group.first);
      for (final t in group.skip(1)) {
        expect(scale(t), moreOrLessEquals(first, epsilon: 0.01), reason: t);
      }
    }
  });
  testWidgets('the eight most frequent themes are charted, most used first', (
    tester,
  ) async {
    final notes = fixture();
    await startStats(
      tester,
      notes: notes,
      prepare: (s) async {
        await s.notes.loadAll();
        await s.organizer.load();
        await s.organizer.update((o) {
          var next = o.addPersonalTag(name: 'Orto');
          final orto = next.personalTags.single.id;
          // Orto on three notes, stress on two, the other themes on one.
          next = next.addTag([for (final n in notes) n.id], orto);
          next = next.addTag([notes[0].id, notes[1].id], 'stress');
          for (final theme in ThemeTag.values) {
            next = next.addTag([notes[0].id], theme.id);
          }
          return next;
        });
      },
    );
    await openStats(tester);
    expect(find.text('Most frequent themes'), findsOneWidget);
    Finder bar(String label) => find.bySemanticsLabel(label);
    final handle = tester.ensureSemantics();
    await tester.pump();
    expect(bar('Orto: 3'), findsOneWidget);
    expect(bar('Stress: 2'), findsOneWidget);
    expect(find.text('Work'), findsOneWidget);
    // Nine tags in use: the last in tag order with one note is left out.
    expect(find.text('Love'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Orto')).dy,
      lessThan(tester.getTopLeft(find.text('Stress')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Stress')).dy,
      lessThan(tester.getTopLeft(find.text('Work')).dy),
    );
    handle.dispose();
  });

  testWidgets('a long tag name wraps instead of shrinking every theme', (
    tester,
  ) async {
    final notes = fixture();
    const long = 'Vacanza in Portogallo e Spagna';
    await startStats(
      tester,
      notes: notes,
      prepare: (s) async {
        await s.notes.loadAll();
        await s.organizer.load();
        await s.organizer.update((o) {
          final next = o.addPersonalTag(name: long);
          return next
              .addTag([for (final n in notes) n.id], next.personalTags[0].id)
              .addTag([notes[0].id], 'stress');
        });
      },
    );
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    var atOne = 0.0;
    for (final textScale in [1.0, 2.0]) {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openStats(tester);
      final p = tester.renderObject<RenderParagraph>(find.text('Stress'));
      final scale = p.textScaler.scale(14) / 14;
      if (textScale == 1) {
        // Shrunk a little at most: still readable.
        atOne = scale;
        expect(scale, greaterThanOrEqualTo(0.85));
      } else {
        // Larger text never makes the labels smaller. (Glyphs of the test
        // font are much wider than real ones, so the longest word limits
        // the size here.)
        expect(scale, greaterThanOrEqualTo(atOne));
      }
      // The long name takes more lines than a short one, and nothing
      // overflows.
      expect(
        tester.getSize(find.text(long)).height,
        greaterThan(tester.getSize(find.text('Stress')).height),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('without tags there is no themes chart', (tester) async {
    await startStats(tester, notes: fixture());
    await openStats(tester);
    expect(find.text('Notes per month'), findsOneWidget);
    expect(find.text('Most frequent themes'), findsNothing);
  });
}
