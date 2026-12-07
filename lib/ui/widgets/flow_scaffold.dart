import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../vault/pin_policy.dart';
import 'pin_pad.dart';

/// Page frame for onboarding and lock flows: optional back button, then
/// scrollable, centred content of limited width.
class FlowScaffold extends StatelessWidget {
  const FlowScaffold({super.key, this.title, this.onBack, required this.child});

  final String? title;
  final VoidCallback? onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: title == null ? null : Text(title!),
      automaticallyImplyLeading: false,
      leading: onBack == null
          ? null
          : IconButton(
              tooltip: AppLocalizations.of(context).back,
              icon: const Icon(Icons.arrow_back),
              onPressed: onBack,
            ),
    ),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: child,
          ),
        ),
      ),
    ),
  );
}

/// A heading, optional explanation, and a [PinPad].
class PinPrompt extends StatelessWidget {
  const PinPrompt({
    super.key,
    required this.title,
    this.subtitle,
    required this.onSubmit,
    this.error,
    this.lockedUntil,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;
  final void Function(String pin) onSubmit;
  final String? error;
  final DateTime? lockedUntil;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: theme.textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 24),
        PinPad(
          // A new prompt (title) starts with an empty pad.
          key: ValueKey('pin-pad-$title'),
          minLength: minPinLength,
          onSubmit: onSubmit,
          error: error,
          lockedUntil: lockedUntil,
          enabled: enabled,
        ),
      ],
    );
  }
}

/// A spinner with a short status line.
class BusyIndicator extends StatelessWidget {
  const BusyIndicator({super.key, required this.label, this.value});

  final String label;

  /// Progress from 0 to 1, or null when unknown.
  final double? value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (value == null)
          const CircularProgressIndicator()
        else
          LinearProgressIndicator(value: value),
        const SizedBox(height: 20),
        Text(label, textAlign: TextAlign.center),
      ],
    ),
  );
}
