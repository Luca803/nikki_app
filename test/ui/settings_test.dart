import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/backup/backup_backend.dart';
import 'package:nikki/backup/backup_service.dart';
import 'package:nikki/backup/backup_state.dart';
import 'package:nikki/backup/run_lock.dart';
import 'package:nikki/backup/sftp_config.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/vault/vault_file.dart';
import 'package:nikki/ui/auto_lock.dart';
import 'package:nikki/ui/dates.dart';
import 'package:nikki/ui/export_flow.dart';
import 'package:nikki/ui/preferences.dart';
import 'package:nikki/ui/services.dart';
import 'package:nikki/vault/secret_store.dart';
import 'package:nikki/vault/vault_service.dart';

import '../support/memory_backend.dart';
import 'flow_helpers.dart';

const _stored = SftpConfig(
  host: 'old.example',
  port: 23,
  username: 'alice',
  password: 'old-secret',
  baseDir: 'nikki',
  hostKeyFingerprint: 'SHA256:pinned',
);

const _unpinned = SftpConfig(
  host: 'old.example',
  port: 23,
  username: 'alice',
  password: 'old-secret',
  baseDir: 'nikki',
);

/// Secrets whose writes fail (reads work).
class _ReadOnlyStore extends MemorySecretStore {
  @override
  Future<void> write(String key, String value) async =>
      throw StateError('write failed');
}

Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  // The settings load with real file IO behind a spinner.
  await pumpUntilFound(tester, find.text('Back up now'));
  await tester.pumpAndSettle();
}

Future<void> enterField(WidgetTester tester, String key, String text) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

/// Seeds the backup state with one uploaded file.
Future<void> seedState(Directory root) async {
  final st = BackupState(uploaded: {'vault.json': 'abc'})
    ..lastSuccess = DateTime.utc(2026, 12, 1, 9);
  await st.save(root);
}

