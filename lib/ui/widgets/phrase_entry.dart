import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../messages.dart';

/// Text area for typing the 24-word recovery phrase. Checks the format
/// locally and shows a specific error; calls [onSubmit] only for a
/// well-formed phrase. [error] shows an error from a later step.
class PhraseEntry extends StatefulWidget {
  const PhraseEntry({
    super.key,
    required this.onSubmit,
    this.error,
    this.initial = '',
  });

  final void Function(String phrase) onSubmit;
  final String? error;
  final String initial;

  @override
  State<PhraseEntry> createState() => _PhraseEntryState();
}

class _PhraseEntryState extends State<PhraseEntry> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initial,
  );
  String? _formatError;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(PhraseEntry old) {
    super.didUpdateWidget(old);
    if (old.error != widget.error) _formatError = null;
  }

  void _submit() {
    final error = checkPhraseFormat(AppLocalizations.of(context), _text.text);
    setState(() => _formatError = error);
    if (error == null) widget.onSubmit(_text.text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context);
    final error = _formatError ?? widget.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.enterRecoveryPhrase, style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          l.phraseEntryHelp,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('phrase-input'),
          controller: _text,
          minLines: 5,
          maxLines: 8,
          autocorrect: false,
          enableSuggestions: false,
          // The keyboard must not learn (or sync) the phrase words.
          enableIMEPersonalizedLearning: false,
          keyboardType: TextInputType.visiblePassword,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            hintText: l.phraseEntryHint,
            errorText: error,
            errorMaxLines: 3,
          ),
          onChanged: (_) {
            if (_formatError != null) setState(() => _formatError = null);
          },
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: _submit, child: Text(l.continueButton)),
      ],
    );
  }
}
