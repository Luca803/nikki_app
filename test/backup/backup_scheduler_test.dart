import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/backup/backup_scheduler.dart';
import 'package:nikki/backup/backup_service.dart';

void main() {
  test('three notifyChanged within 5s trigger one run 10s after the last', () {
    fakeAsync((async) {
      var runs = 0;
      final s = BackupScheduler(
        run: ({bool force = false}) async {
          runs++;
          return const BackupResult(BackupOutcome.success);
        },
      );
      s.notifyChanged();
      async.elapse(const Duration(seconds: 2));
      s.notifyChanged();
      async.elapse(const Duration(seconds: 3));
      s.notifyChanged();
      async.elapse(const Duration(seconds: 9));
      expect(runs, 0);
      async.elapse(const Duration(seconds: 1));
      expect(runs, 1);
      async.elapse(const Duration(minutes: 1));
      expect(runs, 1);
      s.dispose();
    });
  });

  test('runNow runs immediately and cancels the pending debounce', () {
    fakeAsync((async) {
      var runs = 0;
      final s = BackupScheduler(
        run: ({bool force = false}) async {
          runs++;
          return const BackupResult(BackupOutcome.success);
        },
      );
      s.notifyChanged();
      s.runNow();
      async.flushMicrotasks();
      expect(runs, 1);
      async.elapse(const Duration(minutes: 1));
      expect(runs, 1);
      s.dispose();
    });
  });

  test('errors from run are swallowed', () {
    fakeAsync((async) {
      final s = BackupScheduler(
        run: ({bool force = false}) async => throw StateError('x'),
      );
      s.notifyChanged();
      async.elapse(const Duration(seconds: 11));
      async.flushMicrotasks();
      s.dispose();
    });
  });

  test('notifyChanged queues the change once per call and the debounced run '
      'is not forced', () {
    fakeAsync((async) {
      final forced = <bool>[];
      var queued = 0;
      final s = BackupScheduler(
        run: ({bool force = false}) async {
          forced.add(force);
          return const BackupResult(BackupOutcome.upToDate);
        },
        onChangeQueued: () async => queued++,
      );
      s.notifyChanged();
      async.elapse(const Duration(seconds: 2));
      s.notifyChanged();
      async.flushMicrotasks();
      expect(queued, 2);
      expect(forced, isEmpty);
      async.elapse(const Duration(seconds: 10));
      expect(forced, [false]);
      expect(queued, 2);
      s.dispose();
    });
  });

  test(
    'errors from onChangeQueued are swallowed and the run still happens',
    () {
      fakeAsync((async) {
        var runs = 0;
        final s = BackupScheduler(
          run: ({bool force = false}) async {
            runs++;
            return const BackupResult(BackupOutcome.success);
          },
          onChangeQueued: () async => throw StateError('no workmanager'),
        );
        s.notifyChanged();
        async.elapse(const Duration(seconds: 10));
        expect(runs, 1);
        s.dispose();
      });
    },
  );

  test('runNow forces, runIfPending does not', () {
    fakeAsync((async) {
      final forced = <bool>[];
      final s = BackupScheduler(
        run: ({bool force = false}) async {
          forced.add(force);
          return const BackupResult(BackupOutcome.success);
        },
      );
      s.runNow();
      s.runIfPending();
      async.flushMicrotasks();
      expect(forced, [true, false]);
      s.dispose();
    });
  });
}
