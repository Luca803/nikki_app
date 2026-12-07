import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../vault/vault_service.dart';
import '../services.dart';
import '../widgets/flow_scaffold.dart';

/// PIN entry for an existing, locked diary.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  bool _checking = false;
  String? _error;
  DateTime? _lockedUntil;

  /// The device secret is gone; only the recovery phrase can open the diary.
  bool _secretMissing = false;

  Future<void> _unlock(String pin) async {
    final l = AppLocalizations.of(context);
    setState(() {
      _checking = true;
      _error = null;
      _secretMissing = false;
    });
    final UnlockResult result;
    try {
      result = await ref.read(appServicesProvider).vault.unlock(pin);
    } catch (_) {
      if (mounted) {
        setState(() {
          _checking = false;
          _error = l.lockOpenFailed;
        });
      }
      return;
    }
    if (!mounted) return;
    switch (result) {
      case Unlocked():
        final lock = ref.read(lockProvider.notifier);
        try {
          await lock.markUnlocked();
        } catch (_) {
          // Start again from a clean, locked vault.
          lock.lock();
          if (mounted) setState(() => _error = l.errorGeneric);
        }
      case WrongPin(:final retryAfter):
        setState(() {
          _error = l.wrongPin;
          _lockedUntil = retryAfter > Duration.zero
              ? DateTime.now().add(retryAfter)
              : null;
        });
      case LockedOut(:final until):
        setState(() => _lockedUntil = until);
      case DeviceSecretMissing():
        setState(() {
          _secretMissing = true;
          _error = l.errorDeviceSecretMissing;
        });
      case UnlockCancelled():
        break;
    }
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FlowScaffold(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.lock_outline,
            size: 40,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 16),
          PinPrompt(
            title: l.enterYourPin,
            error: _error,
            lockedUntil: _lockedUntil,
            enabled: !_checking,
            onSubmit: _unlock,
          ),
          const SizedBox(height: 16),
          if (_secretMissing)
            FilledButton(
              onPressed: () => context.go('/lock/recover'),
              child: Text(l.useRecoveryPhrase),
            )
          else
            TextButton(
              onPressed: () => context.go('/lock/recover'),
              child: Text(l.forgotPinQuestion),
            ),
        ],
      ),
    );
  }
}
