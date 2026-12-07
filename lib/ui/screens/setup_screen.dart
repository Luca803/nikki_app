import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../services.dart';
import '../widgets/flow_scaffold.dart';
import '../widgets/phrase_grid.dart';

enum _Step { choosePin, confirmPin, creating, showPhrase, confirmWords }

/// Creates a new diary: choose and confirm a PIN, write down the recovery
/// phrase, then type 3 of its words (at random positions) to prove it.
///
/// The asked positions are exposed through the field keys
/// `confirm-word-<n>` (1-based); [random] can be injected for tests.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key, this.random});

  final Random? random;

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  static const _checkedWords = 3;

  _Step _step = _Step.choosePin;
  String _pin = '';
  String? _error;
  List<String> _words = const [];
  List<int> _positions = const [];
  final Map<int, TextEditingController> _answers = {};
  bool _finishing = false;

  @override
  void dispose() {
    for (final c in _answers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _onPin(String pin) => setState(() {
    _pin = pin;
    _error = null;
    _step = _Step.confirmPin;
  });

  Future<void> _onConfirmPin(String pin) async {
    final l = AppLocalizations.of(context);
    if (pin != _pin) {
      setState(() {
        _pin = '';
        _error = l.pinsDoNotMatch;
        _step = _Step.choosePin;
      });
      return;
    }
    setState(() => _step = _Step.creating);
    try {
      final words = await ref.read(appServicesProvider).vault.create(pin);
      if (!mounted) return;
      final random = widget.random ?? Random.secure();
      final positions = <int>{};
      while (positions.length < _checkedWords) {
        positions.add(random.nextInt(words.length));
      }
      setState(() {
        _pin = '';
        _words = words;
        _positions = positions.toList()..sort();
        for (final p in _positions) {
          _answers[p] = TextEditingController();
        }
        _step = _Step.showPhrase;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pin = '';
        _error = l.createFailed;
        _step = _Step.choosePin;
      });
    }
  }

  Future<void> _onConfirmWords() async {
    final l = AppLocalizations.of(context);
    final ok = _positions.every(
      (p) => _answers[p]!.text.trim().toLowerCase() == _words[p],
    );
    if (!ok) {
      setState(() => _error = l.wordsDoNotMatch);
      return;
    }
    setState(() {
      _error = null;
      _finishing = true;
    });
    try {
      await ref.read(lockProvider.notifier).markUnlocked();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _finishing = false;
        _error = l.errorGeneric;
      });
    }
  }

  /// One step back, or null where going back is not allowed: while the
  /// diary is being created, and on the phrase itself (the vault exists, so
  /// only "I wrote them down" leads on).
  VoidCallback? get _back => switch (_step) {
    _Step.choosePin => () => context.go('/welcome'),
    _Step.confirmPin => () => setState(() {
      _pin = '';
      _error = null;
      _step = _Step.choosePin;
    }),
    _Step.confirmWords when !_finishing => () => setState(() {
      _error = null;
      _step = _Step.showPhrase;
    }),
    _ => null,
  };

  void _onSystemBack() {
    final back = _back;
    if (back != null) {
      back();
    } else if (_step == _Step.showPhrase) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).writeDownPhraseFirst),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final canLeave = _step == _Step.choosePin || _step == _Step.confirmPin;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onSystemBack();
      },
      child: _buildStep(context, canLeave),
    );
  }

  Widget _buildStep(BuildContext context, bool canLeave) {
    final l = AppLocalizations.of(context);
    return FlowScaffold(
      title: l.newDiaryTitle,
      onBack: canLeave ? _back : null,
      child: switch (_step) {
        _Step.choosePin => PinPrompt(
          title: l.choosePin,
          subtitle: l.setupPinSubtitle,
          error: _error,
          onSubmit: _onPin,
        ),
        _Step.confirmPin => PinPrompt(
          title: l.confirmPin,
          onSubmit: _onConfirmPin,
        ),
        _Step.creating => BusyIndicator(label: l.creatingDiary),
        _Step.showPhrase => _buildPhrase(context),
        _Step.confirmWords => _buildConfirm(context),
      },
    );
  }

  Widget _buildPhrase(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.yourRecoveryPhrase, style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.error),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber, color: theme.colorScheme.error),
              const SizedBox(width: 12),
              Expanded(child: Text(l.recoveryPhraseWarning)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PhraseGrid(words: _words),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => setState(() {
            _error = null;
            _step = _Step.confirmWords;
          }),
          child: Text(l.wroteThemDown),
        ),
      ],
    );
  }

  Widget _buildConfirm(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.checkYourPhrase, style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          l.typeTheseWords,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        for (final p in _positions) ...[
          TextField(
            key: ValueKey('confirm-word-${p + 1}'),
            controller: _answers[p],
            enabled: !_finishing,
            autocorrect: false,
            enableSuggestions: false,
            // The keyboard must not learn (or sync) the phrase words.
            enableIMEPersonalizedLearning: false,
            keyboardType: TextInputType.visiblePassword,
            decoration: InputDecoration(labelText: l.wordNumber(p + 1)),
          ),
          const SizedBox(height: 12),
        ],
        if (_error != null)
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _finishing ? null : _onConfirmWords,
          child: Text(l.confirm),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _finishing
              ? null
              : () => setState(() {
                  _error = null;
                  _step = _Step.showPhrase;
                }),
          child: Text(l.back),
        ),
      ],
    );
  }
}
