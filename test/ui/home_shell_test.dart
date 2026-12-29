import 'package:flutter_test/flutter_test.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/notes/note.dart';

import 'flow_helpers.dart';

Note noteAt(DateTime local, String title) =>
    Note.create(now: local).copyWith(title: title);

Finder tab(String name) => find.byKey(ValueKey('nav-$name'));

final favoritesTile = find.byKey(const ValueKey('favorites-tile'));

Future<void> openTab(WidgetTester tester, String name) async {
  await tester.tap(tab(name));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the bar shows three destinations after unlock', (tester) async {
    await startUnlocked(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    for (final (key, label) in [
      ('diary', 'Diary'),
      ('albums', 'Albums'),
      ('stats', 'Statistics'),
    ]) {
      expect(
        find.descendant(of: tab(key), matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(timeline(), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  testWidgets('Albums shows the Favorites tile counting live favorites', (
    tester,
  ) async {
    final a = noteAt(DateTime(2026, 3, 10, 8), 'A');
    final b = noteAt(DateTime(2026, 3, 11, 8), 'B');
    await startUnlocked(
      tester,
      notes: [a, b],
      prepare: (s) async {
        await s.notes.loadAll();
        await s.organizer.load();
        await s.organizer.update((o) => o.setFavorite([a.id], true));
      },
    );
    await openTab(tester, 'albums');
    expect(favoritesTile, findsOneWidget);
    expect(
      find.descendant(of: favoritesTile, matching: find.text('Favorites')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: favoritesTile, matching: find.text('1 note')),
      findsOneWidget,
    );
    expect(timeline(), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('the Statistics tab shows the statistics screen', (tester) async {
    await startUnlocked(tester);
    await openTab(tester, 'stats');
    expect(find.byKey(const ValueKey('stats')), findsOneWidget);
  });

  testWidgets('opening a note hides the bar', (tester) async {
    await startUnlocked(
      tester,
      notes: [noteAt(DateTime(2026, 3, 10, 8), 'Hello')],
    );
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.text('Hello'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('the diary keeps its scroll position across tabs', (
    tester,
  ) async {
    await startUnlocked(
      tester,
      notes: [
        for (var day = 1; day <= 28; day++)
          noteAt(DateTime(2026, 2, day, 8), 'Note $day'),
      ],
    );
    await tester.drag(timeline(), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('Note 28'), findsNothing);
    final visible = find.text('Note 20');
    final before = tester.getTopLeft(visible);

    await openTab(tester, 'albums');
    await openTab(tester, 'diary');

    expect(tester.getTopLeft(visible), before);
  });

  testWidgets('bottom sheets cover the bar', (tester) async {
    final a = noteAt(DateTime(2026, 3, 10, 8), 'A');
    await startUnlocked(
      tester,
      notes: [a],
      prepare: (s) async {
        await s.notes.loadAll();
        await s.organizer.load();
        await s.organizer.update(
          (o) => o.addAlbum(name: 'Trips', emoji: '🌊', color: 0),
        );
      },
    );

    /// While a sheet is open, a tap on the Albums tab does not reach the
    /// bar; then the sheet is closed.
    Future<void> expectBarCovered(String sheet) async {
      expect(find.byType(BottomSheet), findsOneWidget, reason: sheet);
      final bar = tester.renderObject(find.byType(NavigationBar));
      final hit = tester.hitTestOnBinding(tester.getCenter(tab('albums')));
      expect(
        hit.path.any((entry) => entry.target == bar),
        isFalse,
        reason: sheet,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing, reason: sheet);
    }

    await tester.tap(find.byTooltip('Calendar'));
    await tester.pumpAndSettle();
    await expectBarCovered('calendar');
    expect(favoritesTile, findsNothing);

    await tester.longPress(find.byKey(ValueKey('note-${a.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add to album'));
    await tester.pumpAndSettle();
    await expectBarCovered('album picker');
    expect(favoritesTile, findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await openTab(tester, 'albums');
    await tester.tap(find.text('Trips'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add notes'));
    await tester.pumpAndSettle();
    await expectBarCovered('add notes');
    // Still in the album, not back on the grid.
    expect(favoritesTile, findsNothing);
  });

  testWidgets('Android back on Albums or Statistics returns to the diary', (
    tester,
  ) async {
    await startUnlocked(tester);
    for (final name in ['albums', 'stats']) {
      await openTab(tester, name);
      expect(timeline(), findsNothing, reason: name);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(timeline(), findsOneWidget, reason: name);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
        reason: name,
      );
    }
  });
}
