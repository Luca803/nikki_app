import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/backup/backup_backend.dart';
import 'package:nikki/crypto/errors.dart';
import 'package:nikki/l10n/app_localizations.dart';
import 'package:nikki/ui/messages.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final it = lookupAppLocalizations(const Locale('it'));

  test('notFound reads differently when restoring and when backing up', () {
    expect(
      backupErrorMessage(en, BackupErrorKind.notFound, restoring: true),
      'No diary backup was found in this folder.',
    );
    expect(
      backupErrorMessage(en, BackupErrorKind.notFound),
      'The backup folder could not be created or written.',
    );
  });

  test('one wording for an unexpected failure', () {
    expect(backupErrorMessage(en, BackupErrorKind.other), en.errorGeneric);
  });

  test('another diary in the folder', () {
    expect(
      backupErrorMessage(en, BackupErrorKind.foreignBackup),
      "This folder already holds a different diary's backup.",
    );
    // The backup layer records the same English text as the error detail.
    expect(
      backupErrorMessage(en, BackupErrorKind.foreignBackup),
      foreignBackupMessage,
    );
  });

  test('messages follow the given language', () {
    expect(
      backupErrorMessage(it, BackupErrorKind.network),
      'Impossibile raggiungere il server.',
    );
    expect(
      recoveryPhraseMessage(
        it,
        const InvalidRecoveryPhrase(
          RecoveryPhraseError.unknownWord,
          word: 'ciao',
        ),
      ),
      "'ciao' non è una parola valida per la frase di recupero.",
    );
    expect(checkPhraseFormat(it, 'abandon'), 'La frase deve avere 24 parole.');
  });
}
