import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/notes/note.dart';
import 'package:nikki/ui/export_flow.dart';
import 'package:nikki/ui/services.dart';

import 'flow_helpers.dart';

/// Exporting some of the notes; the whole diary is in settings_test.dart.
void main() {
  Note noteAt(int day, String title) =>
      Note.create(now: DateTime(2026, 3, day, 8)).copyWith(title: title);

  final a = noteAt(10, 'Tenth');
  final b = noteAt(11, 'Eleventh');
  final c = noteAt(12, 'Twelfth');

  late List<({String name, List<Map<String, dynamic>> notes})> saves;
  late Future<String?> Function() result;

  setUp(() {
    saves = [];
    result = () async => '/saved/file.json';
  });

  Iterable<Object?> savedIds() => saves.single.notes.map((n) => n['id']);

  /// Starts with three notes, two of them in the album "Trips" and hearted,
  /// and an empty album "Empty".
  Future<TestApp> start(WidgetTester tester) => startUnlocked(
    tester,
    notes: [a, b, c],
    prepare: (s) async {
      await s.notes.loadAll();
      await s.organizer.load();
      await s.organizer.update((o) {
        final next = o
            .addAlbum(name: 'Trips', emoji: '🌊', color: 0)
            .setFavorite([a.id, b.id], true);
        return next
            .addToAlbum(next.albums.single.id, [a.id, b.id])
            .addAlbum(name: 'Empty', emoji: '🌊', color: 1);
      });
    },
    overrides: [
      saveFileProvider.overrideWithValue(({
        required Uint8List bytes,
        required String fileName,
      }) async {
        final map = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        saves.add((
          name: fileName,
          notes: (map['notes'] as List).cast<Map<String, dynamic>>(),
        ));
        return result();
      }),
    ],
  );

  Finder card(Note n) => find.byKey(ValueKey('note-${n.id}'));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> select(WidgetTester tester, List<Note> notes) async {
    await tester.longPress(card(notes.first));
    await tester.pumpAndSettle();
    for (final n in notes.skip(1)) {
      await tap(tester, card(n));
    }
  }

  Future<void> openAlbums(WidgetTester tester, String tile) async {
    await tap(tester, find.byKey(const ValueKey('nav-albums')));
    await tap(tester, find.text(tile));
  }

  /// Accepts the warning, then enters the PIN.
  Future<void> confirm(WidgetTester tester, {String pin = '123456'}) async {
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await enterPinWhenAsked(tester, 'Enter your PIN', pin);
  }

  testWidgets('the selected notes are exported and selection mode ends', (
    tester,
  ) async {
    await start(tester);
    await select(tester, [c, a]);
    await tap(tester, find.byTooltip('Export notes'));
    expect(find.text('Export 2 notes?'), findsOneWidget);
    expect(find.textContaining('not encrypted'), findsOneWidget);
    await confirm(tester);
    await pumpUntilFound(tester, find.text('2 notes exported'));
    await tester.pumpAndSettle();
    expect(savedIds(), [a.id, c.id]);
    // The prefix is what deletes copies left in the cache.
    expect(saves.single.name, startsWith('nikki-export-'));
    expect(find.text('2 selected'), findsNothing);
    expect(timeline(), findsOneWidget);
  });

  testWidgets('a wrong PIN exports nothing; back keeps the selection', (
    tester,
  ) async {
    await start(tester);
    await select(tester, [a]);
    await tap(tester, find.byTooltip('Export notes'));
    await confirm(tester, pin: '000000');
    await pumpUntilFound(tester, find.text('Wrong PIN. Try again.'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(saves, isEmpty);
  });

  testWidgets('cancelling the file dialog keeps the selection', (tester) async {
    result = () async => null;
    await start(tester);
    await select(tester, [a]);
    await tap(tester, find.byTooltip('Export notes'));
    await confirm(tester);
    await pumpUntilFound(tester, find.text('1 selected'));
    await settleIo(tester);
    expect(saves, hasLength(1));
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('favorites and albums export their selection', (tester) async {
    await start(tester);
    for (final tile in ['Favorites', 'Trips']) {
      saves.clear();
      await openAlbums(tester, tile);
      await select(tester, [b]);
      await tap(tester, find.byTooltip('Export notes'));
      await confirm(tester);
      await pumpUntilFound(tester, find.text('1 note exported'));
      await tester.pumpAndSettle();
      expect(savedIds(), [b.id], reason: tile);
      expect(find.text('1 selected'), findsNothing, reason: tile);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('the album menu exports the whole album', (tester) async {
    await start(tester);
    await openAlbums(tester, 'Trips');
    await tap(tester, find.byTooltip('More options'));
    await tap(tester, find.text('Export notes'));
    expect(find.text('Export 2 notes?'), findsOneWidget);
    await confirm(tester);
    await pumpUntilFound(tester, find.text('2 notes exported'));
    expect(savedIds(), [a.id, b.id]);
  });

  testWidgets('an empty album has nothing to export', (tester) async {
    await start(tester);
    await openAlbums(tester, 'Empty');
    await tap(tester, find.byTooltip('More options'));
    final item = find.widgetWithText(PopupMenuItem<void>, 'Export notes');
    expect(tester.widget<PopupMenuItem<void>>(item).enabled, isFalse);
  });

  testWidgets('the editor exports its note with the latest edits', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, card(b));
    await tester.enterText(
      find.byKey(const ValueKey('note-body')),
      'Just typed',
    );
    await tap(tester, find.byTooltip('More options'));
    await tester.tap(find.text('Export note'));
    await pumpUntilFound(tester, find.text('Export 1 note?'));
    await tester.pumpAndSettle();
    await confirm(tester);
    await pumpUntilFound(tester, find.text('1 note exported'));
    expect(savedIds(), [b.id]);
    expect(saves.single.notes.single['body'], 'Just typed');
    // Still in the note.
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('note-body')), findsOneWidget);
  });

  testWidgets('a new note cannot be exported before it is saved', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.byTooltip('New note'));
    await tap(tester, find.byTooltip('More options'));
    final item = find.widgetWithText(PopupMenuItem<void>, 'Export note');
    expect(tester.widget<PopupMenuItem<void>>(item).enabled, isFalse);
  });

  testWidgets('locking on the PIN step leaves it and exports nothing', (
    tester,
  ) async {
    final app = await start(tester);
    await select(tester, [a]);
    await tap(tester, find.byTooltip('Export notes'));
    await tap(tester, find.text('Continue'));
    expect(find.text('Needed to export your notes.'), findsOneWidget);
    app.container.read(lockProvider.notifier).lock();
    await tester.pumpAndSettle();
    expect(find.text('Needed to export your notes.'), findsNothing);
    expect(app.container.read(lockProvider), LockState.locked);
    expect(saves, isEmpty);
  });

  testWidgets('the selection count is readable next to the actions', (
    tester,
  ) async {
    await start(tester);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await select(tester, [c]);
    expect(tester.takeException(), isNull);
    final count = tester.getRect(find.text('1 selected'));
    expect(
      count.right,
      lessThanOrEqualTo(
        tester.getRect(find.byTooltip('Add to favorites')).left,
      ),
    );
    final text = tester.renderObject<RenderParagraph>(find.text('1 selected'));
    expect(text.didExceedMaxLines, isFalse);
  });
}
