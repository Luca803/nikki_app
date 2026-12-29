import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/notes/note.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/ui/preferences.dart';
import 'package:nikki/ui/services.dart';

import 'flow_helpers.dart';

Note noteAt(DateTime local, String title) =>
    Note.create(now: local).copyWith(title: title);

final first = noteAt(DateTime(2026, 3, 10, 8), 'First');
final second = noteAt(DateTime(2026, 3, 11, 8), 'Second');

Finder card(Note n) => find.byKey(ValueKey('note-${n.id}'));
Finder onCard(Note n, String text) =>
    find.descendant(of: card(n), matching: find.text(text));
Finder pick(String key) => find.byKey(ValueKey('pick-tag-$key'));
Finder editorChip(String key) => find.byKey(ValueKey('editor-tag-$key'));
final addChip = find.byKey(const ValueKey('editor-add-tag'));

/// Starts with [notes], a personal tag per name in [personal] and, per note,
/// the tags in [tags] (theme ids or personal tag names).
Future<TestApp> start(
  WidgetTester tester, {
  List<Note>? notes,
  List<String> personal = const [],
  Map<Note, List<String>> tags = const {},
  DisplayPrefs prefs = englishPrefs,
}) => startUnlocked(
  tester,
  prefs: prefs,
  notes: notes ?? [first, second],
  prepare: (s) async {
    await s.notes.loadAll();
    await s.organizer.load();
    for (final name in personal) {
      await s.organizer.update((o) => o.addPersonalTag(name: name));
    }
    for (final MapEntry(key: note, value: keys) in tags.entries) {
      for (final key in keys) {
        final id = ThemeTag.fromId(key) != null
            ? key
            : s.organizer.current.personalTags
                  .firstWhere((t) => t.name == key)
                  .id;
        await s.organizer.update((o) => o.addTag([note.id], id));
      }
    }
  },
);

String tagId(TestApp app, String name) => app
    .services
    .organizer
    .current
    .personalTags
    .firstWhere((t) => t.name == name)
    .id;

Set<String> visible(TestApp app, Note n) =>
    app.services.organizer.current.visibleTags(n.id);

Map<String, List<int>> noteFiles(TestApp app) => {
  for (final f in Directory('${app.root.path}/notes').listSync())
    f.path: (f as File).readAsBytesSync(),
};

/// Taps [finder], waits for the organizer write and cancels the backup run
/// that it queues.
Future<void> tapAndSave(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await settleIo(tester);
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(Navigator).first))
      .read(appServicesProvider)
      .scheduler
      .dispose();
}

Future<void> closeSheet(WidgetTester tester) async {
  await tester.tapAt(const Offset(20, 20));
  await tester.pumpAndSettle();
}

