import 'dart:async';

import 'backup_service.dart';

/// Turns change notifications and user requests into backup runs.
class BackupScheduler {
  BackupScheduler({
    required this.run,
    this.debounce = const Duration(seconds: 10),
    this.onChangeQueued,
  });

  /// Usually [BackupService.runBackup].
  final Future<BackupResult> Function({bool force}) run;
  final Duration debounce;

  /// Called once per change, for a backup that still runs if the app is
  /// closed or offline before the debounced run succeeds (the WorkManager
  /// job in production). Errors are ignored.
  final Future<void> Function()? onChangeQueued;
  Timer? _timer;

  /// A local change: queues the change and runs a non-forced backup
  /// [debounce] after the last call.
  void notifyChanged() {
    final queue = onChangeQueued;
    if (queue != null) {
      Future.sync(queue).then<void>((_) {}, onError: (Object _) {});
    }
    _timer?.cancel();
    _timer = Timer(debounce, () {
      _timer = null;
      // The result is already recorded in the backup state.
      run(force: false).then<void>((_) {}, onError: (Object _) {});
    });
  }

  /// "Back up now": always connects, even when nothing is pending.
  Future<BackupResult> runNow() {
    _timer?.cancel();
    _timer = null;
    return run(force: true);
  }

  /// Connects only if something is pending (for example at app start).
  Future<BackupResult> runIfPending() => run(force: false);

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
