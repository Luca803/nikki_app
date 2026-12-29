import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/notes/note.dart';
import 'package:nikki/organizer/organizer_store.dart';
import 'package:nikki/ui/services.dart';

import 'flow_helpers.dart';

Note noteAt(DateTime local, String title) =>
    Note.create(now: local).copyWith(title: title);

final older = noteAt(DateTime(2026, 3, 10, 8), 'Older');
final newer = noteAt(DateTime(2026, 3, 11, 8), 'Newer');

Finder card(Note n) => find.byKey(ValueKey('note-${n.id}'));

Finder heartOn(Note n) =>
    find.descendant(of: card(n), matching: find.byIcon(Icons.favorite));

final favoritesTile = find.byKey(const ValueKey('favorites-tile'));

Finder tileCount(String count) =>
    find.descendant(of: favoritesTile, matching: find.text(count));

final editorHeart = find.byKey(const ValueKey('editor-favorite'));

Future<void> openTab(WidgetTester tester, String name) async {
  await tester.tap(find.byKey(ValueKey('nav-$name')));
  await tester.pumpAndSettle();
}

Future<void> openFavorites(WidgetTester tester) async {
  await openTab(tester, 'albums');
  await tester.tap(favoritesTile);
  await tester.pumpAndSettle();
}

/// Taps [finder] and waits for the organizer write it starts, then cancels
/// the backup run that the write queues.
Future<void> tapAndSave(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await settleIo(tester);
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(Navigator).first))
      .read(appServicesProvider)
      .scheduler
      .dispose();
}

/// The system back button.
Future<void> back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Marks [notes] as favorites before the app starts.
Future<TestApp> startWithFavorites(WidgetTester tester, List<Note> favorites) =>
    startUnlocked(
      tester,
      notes: [older, newer],
      prepare: (s) async {
        await s.notes.loadAll();
        await s.organizer.load();
        await s.organizer.update(
          (o) => o.setFavorite([for (final n in favorites) n.id], true),
        );
      },
    );

/// Path and bytes of every note file.
Map<String, List<int>> noteFiles(TestApp app) => {
  for (final f in Directory('${app.root.path}/notes').listSync())
    f.path: (f as File).readAsBytesSync(),
};