Future<void> openNote(WidgetTester tester, Note n) async {
  await tester.tap(card(n));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a card shows themes in order, then personal tags by name, '
      'at most three and the number of the others', (tester) async {
    final handle = tester.ensureSemantics();
    await start(
      tester,
      personal: ['zeta', 'Alpha', 'beta'],
      tags: {
        first: ['zeta', 'stress', 'beta', 'Alpha', 'lavoro'],
        second: ['salute'],
      },
    );
    for (final name in ['Work', 'Stress', 'Alpha', '+2']) {
      expect(onCard(first, name), findsOneWidget, reason: name);
    }
    expect(onCard(first, 'beta'), findsNothing);
    expect(
      tester.getTopLeft(onCard(first, 'Work')).dx,
      lessThan(tester.getTopLeft(onCard(first, 'Stress')).dx),
    );
    expect(onCard(second, 'Health'), findsOneWidget);
    // Under the title, above the time.
    expect(
      tester.getTopLeft(onCard(second, 'Health')).dy,
      greaterThan(tester.getBottomLeft(onCard(second, 'Second')).dy),
    );
    // Screen readers get every name, also the ones not drawn.
    expect(
      tester.getSemantics(onCard(first, 'First')).label,
      contains('Tags: Work, Stress, Alpha, beta, zeta'),
    );
    handle.dispose();
  });

  testWidgets('theme names follow the language', (tester) async {
    await start(
      tester,
      prefs: const DisplayPrefs(language: AppLanguage.italian),
      tags: {
        first: ['lavoro'],
      },
    );
    expect(onCard(first, 'Lavoro'), findsOneWidget);
  });

  testWidgets('long tag names at text scale 2 do not overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final long = 'W' * 30;
    final app = await start(
      tester,
      personal: [long, '${'M' * 29}2'],
      tags: {
        first: ['crescita_personale', long, '${'M' * 29}2', 'amicizia'],
      },
    );
    expect(tester.takeException(), isNull);
    await openNote(tester, first);
    expect(editorChip(tagId(app, long)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the editor removes and adds tags without writing the note', (
    tester,
  ) async {
    final app = await start(
      tester,
      personal: ['Trip'],
      tags: {
        first: ['lavoro'],
      },
    );
    final before = noteFiles(app);
    await openNote(tester, first);
    expect(editorChip('lavoro'), findsOneWidget);

    await tapAndSave(tester, find.byTooltip('Remove tag Work'));
    expect(visible(app, first), isEmpty);
    expect(app.services.organizer.current.noteTags[first.id]!.removed, {
      'lavoro',
    });
    expect(editorChip('lavoro'), findsNothing);

    await tester.tap(addChip);
    await tester.pumpAndSettle();
    await tapAndSave(tester, pick('salute'));
    await tapAndSave(tester, pick(tagId(app, 'Trip')));
    await closeSheet(tester);
    expect(visible(app, first), {'salute', tagId(app, 'Trip')});
    expect(editorChip('salute'), findsOneWidget);
    expect(editorChip(tagId(app, 'Trip')), findsOneWidget);
    expect(visible(app, second), isEmpty);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await settleIo(tester);
    expect(onCard(first, 'Trip'), findsOneWidget);
    expect(noteFiles(app), before);
  });

  testWidgets('"New tag" creates a tag and puts it on the note', (
    tester,
  ) async {
    final app = await start(tester);
    await openNote(tester, first);
    await tester.tap(addChip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('New tag'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('tag-name')), ' Trip ');
    await tester.pump();
    await tapAndSave(tester, find.widgetWithText(TextButton, 'Save'));
    final id = tagId(app, 'Trip');
    expect(visible(app, first), {id});
    expect(tester.widget<CheckboxListTile>(pick(id)).value, isTrue);
  });

  testWidgets('a new note can be tagged once it is saved', (tester) async {
    final app = await start(tester, notes: []);
    await tester.tap(find.byTooltip('New note'));
    await tester.pumpAndSettle();
    expect(tester.widget<ActionChip>(addChip).onPressed, isNull);
    await tester.tap(addChip);
    await tester.pumpAndSettle();
    expect(find.text('Write something to add tags'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('note-body')), 'text');
    await tester.pump(const Duration(seconds: 2));
    await settleIo(tester);
    expect(tester.widget<ActionChip>(addChip).onPressed, isNotNull);
    app.services.scheduler.dispose();
  });

  testWidgets('selection: a mixed tag goes to all notes, then off all', (
    tester,
  ) async {
    final app = await start(
      tester,
      tags: {
        first: ['lavoro'],
      },
    );
    final before = noteFiles(app);
    await tester.longPress(card(first));
    await tester.pumpAndSettle();
    await tester.tap(card(second));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tags'));
    await tester.pumpAndSettle();
    bool? value(String key) => tester.widget<CheckboxListTile>(pick(key)).value;
    expect(value('lavoro'), isNull);
    expect(value('salute'), isFalse);

    await tapAndSave(tester, pick('lavoro'));
    expect(value('lavoro'), isTrue);
    expect(visible(app, first), {'lavoro'});
    expect(visible(app, second), {'lavoro'});

    await tapAndSave(tester, pick('lavoro'));
    expect(value('lavoro'), isFalse);
    expect(visible(app, first), isEmpty);
    expect(visible(app, second), isEmpty);

    await tapAndSave(tester, pick('salute'));
    expect(visible(app, first), {'salute'});
    expect(visible(app, second), {'salute'});
    expect(noteFiles(app), before);
  });

  testWidgets('selection in Favorites and in an album offers Tags', (
    tester,
  ) async {
    final app = await start(tester);
    await tester.runAsync(() async {
      await app.services.organizer.update(
        (o) => o
            .setFavorite([first.id], true)
            .addAlbum(name: 'Travels', emoji: '🌊', color: 0),
      );
      await app.services.organizer.update(
        (o) => o.addToAlbum(o.albums.single.id, [first.id]),
      );
    });
    await tester.tap(find.byKey(const ValueKey('nav-albums')));
    await tester.pumpAndSettle();
    for (final tile in [
      find.byKey(const ValueKey('favorites-tile')),
      find.byKey(
        ValueKey('album-${app.services.organizer.current.albums.single.id}'),
      ),
    ]) {
      await tester.tap(tile);
      await tester.pumpAndSettle();
      await tester.longPress(card(first).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tags'));
      await tester.pumpAndSettle();
      expect(pick('lavoro'), findsOneWidget);
      await closeSheet(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });
}
