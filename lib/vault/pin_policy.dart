/// Minimum number of digits in a PIN.
const minPinLength = 6;

final _pinPattern = RegExp('^\\d{$minPinLength,}\$');

/// A PIN is at least [minPinLength] ASCII digits.
bool isValidPin(String pin) => _pinPattern.hasMatch(pin);

const _firstLockout = 5;
const _baseDelay = Duration(seconds: 30);
const _maxDelay = Duration(hours: 1);

/// Delay imposed after [failures] consecutive wrong PINs: none before the
/// 5th failure, then 30 s × 2^(failures − 5), capped at 1 h.
Duration lockoutFor(int failures) {
  if (failures < _firstLockout) return Duration.zero;
  final exp = failures - _firstLockout;
  // 30 s × 2^7 already exceeds 1 h; avoid overflow for large counts.
  if (exp >= 7) return _maxDelay;
  final d = _baseDelay * (1 << exp);
  return d > _maxDelay ? _maxDelay : d;
}
