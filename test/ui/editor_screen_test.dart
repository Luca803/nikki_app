import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/notes/note.dart';
import 'package:nikki/ui/preferences.dart';
import 'package:nikki/ui/screens/timeline_screen.dart';
import 'package:nikki/ui/widgets/day_calendar.dart';

import 'flow_helpers.dart';

const bodyKey = ValueKey('note-body');
const titleKey = ValueKey('note-title');

String header(DateTime d) =>
    '${DateFormat('EEEE').format(d)} ${DateFormat('dd/MM/yyyy').format(d)}';

/// [text] on a timeline card.
Finder onCard(String text) =>
    find.descendant(of: find.byType(NoteCard), matching: find.text(text));

TextEditingController bodyController(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(bodyKey)).controller!;

final dateFieldFinder = find.byKey(const ValueKey('selected-date'));

TextField dateField(WidgetTester tester) =>
    tester.widget<TextField>(dateFieldFinder);

/// Starts with a note of 10 March 2026 and opens its date sheet.
Future<(TestApp, Note)> openDateSheet(WidgetTester tester) async {
  final note = Note.create(now: DateTime(2026, 3, 10, 8))
      .copyWith(title: 'Dated');
  final app = await startUnlocked(tester, notes: [note]);
  await tester.tap(find.text('Dated'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('entry-date')));
  await tester.pumpAndSettle();
  return (app, note);
}

final dateDone = find.widgetWithText(FilledButton, 'Done');

Future<void> openNew(WidgetTester tester) async {
  await tester.tap(find.byTooltip('New note'));
  await tester.pumpAndSettle();
  expect(find.byKey(bodyKey), findsOneWidget);
}

