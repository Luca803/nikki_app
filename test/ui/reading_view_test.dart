import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/notes/note.dart';
import 'package:nikki/ui/preferences.dart';

import 'flow_helpers.dart';

Note noteAt(DateTime local, {String title = '', String body = ''}) =>
    Note.create(now: local).copyWith(title: title, body: body);

const readingPrefs = DisplayPrefs(
  language: AppLanguage.english,
  homeView: HomeView.reading,
);

void main() {
  final notes = [
    noteAt(
      DateTime(2026, 3, 12, 18),
      title: 'Evening',
      body: 'e1\ne2\ne3\ne4\ne5',
    ),
    noteAt(DateTime(2026, 3, 10, 8), title: 'First', body: 'first body'),
    noteAt(DateTime(2026, 3, 12, 7), title: 'Morning', body: 'm body'),
  ];
  double y(WidgetTester t, Finder f) => t.getTopLeft(f).dy;

  testWidgets('shows full bodies oldest first with day and time', (
    tester,
  ) async {
    await startUnlocked(tester, prefs: readingPrefs, notes: notes);
    expect(find.textContaining('e5'), findsOneWidget); // beyond 3 lines
    expect(find.text('Tuesday 10/03/2026 · 08:00'), findsOneWidget);
    expect(find.text('Thursday 12/03/2026 · 18:00'), findsOneWidget);
    expect(
      y(tester, find.text('First')),
      lessThan(y(tester, find.text('Morning'))),
    );
    expect(
      y(tester, find.text('Morning')),
      lessThan(y(tester, find.text('Evening'))),
    );
    // Search and calendar are Days-only.
    expect(find.byTooltip('Search'), findsNothing);
    expect(find.byTooltip('Calendar'), findsNothing);
    expect(find.byTooltip('New note'), findsOneWidget);
  });

  testWidgets('reverse button flips the order', (tester) async {
    await startUnlocked(tester, prefs: readingPrefs, notes: notes);
    await tester.tap(find.byTooltip('Newest first'));
    await tester.pumpAndSettle();
    expect(
      y(tester, find.text('Evening')),
      lessThan(y(tester, find.text('Morning'))),
    );
    expect(
      y(tester, find.text('Morning')),
      lessThan(y(tester, find.text('First'))),
    );
    expect(find.byTooltip('Oldest first'), findsOneWidget);
  });

  testWidgets('toggle switches views and saves homeView', (tester) async {
    final app = await startUnlocked(tester, notes: notes);
    expect(find.byTooltip('Search'), findsOneWidget);
    await tester.tap(find.byTooltip('Reading view'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Search'), findsNothing);
    expect(find.textContaining('e5'), findsOneWidget);
    expect(
      await tester.runAsync(() => app.services.secrets.read(homeViewPrefKey)),
      'reading',
    );
    await tester.tap(find.byTooltip('Day view'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Search'), findsOneWidget);
    expect(
      await tester.runAsync(() => app.services.secrets.read(homeViewPrefKey)),
      'days',
    );
  });

  testWidgets('tapping a note opens it', (tester) async {
    await startUnlocked(tester, prefs: readingPrefs, notes: notes);
    await tester.tap(find.text('Morning'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('timeline')), findsNothing);
  });

  testWidgets('empty diary shows the timeline empty text', (tester) async {
    await startUnlocked(tester, prefs: readingPrefs);
    expect(
      find.text('Your diary is empty. Tap + to write your first note.'),
      findsOneWidget,
    );
  });

  testWidgets('list is lazy', (tester) async {
    final many = [
      for (var i = 0; i < 200; i++)
        noteAt(
          DateTime(2025, 1, 1).add(Duration(hours: i)),
          title: 'T$i',
          body: 'body $i',
        ),
    ];
    await startUnlocked(tester, prefs: readingPrefs, notes: many);
    expect(find.text('T0'), findsOneWidget);
    expect(find.text('T199'), findsNothing);
  });
}
