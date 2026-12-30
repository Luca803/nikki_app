// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get back => 'Back';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirm => 'Confirm';

  @override
  String get continueButton => 'Continue';

  @override
  String get pinsDoNotMatch => 'The PINs do not match.';

  @override
  String get wrongPin => 'Wrong PIN. Try again.';

  @override
  String get enterYourPin => 'Enter your PIN';

  @override
  String get chooseNewPin => 'Choose a new PIN';

  @override
  String get confirmNewPin => 'Confirm your new PIN';

  @override
  String get pinMinimum => 'At least 6 digits.';

  @override
  String get errorGeneric => 'Something went wrong. Please try again.';

  @override
  String get errorDeviceSecretMissing =>
      'This device lost its key. Use your recovery phrase.';

  @override
  String get phraseWrongWordCount => 'The phrase must have 24 words.';

  @override
  String phraseUnknownWord(String word) {
    return '\'$word\' is not a recovery word.';
  }

  @override
  String get phraseBadChecksum => 'Some words are wrong or out of order.';

  @override
  String get phraseWrongDiary => 'This phrase does not match this diary.';

  @override
  String get phraseUnusable => 'This phrase cannot be used.';

  @override
  String get backupErrorAuth => 'Wrong username or password.';

  @override
  String get backupErrorNetwork => 'Cannot reach the server.';

  @override
  String get backupErrorHostKey => 'The server identity changed.';

  @override
  String get backupErrorNotFoundRestoring =>
      'No diary backup was found in this folder.';

  @override
  String get backupErrorNotFoundWriting =>
      'The backup folder could not be created or written.';

  @override
  String get backupErrorForeign =>
      'This folder already holds a different diary\'s backup.';

  @override
  String get welcomeTagline =>
      'A private diary. Everything you write is encrypted on this phone before it is saved or backed up.';

  @override
  String get createNewDiary => 'Create new diary';

  @override
  String get restoreFromBackup => 'Restore from backup';

  @override
  String get lockOpenFailed =>
      'The diary could not be opened. If this keeps happening, tap \"Forgot PIN?\".';

  @override
  String get useRecoveryPhrase => 'Use recovery phrase';

  @override
  String get forgotPinQuestion => 'Forgot PIN?';

  @override
  String get forgotPinTitle => 'Forgot PIN';

  @override
  String get recoverFailed => 'The diary could not be recovered. Try again.';

  @override
  String get openingDiary => 'Opening your diary...';

  @override
  String get newDiaryTitle => 'New diary';

  @override
  String get choosePin => 'Choose a PIN';

  @override
  String get confirmPin => 'Confirm your PIN';

  @override
  String get setupPinSubtitle =>
      'At least 6 digits. You will use it to open your diary.';

  @override
  String get creatingDiary => 'Creating your diary...';

  @override
  String get createFailed => 'The diary could not be created. Try again.';

  @override
  String get wordsDoNotMatch =>
      'These words do not match your recovery phrase. Check your list and try again.';

  @override
  String get writeDownPhraseFirst => 'Write down your recovery phrase first.';

  @override
  String get yourRecoveryPhrase => 'Your recovery phrase';

  @override
  String get recoveryPhraseWarning =>
      'Write these 24 words on paper and keep them somewhere safe. They are the only way to recover your diary if you forget your PIN or lose this phone. Never share them.';

  @override
  String get wroteThemDown => 'I wrote them down';

  @override
  String get checkYourPhrase => 'Check your phrase';

  @override
  String get typeTheseWords => 'Type these words from your list.';

  @override
  String wordNumber(int number) {
    return 'Word #$number';
  }

  @override
  String pinTryAgainIn(String time) {
    return 'Try again in $time';
  }

  @override
  String pinDigitsEntered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count digits entered',
      one: '1 digit entered',
    );
    return '$_temp0';
  }

  @override
  String get pinBackspace => 'Delete';

  @override
  String get pinSubmit => 'OK';

  @override
  String get enterRecoveryPhrase => 'Enter your recovery phrase';

  @override
  String get phraseEntryHelp =>
      'Type the 24 words in order, separated by spaces or new lines.';

  @override
  String get phraseEntryHint => 'word1 word2 word3 ...';

  @override
  String get timelineEmpty =>
      'Your diary is empty. Tap + to write your first note.';

  @override
  String get closeSearch => 'Close search';

  @override
  String get searchNotesHint => 'Search notes';

  @override
  String get clearSearch => 'Clear';

  @override
  String get search => 'Search';

  @override
  String get calendar => 'Calendar';

  @override
  String get readingView => 'Reading view';

  @override
  String get dayView => 'Day view';

  @override
  String get newestFirst => 'Newest first';

  @override
  String get oldestFirst => 'Oldest first';

  @override
  String get settings => 'Settings';

  @override
  String get noNotesMatch => 'No notes match.';

  @override
  String get newNote => 'New note';

  @override
  String get emptyNote => 'Empty note';

  @override
  String get previousMonth => 'Previous month';

  @override
  String get nextMonth => 'Next month';

  @override
  String get delete => 'Delete';

  @override
  String get saveFailed => 'Couldn\'t save. Your text is kept.';

  @override
  String get deleteNoteTitle => 'Delete this note?';

  @override
  String get deleteNoteBody => 'It will also be removed from the backup.';

  @override
  String get deleteFailed => 'Couldn\'t delete the note.';

  @override
  String get noteMissing => 'This note no longer exists.';

  @override
  String get moreOptions => 'More options';

  @override
  String get noteTitle => 'Title';

  @override
  String get changeDate => 'Change date';

  @override
  String get noteDate => 'Date';

  @override
  String dateHint(String format) {
    String _temp0 = intl.Intl.selectLogic(format, {
      'dmy': 'DD/MM/YYYY',
      'mdy': 'MM/DD/YYYY',
      'other': 'YYYY-MM-DD',
    });
    return '$_temp0';
  }

  @override
  String get invalidDate => 'Enter a valid date between 1900 and 2100';

  @override
  String noteCreatedEdited(String created, String edited) {
    return 'Created $created · Edited $edited';
  }

  @override
  String get noteBody => 'Note';

  @override
  String get noteBodyHint => 'Write something…';

  @override
  String get formatHeading1 => 'Heading 1';

  @override
  String get formatHeading2 => 'Heading 2';

  @override
  String get formatBold => 'Bold';

  @override
  String get formatItalic => 'Italic';

  @override
  String get formatStrikethrough => 'Strikethrough';

  @override
  String get formatBulletedList => 'Bulleted list';

  @override
  String get formatNumberedList => 'Numbered list';

  @override
  String get formatCheckbox => 'Checkbox';

  @override
  String get save => 'Save';

  @override
  String get done => 'Done';

  @override
  String get tryAgain => 'Try again';

  @override
  String get sftpRequired => 'Required';

  @override
  String get sftpInvalidPort => 'Enter a port number';

  @override
  String get sftpServer => 'Server';

  @override
  String get sftpPort => 'Port';

  @override
  String get sftpUsername => 'Username';

  @override
  String get sftpPassword => 'Password';

  @override
  String get sftpKeepPassword => 'Leave empty to keep the saved password';

  @override
  String get showPassword => 'Show password';

  @override
  String get hidePassword => 'Hide password';

  @override
  String get sftpFolder => 'Folder';

  @override
  String get testConnection => 'Test connection';

  @override
  String get changePin => 'Change PIN';

  @override
  String get enterCurrentPin => 'Enter your current PIN';

  @override
  String get changingPin => 'Changing your PIN...';

  @override
  String get pinChanged => 'PIN changed.';

  @override
  String get recoveryPhrase => 'Recovery phrase';

  @override
  String get revealPhraseSubtitle => 'Your recovery phrase will be shown.';

  @override
  String get phraseShownInfo =>
      'These 24 words can open your diary on any phone. Keep them private and somewhere safe.';

  @override
  String get connectionWorks => 'Connection works.';

  @override
  String get saved => 'Saved.';

  @override
  String savedButUnchecked(String problem) {
    return 'Saved, but the server could not be checked. $problem';
  }

  @override
  String get backupNotConfigured => 'Set up the backup server first.';

  @override
  String get backupAlreadyRunning =>
      'A backup is already running. Try again in a minute.';

  @override
  String get backupUpToDate => 'Everything is already backed up.';

  @override
  String get serverKeyMatches => 'The server key matches the saved one.';

  @override
  String get trustKeyTitle => 'Trust the new server key?';

  @override
  String get trustKeyWarning =>
      'Do this only if you know the server was changed or reinstalled. Otherwise someone may be intercepting the connection.';

  @override
  String savedKey(String fingerprint) {
    return 'Saved key:\n$fingerprint';
  }

  @override
  String presentedKey(String fingerprint) {
    return 'Key the server presents now:\n$fingerprint';
  }

  @override
  String get trust => 'Trust';

  @override
  String get newKeyTrusted => 'The new server key is trusted.';

  @override
  String get sectionBackup => 'Backup';

  @override
  String get backupExplanation =>
      'Notes are encrypted on this phone before upload. The server never sees your text.';

  @override
  String serverKey(String fingerprint) {
    return 'Server key: $fingerprint';
  }

  @override
  String get noBackupYet => 'No backup yet.';

  @override
  String lastBackup(String when) {
    return 'Last backup: $when';
  }

  @override
  String get lastAttemptFailed => 'Last attempt failed:';

  @override
  String get details => 'Details';

  @override
  String get backUpNow => 'Back up now';

  @override
  String get trustNewServerKey => 'Trust new server key';

  @override
  String get finishRestoring => 'Finish restoring';

  @override
  String get notesNotDownloadedYet => 'Some notes were not downloaded yet.';

  @override
  String get sectionAppearance => 'Appearance';

  @override
  String get language => 'Language';

  @override
  String get dateFormat => 'Date format';

  @override
  String get languageSystem => 'System';

  @override
  String get sectionSecurity => 'Security';

  @override
  String get showRecoveryPhrase => 'Show recovery phrase';

  @override
  String get autoLock => 'Auto-lock';

  @override
  String get autoLockExplanation =>
      'Lock the diary after the app has been in the background for:';

  @override
  String get autoLockImmediately => 'Immediately';

  @override
  String get sectionAbout => 'About';

  @override
  String get aboutText => 'Nikki, a private encrypted diary.';

  @override
  String aboutAuthor(String name) {
    return 'Made by $name';
  }

  @override
  String unreadableNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes could not be read.',
      one: '1 note could not be read.',
    );
    return '$_temp0';
  }

  @override
  String get backupUnreadable => 'The backup on this server cannot be read.';

  @override
  String get restoreSetupFailed =>
      'Your diary could not be set up on this phone.';

  @override
  String get notesDownloadFailed => 'Your notes could not be downloaded.';

  @override
  String get waitForDownload => 'Please wait until your notes are downloaded.';

  @override
  String get tapTryAgainToFinish => 'Tap \"Try again\" to finish restoring.';

  @override
  String get restorePinSubtitle =>
      'At least 6 digits. It is used only on this phone.';

  @override
  String get backupServer => 'Backup server';

  @override
  String get restoreServerHelp =>
      'Enter the SFTP account that holds your diary backup.';

  @override
  String get restoringDiary => 'Restoring your diary...';

  @override
  String downloadingNotes(int done, int total) {
    return 'Downloading notes: $done of $total';
  }

  @override
  String get restoreNotFinished => 'Restore not finished';

  @override
  String get connecting => 'Connecting...';

  @override
  String get finishRestoreHelp =>
      'Connect to your backup server to download the rest. Notes already on this phone are kept.';

  @override
  String get notNow => 'Not now';

  @override
  String get sectionData => 'Data';

  @override
  String get exportNotes => 'Export notes';

  @override
  String get exportNotesSubtitle => 'Save all notes as a JSON file';

  @override
  String get exportNote => 'Export note';

  @override
  String exportCountTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Export $count notes?',
      one: 'Export 1 note?',
    );
    return '$_temp0';
  }

  @override
  String countExported(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes exported',
      one: '1 note exported',
    );
    return '$_temp0';
  }

  @override
  String get exportWarningTitle => 'Export notes?';

  @override
  String get exportWarningBody =>
      'The exported file is not encrypted: anyone who opens it can read your notes.';

  @override
  String get exportPinSubtitle => 'Needed to export your notes.';

  @override
  String get notesExported => 'Notes exported';

  @override
  String get exportFailed => 'Export failed';

  @override
  String get navDiary => 'Diary';

  @override
  String get navAlbums => 'Albums';

  @override
  String get navStats => 'Statistics';

  @override
  String get favorites => 'Favorites';

  @override
  String selectedCount(int count) {
    return '$count selected';
  }

  @override
  String get addToFavorites => 'Add to favorites';

  @override
  String get removeFromFavorites => 'Remove from favorites';

  @override
  String get favoritesEmpty => 'Tap the heart on a note to find it here.';

  @override
  String get newAlbum => 'New album';

  @override
  String get editAlbum => 'Edit';

  @override
  String get deleteAlbum => 'Delete album';

  @override
  String get deleteAlbumBody => 'The notes will not be deleted.';

  @override
  String get albumName => 'Album name';

  @override
  String get addToAlbum => 'Add to album';

  @override
  String addCountTo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count notes to',
      one: 'Add 1 note to',
    );
    return '$_temp0';
  }

  @override
  String addedToAlbum(int count, String album) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes added to $album',
      one: '1 note added to $album',
    );
    return '$_temp0';
  }

  @override
  String removedFromAlbum(int count, String album) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes removed from $album',
      one: '1 note removed from $album',
    );
    return '$_temp0';
  }

  @override
  String get albumsUpdated => 'Albums updated';

  @override
  String get removeFromAlbum => 'Remove from album';

  @override
  String get addNotes => 'Add notes';

  @override
  String get allNotes => 'All notes';

  @override
  String get aPeriod => 'A period';

  @override
  String get chooseNotes => 'Choose notes';

  @override
  String get from => 'From';

  @override
  String get to => 'To';

  @override
  String get albumEmpty => 'No notes in this album yet.';

  @override
  String noteCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes',
      one: '1 note',
    );
    return '$_temp0';
  }

  @override
  String albumColor(int number) {
    return 'Color $number';
  }

  @override
  String get statsEmpty =>
      'No statistics yet. Write your first note and they will appear here.';

  @override
  String get statNotes => 'Notes';

  @override
  String get statWords => 'Words';

  @override
  String get statAverageWords => 'Words per note';

  @override
  String get statDaysWritten => 'Days written';

  @override
  String get statCurrentStreak => 'Current streak';

  @override
  String get statLongestStreak => 'Longest streak';

  @override
  String dayCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get heatmapTitle => 'Activity';

  @override
  String heatmapSummaryRecent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days written in the last 12 months',
      one: '1 day written in the last 12 months',
      zero: 'No days written in the last 12 months',
    );
    return '$_temp0';
  }

  @override
  String heatmapSummaryYear(int count, String year) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days written in $year',
      one: '1 day written in $year',
      zero: 'No days written in $year',
    );
    return '$_temp0';
  }

  @override
  String get previousYear => 'Previous year';

  @override
  String get nextYear => 'Next year';

  @override
  String get notesPerMonth => 'Notes per month';

  @override
  String get notesPerWeekday => 'By day of the week';

  @override
  String get notesPerTimeOfDay => 'By time of day';

  @override
  String get timeNight => 'Night';

  @override
  String get timeMorning => 'Morning';

  @override
  String get timeAfternoon => 'Afternoon';

  @override
  String get timeEvening => 'Evening';

  @override
  String get curiosities => 'Curiosities';

  @override
  String get longestNote => 'Longest note';

  @override
  String wordCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count words',
      one: '1 word',
    );
    return '$_temp0';
  }

  @override
  String get firstNote => 'First note';

  @override
  String get largestAlbum => 'Largest album';

  @override
  String get heatmapLess => 'Less';

  @override
  String get heatmapMore => 'More';

  @override
  String get sectionSmartSearch => 'Smart search and tags';

  @override
  String get smartSearch => 'Smart search';

  @override
  String get smartSearchSubtitle =>
      'Search by meaning and tag themes automatically.';

  @override
  String get smartSearchExplanation =>
      'Find notes by meaning, not just by words, and get themes added to them automatically.';

  @override
  String smartSearchDownloadSize(int size) {
    return 'It needs a one-time download of about $size MB.';
  }

  @override
  String get smartSearchPrivacy =>
      'Everything happens on your phone: your notes never leave it.';

  @override
  String get downloadWifiOnly => 'Download on Wi-Fi only';

  @override
  String get turnOn => 'Turn on';

  @override
  String get aiNeedsDownload => 'The model is not downloaded yet.';

  @override
  String get aiDownload => 'Download';

  @override
  String aiDownloading(int percent) {
    return 'Downloading $percent%';
  }

  @override
  String get aiVerifying => 'Checking the download…';

  @override
  String get aiStarting => 'Getting ready…';

  @override
  String aiIndexing(int indexed, int total) {
    return 'Indexing $indexed of $total';
  }

  @override
  String get aiPaused => 'Paused';

  @override
  String aiPausedAt(int indexed, int total) {
    return 'Paused at $indexed of $total';
  }

  @override
  String get aiReady => 'Ready';

  @override
  String get aiPause => 'Pause';

  @override
  String get aiResume => 'Resume';

  @override
  String get retry => 'Retry';

  @override
  String get aiErrorNoWifi =>
      'No Wi-Fi. Connect and try again, or turn smart search off and on to allow mobile data.';

  @override
  String get aiErrorNetwork =>
      'The download failed. Check your connection and try again.';

  @override
  String get aiErrorCorrupt => 'The downloaded file was damaged. Try again.';

  @override
  String get aiErrorStorage =>
      'Couldn\'t save the model. Check the free space on your phone.';

  @override
  String get aiErrorModel =>
      'Smart search couldn\'t run on this phone. Normal search still works.';

  @override
  String get deleteModel => 'Delete model and index';

  @override
  String get deleteModelTitle => 'Delete model and index?';

  @override
  String get deleteModelBody =>
      'Smart search will be turned off. Your notes and tags stay. To use it again you\'ll have to download the model again.';

  @override
  String get myTags => 'My tags';

  @override
  String get myTagsSubtitle => 'Your own tags, added by hand.';

  @override
  String get noTagsYet => 'No tags yet. Create one, then add it to your notes.';

  @override
  String get newTag => 'New tag';

  @override
  String get editTag => 'Rename tag';

  @override
  String get tagName => 'Name';

  @override
  String renameTagNamed(String name) {
    return 'Rename tag $name';
  }

  @override
  String deleteTagNamed(String name) {
    return 'Delete tag $name';
  }

  @override
  String deleteTagTitle(String name) {
    return 'Delete the tag \"$name\"?';
  }

  @override
  String get deleteTagBody =>
      'It will be removed from your notes. Notes are not deleted.';

  @override
  String get tagNameTaken => 'You already have a tag with this name.';

  @override
  String get tagNameIsTheme => 'This is already the name of a theme.';

  @override
  String get themeLavoro => 'Work';

  @override
  String get themeSalute => 'Health';

  @override
  String get themeFamiglia => 'Family';

  @override
  String get themeCrescitaPersonale => 'Personal growth';

  @override
  String get themeSonno => 'Sleep';

  @override
  String get themeAmicizia => 'Friendship';

  @override
  String get themeAmore => 'Love';

  @override
  String get themeStress => 'Stress';

  @override
  String get tags => 'Tags';

  @override
  String get addTag => 'Add tag';

  @override
  String get addTagAfterSave => 'Write something to add tags';

  @override
  String removeTagNamed(String name) {
    return 'Remove tag $name';
  }

  @override
  String noteTagsLabel(String names) {
    return 'Tags: $names';
  }

  @override
  String get searchByMeaning => 'By meaning';

  @override
  String get mostFrequentThemes => 'Most frequent themes';
}
