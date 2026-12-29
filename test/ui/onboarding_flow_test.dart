import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/backup/backup_backend.dart';
import 'package:nikki/backup/backup_service.dart';
import 'package:nikki/backup/sftp_config.dart';
import 'package:nikki/notes/note.dart';
import 'package:nikki/notes/note_repository.dart';
import 'package:nikki/organizer/organizer.dart';
import 'package:nikki/organizer/organizer_codec.dart';
import 'package:nikki/organizer/organizer_store.dart';
import 'package:nikki/ui/services.dart';
import 'package:nikki/vault/secret_store.dart';
import 'package:nikki/vault/vault_service.dart';

import '../support/memory_backend.dart';
import 'flow_helpers.dart';

/// Reads the 24 words shown by the phrase grid, in order.
List<String> readPhrase(WidgetTester tester) => [
  for (var i = 1; i <= 24; i++)
    tester.widget<Text>(find.byKey(ValueKey('phrase-word-$i'))).data!,
];

/// The positions (1-based) the confirm step asks for, read from field keys.
List<int> askedPositions(WidgetTester tester) {
  final positions = <int>[];
  for (final e in find.byType(TextField).evaluate()) {
    final key = e.widget.key;
    if (key is ValueKey<String> && key.value.startsWith('confirm-word-')) {
      positions.add(int.parse(key.value.substring('confirm-word-'.length)));
    }
  }
  return positions;
}

/// Fills [backend] with another device's diary holding notes titled
/// [titles]. Returns its recovery phrase.
Future<List<String>> seedRemoteDiary(
  MemoryBackend backend,
  List<String> titles,
) async {
  final otherRoot = await Directory.systemTemp.createTemp('nikki_o_');
  try {
    final vault = VaultService(
      root: otherRoot,
      secrets: MemorySecretStore(),
      kdf: testKdf,
    );
    final words = await vault.create('432156');
    final repo = NoteRepository(root: otherRoot, dek: () => vault.dek);
    for (final t in titles) {
      await repo.save(Note.create().copyWith(title: t));
    }
    final backup = BackupService(
      root: otherRoot,
      vault: vault,
      openBackend: () async => backend,
    );
    final r = await backup.runBackup();
    expect(r.outcome, BackupOutcome.success);
    return words;
  } finally {
    await otherRoot.delete(recursive: true);
  }
}

/// Fills the restore server form and connects.
Future<void> connectRestore(WidgetTester tester) async {
  await tester.tap(find.text('Restore from backup'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('sftp-host')), 'h');
  await tester.enterText(find.byKey(const ValueKey('sftp-username')), 'u');
  await tester.enterText(find.byKey(const ValueKey('sftp-password')), 'p');
  await tester.tap(find.text('Test connection'));
  await pumpUntilFound(tester, find.byKey(const ValueKey('phrase-input')));
}

/// Presses the Android back button.
Future<void> systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Logs each [clear].
class _LoggingStore extends OrganizerStore {
  _LoggingStore(AppServices s, this.log)
    : super(
        root: s.root,
        dek: () => s.vault.dek,
        liveNoteIds: () => {for (final n in s.notes.notes) n.id},
      );

  final List<String> log;

  @override
  void clear() {
    log.add('clear');
    super.clear();
  }
}

AppServices _withOrganizer(AppServices s, OrganizerStore organizer) =>
    AppServices(
      root: s.root,
      secrets: s.secrets,
      vault: s.vault,
      notes: s.notes,
      organizer: organizer,
      backup: s.backup,
      scheduler: s.scheduler,
      sftp: s.sftp,
      connectBackend: s.connectBackend,
    );

