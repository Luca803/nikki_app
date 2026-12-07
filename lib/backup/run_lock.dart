import 'dart:async';
import 'dart:io';

import '../crypto/random.dart';

/// Keeps backup runs of the app and of the WorkManager isolate apart.
///
/// Both isolates live in the same Android process, where POSIX file locks
/// (`RandomAccessFile.lock`) do not exclude each other, so the lock is the
/// file `<root>/backup.lock` created with O_EXCL. It holds
/// `<pid> <random token>`.
///
/// While held, the lock file is refreshed every [defaultHeartbeat]. A lock
/// is stale, and is taken over, when its process is gone or when it was not
/// refreshed for [defaultStaleAfter]: its holder was an isolate that died
/// without running `finally` (for example a WorkManager engine torn down
/// mid-run), possibly in this very process. A live holder in another
/// isolate keeps refreshing it, so two live runs still exclude each other.
/// A lock held in the calling isolate is never stale.
class BackupRunLock {
  BackupRunLock._(this._file, this._content);

  static const defaultHeartbeat = Duration(seconds: 30);

  /// Several missed heartbeats.
  static const defaultStaleAfter = Duration(minutes: 2);

  /// The locks held in this isolate.
  static final Set<BackupRunLock> _held = {};

  final File _file;
  final String _content;
  Timer? _heartbeat;

  /// Set once the file was found gone or holding another run's token.
  bool _lost = false;

  static File fileIn(Directory root) =>
      File('${root.path}${Platform.pathSeparator}backup.lock');

  /// Takes the lock without waiting. Returns null if another run holds it.
  ///
  /// [heartbeatEvery] and [staleAfter] are for tests.
  static Future<BackupRunLock?> tryAcquire(
    Directory root, {
    DateTime Function() now = DateTime.now,
    Duration heartbeatEvery = defaultHeartbeat,
    Duration staleAfter = defaultStaleAfter,
  }) async {
    if (!await root.exists()) await root.create(recursive: true);
    final file = fileIn(root);
    final token = randomBytes(8)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final content = '$pid $token';
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        await file.create(exclusive: true);
        await file.writeAsString(content, flush: true);
        final lock = BackupRunLock._(file, content);
        _held.add(lock);
        lock._heartbeat = Timer.periodic(heartbeatEvery, (_) => lock.touch());
        return lock;
      } on FileSystemException {
        if (attempt > 0 || !await _isStale(file, now(), staleAfter)) {
          return null;
        }
        try {
          await file.delete();
        } on FileSystemException {
          // Someone else removed it first; try to create it once more.
        }
      }
    }
    return null;
  }

  static Future<bool> _isStale(
    File file,
    DateTime now,
    Duration staleAfter,
  ) async {
    try {
      final content = await file.readAsString();
      if (_held.any((l) => l._content == content)) return false;
      final modified = await file.lastModified();
      if (now.difference(modified) > staleAfter) return true;
      final owner = int.tryParse(content.split(' ').first.trim());
      if (owner == null || owner == pid) return false;
      // Linux and Android: a live process has a /proc entry.
      return !await Directory('/proc/$owner').exists();
    } on FileSystemException {
      // Gone already: not stale, simply free; the retry creates it.
      return true;
    }
  }

  /// Whether the lock file still holds this run's token. Another run may
  /// take a lock over when its heartbeat stopped (the CPU slept or the
  /// isolate was frozen) while this run is still alive; once that is seen
  /// the lock stays lost, and the run must stop without writing anything.
  Future<bool> stillHeld() async {
    if (_lost) return false;
    try {
      if (await _file.readAsString() == _content) return true;
    } on FileSystemException {
      // Gone.
    }
    _lost = true;
    return false;
  }

  /// Marks the lock as still in use, unless it is no longer this run's.
  Future<void> touch() async {
    if (!await stillHeld()) {
      _heartbeat?.cancel();
      _heartbeat = null;
      return;
    }
    try {
      await _file.setLastModified(DateTime.now());
    } on FileSystemException {
      // Best effort.
    }
  }

  /// Releases every lock held in this isolate, for a task that is being
  /// stopped before its `finally` can run.
  static Future<void> releaseHeld() async {
    for (final lock in _held.toList()) {
      await lock.release();
    }
  }

  /// Releases the lock if it is still this holder's.
  Future<void> release() async {
    _heartbeat?.cancel();
    _heartbeat = null;
    _held.remove(this);
    try {
      if (await _file.readAsString() == _content) await _file.delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}
