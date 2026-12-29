import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:nikki/notes/note_repository.dart';
import 'package:nikki/ui/auto_lock.dart';
import 'package:nikki/ui/services.dart';
import 'package:nikki/vault/vault_service.dart';

import 'flow_helpers.dart';

/// Moves the app to [state] through the intermediate states, as Android
/// does (resumed <-> inactive <-> hidden).
Future<void> lifecycle(WidgetTester tester, AppLifecycleState state) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(state);
  await tester.pump();
}

/// A repository whose [loadAll] throws while [fail] is set.
class FlakyRepository extends NoteRepository {
  FlakyRepository({required super.root, required super.dek});

  bool fail = true;

  @override
  Future<void> loadAll() async {
    if (fail) throw StateError('simulated load failure');
    await super.loadAll();
  }
}

void main() {
  testWidgets('auto-lock immediately: hidden lifecycle -> lock screen', (
    tester,
  ) async {
    final app = await startUnlocked(tester);
    expect(timeline(), findsOneWidget);
    await lifecycle(tester, AppLifecycleState.hidden);
    await settleIo(tester, rounds: 3);
    expect(app.container.read(lockProvider), LockState.locked);
    expect(app.services.vault.isUnlocked, isFalse);
    await lifecycle(tester, AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Enter your PIN'), findsOneWidget);
    expect(timeline(), findsNothing);
  });

  testWidgets('auto-lock 60s: resumed after 30s stays unlocked, after 61s '
      'locks', (tester) async {
    var clock = DateTime(2026, 12, 7, 10);
    final app = await startUnlocked(
      tester,
      now: () => clock,
      prepare: (s) => s.secrets.write(autoLockSecondsKey, '60'),
    );
    await tester.pumpAndSettle();

    await lifecycle(tester, AppLifecycleState.hidden);
    await settleIo(tester, rounds: 3);
    expect(app.container.read(lockProvider), LockState.unlocked);
    clock = clock.add(const Duration(seconds: 30));
    await lifecycle(tester, AppLifecycleState.resumed);
    await settleIo(tester, rounds: 3);
    expect(app.container.read(lockProvider), LockState.unlocked);
    expect(timeline(), findsOneWidget);

    await lifecycle(tester, AppLifecycleState.hidden);
    clock = clock.add(const Duration(seconds: 61));
    await lifecycle(tester, AppLifecycleState.resumed);
    await settleIo(tester, rounds: 3);
    await tester.pumpAndSettle();
    expect(app.container.read(lockProvider), LockState.locked);
    expect(find.text('Enter your PIN'), findsOneWidget);
  });

  testWidgets('auto-lock waits for the editor to save unsaved text', (
    tester,
  ) async {
    final app = await startUnlocked(tester);
    await tester.tap(find.byTooltip('New note'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('note-body')),
      'Typed just before leaving',
    );
    // Well within the 1 s save debounce.
    await tester.pump(const Duration(milliseconds: 100));
    expect(app.services.notes.notes, isEmpty);

    await lifecycle(tester, AppLifecycleState.hidden);
    await settleIo(tester);
    expect(app.container.read(lockProvider), LockState.locked);
    expect(app.services.vault.isUnlocked, isFalse);

    final bodies = await tester.runAsync(() async {
      final r = await app.services.vault.unlock('123456');
      expect(r, isA<Unlocked>());
      await app.services.notes.loadAll();
      return [for (final n in app.services.notes.notes) n.body];
    });
    expect(bodies, ['Typed just before leaving']);
  });

  testWidgets('a failing or stuck flush hook still locks', (tester) async {
    final app = await startUnlocked(tester);
    final lock = app.container.read(lockProvider.notifier);
    Future<void> failing() async => throw StateError('save failed');
    final stuck = Completer<void>();
    Future<void> waiting() => stuck.future;
    lock
      ..addFlushHook(failing)
      ..addFlushHook(waiting);
    await lifecycle(tester, AppLifecycleState.hidden);
    await tester.pump(const Duration(milliseconds: 500));
    expect(app.container.read(lockProvider), LockState.unlocked);
    await tester.pump(const Duration(seconds: 2));
    expect(app.container.read(lockProvider), LockState.locked);
    lock
      ..removeFlushHook(failing)
      ..removeFlushHook(waiting);
  });

  testWidgets('no auto-lock while onboarding (noVault)', (tester) async {
    final app = await startApp(tester);
    expect(app.container.read(lockProvider), LockState.noVault);
    // Setup has created and unlocked the vault but not finished yet.
    await tester.runAsync(() => app.services.vault.create('123456'));
    await lifecycle(tester, AppLifecycleState.hidden);
    await settleIo(tester, rounds: 3);
    await lifecycle(tester, AppLifecycleState.resumed);
    await settleIo(tester, rounds: 3);
    expect(app.container.read(lockProvider), LockState.noVault);
    expect(app.services.vault.isUnlocked, isTrue);
  });

  testWidgets('unlock: a failing note load shows an error and re-enables '
      'the pad', (tester) async {
    late FlakyRepository repo;
    final app = await startApp(
      tester,
      wrapServices: (s) {
        repo = FlakyRepository(root: s.root, dek: () => s.vault.dek);
        return AppServices(
          root: s.root,
          secrets: s.secrets,
          vault: s.vault,
          notes: repo,
          organizer: s.organizer,
          backup: s.backup,
          scheduler: s.scheduler,
          sftp: s.sftp,
          connectBackend: s.connectBackend,
        );
      },
      prepare: (s) async {
        await s.vault.create('123456');
        s.vault.lock();
      },
    );
    expect(app.container.read(lockProvider), LockState.locked);
    await enterPin(tester, '123456');
    await pumpUntilFound(
      tester,
      find.text('Something went wrong. Please try again.'),
    );
    final key = tester.widget<TextButton>(
      find.byKey(const ValueKey('pin-key-1')),
    );
    expect(key.onPressed, isNotNull);
    expect(app.container.read(lockProvider), LockState.locked);

    repo.fail = false;
    await enterPin(tester, '123456');
    await pumpUntilFound(tester, timeline());
  });

  Finder cover() => find.byKey(const ValueKey('privacy-cover'));

  testWidgets('auto-lock 60s locks in the background when the grace period '
      'ends, without a resume', (tester) async {
    final app = await startUnlocked(
      tester,
      prepare: (s) => s.secrets.write(autoLockSecondsKey, '60'),
    );
    await tester.pumpAndSettle();
    await lifecycle(tester, AppLifecycleState.hidden);
    await tester.pump(const Duration(seconds: 59));
    expect(app.services.vault.isUnlocked, isTrue);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(app.services.vault.isUnlocked, isFalse);
    expect(app.container.read(lockProvider), LockState.locked);
  });

  testWidgets('auto-lock 60s: a quick return cancels the background timer', (
    tester,
  ) async {
    final app = await startUnlocked(
      tester,
      prepare: (s) => s.secrets.write(autoLockSecondsKey, '60'),
    );
    await tester.pumpAndSettle();
    await lifecycle(tester, AppLifecycleState.hidden);
    await tester.pump(const Duration(seconds: 10));
    await lifecycle(tester, AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 120));
    expect(app.services.vault.isUnlocked, isTrue);
    expect(cover(), findsNothing);
  });

  testWidgets('resume after the grace period covers the diary at once, '
      'before the flush finishes', (tester) async {
    var clock = DateTime(2026, 12, 7, 10);
    final app = await startUnlocked(
      tester,
      now: () => clock,
      prepare: (s) => s.secrets.write(autoLockSecondsKey, '60'),
    );
    await tester.pumpAndSettle();
    final lock = app.container.read(lockProvider.notifier);
    final flushing = Completer<void>();
    Future<void> slow() => flushing.future;
    lock.addFlushHook(slow);
    addTearDown(() => lock.removeFlushHook(slow));

    await lifecycle(tester, AppLifecycleState.hidden);
    // The process was frozen: the timer never ran.
    clock = clock.add(const Duration(seconds: 61));
    await lifecycle(tester, AppLifecycleState.resumed);
    expect(app.container.read(lockProvider), LockState.unlocked);
    expect(cover(), findsOneWidget);

    flushing.complete();
    await tester.pumpAndSettle();
    expect(app.container.read(lockProvider), LockState.locked);
    expect(cover(), findsNothing);
    expect(find.text('Enter your PIN'), findsOneWidget);
  });

  testWidgets('auto-lock immediately: a quick return while the editor saves '
      'shows only the cover', (tester) async {
    final app = await startUnlocked(tester);
    final lock = app.container.read(lockProvider.notifier);
    final flushing = Completer<void>();
    Future<void> slow() => flushing.future;
    lock.addFlushHook(slow);
    addTearDown(() => lock.removeFlushHook(slow));

    await lifecycle(tester, AppLifecycleState.hidden);
    // No frames are drawn while hidden. A quick return while the flush
    // runs shows only the cover in its first frame.
    await lifecycle(tester, AppLifecycleState.resumed);
    expect(app.container.read(lockProvider), LockState.unlocked);
    expect(cover(), findsOneWidget);

    flushing.complete();
    await tester.pumpAndSettle();
    expect(cover(), findsNothing);
    expect(find.text('Enter your PIN'), findsOneWidget);
  });

  testWidgets('hidden while markUnlocked runs: the vault is locked', (
    tester,
  ) async {
    final app = await startApp(
      tester,
      prepare: (s) async {
        await s.vault.create('123456');
        s.vault.lock();
      },
    );
    // The PIN was accepted; the notes are still loading.
    await tester.runAsync(() => app.services.vault.unlock('123456'));
    expect(app.container.read(lockProvider), LockState.locked);
    expect(app.services.vault.isUnlocked, isTrue);

    await lifecycle(tester, AppLifecycleState.hidden);
    await settleIo(tester, rounds: 3);
    expect(app.services.vault.isUnlocked, isFalse);
    expect(app.container.read(lockProvider), LockState.locked);
  });
}
