import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide LockState;

import 'services.dart';
import 'theme.dart';

/// Secret-store key of the auto-lock grace period in seconds.
const autoLockSecondsKey = 'nikki.autolock_seconds';

/// The grace periods offered in settings, in seconds.
const autoLockChoices = [0, 30, 60, 300];

/// The auto-lock grace period in seconds. Starts at 0 (lock immediately)
/// and loads the stored value in the background.
class AutoLockSettings extends Notifier<int> {
  bool _changed = false;

  @override
  int build() {
    _load();
    return 0;
  }

  Future<void> _load() async {
    try {
      final raw = await ref
          .read(appServicesProvider)
          .secrets
          .read(autoLockSecondsKey);
      final v = int.tryParse(raw ?? '');
      if (!_changed && v != null && autoLockChoices.contains(v)) state = v;
    } catch (_) {
      // Keep the safest setting.
    }
  }

  /// Stores and applies [seconds].
  Future<void> set(int seconds) async {
    _changed = true;
    state = seconds;
    await ref
        .read(appServicesProvider)
        .secrets
        .write(autoLockSecondsKey, '$seconds');
  }
}

final autoLockSecondsProvider = NotifierProvider<AutoLockSettings, int>(
  AutoLockSettings.new,
);

/// Locks the diary when the app has been in the background for at least the
/// grace period ([autoLockSecondsProvider]). Open editors are saved first.
///
/// - Grace 0: the diary is covered and locked as soon as the app is hidden.
/// - Grace > 0: a timer locks it in the background when the grace period
///   ends. If the process was frozen and the timer could not run, the
///   resume handler covers the diary in the same frame and then locks.
///
/// While a lock waits for the editor to save, an opaque cover hides the
/// diary, so a quick return never shows a note that is about to lock.
class AutoLock extends ConsumerStatefulWidget {
  const AutoLock({super.key, required this.child, this.now = DateTime.now});

  final Widget child;
  final DateTime Function() now;

  @override
  ConsumerState<AutoLock> createState() => _AutoLockState();
}

class _AutoLockState extends ConsumerState<AutoLock> {
  late final AppLifecycleListener _listener;
  DateTime? _hiddenAt;
  Timer? _graceTimer;
  bool _covered = false;

  @override
  void initState() {
    super.initState();
    // Starts loading the stored grace period.
    ref.read(autoLockSecondsProvider);
    _listener = AppLifecycleListener(onHide: _onHide, onResume: _onResume);
  }

  @override
  void dispose() {
    _graceTimer?.cancel();
    _listener.dispose();
    super.dispose();
  }

  /// Whether there is anything to lock. During onboarding (noVault) the
  /// vault may be temporarily unlocked and locking would break the flow.
  /// When locked, the vault can still be unlocked while markUnlocked loads
  /// the notes; that must be locked too.
  bool get _needsLock {
    final state = ref.read(lockProvider);
    if (state == LockState.noVault) return false;
    return state == LockState.unlocked ||
        ref.read(appServicesProvider).vault.isUnlocked;
  }

  /// Covers the screen at once (no diary frame is drawn after this), then
  /// saves open editors and locks. The cover goes once the lock is done.
  Future<void> _lock() async {
    if (!_needsLock) return;
    if (mounted) setState(() => _covered = true);
    try {
      await ref.read(lockProvider.notifier).lockAfterFlush();
    } finally {
      if (mounted) setState(() => _covered = false);
    }
  }

  void _onHide() {
    _hiddenAt = widget.now();
    _graceTimer?.cancel();
    final grace = Duration(seconds: ref.read(autoLockSecondsProvider));
    if (grace == Duration.zero) {
      unawaited(_lock());
    } else {
      _graceTimer = Timer(grace, () {
        _graceTimer = null;
        unawaited(_lock());
      });
    }
  }

  void _onResume() {
    _graceTimer?.cancel();
    _graceTimer = null;
    final hiddenAt = _hiddenAt;
    _hiddenAt = null;
    if (hiddenAt == null) return;
    final grace = Duration(seconds: ref.read(autoLockSecondsProvider));
    if (widget.now().difference(hiddenAt) >= grace) unawaited(_lock());
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (_covered)
        const ColoredBox(
          key: ValueKey('privacy-cover'),
          color: NikkiColors.background,
        ),
    ],
  );
}
