import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/app.dart';
import 'package:nikki/ui/services.dart';

void main() {
  test('noVault allows only onboarding routes', () {
    for (final l in ['/welcome', '/setup', '/restore']) {
      expect(lockRedirect(LockState.noVault, l), isNull, reason: l);
    }
    for (final l in ['/', '/lock', '/lock/recover', '/note/new', '/settings']) {
      expect(lockRedirect(LockState.noVault, l), '/welcome', reason: l);
    }
  });

  test('locked allows only lock routes', () {
    for (final l in ['/lock', '/lock/recover']) {
      expect(lockRedirect(LockState.locked, l), isNull, reason: l);
    }
    for (final l in ['/', '/welcome', '/setup', '/restore', '/note/x']) {
      expect(lockRedirect(LockState.locked, l), '/lock', reason: l);
    }
  });

  test('unlocked sends onboarding and lock routes home', () {
    for (final l in [
      '/welcome',
      '/setup',
      '/restore',
      '/lock',
      '/lock/recover',
    ]) {
      expect(lockRedirect(LockState.unlocked, l), '/', reason: l);
    }
    for (final l in ['/', '/note/new', '/note/abc', '/settings']) {
      expect(lockRedirect(LockState.unlocked, l), isNull, reason: l);
    }
  });

  test('the tab routes need an unlocked diary', () {
    for (final l in ['/albums', '/stats']) {
      expect(lockRedirect(LockState.unlocked, l), isNull, reason: l);
      expect(lockRedirect(LockState.locked, l), '/lock', reason: l);
    }
  });

  test('an unfinished restore sends an unlocked diary to finish it', () {
    for (final l in ['/', '/note/abc', '/settings', '/welcome']) {
      expect(
        lockRedirect(LockState.unlocked, l, restore: RestoreStatus.pending),
        finishRestoreRoute,
        reason: l,
      );
    }
    expect(
      lockRedirect(
        LockState.unlocked,
        finishRestoreRoute,
        restore: RestoreStatus.pending,
      ),
      isNull,
    );
    // Postponed: the diary is usable; Settings opens the screen.
    expect(
      lockRedirect(LockState.unlocked, '/', restore: RestoreStatus.deferred),
      isNull,
    );
    expect(
      lockRedirect(
        LockState.unlocked,
        finishRestoreRoute,
        restore: RestoreStatus.deferred,
      ),
      isNull,
    );
    expect(
      lockRedirect(
        LockState.locked,
        finishRestoreRoute,
        restore: RestoreStatus.pending,
      ),
      '/lock',
    );
  });
}
