import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../crypto/errors.dart';
import '../../l10n/app_localizations.dart';
import '../../vault/vault_service.dart';
import '../messages.dart';
import '../services.dart';
import '../widgets/flow_scaffold.dart';
import '../widgets/phrase_entry.dart';

enum _Step { phrase, choosePin, confirmPin, working }

/// "Forgot PIN": unlock with the recovery phrase and set a new PIN.
class RecoverScreen extends ConsumerStatefulWidget {
  const RecoverScreen({super.key});

  @override
  ConsumerState<RecoverScreen> createState() => _RecoverScreenState();
}

class _RecoverScreenState extends ConsumerState<RecoverScreen> {
  _Step _step = _Step.phrase;
  String _phrase = '';
  String _pin = '';
  String? _phraseError;
  String? _pinError;

  void _onPhrase(String phrase) => setState(() {
    _phrase = phrase;
    _phraseError = null;
    _step = _Step.choosePin;
  });

  void _onPin(String pin) => setState(() {
    _pin = pin;
    _pinError = null;
    _step = _Step.confirmPin;
  });

  Future<void> _onConfirmPin(String pin) async {
    final l = AppLocalizations.of(context);
    if (pin != _pin) {
      setState(() {
        _pin = '';
        _pinError = l.pinsDoNotMatch;
        _step = _Step.choosePin;
      });
      return;
    }
    setState(() => _step = _Step.working);
    try {
      await ref.read(appServicesProvider).vault.recover(_phrase, pin);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _pin = '';
        _phraseError = e is InvalidRecoveryPhrase || e is WrongRecoveryPhrase
            ? recoveryPhraseMessage(l, e)
            : l.recoverFailed;
        _step = _Step.phrase;
      });
      return;
    }
    if (!mounted) return;
    final lock = ref.read(lockProvider.notifier);
    try {
      await lock.markUnlocked();
    } catch (_) {
      // The recovery worked and the new PIN is set; only opening failed.
      lock.lock();
      if (!mounted) return;
      setState(() {
        _pin = '';
        _phraseError = l.errorGeneric;
        _step = _Step.phrase;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FlowScaffold(
      title: l.forgotPinTitle,
      onBack: _step == _Step.working ? null : () => context.go('/lock'),
      child: switch (_step) {
        _Step.phrase => PhraseEntry(
          initial: _phrase,
          error: _phraseError,
          onSubmit: _onPhrase,
        ),
        _Step.choosePin => PinPrompt(
          title: l.chooseNewPin,
          subtitle: l.pinMinimum,
          error: _pinError,
          onSubmit: _onPin,
        ),
        _Step.confirmPin => PinPrompt(
          title: l.confirmNewPin,
          onSubmit: _onConfirmPin,
        ),
        _Step.working => BusyIndicator(label: l.openingDiary),
      },
    );
  }
}