void main() {
  testWidgets('change pin: wrong current shows error; correct switches pin', (
    tester,
  ) async {
    final app = await startUnlocked(tester);
    await openSettings(tester);
    await tapText(tester, 'Change PIN');
    await tester.pumpAndSettle();

    await enterPinWhenAsked(tester, 'Enter your current PIN', '999999');
    await enterPinWhenAsked(tester, 'Choose a new PIN', '567856');
    await enterPinWhenAsked(tester, 'Confirm your new PIN', '567856');
    await pumpUntilFound(tester, find.text('Wrong PIN. Try again.'));
    expect(find.text('Enter your current PIN'), findsOneWidget);

    await enterPin(tester, '123456');
    await enterPinWhenAsked(tester, 'Choose a new PIN', '567856');
    await enterPinWhenAsked(tester, 'Confirm your new PIN', '567856');
    await pumpUntilFound(tester, find.text('PIN changed.'));
    expect(find.text('Back up now'), findsOneWidget);

    final words = await tester.runAsync(
      () => app.services.vault.revealPhrase('567856'),
    );
    expect(words, hasLength(24));
    final oldPin = await tester.runAsync(() async {
      try {
        await app.services.vault.revealPhrase('123456');
        return null;
      } on Object catch (e) {
        return e;
      }
    });
    expect(oldPin, isA<IncorrectPin>());
  });

  testWidgets('change pin: mismatched confirmation asks again', (tester) async {
    await startUnlocked(tester);
    await openSettings(tester);
    await tapText(tester, 'Change PIN');
    await tester.pumpAndSettle();
    await enterPinWhenAsked(tester, 'Enter your current PIN', '123456');
    await enterPinWhenAsked(tester, 'Choose a new PIN', '567856');
    await enterPinWhenAsked(tester, 'Confirm your new PIN', '567956');
    await pumpUntilFound(tester, find.text('The PINs do not match.'));
    expect(find.text('Choose a new PIN'), findsOneWidget);
  });

  testWidgets('show recovery phrase requires pin and shows 24 words', (
    tester,
  ) async {
    final app = await startUnlocked(tester);
    final expected = await tester.runAsync(
      () => app.services.vault.revealPhrase('123456'),
    );
    await openSettings(tester);
    await tapText(tester, 'Show recovery phrase');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('phrase-word-1')), findsNothing);

    await enterPinWhenAsked(tester, 'Enter your PIN', '000000');
    await pumpUntilFound(tester, find.text('Wrong PIN. Try again.'));
    expect(find.byKey(const ValueKey('phrase-word-1')), findsNothing);

    await enterPin(tester, '123456');
    await pumpUntilFound(tester, find.byKey(const ValueKey('phrase-word-24')));
    for (var i = 0; i < 24; i++) {
      final t = tester.widget<Text>(
        find.byKey(ValueKey('phrase-word-${i + 1}')),
      );
      expect(t.data, expected![i]);
    }
    expect(find.byTooltip('Copy'), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('phrase-word-1')), findsNothing);
    expect(find.text('Back up now'), findsOneWidget);
  });

  testWidgets('back up now with MemoryBackend shows last success time', (
    tester,
  ) async {
    final backend = MemoryBackend();
    final app = await startUnlocked(tester, openBackend: () async => backend);
    await openSettings(tester);
    expect(find.text('No backup yet.'), findsOneWidget);

    await tapText(tester, 'Back up now');
    await pumpUntilFound(tester, find.textContaining('Last backup: '));
    expect(find.text('No backup yet.'), findsNothing);
    expect(backend.files.keys, contains('vault.json'));
    final st = await tester.runAsync(() => BackupState.load(app.root));
    expect(st!.lastSuccess, isNotNull);
  });

  testWidgets('host key mismatch: the trust dialog shows the key the server '
      'presented and pins exactly that key', (tester) async {
    final app = await startUnlocked(
      tester,
      openBackend: () async => MemoryBackend(),
      serverFingerprint: 'SHA256:presented-new-key',
      prepare: (s) => s.sftp.save(_stored),
    );
    await openSettings(tester);
    expect(find.text('Trust new server key'), findsNothing);

    await tapText(tester, 'Back up now');
    await pumpUntilFound(tester, find.text('Trust new server key'));
    expect(find.text('The server identity changed.'), findsOneWidget);

    await tapText(tester, 'Trust new server key');
    await pumpUntilFound(tester, find.text('Trust the new server key?'));
    expect(find.textContaining('SHA256:presented-new-key'), findsOneWidget);
    expect(find.textContaining('SHA256:pinned'), findsWidgets);
    await tester.tap(find.text('Trust'));
    await settleIo(tester);
    final c = await tester.runAsync(() => app.services.sftp.load());
    expect(c!.hostKeyFingerprint, 'SHA256:presented-new-key');
    expect(c.host, _stored.host);
    expect(c.username, _stored.username);
    expect(c.password, _stored.password);
    expect(find.text('Trust new server key'), findsNothing);

    final r = await tester.runAsync(() => app.services.backup.runBackup());
    expect(r!.outcome, BackupOutcome.success);
  });

  testWidgets('the pinned server key is shown', (tester) async {
    await startUnlocked(tester, prepare: (s) => s.sftp.save(_stored));
    await openSettings(tester);
    expect(find.text('Server key: SHA256:pinned'), findsOneWidget);
  });

  testWidgets('test connection pins the server key when none is stored', (
    tester,
  ) async {
    final app = await startUnlocked(
      tester,
      openBackend: () async => MemoryBackend(),
      serverFingerprint: 'SHA256:first-seen',
      prepare: (s) => s.sftp.save(_unpinned),
    );
    await openSettings(tester);
    expect(find.textContaining('Server key:'), findsNothing);
    await tapText(tester, 'Test connection');
    await pumpUntilFound(tester, find.text('Connection works.'));
    final c = await tester.runAsync(() => app.services.sftp.load());
    expect(c!.hostKeyFingerprint, 'SHA256:first-seen');
    expect(c.password, _unpinned.password);
    expect(find.text('Server key: SHA256:first-seen'), findsOneWidget);
  });

  testWidgets('save pins the server key of a new server', (tester) async {
    final app = await startUnlocked(
      tester,
      openBackend: () async => MemoryBackend(),
      serverFingerprint: 'SHA256:first-seen',
    );
    await openSettings(tester);
    await enterField(tester, 'sftp-host', 'h');
    await enterField(tester, 'sftp-username', 'u');
    await enterField(tester, 'sftp-password', 'p');
    await tapText(tester, 'Save');
    await pumpUntilFound(tester, find.text('Saved.'));
    final c = await tester.runAsync(() => app.services.sftp.load());
    expect(c!.hostKeyFingerprint, 'SHA256:first-seen');
    cancelQueuedBackup(app);
  });

  testWidgets('saving the server queues a backup to it', (tester) async {
    var queued = 0;
    final app = await startUnlocked(
      tester,
      openBackend: () async => MemoryBackend(),
      serverFingerprint: 'SHA256:first-seen',
      onChangeQueued: () async => queued++,
    );
    await openSettings(tester);
    await enterField(tester, 'sftp-host', 'h');
    await enterField(tester, 'sftp-username', 'u');
    await enterField(tester, 'sftp-password', 'p');
    await tapText(tester, 'Save');
    await pumpUntilFound(tester, find.text('Saved.'));
    expect(queued, 1);
    cancelQueuedBackup(app);
  });

  testWidgets('the stored password is not reused for another server', (
    tester,
  ) async {
    final app = await startUnlocked(
      tester,
      openBackend: () async => MemoryBackend(),
      prepare: (s) => s.sftp.save(_stored),
    );
    await openSettings(tester);
    await enterField(tester, 'sftp-host', 'evil.example');
    await tapText(tester, 'Save');
    await tester.pumpAndSettle();
    expect(find.text('Required'), findsOneWidget);
    final c = await tester.runAsync(() => app.services.sftp.load());
    expect(c!.host, _stored.host);
  });

  testWidgets('saving a new password keeps the pinned key and upload state; '
      'the stored password is never shown', (tester) async {
    final app = await startUnlocked(
      tester,
      openBackend: () async => MemoryBackend(),
      prepare: (s) async {
        await s.sftp.save(_stored);
        await seedState(s.root);
      },
    );
    await openSettings(tester);
    expect(find.text('old-secret'), findsNothing);
    final pw = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const ValueKey('sftp-password')),
        matching: find.byType(TextField),
      ),
    );
    expect(pw.obscureText, isTrue);
    expect(pw.controller!.text, isEmpty);

    // Saving without typing a password keeps the stored one.
    await tapText(tester, 'Save');
    await pumpUntilFound(tester, find.text('Saved.'));
    var c = await tester.runAsync(() => app.services.sftp.load());
    expect(c!.password, 'old-secret');
    expect(c.hostKeyFingerprint, 'SHA256:pinned');

    await enterField(tester, 'sftp-password', 'new-secret');
    await tapText(tester, 'Save');
    await settleIo(tester);
    c = await tester.runAsync(() => app.services.sftp.load());
    expect(c!.password, 'new-secret');
    expect(c.hostKeyFingerprint, 'SHA256:pinned');
    final st = await tester.runAsync(() => BackupState.load(app.root));
    expect(st!.uploaded, {'vault.json': 'abc'});
    cancelQueuedBackup(app);
  });

  for (final (field, value) in [
    ('sftp-host', 'new.example'),
    ('sftp-port', '2222'),
    ('sftp-username', 'bob'),
    ('sftp-basedir', 'diary'),
  ]) {
    testWidgets('changing $field resets the pinned key; the new '
        'destination differs', (tester) async {
      final app = await startUnlocked(
        tester,
        openBackend: () async => MemoryBackend(),
        prepare: (s) async {
          await s.sftp.save(_stored);
          await seedState(s.root);
        },
      );
      await openSettings(tester);
      await enterField(tester, field, value);
      // Another account needs its own password.
      final sameAccount = field == 'sftp-basedir';
      if (!sameAccount) await enterField(tester, 'sftp-password', 'other');
      await tapText(tester, 'Save');
      await pumpUntilFound(tester, find.text('Saved.'));
      final c = await tester.runAsync(() => app.services.sftp.load());
      expect(c!.hostKeyFingerprint, isNull);
      expect(c.password, sameAccount ? 'old-secret' : 'other');
      // Upload records are kept per destination (see BackupService), so the
      // next run uploads everything to the new one.
      expect(c.destination, isNot(_stored.destination));
      cancelQueuedBackup(app);
    });
  }

  testWidgets('test connection shows an inline result', (tester) async {
    await startUnlocked(
      tester,
      openBackend: () async => MemoryBackend(),
      prepare: (s) => s.sftp.save(_stored),
    );
    await openSettings(tester);
    await tapText(tester, 'Test connection');
    await pumpUntilFound(tester, find.text('Connection works.'));
  });

  testWidgets('auto-lock choice is stored', (tester) async {
    final app = await startUnlocked(tester);
    await openSettings(tester);
    expect(
      await tester.runAsync(
        () => app.services.secrets.read(autoLockSecondsKey),
      ),
      isNull,
    );
    await tapText(tester, '1 min');
    await settleIo(tester, rounds: 3);
    expect(
      await tester.runAsync(
        () => app.services.secrets.read(autoLockSecondsKey),
      ),
      '60',
    );
    expect(app.container.read(autoLockSecondsProvider), 60);
  });

  testWidgets('about shows unreadable notes only when there are some', (
    tester,
  ) async {
    await startUnlocked(tester);
    await openSettings(tester);
    expect(find.textContaining('could not be read'), findsNothing);
  });

  testWidgets('about shows the number of unreadable notes', (tester) async {
    await startUnlocked(
      tester,
      prepare: (s) async {
        final dir = Directory('${s.root.path}/notes');
        await dir.create(recursive: true);
        // Not valid ciphertext for this vault.
        await File('${dir.path}/broken.nikki').writeAsBytes(List.filled(80, 7));
      },
    );
    await openSettings(tester);
    await tester.ensureVisible(find.text('1 note could not be read.'));
    expect(find.text('1 note could not be read.'), findsOneWidget);
  });

  testWidgets('show recovery phrase with a lost device secret says so', (
    tester,
  ) async {
    final app = await startUnlocked(tester);
    await tester.runAsync(
      () => app.services.secrets.delete('nikki.device_secret'),
    );
    await openSettings(tester);
    await tapText(tester, 'Show recovery phrase');
    await tester.pumpAndSettle();
    await enterPinWhenAsked(tester, 'Enter your PIN', '123456');
    await pumpUntilFound(
      tester,
      find.text('This device lost its key. Use your recovery phrase.'),
    );
    final secret = await tester.runAsync(
      () => app.services.secrets.read('nikki.device_secret'),
    );
    expect(secret, isNull);
  });

  testWidgets('back up now while the background job runs says so', (
    tester,
  ) async {
    final backend = MemoryBackend();
    final app = await startUnlocked(tester, openBackend: () async => backend);
    final held = await tester.runAsync(
      () => BackupRunLock.tryAcquire(app.root),
    );
    await openSettings(tester);
    await tapText(tester, 'Back up now');
    await pumpUntilFound(
      tester,
      find.text('A backup is already running. Try again in a minute.'),
    );
    expect(backend.putCount, 0);
    await tester.runAsync(() => held!.release());
  });

  group('a folder holding another diary', () {
    MemoryBackend foreign() =>
        MemoryBackend()
          ..files['vault.json'] = Uint8List.fromList(
            utf8.encode(
              RemoteVault(recoveryWrap: Uint8List.fromList(List.filled(72, 3)))
                  .toJsonString(),
            ),
          );

    Future<void> fillForm(WidgetTester tester) async {
      await enterField(tester, 'sftp-host', 'h');
      await enterField(tester, 'sftp-username', 'u');
      await enterField(tester, 'sftp-password', 'p');
    }

    testWidgets('save refuses it and saves nothing', (tester) async {
      final backend = foreign();
      final app = await startUnlocked(tester, openBackend: () async => backend);
      await openSettings(tester);
      await fillForm(tester);
      await tapText(tester, 'Save');
      await pumpUntilFound(tester, find.text(foreignBackupMessage));
      final c = await tester.runAsync(() => app.services.sftp.load());
      expect(c, isNull);
      expect(backend.putCount, 0);
    });

    testWidgets('test connection reports it', (tester) async {
      await startUnlocked(tester, openBackend: () async => foreign());
      await openSettings(tester);
      await fillForm(tester);
      await tapText(tester, 'Test connection');
      await pumpUntilFound(tester, find.text(foreignBackupMessage));
      expect(find.text('Connection works.'), findsNothing);
    });
  });

  testWidgets('save with an unreachable server saves and says so', (
    tester,
  ) async {
    final app = await startUnlocked(tester);
    await openSettings(tester);
    await enterField(tester, 'sftp-host', 'h');
    await enterField(tester, 'sftp-username', 'u');
    await enterField(tester, 'sftp-password', 'p');
    await tapText(tester, 'Save');
    await pumpUntilFound(
      tester,
      find.text(
        'Saved, but the server could not be checked. '
        'Cannot reach the server.',
      ),
    );
    final c = await tester.runAsync(() => app.services.sftp.load());
    expect(c!.host, 'h');
    cancelQueuedBackup(app);
  });

  testWidgets('the raw error text is behind Details', (tester) async {
    await startUnlocked(
      tester,
      openBackend: () async => throw const BackupException(
        BackupErrorKind.network,
        'SocketException: raw internal detail',
      ),
    );
    await openSettings(tester);
    await tapText(tester, 'Back up now');
    await pumpUntilFound(tester, find.text('Cannot reach the server.'));
    expect(find.textContaining('raw internal detail'), findsNothing);
    await tapText(tester, 'Details');
    await tester.pumpAndSettle();
    expect(find.textContaining('raw internal detail'), findsOneWidget);
  });

  testWidgets('language: shown in its own language, applied at once and '
      'stored', (tester) async {
    final app = await startUnlocked(tester);
    await openSettings(tester);
    expect(find.text('Appearance'), findsOneWidget);
    for (final label in ['System', 'Italiano', 'English']) {
      expect(find.text(label), findsOneWidget);
    }
    await tapText(tester, 'Italiano');
    await settleIo(tester, rounds: 3);
    await tester.pumpAndSettle();
    expect(find.text('Impostazioni'), findsOneWidget);
    expect(find.text('Aspetto'), findsOneWidget);
    // Language names are not translated; System is.
    for (final label in ['Sistema', 'Italiano', 'English']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(
      await tester.runAsync(() => app.services.secrets.read(languagePrefKey)),
      'italian',
    );
    expect(
      app.container.read(displayPrefsProvider).language,
      AppLanguage.italian,
    );
  });

  testWidgets('date format: three options labelled by today, applied at once', (
    tester,
  ) async {
    final app = await startUnlocked(tester);
    await openSettings(tester);
    final today = DateTime.now();
    String f(DateFormatChoice c) => formatDate(today, c);
    for (final c in DateFormatChoice.values) {
      expect(find.text(f(c)), findsOneWidget);
    }
    await tapText(tester, f(DateFormatChoice.ymd));
    await settleIo(tester, rounds: 3);
    await tester.pumpAndSettle();
    expect(
      app.container.read(displayPrefsProvider).dateFormat,
      DateFormatChoice.ymd,
    );
  });

  testWidgets('language: a failing store still switches for this session', (
    tester,
  ) async {
    final app = await startApp(
      tester,
      wrapServices: (s) => AppServices(
        root: s.root,
        secrets: _ReadOnlyStore(),
        vault: s.vault,
        notes: s.notes,
        organizer: s.organizer,
        backup: s.backup,
        scheduler: s.scheduler,
        sftp: s.sftp,
        connectBackend: s.connectBackend,
      ),
      prepare: (s) => s.vault.create('123456'),
    );
    await tester.runAsync(
      () => app.container.read(lockProvider.notifier).markUnlocked(),
    );
    await tester.pumpAndSettle();
    await openSettings(tester);
    await tapText(tester, 'Italiano');
    await settleIo(tester, rounds: 3);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Impostazioni'), findsOneWidget);
  });

  group('export notes', () {
    final older = Note(
      id: 'older',
      title: 'Caffè ☕',
      body: 'First **day**',
      entryDate: DateTime(2026, 3, 1),
      createdAt: DateTime.utc(2026, 3, 1, 9),
      updatedAt: DateTime.utc(2026, 3, 1, 10),
      deleted: false,
    );
    final newer = Note(
      id: 'newer',
      title: 'Second',
      body: 'Later',
      entryDate: DateTime(2026, 3, 5),
      createdAt: DateTime.utc(2026, 3, 5, 9),
      updatedAt: DateTime.utc(2026, 3, 5, 9),
      deleted: false,
    );

    /// Records each save call; [result] decides what the dialog returns.
    late List<({String fileName, Uint8List bytes, String text})> saves;
    late Future<String?> Function() result;

    setUp(() {
      saves = [];
      result = () async => '/saved/file.json';
    });

    Future<TestApp> start(WidgetTester tester) => startUnlocked(
      tester,
      notes: [newer, older],
      overrides: [
        saveFileProvider.overrideWithValue(({
          required Uint8List bytes,
          required String fileName,
        }) async {
          saves.add((
            fileName: fileName,
            bytes: bytes,
            text: utf8.decode(bytes),
          ));
          return result();
        }),
      ],
    );

    Future<void> openExport(WidgetTester tester) async {
      await openSettings(tester);
      await tapText(tester, 'Export notes');
      await tester.pumpAndSettle();
    }

    testWidgets('the Data section sits between Security and About', (
      tester,
    ) async {
      await startUnlocked(tester);
      await openSettings(tester);
      double y(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(find.text('Save all notes as a JSON file'), findsOneWidget);
      expect(y('Security'), lessThan(y('Data')));
      expect(y('Data'), lessThan(y('Export notes')));
      expect(y('Export notes'), lessThan(y('About')));
    });

    testWidgets('About shows the author and a selectable email', (
      tester,
    ) async {
      await startUnlocked(tester);
      await openSettings(tester);
      expect(find.text('Made by Luca Marinelli'), findsOneWidget);
      expect(find.byType(SelectableText), findsOneWidget);
      expect(find.text('luca8marinelli@gmail.com'), findsOneWidget);
    });

    testWidgets('cancel on the warning does nothing', (tester) async {
      await start(tester);
      await openExport(tester);
      expect(find.text('Export notes?'), findsOneWidget);
      expect(
        find.text(
          'The exported file is not encrypted: anyone who opens it can '
          'read your notes.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Export notes?'), findsNothing);
      expect(find.text('Enter your PIN'), findsNothing);
      expect(find.text('Back up now'), findsOneWidget);
      expect(saves, isEmpty);
    });

    testWidgets('back from the PIN step does nothing', (tester) async {
      await start(tester);
      await openExport(tester);
      await tester.tap(find.text('Continue'));
      await pumpUntilFound(tester, find.text('Enter your PIN'));
      expect(find.text('Needed to export your notes.'), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Back up now'), findsOneWidget);
      expect(saves, isEmpty);
    });

    testWidgets('a wrong PIN says so and saves nothing; the right PIN saves '
        'the live notes oldest first', (tester) async {
      final app = await start(tester);
      await openExport(tester);
      await tester.tap(find.text('Continue'));
      await enterPinWhenAsked(tester, 'Enter your PIN', '000000');
      await pumpUntilFound(tester, find.text('Wrong PIN. Try again.'));
      expect(saves, isEmpty);
      expect(
        await tester.runAsync(
          () => app.services.secrets.read('nikki.pin_failures'),
        ),
        '1',
      );

      final before = DateTime.now();
      await enterPin(tester, '123456');
      await pumpUntilFound(tester, find.text('Notes exported'));
      final after = DateTime.now();
      expect(find.text('Back up now'), findsOneWidget);
      expect(saves, hasLength(1));
      String two(int v) => v.toString().padLeft(2, '0');
      String name(DateTime d) =>
          'nikki-export-${d.year}-${two(d.month)}-${two(d.day)}.json';
      // Either day, in case the test runs across midnight.
      expect(saves.single.fileName, anyOf(name(before), name(after)));
      final map = jsonDecode(saves.single.text) as Map;
      expect(map['app'], 'nikki');
      expect(map['format'], 1);
      final notes = map['notes'] as List;
      expect(notes.map((n) => (n as Map)['id']), ['older', 'newer']);
      expect((notes.first as Map)['title'], 'Caffè ☕');
      // The plaintext bytes are wiped once the save call is done.
      expect(saves.single.bytes.every((b) => b == 0), isTrue);
    });

    testWidgets('cancelling the file dialog shows nothing', (tester) async {
      result = () async => null;
      await start(tester);
      await openExport(tester);
      await tester.tap(find.text('Continue'));
      await enterPinWhenAsked(tester, 'Enter your PIN', '123456');
      await pumpUntilFound(tester, find.text('Back up now'));
      await settleIo(tester);
      expect(saves, hasLength(1));
      expect(find.text('Notes exported'), findsNothing);
      expect(find.text('Export failed'), findsNothing);
    });

    testWidgets('a failing save says so', (tester) async {
      result = () async => throw StateError('disk full');
      await start(tester);
      await openExport(tester);
      await tester.tap(find.text('Continue'));
      await enterPinWhenAsked(tester, 'Enter your PIN', '123456');
      await pumpUntilFound(tester, find.text('Export failed'));
      expect(find.text('Notes exported'), findsNothing);
    });
  });
}
