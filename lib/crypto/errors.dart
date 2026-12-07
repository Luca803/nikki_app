/// Thrown when authenticated decryption fails (bad key, tampering, wrong AAD
/// or truncated input). Carries no secret material.
class DecryptionFailed implements Exception {
  const DecryptionFailed();

  @override
  String toString() => 'DecryptionFailed';
}

/// Why a recovery phrase was rejected.
enum RecoveryPhraseError { wrongWordCount, unknownWord, badChecksum }

/// Thrown when a typed recovery phrase is not a valid 24-word BIP39 phrase.
/// [word] is set only for [RecoveryPhraseError.unknownWord].
class InvalidRecoveryPhrase implements Exception {
  const InvalidRecoveryPhrase(this.reason, {this.word});

  final RecoveryPhraseError reason;
  final String? word;

  @override
  String toString() => 'InvalidRecoveryPhrase($reason)';
}