Future<void> goBack(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('new note: typing then back saves it and it appears in '
      'timeline', (tester) async {
    final app = await startUnlocked(tester);
    await openNew(tester);
    await tester.enterText(find.byKey(bodyKey), 'Walked to the lake');
    await tester.pump();
    // System back goes through PopScope.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(bodyKey), findsNothing);
    await pumpUntilFound(tester, onCard('Walked to the lake'));
    expect(timeline(), findsOneWidget);
    expect(app.services.notes.notes, hasLength(1));
    expect(app.services.notes.notes.single.body, 'Walked to the lake');
  });

  testWidgets('autosave after 1 s does not duplicate the note', (tester) async {
    final app = await startUnlocked(tester);
    await openNew(tester);
    await tester.enterText(find.byKey(bodyKey), 'first');
    await tester.pump(const Duration(milliseconds: 500));
    await settleIo(tester, rounds: 5);
    expect(app.services.notes.notes, isEmpty);
    await tester.pump(const Duration(milliseconds: 600));
    await settleIo(tester);
    expect(app.services.notes.notes, hasLength(1));

    await tester.enterText(find.byKey(titleKey), 'Title');
    await tester.enterText(find.byKey(bodyKey), 'first and second');
    await goBack(tester);
    await pumpUntilFound(tester, onCard('Title'));
    expect(app.services.notes.notes, hasLength(1));
    expect(app.services.notes.notes.single.title, 'Title');
    expect(app.services.notes.notes.single.body, 'first and second');
  });

  testWidgets('new note left empty is not saved', (tester) async {
    final app = await startUnlocked(tester);
    await openNew(tester);
    await tester.enterText(find.byKey(bodyKey), '   ');
    await tester.pump(const Duration(seconds: 2));
    await goBack(tester);
    await settleIo(tester);
    expect(app.services.notes.notes, isEmpty);
    expect(
      find.text('Your diary is empty. Tap + to write your first note.'),
      findsOneWidget,
    );
  });

  testWidgets('editing an existing note updates updatedAt but not '
      'createdAt', (tester) async {
    final original = Note.create(now: DateTime(2026, 3, 10, 8))
        .copyWith(title: 'Journal', body: 'old text');
    final app = await startUnlocked(tester, notes: [original]);

    // Opening and leaving without a change keeps updatedAt.
    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Created'), findsOneWidget);
    await goBack(tester);
    await settleIo(tester);
    expect(app.services.notes.byId(original.id)!.updatedAt, original.updatedAt);

    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(bodyKey), 'new text');
    await goBack(tester);
    await pumpUntilFound(tester, onCard('new text'));
    final saved = app.services.notes.byId(original.id)!;
    expect(saved.body, 'new text');
    expect(saved.createdAt, original.createdAt);
    expect(saved.updatedAt.isAfter(original.updatedAt), isTrue);
  });

  testWidgets('changing entryDate moves note to that day group', (
    tester,
  ) async {
    final original = Note.create(now: DateTime(2026, 3, 10, 8))
        .copyWith(title: 'Moving');
    final app = await startUnlocked(tester, notes: [original]);
    expect(find.text(header(DateTime(2026, 3, 10))), findsOneWidget);

    await tester.tap(find.text('Moving'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('entry-date')));
    await tester.pumpAndSettle();
    expect(find.byType(DayCalendar), findsOneWidget);
    expect(dateField(tester).controller!.text, '10/03/2026');
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    expect(find.byType(DayCalendar), findsNothing);
    await goBack(tester);
    await pumpUntilFound(tester, find.text(header(DateTime(2026, 3, 20))));
    expect(find.text(header(DateTime(2026, 3, 10))), findsNothing);
    expect(
      app.services.notes.byId(original.id)!.entryDate,
      DateTime(2026, 3, 20),
    );
  });

  testWidgets('picking the same day in the date sheet changes nothing', (
    tester,
  ) async {
    final original = Note.create(now: DateTime(2026, 3, 10, 8))
        .copyWith(title: 'Same');
    final app = await startUnlocked(tester, notes: [original]);
    await tester.tap(find.text('Same'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('entry-date')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    await goBack(tester);
    final saved = app.services.notes.byId(original.id)!;
    expect(saved.entryDate, DateTime(2026, 3, 10));
    expect(saved.updatedAt, original.updatedAt);
  });

  testWidgets('date sheet header follows the chosen format', (tester) async {
    final original = Note.create(now: DateTime(2026, 3, 10, 8))
        .copyWith(title: 'Fmt');
    final app = await startUnlocked(tester, notes: [original]);
    await app.container
        .read(displayPrefsProvider.notifier)
        .setDateFormat(DateFormatChoice.ymd);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fmt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('entry-date')));
    await tester.pumpAndSettle();
    expect(dateField(tester).controller!.text, '2026-03-10');
  });

  testWidgets('a typed date moves the calendar and Done saves it', (
    tester,
  ) async {
    final (app, note) = await openDateSheet(tester);
    await tester.enterText(dateFieldFinder, '05/11/1998');
    await tester.pumpAndSettle();
    expect(find.text('November 1998'), findsOneWidget);
    await tester.tap(dateDone);
    await tester.pumpAndSettle();
    expect(find.byType(DayCalendar), findsNothing);
    expect(find.text('05/11/1998'), findsOneWidget);
    await goBack(tester);
    await pumpUntilFound(tester, find.text(header(DateTime(1998, 11, 5))));
    final saved = app.services.notes.byId(note.id)!;
    expect(saved.entryDate, DateTime(1998, 11, 5));
    expect(saved.createdAt, note.createdAt);
  });

  testWidgets('the keyboard action confirms a typed date', (tester) async {
    await openDateSheet(tester);
    await tester.enterText(dateFieldFinder, '05/11/1998');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(DayCalendar), findsNothing);
    expect(find.text('05/11/1998'), findsOneWidget);
  });

  testWidgets('a date that does not exist is an error and cannot be saved', (
    tester,
  ) async {
    await openDateSheet(tester);
    const error = 'Enter a valid date between 1900 and 2100';
    bool canSave() => tester.widget<FilledButton>(dateDone).onPressed != null;
    expect(canSave(), isTrue);

    // Unfinished: not saved, but no error while typing.
    await tester.enterText(dateFieldFinder, '31/02');
    await tester.pumpAndSettle();
    expect((canSave(), find.text(error).evaluate().length), (false, 0));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(DayCalendar), findsOneWidget);
    expect(find.text(error), findsOneWidget);

    for (final text in ['31/02/2026', '01/01/1899']) {
      await tester.enterText(dateFieldFinder, text);
      await tester.pumpAndSettle();
      expect((canSave(), find.text(error).evaluate().length), (false, 1));
    }
    await tester.enterText(dateFieldFinder, '28/02/2026');
    await tester.pumpAndSettle();
    expect((canSave(), find.text(error).evaluate().length), (true, 0));
  });

  testWidgets('tapping the date selects it all, to type over it', (
    tester,
  ) async {
    await openDateSheet(tester);
    await tester.tap(dateFieldFinder);
    await tester.pumpAndSettle();
    expect(
      dateField(tester).controller!.selection,
      const TextSelection(baseOffset: 0, extentOffset: 10),
    );
  });

  testWidgets('the date sheet fits above the keyboard', (tester) async {
    await openDateSheet(tester);
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getBottomLeft(dateFieldFinder).dy, lessThan(340));
  });

  testWidgets('toolbar bold wraps selected text with **', (tester) async {
    await startUnlocked(tester);
    await openNew(tester);
    await tester.enterText(find.byKey(bodyKey), 'hello world');
    await tester.pump();
    final c = bodyController(tester);
    c.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
    await tester.tap(find.byTooltip('Bold'));
    await tester.pump();
    expect(c.text, '**hello** world');

    c.selection = const TextSelection.collapsed(offset: 0);
    await tester.tap(find.byTooltip('Checkbox'));
    await tester.pump();
    expect(c.text, '- [ ] **hello** world');
    for (final label in [
      'Heading 1',
      'Heading 2',
      'Italic',
      'Strikethrough',
      'Bulleted list',
      'Numbered list',
    ]) {
      expect(find.byTooltip(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('Enter in a list continues the list', (tester) async {
    await startUnlocked(tester);
    await openNew(tester);
    final c = bodyController(tester);
    c.value = const TextEditingValue(
      text: '- milk',
      selection: TextSelection.collapsed(offset: 6),
    );
    c.value = const TextEditingValue(
      text: '- milk\n',
      selection: TextSelection.collapsed(offset: 7),
    );
    await tester.pump();
    expect(c.text, '- milk\n- ');
    expect(c.selection, const TextSelection.collapsed(offset: 9));
  });

  testWidgets('tapping a checkbox toggles it', (tester) async {
    final original = Note.create(now: DateTime(2026, 3, 10, 8))
        .copyWith(title: 'List', body: '- [ ] eggs');
    await startUnlocked(tester, notes: [original]);
    await tester.tap(find.text('List'));
    await tester.pumpAndSettle();
    final c = bodyController(tester);
    // The tap has already placed the caret on the box when onTap runs.
    c.selection = const TextSelection.collapsed(offset: 3);
    tester.widget<TextField>(find.byKey(bodyKey)).onTap!();
    await tester.pump();
    expect(c.text, '- [x] eggs');
    // A caret outside the box changes nothing.
    c.selection = const TextSelection.collapsed(offset: 8);
    tester.widget<TextField>(find.byKey(bodyKey)).onTap!();
    await tester.pump();
    expect(c.text, '- [x] eggs');
  });

  testWidgets('delete with confirmation removes note from timeline', (
    tester,
  ) async {
    final original = Note.create(now: DateTime(2026, 3, 10, 8))
        .copyWith(title: 'Doomed');
    final app = await startUnlocked(tester, notes: [original]);
    await tester.tap(find.text('Doomed'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this note?'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.byKey(bodyKey), findsOneWidget);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await pumpUntilFound(
      tester,
      find.text('Your diary is empty. Tap + to write your first note.'),
    );
    expect(app.services.notes.byId(original.id), isNull);
  });

  testWidgets('a failed save shows a snackbar and keeps the text', (
    tester,
  ) async {
    final app = await startUnlocked(tester);
    await openNew(tester);
    // Dropping the DEK behind the UI's back makes every save throw.
    app.services.vault.lock();
    await tester.enterText(find.byKey(bodyKey), 'precious words');
    await tester.pump(const Duration(seconds: 1));
    await pumpUntilFound(
      tester,
      find.text("Couldn't save. Your text is kept."),
    );
    expect(bodyController(tester).text, 'precious words');
    expect(app.services.notes.notes, isEmpty);
  });

  testWidgets('the title is at least 48 dp tall and a tap far below a short '
      'note continues writing at its end', (tester) async {
    final original = Note.create(now: DateTime(2026, 3, 10, 8))
        .copyWith(title: 'Short', body: 'one line');
    await startUnlocked(tester, notes: [original]);
    await tester.tap(find.text('Short'));
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byKey(titleKey)).height,
      greaterThanOrEqualTo(48),
    );

    // Near the bottom of the screen, far below the 160 dp minimum area.
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    await tester.tapAt(Offset(screen.width / 2, screen.height - 40));
    await tester.pump();
    final body = tester.widget<TextField>(find.byKey(bodyKey));
    expect(body.focusNode!.hasFocus, isTrue);
    expect(
      body.controller!.selection,
      const TextSelection.collapsed(offset: 'one line'.length),
    );
  });

  testWidgets('title and body keep their names for screen readers when '
      'filled', (tester) async {
    final handle = tester.ensureSemantics();
    final original = Note.create(now: DateTime(2026, 3, 10, 8))
        .copyWith(title: 'Named', body: 'some text');
    await startUnlocked(tester, notes: [original]);
    await tester.tap(find.text('Named'));
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(find.byKey(titleKey)),
      isSemantics(label: 'Title', value: 'Named', isTextField: true),
    );
    expect(
      tester.getSemantics(find.byKey(bodyKey)),
      isSemantics(label: 'Note', value: 'some text', isTextField: true),
    );
    handle.dispose();
  });
}