void main() {
  testWidgets('fresh install shows welcome; create diary -> pin x2 -> '
      '24 words -> confirm 3 words -> timeline', (tester) async {
    final app = await startApp(tester);
    expect(find.text('Create new diary'), findsOneWidget);
    expect(find.text('Restore from backup'), findsOneWidget);

    await tester.tap(find.text('Create new diary'));
    await tester.pumpAndSettle();
    await enterPinWhenAsked(tester, 'Choose a PIN', '123456');
    await enterPinWhenAsked(tester, 'Confirm your PIN', '123456');

    await pumpUntilFound(tester, find.byKey(const ValueKey('phrase-word-1')));
    final words = readPhrase(tester);
    expect(words, hasLength(24));
    expect(find.textContaining('only way to recover'), findsOneWidget);

    await tapText(tester, 'I wrote them down');
    await tester.pumpAndSettle();

    var positions = askedPositions(tester);
    expect(positions, hasLength(3));
    expect(positions.toSet(), hasLength(3));
    expect(positions.every((p) => p >= 1 && p <= 24), isTrue);

    // A wrong word shows an inline error and allows a retry.
    for (final p in positions) {
      await tester.enterText(
        find.byKey(ValueKey('confirm-word-$p')),
        p == positions.first ? 'wrongword' : words[p - 1],
      );
    }
    await tapText(tester, 'Confirm');
    await tester.pumpAndSettle();
    expect(find.textContaining('do not match'), findsOneWidget);
    expect(timeline(), findsNothing);

    // "Back" shows the words again.
    await tapText(tester, 'Back');
    await tester.pumpAndSettle();
    expect(readPhrase(tester), words);
    await tapText(tester, 'I wrote them down');
    await tester.pumpAndSettle();

    positions = askedPositions(tester);
    for (final p in positions) {
      await tester.enterText(
        find.byKey(ValueKey('confirm-word-$p')),
        '  ${words[p - 1].toUpperCase()} ',
      );
    }
    await tapText(tester, 'Confirm');
    await pumpUntilFound(tester, timeline());

    expect(app.services.vault.isUnlocked, isTrue);
    expect(app.container.read(lockProvider), LockState.unlocked);
  });

  testWidgets('setup rejects mismatched pin confirmation', (tester) async {
    final app = await startApp(tester);
    await tester.tap(find.text('Create new diary'));
    await tester.pumpAndSettle();
    await enterPinWhenAsked(tester, 'Choose a PIN', '123456');
    await enterPinWhenAsked(tester, 'Confirm your PIN', '567856');
    await tester.pumpAndSettle();

    expect(find.text('The PINs do not match.'), findsOneWidget);
    expect(find.text('Choose a PIN'), findsOneWidget);
    final exists = await tester.runAsync(() => app.services.vault.exists());
    expect(exists, isFalse);
  });

  testWidgets('restore: MemoryBackend prefilled from another vault -> '
      'phrase -> pin -> notes visible', (tester) async {
    final backend = MemoryBackend();
    late List<String> words;
    final app = await startApp(
      tester,
      openBackend: () async => backend,
      prepare: (_) async {
        // Another device: its own vault, two notes, one backup run.
        final otherRoot = await Directory.systemTemp.createTemp('nikki_o_');
        try {
          final vault = VaultService(
            root: otherRoot,
            secrets: MemorySecretStore(),
            kdf: testKdf,
          );
          words = await vault.create('432156');
          final repo = NoteRepository(root: otherRoot, dek: () => vault.dek);
          await repo.save(Note.create().copyWith(title: 'First remote note'));
          await repo.save(Note.create().copyWith(title: 'Second remote note'));
          final backup = BackupService(
            root: otherRoot,
            vault: vault,
            openBackend: () async => backend,
          );
          final r = await backup.runBackup();
          expect(r.outcome, BackupOutcome.success);
        } finally {
          await otherRoot.delete(recursive: true);
        }
      },
    );

    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('sftp-host')), 'h');
    await tester.enterText(find.byKey(const ValueKey('sftp-username')), 'u');
    await tester.enterText(find.byKey(const ValueKey('sftp-password')), 'p');
    await tester.tap(find.text('Test connection'));

    final phraseField = find.byKey(const ValueKey('phrase-input'));
    await pumpUntilFound(tester, phraseField);

    // A malformed phrase gets a specific error.
    await tester.enterText(phraseField, 'abandon abandon');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('The phrase must have 24 words.'), findsOneWidget);

    await tester.enterText(phraseField, words.join('\n'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await enterPinWhenAsked(tester, 'Choose a new PIN', '111111');
    await enterPinWhenAsked(tester, 'Confirm your new PIN', '111111');

    await pumpUntilFound(tester, find.text('First remote note'));
    expect(find.text('Second remote note'), findsOneWidget);
    expect(timeline(), findsOneWidget);

    final saved = await tester.runAsync(() => app.services.sftp.load());
    expect(saved?.host, 'h');
    expect(saved?.port, 23);
    expect(saved?.baseDir, 'nikki');

    // Nothing is re-uploaded after a restore.
    final before = backend.putCount;
    final r = await tester.runAsync(() => app.services.backup.runBackup());
    expect(r!.outcome, BackupOutcome.success);
    expect(backend.putCount, before);
  });

  testWidgets('system back steps back through setup and never skips the '
      'phrase', (tester) async {
    await startApp(tester);
    await tester.tap(find.text('Create new diary'));
    await tester.pumpAndSettle();
    await enterPinWhenAsked(tester, 'Choose a PIN', '123456');
    await pumpUntilFound(tester, find.text('Confirm your PIN'));
    await systemBack(tester);
    expect(find.text('Choose a PIN'), findsOneWidget);

    await enterPin(tester, '123456');
    await enterPinWhenAsked(tester, 'Confirm your PIN', '123456');
    await pumpUntilFound(tester, find.byKey(const ValueKey('phrase-word-1')));
    await systemBack(tester);
    expect(find.byKey(const ValueKey('phrase-word-1')), findsOneWidget);
    expect(find.text('Write down your recovery phrase first.'), findsOneWidget);
    // Let the message go away.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();

    await tapText(tester, 'I wrote them down');
    await tester.pumpAndSettle();
    expect(find.text('Check your phrase'), findsOneWidget);
    await systemBack(tester);
    expect(find.byKey(const ValueKey('phrase-word-1')), findsOneWidget);
  });

  testWidgets('system back on the first setup step returns to welcome', (
    tester,
  ) async {
    await startApp(tester);
    await tester.tap(find.text('Create new diary'));
    await tester.pumpAndSettle();
    await systemBack(tester);
    expect(find.text('Create new diary'), findsOneWidget);
  });

  testWidgets('system back steps back through restore and is blocked '
      'during the download', (tester) async {
    final backend = MemoryBackend();
    late List<String> words;
    final app = await startApp(
      tester,
      openBackend: () async => backend,
      prepare: (_) async =>
          words = await seedRemoteDiary(backend, ['Remote note']),
    );
    await connectRestore(tester);
    await systemBack(tester);
    expect(find.byKey(const ValueKey('sftp-host')), findsOneWidget);
    await tester.tap(find.text('Test connection'));
    await pumpUntilFound(tester, find.byKey(const ValueKey('phrase-input')));

    await tester.enterText(
      find.byKey(const ValueKey('phrase-input')),
      words.join(' '),
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await pumpUntilFound(tester, find.text('Choose a new PIN'));
    await systemBack(tester);
    expect(find.byKey(const ValueKey('phrase-input')), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    final gate = Completer<void>();
    var downloading = false;
    backend.onGet = (path) async {
      if (path.startsWith('notes/')) {
        downloading = true;
        await gate.future;
      }
    };
    await enterPinWhenAsked(tester, 'Choose a new PIN', '111111');
    await enterPinWhenAsked(tester, 'Confirm your new PIN', '111111');
    for (var i = 0; i < 300 && !downloading; i++) {
      await settleIo(tester, rounds: 1);
    }
    expect(downloading, isTrue);
    // The server is saved and the restore marked before the download, so
    // an interrupted restore can be finished after the next unlock.
    final marked = await tester.runAsync(
      () => app.services.backup.isRestorePending(),
    );
    expect(marked, isTrue);
    final saved = await tester.runAsync(() => app.services.sftp.load());
    expect(saved?.host, 'h');
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Restoring your diary...'), findsOneWidget);
    expect(
      find.text('Please wait until your notes are downloaded.'),
      findsOneWidget,
    );
    gate.complete();
    await pumpUntilFound(tester, find.text('Remote note'));
    final stillMarked = await tester.runAsync(
      () => app.services.backup.isRestorePending(),
    );
    expect(stillMarked, isFalse);
  });

  group('interrupted restore', () {
    const config = SftpConfig(host: 'h', username: 'u', password: 'p');

    /// The state after the app was killed during the download: vault
    /// restored, server saved, marker set, no notes downloaded.
    Future<TestApp> startInterrupted(
      WidgetTester tester,
      MemoryBackend backend, {
      Future<void> Function()? onChangeQueued,
      String? albumName,
      AppServices Function(AppServices)? wrapServices,
    }) => startApp(
      tester,
      wrapServices: wrapServices,
      openBackend: () async => backend,
      onChangeQueued: onChangeQueued,
      prepare: (s) async {
        final words = await seedRemoteDiary(backend, ['First', 'Second']);
        await s.backup.markRestorePending();
        await s.vault.restore(
          await s.backup.fetchRemoteVault(backend),
          words.join(' '),
          '111111',
        );
        await s.sftp.save(config);
        if (albumName != null) {
          backend.files['organizer.nikki'] = await encodeOrganizer(
            Organizer.empty.addAlbum(name: albumName, emoji: '🌊', color: 1),
            s.vault.dek,
          );
        }
        s.vault.lock();
      },
    );

    testWidgets('is finished after unlocking', (tester) async {
      final backend = MemoryBackend();
      var queued = 0;
      final app = await startInterrupted(
        tester,
        backend,
        onChangeQueued: () async => queued++,
      );
      expect(find.text('Enter your PIN'), findsOneWidget);
      await enterPin(tester, '111111');
      await pumpUntilFound(tester, find.text('Finish restoring'));
      expect(timeline(), findsNothing);

      await tester.tap(find.text('Finish restoring'));
      await pumpUntilFound(tester, find.text('First'));
      expect(find.text('Second'), findsOneWidget);
      expect(timeline(), findsOneWidget);
      final marked = await tester.runAsync(
        () => app.services.backup.isRestorePending(),
      );
      expect(marked, isFalse);
      // The saved server gets a backup run.
      expect(queued, 1);
      cancelQueuedBackup(app);
    });

    testWidgets('shows the organizer from the backup once finished', (
      tester,
    ) async {
      final backend = MemoryBackend();
      final app = await startInterrupted(tester, backend, albumName: 'Trips');
      // Already listening, as a screen showing albums would be.
      app.container.listen(organizerProvider, (_, _) {});
      await enterPin(tester, '111111');
      await pumpUntilFound(tester, find.text('Finish restoring'));
      await tester.pumpAndSettle();
      expect(app.services.organizer.current.albums, isEmpty);

      await tester.tap(find.text('Finish restoring'));
      await pumpUntilFound(tester, find.text('First'));
      await tester.pumpAndSettle();
      expect(app.services.organizer.current.albums.map((a) => a.name), [
        'Trips',
      ]);
      final shown = app.container.read(organizerProvider).value;
      expect(shown?.albums.map((a) => a.name), ['Trips']);
      cancelQueuedBackup(app);
    });

    testWidgets('forgets the organizer before downloading, so no stale '
        'update can overwrite the restored one', (tester) async {
      final backend = MemoryBackend();
      final log = <String>[];
      backend.onGet = (path) async {
        if (path.startsWith('notes/')) log.add('download');
      };
      final app = await startInterrupted(
        tester,
        backend,
        wrapServices: (s) => _withOrganizer(s, _LoggingStore(s, log)),
      );
      await enterPin(tester, '111111');
      await pumpUntilFound(tester, find.text('Finish restoring'));
      await tester.pumpAndSettle();
      log.clear();

      await tester.tap(find.text('Finish restoring'));
      await pumpUntilFound(tester, find.text('First'));
      expect(log.first, 'clear');
      expect(log, contains('download'));
      cancelQueuedBackup(app);
    });

    testWidgets('that fails again keeps the organizer of this phone', (
      tester,
    ) async {
      final backend = MemoryBackend();
      final app = await startInterrupted(tester, backend);
      await tester.runAsync(() async {
        await app.services.vault.unlock('111111');
        await app.services.organizer.update(
          (o) => o.addAlbum(name: 'Local', emoji: '🌊', color: 0),
        );
        app.services.organizer.clear();
        app.services.vault.lock();
      });
      backend.onGet = (path) async {
        if (path.startsWith('notes/')) {
          throw const BackupException(BackupErrorKind.network, 'offline');
        }
      };
      await enterPin(tester, '111111');
      await pumpUntilFound(tester, find.text('Finish restoring'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Finish restoring'));
      await settleIo(tester, rounds: 40);
      await tester.pumpAndSettle();
      expect(find.text('Finish restoring'), findsOneWidget);
      expect(app.services.organizer.current.albums.map((a) => a.name), [
        'Local',
      ]);
    });

    testWidgets('can be postponed and finished from Settings', (tester) async {
      final backend = MemoryBackend();
      final app = await startInterrupted(tester, backend);
      await enterPin(tester, '111111');
      await pumpUntilFound(tester, find.text('Not now'));
      await tester.tap(find.text('Not now'));
      await pumpUntilFound(tester, timeline());
      await tester.pumpAndSettle();
      expect(find.text('First'), findsNothing);

      await tester.tap(find.byTooltip('Settings'));
      await pumpUntilFound(tester, find.text('Back up now'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Finish restoring');
      await pumpUntilFound(tester, find.text('Not now'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Finish restoring');
      await pumpUntilFound(tester, find.text('First'));
      cancelQueuedBackup(app);
    });

    testWidgets('a marker without a vault is dropped at start-up', (
      tester,
    ) async {
      final app = await startApp(
        tester,
        prepare: (s) => s.backup.markRestorePending(),
      );
      expect(find.text('Create new diary'), findsOneWidget);
      final marked = await tester.runAsync(
        () => app.services.backup.isRestorePending(),
      );
      expect(marked, isFalse);
    });
  });
}
