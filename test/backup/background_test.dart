import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/backup/background.dart';
import 'package:nikki/backup/backup_backend.dart';
import 'package:nikki/backup/backup_service.dart';
import 'package:nikki/backup/backup_state.dart';
import 'package:nikki/backup/run_lock.dart';
import 'package:nikki/backup/sftp_config.dart';
import 'package:nikki/crypto/kdf.dart';
import 'package:nikki/vault/secret_store.dart';
import 'package:nikki/vault/vault_service.dart';
import 'package:workmanager/workmanager.dart';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('nikki_bg_'));
  tearDown(() => root.deleteSync(recursive: true));

  test('runBackgroundBackup without config is notConfigured', () async {
    final result = await runBackgroundBackup(
      root: root,
      secrets: MemorySecretStore(),
    );
    expect(result.outcome, BackupOutcome.notConfigured);
  });

  test('runBackgroundBackup never throws', () async {
    final result = await runBackgroundBackup(
      root: Directory('${root.path}/missing/deeper'),
      secrets: MemorySecretStore(),
    );
    expect(result.outcome, isNot(BackupOutcome.success));
  });

  test(
    'runBackgroundBackup does not connect when nothing is pending',
    () async {
      final secrets = MemorySecretStore();
      final vault = VaultService(
        root: root,
        secrets: secrets,
        kdf: const KdfParams(memoryKiB: 64, iterations: 1, parallelism: 1),
      );
      await vault.create('482913');
      // Unreachable: a connection attempt would fail.
      const config = SftpConfig(
        host: 'nikki-test.invalid',
        username: 'u',
        password: 'p',
      );
      await SftpConfigStore(secrets).save(config);
      final remote = await vault.readRemoteVault();
      await BackupState(
        uploaded: {
          'vault.json': sha256
              .convert(utf8.encode(remote.toJsonString()))
              .toString(),
        },
        lastSuccess: DateTime.utc(2026),
        destination: config.destination,
      ).save(root);

      final result = await runBackgroundBackup(root: root, secrets: secrets);
      expect(result.outcome, BackupOutcome.upToDate);
    },
  );

  test('openConfiguredBackend returns null with no config', () async {
    final store = SftpConfigStore(MemorySecretStore());
    expect(await openConfiguredBackend(store), isNull);
  });

  test('task names', () {
    expect(pendingBackupTask, 'nikki.pendingBackup');
    expect(legacyPeriodicBackupTask, 'nikki.periodicBackup');
  });

  test('a stopped task releases the run lock it held', () async {
    final lock = await BackupRunLock.tryAcquire(root);
    expect(lock, isNotNull);
    await handleBackgroundTaskStopped(pendingBackupTask, StopReason.unknown);
    expect(BackupRunLock.fileIn(root).existsSync(), isFalse);
    expect(await BackupRunLock.tryAcquire(root), isNotNull);
    await BackupRunLock.releaseHeld();
  });

  group('handleBackgroundTask', () {
    Future<bool> handle(String task, BackupResult result) =>
        handleBackgroundTask(task, () async => result);

    test('unknown tasks, including the old periodic one, are done without '
        'running', () async {
      var ran = false;
      for (final task in [legacyPeriodicBackupTask, 'other']) {
        expect(
          await handleBackgroundTask(task, () async {
            ran = true;
            return const BackupResult(BackupOutcome.success);
          }),
          isTrue,
        );
      }
      expect(ran, isFalse);
    });

    test('the pending task is done unless it failed on the network', () async {
      for (final outcome in [
        BackupOutcome.success,
        BackupOutcome.upToDate,
        BackupOutcome.notConfigured,
      ]) {
        expect(await handle(pendingBackupTask, BackupResult(outcome)), isTrue);
      }
      for (final kind in [
        BackupErrorKind.auth,
        BackupErrorKind.hostKeyMismatch,
        BackupErrorKind.foreignBackup,
        BackupErrorKind.other,
      ]) {
        expect(
          await handle(
            pendingBackupTask,
            BackupResult(BackupOutcome.failed, errorKind: kind),
          ),
          isTrue,
        );
      }
    });

    test('a network failure asks WorkManager to retry', () async {
      expect(
        await handle(
          pendingBackupTask,
          const BackupResult(
            BackupOutcome.failed,
            errorKind: BackupErrorKind.network,
          ),
        ),
        isFalse,
      );
    });

    test('a run skipped for another run in progress is retried, so the '
        'change is not dropped', () async {
      expect(
        await handle(
          pendingBackupTask,
          const BackupResult(BackupOutcome.skipped),
        ),
        isFalse,
      );
    });

    test('a run that throws is done', () async {
      expect(
        await handleBackgroundTask(
          pendingBackupTask,
          () async => throw StateError('x'),
        ),
        isTrue,
      );
    });
  });
}
