import '../backup/backup_backend.dart';
import '../crypto/errors.dart';
import '../crypto/recovery_phrase.dart';
import '../l10n/app_localizations.dart';
import '../vault/vault_service.dart';

/// User-facing text for a rejected recovery phrase.
String recoveryPhraseMessage(AppLocalizations l, Object error) =>
    switch (error) {
      InvalidRecoveryPhrase(reason: RecoveryPhraseError.wrongWordCount) =>
        l.phraseWrongWordCount,
      InvalidRecoveryPhrase(
        reason: RecoveryPhraseError.unknownWord,
        :final word,
      ) =>
        l.phraseUnknownWord(word ?? ''),
      InvalidRecoveryPhrase(reason: RecoveryPhraseError.badChecksum) =>
        l.phraseBadChecksum,
      WrongRecoveryPhrase() => l.phraseWrongDiary,
      _ => l.phraseUnusable,
    };

/// User-facing text for a backup or connection failure. [restoring]: the
/// failure happened while reading a backup, not while writing one.
String backupErrorMessage(
  AppLocalizations l,
  BackupErrorKind kind, {
  bool restoring = false,
}) => switch (kind) {
  BackupErrorKind.auth => l.backupErrorAuth,
  BackupErrorKind.network => l.backupErrorNetwork,
  BackupErrorKind.hostKeyMismatch => l.backupErrorHostKey,
  BackupErrorKind.notFound =>
    restoring ? l.backupErrorNotFoundRestoring : l.backupErrorNotFoundWriting,
  BackupErrorKind.foreignBackup => l.backupErrorForeign,
  BackupErrorKind.other => l.errorGeneric,
};

/// Checks the format of a typed recovery phrase without touching the vault.
/// Returns an error message, or null if the phrase is well-formed.
String? checkPhraseFormat(AppLocalizations l, String phrase) {
  try {
    final entropy = mnemonicToEntropy(normalizePhrase(phrase));
    entropy.fillRange(0, entropy.length, 0);
    return null;
  } on InvalidRecoveryPhrase catch (e) {
    return recoveryPhraseMessage(l, e);
  }
}
