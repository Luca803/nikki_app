import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/backup/run_lock.dart';

/// Holds the lock in another isolate of this process (like the WorkManager
/// isolate next to the app) until the isolate is killed.
Future<void> _holdLock(List<Object> args) async {
  final reply = args[0] as SendPort;
  final lock = await BackupRunLock.tryAcquire(
    Directory(args[1] as String),
    heartbeatEvery: const Duration(milliseconds: 20),
  );
  reply.send(lock != null);
}

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('nikki_lock_'));
  tearDown(() async {
    await BackupRunLock.releaseHeld();
    root.deleteSync(recursive: true);
  });

  File lockFile() => BackupRunLock.fileIn(root);

  test('a held lock is refreshed by its heartbeat', () async {
    final lock = await BackupRunLock.tryAcquire(
      root,
      heartbeatEvery: const Duration(milliseconds: 20),
    );
    expect(lock, isNotNull);
    final old = DateTime.now().subtract(const Duration(hours: 1));
    lockFile().setLastModifiedSync(old);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(lockFile().lastModifiedSync().isAfter(old), isTrue);
    await lock!.release();
    expect(lockFile().existsSync(), isFalse);
  });

  test('a lock of this process left by a dead isolate is taken over once '
      'its heartbeat stops', () async {
    lockFile().writeAsStringSync('$pid dead-isolate');
    lockFile().setLastModifiedSync(
      DateTime.now().subtract(const Duration(minutes: 3)),
    );
    final lock = await BackupRunLock.tryAcquire(root);
    expect(lock, isNotNull);
    await lock!.release();
  });

  test('a lock held in this isolate is never taken over', () async {
    final held = await BackupRunLock.tryAcquire(root);
    lockFile().setLastModifiedSync(
      DateTime.now().subtract(const Duration(hours: 1)),
    );
    expect(await BackupRunLock.tryAcquire(root), isNull);
    await held!.release();
  });

  test('a live run in another isolate of this process excludes this one; '
      'when that isolate dies its lock is taken over', () async {
    final port = ReceivePort();
    final iso = await Isolate.spawn(_holdLock, [port.sendPort, root.path]);
    expect(await port.first, isTrue);

    const stale = Duration(milliseconds: 300);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(await BackupRunLock.tryAcquire(root, staleAfter: stale), isNull);

    // Killed like an engine torn down by WorkManager: no finally runs.
    iso.kill(priority: Isolate.immediate);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    final lock = await BackupRunLock.tryAcquire(root, staleAfter: stale);
    expect(lock, isNotNull);
    await lock!.release();
  });

  test('stillHeld is false once another run took the lock over; the '
      'heartbeat notices it and stops refreshing the file', () async {
    final lock = await BackupRunLock.tryAcquire(
      root,
      heartbeatEvery: const Duration(milliseconds: 20),
    );
    expect(await lock!.stillHeld(), isTrue);
    lockFile().writeAsStringSync('$pid other-run');
    final old = DateTime.now().subtract(const Duration(hours: 1));
    lockFile().setLastModifiedSync(old);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    // The other run's lock is not kept alive by this heartbeat.
    expect(lockFile().lastModifiedSync(), old);
    // Lost for good, even if the file came back with this run's token.
    expect(await lock.stillHeld(), isFalse);
    await lock.release();
    expect(lockFile().readAsStringSync(), '$pid other-run');
  });

  test('stillHeld is false when the lock file is gone', () async {
    final lock = await BackupRunLock.tryAcquire(root);
    lockFile().deleteSync();
    expect(await lock!.stillHeld(), isFalse);
    await lock.release();
  });

  test('releaseHeld releases the locks held in this isolate', () async {
    final held = await BackupRunLock.tryAcquire(root);
    expect(held, isNotNull);
    await BackupRunLock.releaseHeld();
    expect(lockFile().existsSync(), isFalse);
    final next = await BackupRunLock.tryAcquire(root);
    expect(next, isNotNull);
    // The old holder's release does not remove the new lock.
    await held!.release();
    expect(lockFile().existsSync(), isTrue);
    await next!.release();
  });
}
