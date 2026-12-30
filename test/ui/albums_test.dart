import 'dart:io';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/notes/note.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/ui/services.dart';
import 'package:nikki/ui/theme.dart';

import 'flow_helpers.dart';

Note noteAt(DateTime local, String title) =>
    Note.create(now: local).copyWith(title: title);

final march10 = noteAt(DateTime(2026, 3, 10, 8), 'Tenth');
final march11 = noteAt(DateTime(2026, 3, 11, 8), 'Eleventh');
final march12 = noteAt(DateTime(2026, 3, 12, 8), 'Twelfth');
final april2 = noteAt(DateTime(2026, 4, 2, 8), 'April');
final allNotes = [march10, march11, march12, april2];

Finder card(Note n) => find.byKey(ValueKey('note-${n.id}'));

Finder albumTile(Album a) => find.byKey(ValueKey('album-${a.id}'));

final newAlbumTile = find.byKey(const ValueKey('new-album-tile'));
final nameField = find.byKey(const ValueKey('album-name'));

Finder saveButton() => find.widgetWithText(TextButton, 'Save');

Finder doneButton() => find.widgetWithText(FilledButton, 'Done');

Finder pickerRow(String album) => find.widgetWithText(CheckboxListTile, album);

/// Selects [notes] on the timeline and opens the album picker.
Future<void> openPicker(WidgetTester tester, List<Note> notes) async {
  await tester.longPress(card(notes.first));
  await tester.pumpAndSettle();
  for (final n in notes.skip(1)) {
    await tester.tap(card(n));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byTooltip('Add to album'));
  await tester.pumpAndSettle();
}

