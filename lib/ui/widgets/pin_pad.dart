import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// On-screen numeric keypad for PIN entry (never the system keyboard).
///
/// Shows one dot per digit typed. Submit is enabled from [minLength] digits;
/// the entered digits are cleared on submit. While [lockedUntil] is in the
/// future the keys are disabled and a "Try again in mm:ss" countdown shows.
/// [enabled] = false disables the keys too (for example while checking).
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.minLength,
    required this.onSubmit,
    this.error,
    this.lockedUntil,
    this.enabled = true,
  });

  final int minLength;
  final void Function(String pin) onSubmit;
  final String? error;
  final DateTime? lockedUntil;
  final bool enabled;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  static const _maxLength = 16;

  String _digits = '';
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(PinPad old) {
    super.didUpdateWidget(old);
    if (old.lockedUntil != widget.lockedUntil) _syncTicker();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Duration get _remaining {
    final until = widget.lockedUntil;
    if (until == null) return Duration.zero;
    final left = until.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  bool get _locked => _remaining > Duration.zero;

  void _syncTicker() {
    _ticker?.cancel();
    _ticker = null;
    if (!_locked) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_locked) {
        _ticker?.cancel();
        _ticker = null;
      }
      setState(() {});
    });
  }

  bool get _active => widget.enabled && !_locked;

  void _add(String d) {
    if (_digits.length >= _maxLength) return;
    setState(() => _digits += d);
  }

  void _backspace() {
    if (_digits.isEmpty) return;
    setState(() => _digits = _digits.substring(0, _digits.length - 1));
  }

  void _submit() {
    final pin = _digits;
    setState(() => _digits = '');
    widget.onSubmit(pin);
  }

  String _format(Duration d) {
    // Round up so the countdown never shows 00:00 while still locked.
    final total = (d.inMilliseconds + 999) ~/ 1000;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(total ~/ 60)}:${two(total % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final l = AppLocalizations.of(context);
    final dots = _digits.length < widget.minLength
        ? widget.minLength
        : _digits.length;
    final message = _locked
        ? l.pinTryAgainIn(_format(_remaining))
        : widget.error;

    Widget key(String d) => _Key(
      child: TextButton(
        key: ValueKey('pin-key-$d'),
        onPressed: _active ? () => _add(d) : null,
        style: TextButton.styleFrom(shape: const CircleBorder()),
        child: Text(d, style: text.headlineMedium),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: l.pinDigitsEntered(_digits.length),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < dots; i++)
                Container(
                  width: 14,
                  height: 14,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < _digits.length ? scheme.primary : null,
                    border: Border.all(color: scheme.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 48,
          child: Center(
            child: message == null
                ? null
                : Text(
                    message,
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(color: scheme.error),
                  ),
          ),
        ),
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [for (final d in row) key(d)],
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Key(
              child: IconButton(
                key: const ValueKey('pin-backspace'),
                tooltip: l.pinBackspace,
                onPressed: _active && _digits.isNotEmpty ? _backspace : null,
                icon: const Icon(Icons.backspace_outlined),
              ),
            ),
            key('0'),
            _Key(
              child: IconButton(
                key: const ValueKey('pin-submit'),
                tooltip: l.pinSubmit,
                onPressed: _active && _digits.length >= widget.minLength
                    ? _submit
                    : null,
                icon: const Icon(Icons.check_circle),
                iconSize: 40,
                color: scheme.primary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(6),
    child: SizedBox(width: 72, height: 72, child: child),
  );
}
