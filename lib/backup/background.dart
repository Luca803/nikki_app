import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

import '../vault/secret_store.dart';
import '../vault/vault_service.dart';
import 'backup_backend.dart';
import 'backup_service.dart';
import 'run_lock.dart';
import 'sftp_backend.dart';
import 'sftp_config.dart';

/// One-off job queued after each change: uploads it once the phone has a
/// network connection, also when the app is closed.
const pendingBackupTask = 'nikki.pendingBackup';

/// The 15-minute periodic job of earlier versions; cancelled at start-up.
const legacyPeriodicBackupTask = 'nikki.periodicBackup';

/// Loads the SFTP config and connects. Returns null when none is saved.
///
/// The first seen host key fingerprint is pinned into the saved config.
///
/// [connect] defaults to [SftpBackend.connect]; tests pass a fake.
Future<BackupBackend?> openConfiguredBackend(
  SftpConfigStore store, {
  Future<BackupBackend> Function(
        SftpConfig config, {
        required Future<void> Function(String fingerprint) onFirstFingerprint,
      })
      connect =
      SftpBackend.connect,
}) async {
  final config = await store.load();
  if (config == null) return null;
  return connect(
    config,
    onFirstFingerprint: (fp) =>
        store.save(config.copyWith(hostKeyFingerprint: fp)),
  );
}

/// The destination of the saved config, without connecting. Null when
/// none is saved.
Future<String?> configuredDestination(SftpConfigStore store) async =>
    (await store.load())?.destination;

/// Runs one non-forced backup with a locked vault (no DEK needed). Never throws.
Future<BackupResult> runBackgroundBackup({
  required Directory root,
  required SecretStore secrets,
}) async {
  try {
    final vault = VaultService(root: root, secrets: secrets);
    final store = SftpConfigStore(secrets);
    final service = BackupService(
      root: root,
      vault: vault,
      openBackend: () => openConfiguredBackend(store),
      configuredDestination: () => configuredDestination(store),
    );
    return await service.runBackup();
  } catch (e) {
    return BackupResult(
      BackupOutcome.failed,
      error: e.runtimeType.toString(),
      errorKind: BackupErrorKind.other,
    );
  }
}

/// Runs [task] and tells WorkManager whether it is done (true) or should
/// be retried with its backoff (false).
///
/// Only [pendingBackupTask] runs [run]; any other task, including the old
/// periodic one, is done. A run that failed on the network, or was
/// skipped because another run held the lock (it may have read the files
/// before the change), is retried; every other result is final (failures
/// are recorded in the backup state and retried by the next trigger).
Future<bool> handleBackgroundTask(
  String task,
  Future<BackupResult> Function() run,
) async {
  if (task != pendingBackupTask) return true;
  try {
    final result = await run();
    if (result.outcome == BackupOutcome.skipped) return false;
    return !(result.outcome == BackupOutcome.failed &&
        result.errorKind == BackupErrorKind.network);
  } catch (_) {
    return true;
  }
}

/// Called when WorkManager stops a running task (for example when a new
/// change replaces the queued job). The engine is destroyed right after, so
/// the run's `finally` never releases its lock: release it here.
Future<void> handleBackgroundTaskStopped(String task, StopReason reason) =>
    BackupRunLock.releaseHeld();

/// WorkManager entry point, runs in a background isolate.
@pragma('vm:entry-point')
void backupCallbackDispatcher() {
  Workmanager().executeTask(
    (task, inputData) => handleBackgroundTask(task, () async {
      WidgetsFlutterBinding.ensureInitialized();
      final root = await getApplicationSupportDirectory();
      return runBackgroundBackup(root: root, secrets: SecureSecretStore());
    }),
    onTaskStopped: handleBackgroundTaskStopped,
  );
}

/// Initializes WorkManager and cancels the periodic job of earlier
/// versions. Best effort: never throws.
Future<void> initBackgroundBackup() async {
  try {
    final wm = Workmanager();
    await wm.initialize(backupCallbackDispatcher);
    await wm.cancelByUniqueName(legacyPeriodicBackupTask);
  } catch (_) {
    // The app works without background backups.
  }
}

/// Queues [pendingBackupTask] a minute from now, to run once the phone is
/// online. Needs [initBackgroundBackup] first.
///
/// `replace` keeps a single job after a burst of changes (append policies
/// would chain one job per save). A job that is already running is
/// cancelled; that is safe: [handleBackgroundTaskStopped] releases its run
/// lock (and a lock left anyway goes stale within minutes, see
/// [BackupRunLock]), runs resume where they stopped, and the replacement
/// job runs after the latest change.
Future<void> enqueuePendingBackup() => Workmanager().registerOneOffTask(
  pendingBackupTask,
  pendingBackupTask,
  initialDelay: const Duration(minutes: 1),
  constraints: Constraints(networkType: NetworkType.connected),
  existingWorkPolicy: ExistingWorkPolicy.replace,
);