Future<void> openTab(WidgetTester tester, String name) async {
  await tester.tap(find.byKey(ValueKey('nav-$name')));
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

Future<void> back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Starts with [notes] saved and an album per name in [albums], created in
/// that order.
Future<TestApp> startWithAlbums(
  WidgetTester tester, {
  List<Note> notes = const [],
  List<String> albums = const [],
  Map<String, List<Note>> contents = const {},
}) => startUnlocked(
  tester,
  notes: notes,
  prepare: (s) async {
    await s.notes.loadAll();
    await s.organizer.load();
    for (final (i, name) in albums.indexed) {
      await s.organizer.update(
        (o) => o.addAlbum(
          name: name,
          emoji: '🌊',
          color: i,
          now: DateTime.utc(2026, 1, 1 + i),
        ),
      );
      final id = s.organizer.current.albums.last.id;
      await s.organizer.update(
        (o) => o.addToAlbum(id, [for (final n in contents[name] ?? []) n.id]),
      );
    }
  },
);

Album album(TestApp app, String name) =>
    app.services.organizer.current.albums.firstWhere((a) => a.name == name);

Future<void> openAlbum(WidgetTester tester, TestApp app, String name) async {
  await openTab(tester, 'albums');
  await tester.tap(albumTile(album(app, name)));
  await tester.pumpAndSettle();
}

Future<void> openMenuItem(WidgetTester tester, String item) async {
  await tester.tap(find.byTooltip('More options'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

/// Path and bytes of every note file.
Map<String, List<int>> noteFiles(TestApp app) => {
  for (final f in Directory('${app.root.path}/notes').listSync())
    f.path: (f as File).readAsBytesSync(),
};

void main() {
  testWidgets('a new album shows its emoji, name and "0 notes"', (
    tester,
  ) async {
    final app = await startUnlocked(tester);
    await openTab(tester, 'albums');
    await tester.tap(newAlbumTile);
    await tester.pumpAndSettle();
    await tester.enterText(nameField, '  Travels  ');
    await tester.tap(find.byKey(const ValueKey('emoji-✈️')));
    await tester.tap(find.byKey(const ValueKey('color-3')));
    await tester.pump();
    await tapAndSave(tester, saveButton());

    final created = app.services.organizer.current.albums.single;
    expect(created.name, 'Travels');
    expect(created.emoji, '✈️');
    expect(created.color, 3);
    final tile = albumTile(created);
    for (final text in ['✈️', 'Travels', '0 notes']) {
      expect(
        find.descendant(of: tile, matching: find.text(text)),
        findsOneWidget,
      );
    }
    // Favorites first, the new-album tile last.
    final favorites = find.byKey(const ValueKey('favorites-tile'));
    expect(
      tester.getTopLeft(favorites).dx,
      lessThan(tester.getTopLeft(tile).dx),
    );
    expect(
      tester.getTopLeft(newAlbumTile).dy,
      greaterThan(tester.getTopLeft(tile).dy),
    );
  });

  testWidgets('Save stays disabled while the name is blank or too long', (
    tester,
  ) async {
    await startUnlocked(tester);
    await openTab(tester, 'albums');
    await tester.tap(newAlbumTile);
    await tester.pumpAndSettle();
    bool saveEnabled() =>
        tester.widget<TextButton>(saveButton()).onPressed != null;

    expect(saveEnabled(), isFalse);
    await tester.enterText(nameField, '   ');
    await tester.pump();
    expect(saveEnabled(), isFalse);
    await tester.enterText(nameField, 'A');
    await tester.pump();
    expect(saveEnabled(), isTrue);

    // 20 emoji are 40 UTF-16 code units, the most a name may have.
    final longest = '😀' * 20;
    await tester.enterText(nameField, longest);
    await tester.pump();
    await tester.enterText(nameField, '$longest!');
    await tester.pump();
    expect(tester.widget<TextField>(nameField).controller!.text, longest);
    expect(saveEnabled(), isTrue);
  });

  testWidgets('the editor sheet adds the note; the tile counts it', (
    tester,
  ) async {
    final app = await startWithAlbums(
      tester,
      notes: [march10],
      albums: ['Travels'],
    );
    await tester.tap(card(march10));
    await tester.pumpAndSettle();
    await openMenuItem(tester, 'Add to album');
    await tester.tap(pickerRow('Travels'));
    await tester.pumpAndSettle();
    await tapAndSave(tester, doneButton());
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('1 note added to Travels'), findsOneWidget);
    expect(album(app, 'Travels').noteIds, {march10.id});
    await tester.pageBack();
    await tester.pumpAndSettle();

    await openTab(tester, 'albums');
    expect(
      find.descendant(
        of: albumTile(album(app, 'Travels')),
        matching: find.text('1 note'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('"Add to album" in the editor waits for a saved note', (
    tester,
  ) async {
    await startWithAlbums(tester, albums: ['Travels']);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<PopupMenuItem<void>>(
            find.widgetWithText(PopupMenuItem<void>, 'Add to album'),
          )
          .enabled,
      isFalse,
    );
  });

  testWidgets('a note in two albums appears in both', (tester) async {
    final app = await startWithAlbums(
      tester,
      notes: [march10, march11],
      albums: ['Travels', 'Family'],
    );
    await openPicker(tester, [march10]);
    await tester.tap(pickerRow('Travels'));
    await tester.tap(pickerRow('Family'));
    await tester.pumpAndSettle();
    await tapAndSave(tester, doneButton());
    expect(find.text('Albums updated'), findsOneWidget);

    for (final name in ['Travels', 'Family']) {
      expect(album(app, name).noteIds, {march10.id});
      await openAlbum(tester, app, name);
      expect(card(march10), findsOneWidget);
      expect(card(march11), findsNothing);
      await back(tester);
      await openTab(tester, 'diary');
    }
  });

  testWidgets('Done adds the selection, says so and ends selection mode', (
    tester,
  ) async {
    final app = await startWithAlbums(
      tester,
      notes: [march10, march11],
      albums: ['Travels'],
    );
    await openPicker(tester, [march10, march11]);
    expect(find.text('Add 2 notes to'), findsOneWidget);
    expect(tester.widget<FilledButton>(doneButton()).onPressed, isNull);

    await tester.tap(pickerRow('Travels'));
    await tester.pumpAndSettle();
    // Only a draft so far.
    expect(album(app, 'Travels').noteIds, isEmpty);
    await tapAndSave(tester, doneButton());

    expect(album(app, 'Travels').noteIds, {march10.id, march11.id});
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('2 selected'), findsNothing);
    expect(find.text('2 notes added to Travels'), findsOneWidget);
  });

  testWidgets('leaving the picker without Done changes nothing', (
    tester,
  ) async {
    final app = await startWithAlbums(
      tester,
      notes: [march10],
      albums: ['Travels'],
    );
    await openPicker(tester, [march10]);
    await tester.tap(pickerRow('Travels'));
    await tester.pumpAndSettle();
    await back(tester);
    await settleIo(tester);

    expect(find.byType(BottomSheet), findsNothing);
    expect(album(app, 'Travels').noteIds, isEmpty);
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a mixed box fills, empties, then returns to mixed', (
    tester,
  ) async {
    final app = await startWithAlbums(
      tester,
      notes: [march10, march11],
      albums: ['Travels'],
      contents: {
        'Travels': [march10],
      },
    );
    await openPicker(tester, [march10, march11]);
    final box = pickerRow('Travels');
    bool? value() => tester.widget<CheckboxListTile>(box).value;
    bool canSave() =>
        tester.widget<FilledButton>(doneButton()).onPressed != null;
    expect((value(), canSave()), (null, false));
    await tester.tap(box);
    await tester.pumpAndSettle();
    expect((value(), canSave()), (true, true));
    await tester.tap(box);
    await tester.pumpAndSettle();
    expect((value(), canSave()), (false, true));
    await tester.tap(box);
    await tester.pumpAndSettle();
    expect((value(), canSave()), (null, false));

    await tester.tap(box);
    await tester.pumpAndSettle();
    await tapAndSave(tester, doneButton());
    expect(album(app, 'Travels').noteIds, {march10.id, march11.id});
    // The other one was already there.
    expect(find.text('1 note added to Travels'), findsOneWidget);
  });

  testWidgets('unticking an album removes the selection from it', (
    tester,
  ) async {
    final app = await startWithAlbums(
      tester,
      notes: [march10, march11],
      albums: ['Travels'],
      contents: {
        'Travels': [march10, march11],
      },
    );
    await openPicker(tester, [march10]);
    await tester.tap(pickerRow('Travels'));
    await tester.pumpAndSettle();
    await tapAndSave(tester, doneButton());
    expect(album(app, 'Travels').noteIds, {march11.id});
    expect(find.text('1 note removed from Travels'), findsOneWidget);
  });

  testWidgets('"New album" in the picker saves it with the other ticks', (
    tester,
  ) async {
    final app = await startWithAlbums(
      tester,
      notes: [march10, march11],
      albums: ['Travels', 'Work'],
    );
    await openPicker(tester, [march10]);
    await tester.tap(pickerRow('Travels'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New album'));
    await tester.pumpAndSettle();
    await tester.enterText(nameField, 'Family');
    await tester.pump();
    await tapAndSave(tester, saveButton());

    expect(album(app, 'Family').noteIds, {march10.id});
    expect(album(app, 'Travels').noteIds, {march10.id});
    expect(album(app, 'Work').noteIds, isEmpty);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('1 selected'), findsNothing);
    expect(find.text('Albums updated'), findsOneWidget);
  });

  testWidgets('picker rows show how many notes each album has', (tester) async {
    await startWithAlbums(
      tester,
      notes: [march10, march11],
      albums: ['Travels'],
      contents: {
        'Travels': [march10],
      },
    );
    await openPicker(tester, [march11]);
    expect(
      find.descendant(of: pickerRow('Travels'), matching: find.text('1 note')),
      findsOneWidget,
    );
  });

  testWidgets('Add notes > A period adds the notes dated in it', (
    tester,
  ) async {
    final app = await startWithAlbums(
      tester,
      notes: allNotes,
      albums: ['Travels'],
    );
    await openAlbum(tester, app, 'Travels');
    expect(find.text('No notes in this album yet.'), findsOneWidget);
    await openMenuItem(tester, 'Add notes');
    await tester.tap(find.text('A period'));
    await tester.pumpAndSettle();

    // From defaults to the oldest day, to to the newest.
    await tester.tap(find.byKey(const ValueKey('period-from')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('11'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('period-to')));
    await tester.pumpAndSettle();
    // The picker opens on April; go back to March.
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('12'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tapAndSave(tester, find.widgetWithText(FilledButton, 'Add notes'));

    expect(album(app, 'Travels').noteIds, {march11.id, march12.id});
    expect(card(march11), findsOneWidget);
    expect(card(march12), findsOneWidget);
    expect(card(march10), findsNothing);
    // Newest first.
    expect(
      tester.getTopLeft(card(march12)).dy,
      lessThan(tester.getTopLeft(card(march11)).dy),
    );
  });

  testWidgets('Add notes > All notes adds every live note', (tester) async {
    final app = await startWithAlbums(
      tester,
      notes: allNotes,
      albums: ['Travels'],
    );
    await openAlbum(tester, app, 'Travels');
    await openMenuItem(tester, 'Add notes');
    await tapAndSave(tester, find.text('All notes'));
    expect(album(app, 'Travels').noteIds, {for (final n in allNotes) n.id});
    for (final n in allNotes) {
      expect(card(n), findsOneWidget);
    }
  });

  testWidgets('Add notes > Choose notes adds the picked ones', (tester) async {
    final app = await startWithAlbums(
      tester,
      notes: allNotes,
      albums: ['Travels'],
      contents: {
        'Travels': [march10],
      },
    );
    await openAlbum(tester, app, 'Travels');
    await openMenuItem(tester, 'Add notes');
    await tester.tap(find.text('Choose notes'));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    // Notes already in the album are not offered.
    expect(find.descendant(of: sheet, matching: card(march10)), findsNothing);
    final add = find.widgetWithText(FilledButton, 'Add notes');
    expect(tester.widget<FilledButton>(add).onPressed, isNull);
    await tester.tap(find.descendant(of: sheet, matching: card(april2)));
    await tester.pump();
    await tapAndSave(tester, add);
    expect(album(app, 'Travels').noteIds, {march10.id, april2.id});
  });

  testWidgets('deleting an album keeps every note', (tester) async {
    final app = await startWithAlbums(
      tester,
      notes: [march10, march11],
      albums: ['Travels'],
      contents: {
        'Travels': [march10, march11],
      },
    );
    final before = noteFiles(app);
    await openAlbum(tester, app, 'Travels');
    await openMenuItem(tester, 'Delete album');
    expect(find.text('The notes will not be deleted.'), findsOneWidget);
    await tapAndSave(tester, find.widgetWithText(TextButton, 'Delete'));

    expect(app.services.organizer.current.albums, isEmpty);
    expect(find.text('Travels'), findsNothing);
    expect(find.byKey(const ValueKey('favorites-tile')), findsOneWidget);
    expect(noteFiles(app), before);
    await openTab(tester, 'diary');
    expect(card(march10), findsOneWidget);
    expect(card(march11), findsOneWidget);
  });

  testWidgets('Edit changes the name, emoji and color', (tester) async {
    final app = await startWithAlbums(tester, albums: ['Travels']);
    await openAlbum(tester, app, 'Travels');
    await openMenuItem(tester, 'Edit');
    expect(tester.widget<TextField>(nameField).controller!.text, 'Travels');
    await tester.enterText(nameField, 'Trips');
    await tester.tap(find.byKey(const ValueKey('emoji-🏔️')));
    await tester.tap(find.byKey(const ValueKey('color-5')));
    await tester.pump();
    await tapAndSave(tester, saveButton());
    final edited = app.services.organizer.current.albums.single;
    expect((edited.name, edited.emoji, edited.color), ('Trips', '🏔️', 5));
    expect(find.text('🏔️ Trips'), findsOneWidget);
  });

  testWidgets('removing from an album keeps the note', (tester) async {
    final app = await startWithAlbums(
      tester,
      notes: [march10, march11],
      albums: ['Travels'],
      contents: {
        'Travels': [march10, march11],
      },
    );
    final before = noteFiles(app);
    await openAlbum(tester, app, 'Travels');
    await tester.longPress(card(march10));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    await tapAndSave(tester, find.byTooltip('Remove from album'));

    expect(album(app, 'Travels').noteIds, {march11.id});
    expect(card(march10), findsNothing);
    expect(find.text('1 selected'), findsNothing);
    expect(noteFiles(app), before);
    await back(tester);
    await openTab(tester, 'diary');
    expect(card(march10), findsOneWidget);
  });

  testWidgets('the heart in album selection marks favorites', (tester) async {
    final app = await startWithAlbums(
      tester,
      notes: [march10],
      albums: ['Travels'],
      contents: {
        'Travels': [march10],
      },
    );
    await openAlbum(tester, app, 'Travels');
    await tester.longPress(card(march10));
    await tester.pumpAndSettle();
    await tapAndSave(tester, find.byTooltip('Add to favorites'));
    expect(app.services.organizer.current.favorites, {march10.id});
    // Back leaves selection first, then the album.
    await back(tester);
    expect(find.text('1 selected'), findsNothing);
    expect(card(march10), findsOneWidget);
    await back(tester);
    expect(albumTile(album(app, 'Travels')), findsOneWidget);
  });

  testWidgets('a note created from an album FAB lands in that album', (
    tester,
  ) async {
    final app = await startWithAlbums(tester, albums: ['Travels']);
    await openAlbum(tester, app, 'Travels');
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('note-title')),
      'Invented',
    );
    await tester.pump(const Duration(seconds: 2));
    await settleIo(tester);
    final note = app.services.notes.notes.single;
    expect(album(app, 'Travels').noteIds, {note.id});
    // Later saves do not add it again or fail.
    await tester.enterText(
      find.byKey(const ValueKey('note-title')),
      'Invented too',
    );
    await tester.pump(const Duration(seconds: 2));
    await settleIo(tester);
    await tester.pageBack();
    await settleIo(tester);
    await tester.pumpAndSettle();
    cancelQueuedBackup(app);
    expect(card(note), findsOneWidget);
  });

  testWidgets('tapping the Albums tab inside an album returns to the grid', (
    tester,
  ) async {
    final app = await startWithAlbums(tester, albums: ['Travels']);
    await openAlbum(tester, app, 'Travels');
    expect(find.text('🌊 Travels'), findsOneWidget);
    await openTab(tester, 'albums');
    expect(find.text('🌊 Travels'), findsNothing);
    expect(albumTile(album(app, 'Travels')), findsOneWidget);
  });

  testWidgets('an unknown album goes back to the grid', (tester) async {
    await startWithAlbums(tester, albums: ['Travels']);
    await openTab(tester, 'albums');
    GoRouter.of(tester.element(newAlbumTile)).go('/albums/unknown');
    await tester.pumpAndSettle();
    expect(newAlbumTile, findsOneWidget);
  });

  testWidgets('tiles fit long names at a large text size', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await startWithAlbums(
      tester,
      albums: ['Mountain trips with the family 2026'],
    );
    await openTab(tester, 'albums');
    expect(MediaQuery.textScalerOf(tester.element(newAlbumTile)).scale(10), 20);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long name is not hidden by the note count on a small '
      'phone, at any text size', (tester) async {
    const name = 'Mountain trips with the family, 2026';
    final app = await startWithAlbums(tester, albums: [name]);
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openTab(tester, 'albums');
    final tile = albumTile(album(app, name));
    for (final scale in [1.0, 1.3, 2.0]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final title = tester.renderObject<RenderParagraph>(
        find.descendant(of: tile, matching: find.text(name)),
      );
      // The title gets the height its lines need: it is not squeezed.
      expect(
        title.size.height,
        closeTo(title.getMaxIntrinsicHeight(title.size.width), 0.5),
        reason: 'x$scale',
      );
      final count = find.descendant(of: tile, matching: find.text('0 notes'));
      expect(
        tester
            .getBottomLeft(find.descendant(of: tile, matching: find.text(name)))
            .dy,
        lessThanOrEqualTo(tester.getTopLeft(count).dy),
        reason: 'x$scale',
      );
      expect(
        tester.getBottomLeft(count).dy,
        lessThanOrEqualTo(tester.getBottomLeft(tile).dy),
        reason: 'x$scale',
      );
    }
  });

  test('the album palette has one readable color per index', () {
    expect(NikkiColors.albumPalette, hasLength(albumColorCount));
    expect(NikkiColors.albumPalette.toSet(), hasLength(albumColorCount));
    for (final c in NikkiColors.albumPalette) {
      // WCAG contrast of white text on the tile.
      final contrast = 1.05 / (c.computeLuminance() + 0.05);
      expect(contrast, greaterThanOrEqualTo(4.5), reason: '$c');
    }
  });

  testWidgets('locking inside an album does not navigate to the grid', (
    tester,
  ) async {
    final app = await startWithAlbums(tester, albums: ['Travels']);
    await openAlbum(tester, app, 'Travels');
    final router = GoRouter.of(tester.element(find.text('🌊 Travels')));
    final visited = <String>[];
    router.routeInformationProvider.addListener(
      () => visited.add(router.routeInformationProvider.value.uri.path),
    );
    app.container.read(lockProvider.notifier).lock();
    await tester.pumpAndSettle();
    expect(visited, isNot(contains('/albums')));
    expect(find.text('Enter your PIN'), findsOneWidget);
  });

  testWidgets('Add notes with nothing to add closes without writing', (
    tester,
  ) async {
    final app = await startWithAlbums(tester, albums: ['Travels']);
    final updatedAt = app.services.organizer.current.updatedAt;
    await openAlbum(tester, app, 'Travels');
    await openMenuItem(tester, 'Add notes');
    await tapAndSave(tester, find.text('All notes'));
    expect(find.byType(BottomSheet), findsNothing);
    expect(app.services.organizer.current.updatedAt, updatedAt);
  });
}