void main() {
  testWidgets('the editor heart marks the card and counts on the tile', (
    tester,
  ) async {
    final app = await startUnlocked(tester, notes: [older, newer]);
    expect(heartOn(older), findsNothing);
    final before = noteFiles(app);

    await tester.tap(card(older));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add to favorites'), findsOneWidget);
    await tapAndSave(tester, editorHeart);
    expect(find.byTooltip('Remove from favorites'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(heartOn(older), findsOneWidget);
    expect(heartOn(newer), findsNothing);
    expect(app.services.organizer.current.favorites, {older.id});
    // A heart change writes no note file.
    expect(noteFiles(app), before);
    await openTab(tester, 'albums');
    expect(tileCount('1 note'), findsOneWidget);
  });

  testWidgets('the editor heart waits for a new note to be saved', (
    tester,
  ) async {
    await startUnlocked(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(editorHeart).onPressed, isNull);

    await tester.enterText(
      find.byKey(const ValueKey('note-title')),
      'Invented',
    );
    await tester.pump(const Duration(seconds: 2));
    await settleIo(tester);
    expect(tester.widget<IconButton>(editorHeart).onPressed, isNotNull);
  });

  testWidgets('selection mode adds and then removes two hearts', (
    tester,
  ) async {
    final app = await startUnlocked(tester, notes: [older, newer]);
    final before = noteFiles(app);

    await tester.longPress(card(older));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    await tester.tap(card(newer));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);

    await tapAndSave(tester, find.byTooltip('Add to favorites'));
    expect(app.services.organizer.current.favorites, {older.id, newer.id});
    expect(heartOn(older), findsOneWidget);
    expect(heartOn(newer), findsOneWidget);

    await tapAndSave(tester, find.byTooltip('Remove from favorites'));
    expect(app.services.organizer.current.favorites, isEmpty);
    expect(heartOn(older), findsNothing);
    expect(heartOn(newer), findsNothing);
    expect(noteFiles(app), before);
  });

  testWidgets('a mixed selection adds the missing hearts', (tester) async {
    final app = await startWithFavorites(tester, [older]);
    await tester.longPress(card(older));
    await tester.pumpAndSettle();
    await tester.tap(card(newer));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    await tapAndSave(tester, find.byTooltip('Add to favorites'));
    expect(app.services.organizer.current.favorites, {older.id, newer.id});
  });

  testWidgets('selection ends with X, back, or deselecting the last', (
    tester,
  ) async {
    await startUnlocked(tester, notes: [older, newer]);

    await tester.longPress(card(older));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsNothing);

    await tester.longPress(card(older));
    await tester.pumpAndSettle();
    await back(tester);
    expect(find.text('1 selected'), findsNothing);
    expect(timeline(), findsOneWidget);

    await tester.longPress(card(older));
    await tester.pumpAndSettle();
    await tester.tap(card(older));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsNothing);
    expect(find.byKey(const ValueKey('note-title')), findsNothing);
  });

  testWidgets('search results can be selected; back leaves selection first', (
    tester,
  ) async {
    await startUnlocked(tester, notes: [older, newer]);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.longPress(card(older));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    await back(tester);
    expect(find.text('1 selected'), findsNothing);
    expect(find.byKey(const ValueKey('search-field')), findsOneWidget);
  });

  testWidgets('Favorites lists the favorite notes, newest first', (
    tester,
  ) async {
    final app = await startWithFavorites(tester, [older, newer]);
    await openFavorites(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(
      tester.getTopLeft(card(newer)).dy,
      lessThan(tester.getTopLeft(card(older)).dy),
    );

    await tester.longPress(card(newer));
    await tester.pumpAndSettle();
    await tapAndSave(tester, find.byTooltip('Remove from favorites'));
    expect(app.services.organizer.current.favorites, {older.id});
    expect(card(newer), findsNothing);
    expect(card(older), findsOneWidget);
    expect(find.text('1 selected'), findsNothing);
  });

  testWidgets('an empty Favorites screen says how to fill it', (tester) async {
    await startUnlocked(tester, notes: [older]);
    await openFavorites(tester);
    expect(
      find.text('Tap the heart on a note to find it here.'),
      findsOneWidget,
    );
  });

  testWidgets('a deleted favorite leaves Favorites and its count', (
    tester,
  ) async {
    await startWithFavorites(tester, [older]);
    await openFavorites(tester);
    await tester.tap(card(older));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await pumpUntilFound(
      tester,
      find.text('Tap the heart on a note to find it here.'),
    );
    await tester.pumpAndSettle();
    expect(card(older), findsNothing);
    await back(tester);
    expect(tileCount('0 notes'), findsOneWidget);
  });

  testWidgets('a failed heart save shows an error and queues no backup', (
    tester,
  ) async {
    var queued = 0;
    final app = await startUnlocked(
      tester,
      notes: [older],
      onChangeQueued: () async => queued++,
    );
    // A directory in the way of the organizer file makes the write fail.
    Directory('${app.root.path}/${OrganizerStore.fileName}').createSync();
    await tester.longPress(card(older));
    await tester.pumpAndSettle();
    await tapAndSave(tester, find.byTooltip('Add to favorites'));
    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
    expect(heartOn(older), findsNothing);
    expect(find.text('1 selected'), findsOneWidget);
    expect(queued, 0);
  });

  testWidgets('every heart write queues a backup', (tester) async {
    var queued = 0;
    final app = await startUnlocked(
      tester,
      notes: [older],
      onChangeQueued: () async => queued++,
    );
    await tester.longPress(card(older));
    await tester.pumpAndSettle();
    await tapAndSave(tester, find.byTooltip('Add to favorites'));
    expect(queued, 1);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.tap(card(older));
    await tester.pumpAndSettle();
    await tapAndSave(tester, editorHeart);
    expect(queued, 2);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.longPress(card(older));
    await tester.pumpAndSettle();
    await tapAndSave(tester, find.byTooltip('Add to favorites'));
    await tester.tap(find.byTooltip('Close'));
    await openFavorites(tester);
    await tester.longPress(card(older));
    await tester.pumpAndSettle();
    await tapAndSave(tester, find.byTooltip('Remove from favorites'));
    expect(queued, 4);
    cancelQueuedBackup(app);
  });

  testWidgets('a favorite that left and came back is not selected', (
    tester,
  ) async {
    final app = await startWithFavorites(tester, [older, newer]);
    await openFavorites(tester);
    await tester.longPress(card(older));
    await tester.pumpAndSettle();
    await tester.tap(card(newer));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);

    Future<void> setOlder(bool favorite) async {
      await tester.runAsync(
        () => app.services.organizer.update(
          (o) => o.setFavorite([older.id], favorite),
        ),
      );
      await settleIo(tester, rounds: 3);
      await tester.pumpAndSettle();
    }

    await setOlder(false);
    expect(find.text('1 selected'), findsOneWidget);
    await setOlder(true);
    expect(card(older), findsOneWidget);
    expect(find.text('1 selected'), findsOneWidget);
  });

  testWidgets('a note that left and came back to the results is not selected', (
    tester,
  ) async {
    final app = await startUnlocked(tester, notes: [older, newer]);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('search-field')), 'er');
    await tester.pumpAndSettle();
    await tester.longPress(card(older));
    await tester.pumpAndSettle();
    await tester.tap(card(newer));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);

    Future<void> rename(String title) async {
      await tester.runAsync(
        () => app.services.notes.save(older.copyWith(title: title)),
      );
      await settleIo(tester, rounds: 3);
      await tester.pumpAndSettle();
    }

    await rename('Gone');
    expect(card(older), findsNothing);
    expect(find.text('1 selected'), findsOneWidget);
    await rename('Older');
    expect(card(older), findsOneWidget);
    expect(find.text('1 selected'), findsOneWidget);
  });

  testWidgets('back on a tab root returns to the diary', (tester) async {
    var exits = 0;
    // What Android is told, for its predictive back gesture.
    bool? handlesBack;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') exits++;
        if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
          handlesBack = call.arguments as bool;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await startUnlocked(tester);

    await openTab(tester, 'albums');
    expect(handlesBack, isTrue);
    await back(tester);
    expect(timeline(), findsOneWidget);
    await openTab(tester, 'stats');
    expect(handlesBack, isTrue);
    await back(tester);
    expect(timeline(), findsOneWidget);

    await openFavorites(tester);
    await back(tester);
    expect(favoritesTile, findsOneWidget);
    await back(tester);
    expect(timeline(), findsOneWidget);
    expect(exits, 0);

    await back(tester);
    expect(exits, 1);
  });

  testWidgets('a selected card keeps its time readable', (tester) async {
    await startWithFavorites(tester, []);
    await tester.longPress(card(newer));
    await tester.pumpAndSettle();
    final time = find.descendant(of: card(newer), matching: find.text('08:00'));
    final background = tester.widget<Card>(card(newer)).color!;
    expect(
      contrastRatio(paintedTextColor(tester, time), background),
      greaterThanOrEqualTo(4.5),
    );
  });
}
