import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/backup/backup_backend.dart';
import 'package:nikki/l10n/app_localizations.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/ui/preferences.dart';

import 'flow_helpers.dart';

Map<String, dynamic> _arb(String name) =>
    jsonDecode(File('lib/l10n/$name').readAsStringSync())
        as Map<String, dynamic>;

/// The placeholder names used in an ICU message, e.g. {count} and the
/// selector of `{count, plural, ...}`.
Set<String> _placeholders(String message) => {
  for (final m in RegExp(r'\{(\w+)\s*[,}]').allMatches(message)) m.group(1)!,
};

const _italian = DisplayPrefs(language: AppLanguage.italian);

/// Switches the language as Settings does, then lets the app rebuild.
Future<void> _switchTo(
  WidgetTester tester,
  TestApp app,
  AppLanguage language,
) async {
  await tester.runAsync(
    () =>
        app.container.read(displayPrefsProvider.notifier).setLanguage(language),
  );
  await tester.pump();
}

void main() {
  // Day and month names for every locale, as in main().
  setUpAll(initializeDateFormatting);

  group('ARB files', () {
    final en = _arb('app_en.arb');
    final it = _arb('app_it.arb');
    List<String> messages(Map<String, dynamic> arb) =>
        arb.keys.where((k) => !k.startsWith('@')).toList()..sort();

    test('Italian counts one selected note in the singular', () {
      final it = lookupAppLocalizations(const Locale('it'));
      expect(it.selectedCount(1), '1 selezionata');
      expect(it.selectedCount(3), '3 selezionate');
    });

    test('have the same keys', () {
      expect(messages(it), messages(en));
    });

    test('use the same placeholders', () {
      for (final key in messages(en)) {
        expect(
          _placeholders(it[key] as String),
          _placeholders(en[key] as String),
          reason: key,
        );
      }
    });

    test('declare every placeholder in the template', () {
      for (final key in messages(en)) {
        final used = _placeholders(en[key] as String);
        final meta = en['@$key'] as Map<String, dynamic>?;
        final declared =
            (meta?['placeholders'] as Map<String, dynamic>?)?.keys.toSet() ??
            <String>{};
        expect(declared, used, reason: key);
      }
    });
  });

  group('app language', () {
    testWidgets('Italian', (tester) async {
      await startApp(
        tester,
        prefs: const DisplayPrefs(language: AppLanguage.italian),
      );
      expect(find.text('Crea un nuovo diario'), findsOneWidget);
      expect(find.text('Create new diary'), findsNothing);
    });

    testWidgets('English', (tester) async {
      await startApp(tester);
      expect(find.text('Create new diary'), findsOneWidget);
    });

    testWidgets('System follows an Italian phone', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('it', 'IT')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await startApp(tester, prefs: const DisplayPrefs());
      expect(find.text('Crea un nuovo diario'), findsOneWidget);
    });

    testWidgets('System falls back to English for other languages', (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = const [Locale('fr', 'FR')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await startApp(tester, prefs: const DisplayPrefs());
      expect(find.text('Create new diary'), findsOneWidget);
    });
  });

  group('runtime switch', () {
    testWidgets('the timeline changes language without a restart', (
      tester,
    ) async {
      final app = await startUnlocked(tester, prefs: _italian);
      expect(
        find.text('Il diario è vuoto. Tocca + per scrivere la tua prima nota.'),
        findsOneWidget,
      );
      await _switchTo(tester, app, AppLanguage.english);
      await tester.pumpAndSettle();
      expect(
        find.text('Your diary is empty. Tap + to write your first note.'),
        findsOneWidget,
      );
    });

    testWidgets('an open editor keeps its unsaved text', (tester) async {
      final app = await startUnlocked(tester, prefs: _italian);
      await tester.tap(find.byTooltip('Nuova nota'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('note-title')), 'Gita');
      await tester.enterText(
        find.byKey(const ValueKey('note-body')),
        'Parole non ancora salvate',
      );
      await tester.pump();
      // Before the 1 s autosave.
      expect(app.services.notes.notes, isEmpty);
      expect(find.byTooltip('Altre opzioni'), findsOneWidget);

      await _switchTo(tester, app, AppLanguage.english);
      await tester.pump();

      expect(find.byTooltip('More options'), findsOneWidget);
      expect(find.text('Parole non ancora salvate'), findsOneWidget);
      expect(find.text('Gita'), findsOneWidget);
      // Still the same unsaved note, saved later as usual.
      await tester.pump(const Duration(seconds: 1));
      await settleIo(tester);
      expect(app.services.notes.notes.single.body, 'Parole non ancora salvate');
    });
  });

  group('dates', () {
    final day = DateTime(2026, 12, 7);
    final note = Note(
      id: '00000000-0000-4000-8000-000000000001',
      title: 'Nota',
      body: '',
      entryDate: day,
      createdAt: DateTime.utc(2026, 12, 7, 9),
      updatedAt: DateTime.utc(2026, 12, 7, 9),
      deleted: false,
    );

    testWidgets('follow the app language, not the phone', (tester) async {
      final app = await startUnlocked(tester, prefs: _italian, notes: [note]);
      await pumpUntilFound(tester, find.text('lunedì 07/12/2026'));
      await _switchTo(tester, app, AppLanguage.english);
      await tester.pumpAndSettle();
      expect(find.text('Monday 07/12/2026'), findsOneWidget);
    });
  });

  group('Italian screens', () {
    testWidgets('restore: server form', (tester) async {
      await startApp(tester, prefs: _italian);
      await tester.tap(find.text('Ripristina da backup'));
      await tester.pumpAndSettle();
      expect(find.text('Server di backup'), findsOneWidget);
      expect(find.text('Porta'), findsOneWidget);
      expect(find.text('Prova connessione'), findsOneWidget);
    });

    testWidgets('settings: an error recorded in English is not repeated '
        'under Details', (tester) async {
      await startUnlocked(
        tester,
        prefs: _italian,
        openBackend: () async => throw const BackupException(
          BackupErrorKind.foreignBackup,
          foreignBackupMessage,
        ),
      );
      await tester.tap(find.byTooltip('Impostazioni'));
      await pumpUntilFound(tester, find.text('Esegui backup ora'));
      await tapText(tester, 'Esegui backup ora');
      await pumpUntilFound(
        tester,
        find.text('Questa cartella contiene già il backup di un altro diario.'),
      );
      expect(find.text('Dettagli'), findsNothing);
    });
  });
}
