// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_it.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('it'),
  ];

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @continueButton.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueButton;

  /// No description provided for @pinsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'The PINs do not match.'**
  String get pinsDoNotMatch;

  /// No description provided for @wrongPin.
  ///
  /// In en, this message translates to:
  /// **'Wrong PIN. Try again.'**
  String get wrongPin;

  /// No description provided for @enterYourPin.
  ///
  /// In en, this message translates to:
  /// **'Enter your PIN'**
  String get enterYourPin;

  /// No description provided for @chooseNewPin.
  ///
  /// In en, this message translates to:
  /// **'Choose a new PIN'**
  String get chooseNewPin;

  /// No description provided for @confirmNewPin.
  ///
  /// In en, this message translates to:
  /// **'Confirm your new PIN'**
  String get confirmNewPin;

  /// Subtitle under "Choose a new PIN".
  ///
  /// In en, this message translates to:
  /// **'At least 6 digits.'**
  String get pinMinimum;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get errorGeneric;

  /// No description provided for @errorDeviceSecretMissing.
  ///
  /// In en, this message translates to:
  /// **'This device lost its key. Use your recovery phrase.'**
  String get errorDeviceSecretMissing;

  /// No description provided for @phraseWrongWordCount.
  ///
  /// In en, this message translates to:
  /// **'The phrase must have 24 words.'**
  String get phraseWrongWordCount;

  /// No description provided for @phraseUnknownWord.
  ///
  /// In en, this message translates to:
  /// **'\'{word}\' is not a recovery word.'**
  String phraseUnknownWord(String word);

  /// No description provided for @phraseBadChecksum.
  ///
  /// In en, this message translates to:
  /// **'Some words are wrong or out of order.'**
  String get phraseBadChecksum;

  /// No description provided for @phraseWrongDiary.
  ///
  /// In en, this message translates to:
  /// **'This phrase does not match this diary.'**
  String get phraseWrongDiary;

  /// No description provided for @phraseUnusable.
  ///
  /// In en, this message translates to:
  /// **'This phrase cannot be used.'**
  String get phraseUnusable;

  /// No description provided for @backupErrorAuth.
  ///
  /// In en, this message translates to:
  /// **'Wrong username or password.'**
  String get backupErrorAuth;

  /// No description provided for @backupErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Cannot reach the server.'**
  String get backupErrorNetwork;

  /// No description provided for @backupErrorHostKey.
  ///
  /// In en, this message translates to:
  /// **'The server identity changed.'**
  String get backupErrorHostKey;

  /// No description provided for @backupErrorNotFoundRestoring.
  ///
  /// In en, this message translates to:
  /// **'No diary backup was found in this folder.'**
  String get backupErrorNotFoundRestoring;

  /// No description provided for @backupErrorNotFoundWriting.
  ///
  /// In en, this message translates to:
  /// **'The backup folder could not be created or written.'**
  String get backupErrorNotFoundWriting;

  /// No description provided for @backupErrorForeign.
  ///
  /// In en, this message translates to:
  /// **'This folder already holds a different diary\'s backup.'**
  String get backupErrorForeign;

  /// No description provided for @welcomeTagline.
  ///
  /// In en, this message translates to:
  /// **'A private diary. Everything you write is encrypted on this phone before it is saved or backed up.'**
  String get welcomeTagline;

  /// No description provided for @createNewDiary.
  ///
  /// In en, this message translates to:
  /// **'Create new diary'**
  String get createNewDiary;

  /// No description provided for @restoreFromBackup.
  ///
  /// In en, this message translates to:
  /// **'Restore from backup'**
  String get restoreFromBackup;

  /// No description provided for @lockOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'The diary could not be opened. If this keeps happening, tap \"Forgot PIN?\".'**
  String get lockOpenFailed;

  /// No description provided for @useRecoveryPhrase.
  ///
  /// In en, this message translates to:
  /// **'Use recovery phrase'**
  String get useRecoveryPhrase;

  /// No description provided for @forgotPinQuestion.
  ///
  /// In en, this message translates to:
  /// **'Forgot PIN?'**
  String get forgotPinQuestion;

  /// No description provided for @forgotPinTitle.
  ///
  /// In en, this message translates to:
  /// **'Forgot PIN'**
  String get forgotPinTitle;

  /// No description provided for @recoverFailed.
  ///
  /// In en, this message translates to:
  /// **'The diary could not be recovered. Try again.'**
  String get recoverFailed;

  /// No description provided for @openingDiary.
  ///
  /// In en, this message translates to:
  /// **'Opening your diary...'**
  String get openingDiary;

  /// No description provided for @newDiaryTitle.
  ///
  /// In en, this message translates to:
  /// **'New diary'**
  String get newDiaryTitle;

  /// No description provided for @choosePin.
  ///
  /// In en, this message translates to:
  /// **'Choose a PIN'**
  String get choosePin;

  /// No description provided for @confirmPin.
  ///
  /// In en, this message translates to:
  /// **'Confirm your PIN'**
  String get confirmPin;

  /// No description provided for @setupPinSubtitle.
  ///
  /// In en, this message translates to:
  /// **'At least 6 digits. You will use it to open your diary.'**
  String get setupPinSubtitle;

  /// No description provided for @creatingDiary.
  ///
  /// In en, this message translates to:
  /// **'Creating your diary...'**
  String get creatingDiary;

  /// No description provided for @createFailed.
  ///
  /// In en, this message translates to:
  /// **'The diary could not be created. Try again.'**
  String get createFailed;

  /// No description provided for @wordsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'These words do not match your recovery phrase. Check your list and try again.'**
  String get wordsDoNotMatch;

  /// No description provided for @writeDownPhraseFirst.
  ///
  /// In en, this message translates to:
  /// **'Write down your recovery phrase first.'**
  String get writeDownPhraseFirst;

  /// No description provided for @yourRecoveryPhrase.
  ///
  /// In en, this message translates to:
  /// **'Your recovery phrase'**
  String get yourRecoveryPhrase;

  /// No description provided for @recoveryPhraseWarning.
  ///
  /// In en, this message translates to:
  /// **'Write these 24 words on paper and keep them somewhere safe. They are the only way to recover your diary if you forget your PIN or lose this phone. Never share them.'**
  String get recoveryPhraseWarning;

  /// No description provided for @wroteThemDown.
  ///
  /// In en, this message translates to:
  /// **'I wrote them down'**
  String get wroteThemDown;

  /// No description provided for @checkYourPhrase.
  ///
  /// In en, this message translates to:
  /// **'Check your phrase'**
  String get checkYourPhrase;

  /// No description provided for @typeTheseWords.
  ///
  /// In en, this message translates to:
  /// **'Type these words from your list.'**
  String get typeTheseWords;

  /// Label of a recovery-word field; number is its position (1-24).
  ///
  /// In en, this message translates to:
  /// **'Word #{number}'**
  String wordNumber(int number);

  /// Lockout countdown; time is mm:ss.
  ///
  /// In en, this message translates to:
  /// **'Try again in {time}'**
  String pinTryAgainIn(String time);

  /// Screen-reader label of the PIN dots.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 digit entered} other{{count} digits entered}}'**
  String pinDigitsEntered(int count);

  /// Tooltip of the PIN backspace key.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get pinBackspace;

  /// Tooltip of the PIN submit key.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get pinSubmit;

  /// No description provided for @enterRecoveryPhrase.
  ///
  /// In en, this message translates to:
  /// **'Enter your recovery phrase'**
  String get enterRecoveryPhrase;

  /// No description provided for @phraseEntryHelp.
  ///
  /// In en, this message translates to:
  /// **'Type the 24 words in order, separated by spaces or new lines.'**
  String get phraseEntryHelp;

  /// No description provided for @phraseEntryHint.
  ///
  /// In en, this message translates to:
  /// **'word1 word2 word3 ...'**
  String get phraseEntryHint;

  /// No description provided for @timelineEmpty.
  ///
  /// In en, this message translates to:
  /// **'Your diary is empty. Tap + to write your first note.'**
  String get timelineEmpty;

  /// No description provided for @closeSearch.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get closeSearch;

  /// No description provided for @searchNotesHint.
  ///
  /// In en, this message translates to:
  /// **'Search notes'**
  String get searchNotesHint;

  /// No description provided for @clearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearSearch;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @calendar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get calendar;

  /// No description provided for @readingView.
  ///
  /// In en, this message translates to:
  /// **'Reading view'**
  String get readingView;

  /// No description provided for @dayView.
  ///
  /// In en, this message translates to:
  /// **'Day view'**
  String get dayView;

  /// No description provided for @newestFirst.
  ///
  /// In en, this message translates to:
  /// **'Newest first'**
  String get newestFirst;

  /// No description provided for @oldestFirst.
  ///
  /// In en, this message translates to:
  /// **'Oldest first'**
  String get oldestFirst;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @noNotesMatch.
  ///
  /// In en, this message translates to:
  /// **'No notes match.'**
  String get noNotesMatch;

  /// No description provided for @newNote.
  ///
  /// In en, this message translates to:
  /// **'New note'**
  String get newNote;

  /// No description provided for @emptyNote.
  ///
  /// In en, this message translates to:
  /// **'Empty note'**
  String get emptyNote;

  /// No description provided for @previousMonth.
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get previousMonth;

  /// No description provided for @nextMonth.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get nextMonth;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @saveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save. Your text is kept.'**
  String get saveFailed;

  /// No description provided for @deleteNoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this note?'**
  String get deleteNoteTitle;

  /// No description provided for @deleteNoteBody.
  ///
  /// In en, this message translates to:
  /// **'It will also be removed from the backup.'**
  String get deleteNoteBody;

  /// No description provided for @deleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete the note.'**
  String get deleteFailed;

  /// No description provided for @noteMissing.
  ///
  /// In en, this message translates to:
  /// **'This note no longer exists.'**
  String get noteMissing;

  /// No description provided for @moreOptions.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get moreOptions;

  /// No description provided for @noteTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get noteTitle;

  /// No description provided for @changeDate.
  ///
  /// In en, this message translates to:
  /// **'Change date'**
  String get changeDate;

  /// No description provided for @noteDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get noteDate;

  /// Shown in the empty date field.
  ///
  /// In en, this message translates to:
  /// **'{format, select, dmy{DD/MM/YYYY} mdy{MM/DD/YYYY} other{YYYY-MM-DD}}'**
  String dateHint(String format);

  /// No description provided for @invalidDate.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid date between 1900 and 2100'**
  String get invalidDate;

  /// Both values are a formatted date and time.
  ///
  /// In en, this message translates to:
  /// **'Created {created} · Edited {edited}'**
  String noteCreatedEdited(String created, String edited);

  /// Screen-reader name of the note text field.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get noteBody;

  /// No description provided for @noteBodyHint.
  ///
  /// In en, this message translates to:
  /// **'Write something…'**
  String get noteBodyHint;

  /// No description provided for @formatHeading1.
  ///
  /// In en, this message translates to:
  /// **'Heading 1'**
  String get formatHeading1;

  /// No description provided for @formatHeading2.
  ///
  /// In en, this message translates to:
  /// **'Heading 2'**
  String get formatHeading2;

  /// No description provided for @formatBold.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get formatBold;

  /// No description provided for @formatItalic.
  ///
  /// In en, this message translates to:
  /// **'Italic'**
  String get formatItalic;

  /// No description provided for @formatStrikethrough.
  ///
  /// In en, this message translates to:
  /// **'Strikethrough'**
  String get formatStrikethrough;

  /// No description provided for @formatBulletedList.
  ///
  /// In en, this message translates to:
  /// **'Bulleted list'**
  String get formatBulletedList;

  /// No description provided for @formatNumberedList.
  ///
  /// In en, this message translates to:
  /// **'Numbered list'**
  String get formatNumberedList;

  /// No description provided for @formatCheckbox.
  ///
  /// In en, this message translates to:
  /// **'Checkbox'**
  String get formatCheckbox;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @sftpRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get sftpRequired;

  /// No description provided for @sftpInvalidPort.
  ///
  /// In en, this message translates to:
  /// **'Enter a port number'**
  String get sftpInvalidPort;

  /// No description provided for @sftpServer.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get sftpServer;

  /// No description provided for @sftpPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get sftpPort;

  /// No description provided for @sftpUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get sftpUsername;

  /// No description provided for @sftpPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get sftpPassword;

  /// No description provided for @sftpKeepPassword.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to keep the saved password'**
  String get sftpKeepPassword;

  /// No description provided for @showPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get showPassword;

  /// No description provided for @hidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hidePassword;

  /// No description provided for @sftpFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get sftpFolder;

  /// No description provided for @testConnection.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get testConnection;

  /// No description provided for @changePin.
  ///
  /// In en, this message translates to:
  /// **'Change PIN'**
  String get changePin;

  /// No description provided for @enterCurrentPin.
  ///
  /// In en, this message translates to:
  /// **'Enter your current PIN'**
  String get enterCurrentPin;

  /// No description provided for @changingPin.
  ///
  /// In en, this message translates to:
  /// **'Changing your PIN...'**
  String get changingPin;

  /// No description provided for @pinChanged.
  ///
  /// In en, this message translates to:
  /// **'PIN changed.'**
  String get pinChanged;

  /// No description provided for @recoveryPhrase.
  ///
  /// In en, this message translates to:
  /// **'Recovery phrase'**
  String get recoveryPhrase;

  /// No description provided for @revealPhraseSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your recovery phrase will be shown.'**
  String get revealPhraseSubtitle;

  /// No description provided for @phraseShownInfo.
  ///
  /// In en, this message translates to:
  /// **'These 24 words can open your diary on any phone. Keep them private and somewhere safe.'**
  String get phraseShownInfo;

  /// No description provided for @connectionWorks.
  ///
  /// In en, this message translates to:
  /// **'Connection works.'**
  String get connectionWorks;

  /// No description provided for @saved.
  ///
  /// In en, this message translates to:
  /// **'Saved.'**
  String get saved;

  /// problem is one of the backup error messages.
  ///
  /// In en, this message translates to:
  /// **'Saved, but the server could not be checked. {problem}'**
  String savedButUnchecked(String problem);

  /// No description provided for @backupNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Set up the backup server first.'**
  String get backupNotConfigured;

  /// No description provided for @backupAlreadyRunning.
  ///
  /// In en, this message translates to:
  /// **'A backup is already running. Try again in a minute.'**
  String get backupAlreadyRunning;

  /// No description provided for @backupUpToDate.
  ///
  /// In en, this message translates to:
  /// **'Everything is already backed up.'**
  String get backupUpToDate;

  /// No description provided for @serverKeyMatches.
  ///
  /// In en, this message translates to:
  /// **'The server key matches the saved one.'**
  String get serverKeyMatches;

  /// No description provided for @trustKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'Trust the new server key?'**
  String get trustKeyTitle;

  /// No description provided for @trustKeyWarning.
  ///
  /// In en, this message translates to:
  /// **'Do this only if you know the server was changed or reinstalled. Otherwise someone may be intercepting the connection.'**
  String get trustKeyWarning;

  /// No description provided for @savedKey.
  ///
  /// In en, this message translates to:
  /// **'Saved key:\n{fingerprint}'**
  String savedKey(String fingerprint);

  /// No description provided for @presentedKey.
  ///
  /// In en, this message translates to:
  /// **'Key the server presents now:\n{fingerprint}'**
  String presentedKey(String fingerprint);

  /// No description provided for @trust.
  ///
  /// In en, this message translates to:
  /// **'Trust'**
  String get trust;

  /// No description provided for @newKeyTrusted.
  ///
  /// In en, this message translates to:
  /// **'The new server key is trusted.'**
  String get newKeyTrusted;

  /// No description provided for @sectionBackup.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get sectionBackup;

  /// No description provided for @backupExplanation.
  ///
  /// In en, this message translates to:
  /// **'Notes are encrypted on this phone before upload. The server never sees your text.'**
  String get backupExplanation;

  /// No description provided for @serverKey.
  ///
  /// In en, this message translates to:
  /// **'Server key: {fingerprint}'**
  String serverKey(String fingerprint);

  /// No description provided for @noBackupYet.
  ///
  /// In en, this message translates to:
  /// **'No backup yet.'**
  String get noBackupYet;

  /// when is a formatted date and time.
  ///
  /// In en, this message translates to:
  /// **'Last backup: {when}'**
  String lastBackup(String when);

  /// No description provided for @lastAttemptFailed.
  ///
  /// In en, this message translates to:
  /// **'Last attempt failed:'**
  String get lastAttemptFailed;

  /// No description provided for @details.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get details;

  /// No description provided for @backUpNow.
  ///
  /// In en, this message translates to:
  /// **'Back up now'**
  String get backUpNow;

  /// No description provided for @trustNewServerKey.
  ///
  /// In en, this message translates to:
  /// **'Trust new server key'**
  String get trustNewServerKey;

  /// No description provided for @finishRestoring.
  ///
  /// In en, this message translates to:
  /// **'Finish restoring'**
  String get finishRestoring;

  /// No description provided for @notesNotDownloadedYet.
  ///
  /// In en, this message translates to:
  /// **'Some notes were not downloaded yet.'**
  String get notesNotDownloadedYet;

  /// No description provided for @sectionAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get sectionAppearance;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @dateFormat.
  ///
  /// In en, this message translates to:
  /// **'Date format'**
  String get dateFormat;

  /// Language option: follow the phone language.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// No description provided for @sectionSecurity.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get sectionSecurity;

  /// No description provided for @showRecoveryPhrase.
  ///
  /// In en, this message translates to:
  /// **'Show recovery phrase'**
  String get showRecoveryPhrase;

  /// No description provided for @autoLock.
  ///
  /// In en, this message translates to:
  /// **'Auto-lock'**
  String get autoLock;

  /// No description provided for @autoLockExplanation.
  ///
  /// In en, this message translates to:
  /// **'Lock the diary after the app has been in the background for:'**
  String get autoLockExplanation;

  /// No description provided for @autoLockImmediately.
  ///
  /// In en, this message translates to:
  /// **'Immediately'**
  String get autoLockImmediately;

  /// No description provided for @sectionAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get sectionAbout;

  /// No description provided for @aboutText.
  ///
  /// In en, this message translates to:
  /// **'Nikki, a private encrypted diary.'**
  String get aboutText;

  /// No description provided for @aboutAuthor.
  ///
  /// In en, this message translates to:
  /// **'Made by {name}'**
  String aboutAuthor(String name);

  /// No description provided for @unreadableNotes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note could not be read.} other{{count} notes could not be read.}}'**
  String unreadableNotes(int count);

  /// No description provided for @backupUnreadable.
  ///
  /// In en, this message translates to:
  /// **'The backup on this server cannot be read.'**
  String get backupUnreadable;

  /// No description provided for @restoreSetupFailed.
  ///
  /// In en, this message translates to:
  /// **'Your diary could not be set up on this phone.'**
  String get restoreSetupFailed;

  /// No description provided for @notesDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Your notes could not be downloaded.'**
  String get notesDownloadFailed;

  /// No description provided for @waitForDownload.
  ///
  /// In en, this message translates to:
  /// **'Please wait until your notes are downloaded.'**
  String get waitForDownload;

  /// No description provided for @tapTryAgainToFinish.
  ///
  /// In en, this message translates to:
  /// **'Tap \"Try again\" to finish restoring.'**
  String get tapTryAgainToFinish;

  /// No description provided for @restorePinSubtitle.
  ///
  /// In en, this message translates to:
  /// **'At least 6 digits. It is used only on this phone.'**
  String get restorePinSubtitle;

  /// No description provided for @backupServer.
  ///
  /// In en, this message translates to:
  /// **'Backup server'**
  String get backupServer;

  /// No description provided for @restoreServerHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter the SFTP account that holds your diary backup.'**
  String get restoreServerHelp;

  /// No description provided for @restoringDiary.
  ///
  /// In en, this message translates to:
  /// **'Restoring your diary...'**
  String get restoringDiary;

  /// No description provided for @downloadingNotes.
  ///
  /// In en, this message translates to:
  /// **'Downloading notes: {done} of {total}'**
  String downloadingNotes(int done, int total);

  /// No description provided for @restoreNotFinished.
  ///
  /// In en, this message translates to:
  /// **'Restore not finished'**
  String get restoreNotFinished;

  /// No description provided for @connecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get connecting;

  /// No description provided for @finishRestoreHelp.
  ///
  /// In en, this message translates to:
  /// **'Connect to your backup server to download the rest. Notes already on this phone are kept.'**
  String get finishRestoreHelp;

  /// No description provided for @notNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// No description provided for @sectionData.
  ///
  /// In en, this message translates to:
  /// **'Data'**
  String get sectionData;

  /// No description provided for @exportNotes.
  ///
  /// In en, this message translates to:
  /// **'Export notes'**
  String get exportNotes;

  /// No description provided for @exportNotesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Save all notes as a JSON file'**
  String get exportNotesSubtitle;

  /// No description provided for @exportNote.
  ///
  /// In en, this message translates to:
  /// **'Export note'**
  String get exportNote;

  /// No description provided for @exportCountTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Export 1 note?} other{Export {count} notes?}}'**
  String exportCountTitle(int count);

  /// No description provided for @countExported.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note exported} other{{count} notes exported}}'**
  String countExported(int count);

  /// No description provided for @exportWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Export notes?'**
  String get exportWarningTitle;

  /// No description provided for @exportWarningBody.
  ///
  /// In en, this message translates to:
  /// **'The exported file is not encrypted: anyone who opens it can read your notes.'**
  String get exportWarningBody;

  /// No description provided for @exportPinSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Needed to export your notes.'**
  String get exportPinSubtitle;

  /// No description provided for @notesExported.
  ///
  /// In en, this message translates to:
  /// **'Notes exported'**
  String get notesExported;

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'Export failed'**
  String get exportFailed;

  /// No description provided for @navDiary.
  ///
  /// In en, this message translates to:
  /// **'Diary'**
  String get navDiary;

  /// No description provided for @navAlbums.
  ///
  /// In en, this message translates to:
  /// **'Albums'**
  String get navAlbums;

  /// No description provided for @navStats.
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get navStats;

  /// No description provided for @favorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get favorites;

  /// No description provided for @selectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectedCount(int count);

  /// No description provided for @addToFavorites.
  ///
  /// In en, this message translates to:
  /// **'Add to favorites'**
  String get addToFavorites;

  /// No description provided for @removeFromFavorites.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get removeFromFavorites;

  /// No description provided for @favoritesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Tap the heart on a note to find it here.'**
  String get favoritesEmpty;

  /// No description provided for @newAlbum.
  ///
  /// In en, this message translates to:
  /// **'New album'**
  String get newAlbum;

  /// No description provided for @editAlbum.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editAlbum;

  /// No description provided for @deleteAlbum.
  ///
  /// In en, this message translates to:
  /// **'Delete album'**
  String get deleteAlbum;

  /// No description provided for @deleteAlbumBody.
  ///
  /// In en, this message translates to:
  /// **'The notes will not be deleted.'**
  String get deleteAlbumBody;

  /// No description provided for @albumName.
  ///
  /// In en, this message translates to:
  /// **'Album name'**
  String get albumName;

  /// No description provided for @addToAlbum.
  ///
  /// In en, this message translates to:
  /// **'Add to album'**
  String get addToAlbum;

  /// Heading above the list of albums.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Add 1 note to} other{Add {count} notes to}}'**
  String addCountTo(int count);

  /// No description provided for @addedToAlbum.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note added to {album}} other{{count} notes added to {album}}}'**
  String addedToAlbum(int count, String album);

  /// No description provided for @removedFromAlbum.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note removed from {album}} other{{count} notes removed from {album}}}'**
  String removedFromAlbum(int count, String album);

  /// No description provided for @albumsUpdated.
  ///
  /// In en, this message translates to:
  /// **'Albums updated'**
  String get albumsUpdated;

  /// No description provided for @removeFromAlbum.
  ///
  /// In en, this message translates to:
  /// **'Remove from album'**
  String get removeFromAlbum;

  /// No description provided for @addNotes.
  ///
  /// In en, this message translates to:
  /// **'Add notes'**
  String get addNotes;

  /// No description provided for @allNotes.
  ///
  /// In en, this message translates to:
  /// **'All notes'**
  String get allNotes;

  /// No description provided for @aPeriod.
  ///
  /// In en, this message translates to:
  /// **'A period'**
  String get aPeriod;

  /// No description provided for @chooseNotes.
  ///
  /// In en, this message translates to:
  /// **'Choose notes'**
  String get chooseNotes;

  /// No description provided for @from.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get from;

  /// No description provided for @to.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get to;

  /// No description provided for @albumEmpty.
  ///
  /// In en, this message translates to:
  /// **'No notes in this album yet.'**
  String get albumEmpty;

  /// No description provided for @noteCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note} other{{count} notes}}'**
  String noteCount(int count);

  /// No description provided for @albumColor.
  ///
  /// In en, this message translates to:
  /// **'Color {number}'**
  String albumColor(int number);

  /// No description provided for @statsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No statistics yet. Write your first note and they will appear here.'**
  String get statsEmpty;

  /// No description provided for @statNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get statNotes;

  /// No description provided for @statWords.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get statWords;

  /// No description provided for @statAverageWords.
  ///
  /// In en, this message translates to:
  /// **'Words per note'**
  String get statAverageWords;

  /// No description provided for @statDaysWritten.
  ///
  /// In en, this message translates to:
  /// **'Days written'**
  String get statDaysWritten;

  /// No description provided for @statCurrentStreak.
  ///
  /// In en, this message translates to:
  /// **'Current streak'**
  String get statCurrentStreak;

  /// No description provided for @statLongestStreak.
  ///
  /// In en, this message translates to:
  /// **'Longest streak'**
  String get statLongestStreak;

  /// No description provided for @dayCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String dayCount(int count);

  /// No description provided for @heatmapTitle.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get heatmapTitle;

  /// No description provided for @heatmapSummaryRecent.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No days written in the last 12 months} =1{1 day written in the last 12 months} other{{count} days written in the last 12 months}}'**
  String heatmapSummaryRecent(int count);

  /// No description provided for @heatmapSummaryYear.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No days written in {year}} =1{1 day written in {year}} other{{count} days written in {year}}}'**
  String heatmapSummaryYear(int count, String year);

  /// No description provided for @previousYear.
  ///
  /// In en, this message translates to:
  /// **'Previous year'**
  String get previousYear;

  /// No description provided for @nextYear.
  ///
  /// In en, this message translates to:
  /// **'Next year'**
  String get nextYear;

  /// No description provided for @notesPerMonth.
  ///
  /// In en, this message translates to:
  /// **'Notes per month'**
  String get notesPerMonth;

  /// No description provided for @notesPerWeekday.
  ///
  /// In en, this message translates to:
  /// **'By day of the week'**
  String get notesPerWeekday;

  /// No description provided for @notesPerTimeOfDay.
  ///
  /// In en, this message translates to:
  /// **'By time of day'**
  String get notesPerTimeOfDay;

  /// No description provided for @timeNight.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get timeNight;

  /// No description provided for @timeMorning.
  ///
  /// In en, this message translates to:
  /// **'Morning'**
  String get timeMorning;

  /// No description provided for @timeAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Afternoon'**
  String get timeAfternoon;

  /// No description provided for @timeEvening.
  ///
  /// In en, this message translates to:
  /// **'Evening'**
  String get timeEvening;

  /// No description provided for @curiosities.
  ///
  /// In en, this message translates to:
  /// **'Curiosities'**
  String get curiosities;

  /// No description provided for @longestNote.
  ///
  /// In en, this message translates to:
  /// **'Longest note'**
  String get longestNote;

  /// No description provided for @wordCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 word} other{{count} words}}'**
  String wordCount(int count);

  /// No description provided for @firstNote.
  ///
  /// In en, this message translates to:
  /// **'First note'**
  String get firstNote;

  /// No description provided for @largestAlbum.
  ///
  /// In en, this message translates to:
  /// **'Largest album'**
  String get largestAlbum;

  /// No description provided for @heatmapLess.
  ///
  /// In en, this message translates to:
  /// **'Less'**
  String get heatmapLess;

  /// No description provided for @heatmapMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get heatmapMore;

  /// No description provided for @sectionSmartSearch.
  ///
  /// In en, this message translates to:
  /// **'Smart search and tags'**
  String get sectionSmartSearch;

  /// No description provided for @smartSearch.
  ///
  /// In en, this message translates to:
  /// **'Smart search'**
  String get smartSearch;

  /// No description provided for @smartSearchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Search by meaning and tag themes automatically.'**
  String get smartSearchSubtitle;

  /// No description provided for @smartSearchExplanation.
  ///
  /// In en, this message translates to:
  /// **'Find notes by meaning, not just by words, and get themes added to them automatically.'**
  String get smartSearchExplanation;

  /// No description provided for @smartSearchDownloadSize.
  ///
  /// In en, this message translates to:
  /// **'It needs a one-time download of about {size} MB.'**
  String smartSearchDownloadSize(int size);

  /// No description provided for @smartSearchPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Everything happens on your phone: your notes never leave it.'**
  String get smartSearchPrivacy;

  /// No description provided for @downloadWifiOnly.
  ///
  /// In en, this message translates to:
  /// **'Download on Wi-Fi only'**
  String get downloadWifiOnly;

  /// No description provided for @turnOn.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get turnOn;

  /// No description provided for @aiNeedsDownload.
  ///
  /// In en, this message translates to:
  /// **'The model is not downloaded yet.'**
  String get aiNeedsDownload;

  /// No description provided for @aiDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get aiDownload;

  /// No description provided for @aiDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading {percent}%'**
  String aiDownloading(int percent);

  /// No description provided for @aiVerifying.
  ///
  /// In en, this message translates to:
  /// **'Checking the download…'**
  String get aiVerifying;

  /// No description provided for @aiStarting.
  ///
  /// In en, this message translates to:
  /// **'Getting ready…'**
  String get aiStarting;

  /// No description provided for @aiIndexing.
  ///
  /// In en, this message translates to:
  /// **'Indexing {indexed} of {total}'**
  String aiIndexing(int indexed, int total);

  /// No description provided for @aiPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get aiPaused;

  /// No description provided for @aiPausedAt.
  ///
  /// In en, this message translates to:
  /// **'Paused at {indexed} of {total}'**
  String aiPausedAt(int indexed, int total);

  /// No description provided for @aiReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get aiReady;

  /// No description provided for @aiPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get aiPause;

  /// No description provided for @aiResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get aiResume;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @aiErrorNoWifi.
  ///
  /// In en, this message translates to:
  /// **'No Wi-Fi. Connect and try again, or turn smart search off and on to allow mobile data.'**
  String get aiErrorNoWifi;

  /// No description provided for @aiErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'The download failed. Check your connection and try again.'**
  String get aiErrorNetwork;

  /// No description provided for @aiErrorCorrupt.
  ///
  /// In en, this message translates to:
  /// **'The downloaded file was damaged. Try again.'**
  String get aiErrorCorrupt;

  /// No description provided for @aiErrorStorage.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the model. Check the free space on your phone.'**
  String get aiErrorStorage;

  /// No description provided for @aiErrorModel.
  ///
  /// In en, this message translates to:
  /// **'Smart search couldn\'t run on this phone. Normal search still works.'**
  String get aiErrorModel;

  /// No description provided for @deleteModel.
  ///
  /// In en, this message translates to:
  /// **'Delete model and index'**
  String get deleteModel;

  /// No description provided for @deleteModelTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete model and index?'**
  String get deleteModelTitle;

  /// No description provided for @deleteModelBody.
  ///
  /// In en, this message translates to:
  /// **'Smart search will be turned off. Your notes and tags stay. To use it again you\'ll have to download the model again.'**
  String get deleteModelBody;

  /// No description provided for @myTags.
  ///
  /// In en, this message translates to:
  /// **'My tags'**
  String get myTags;

  /// No description provided for @myTagsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your own tags, added by hand.'**
  String get myTagsSubtitle;

  /// No description provided for @noTagsYet.
  ///
  /// In en, this message translates to:
  /// **'No tags yet. Create one, then add it to your notes.'**
  String get noTagsYet;

  /// No description provided for @newTag.
  ///
  /// In en, this message translates to:
  /// **'New tag'**
  String get newTag;

  /// No description provided for @editTag.
  ///
  /// In en, this message translates to:
  /// **'Rename tag'**
  String get editTag;

  /// No description provided for @tagName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get tagName;

  /// No description provided for @renameTagNamed.
  ///
  /// In en, this message translates to:
  /// **'Rename tag {name}'**
  String renameTagNamed(String name);

  /// No description provided for @deleteTagNamed.
  ///
  /// In en, this message translates to:
  /// **'Delete tag {name}'**
  String deleteTagNamed(String name);

  /// No description provided for @deleteTagTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete the tag \"{name}\"?'**
  String deleteTagTitle(String name);

  /// No description provided for @deleteTagBody.
  ///
  /// In en, this message translates to:
  /// **'It will be removed from your notes. Notes are not deleted.'**
  String get deleteTagBody;

  /// No description provided for @tagNameTaken.
  ///
  /// In en, this message translates to:
  /// **'You already have a tag with this name.'**
  String get tagNameTaken;

  /// No description provided for @tagNameIsTheme.
  ///
  /// In en, this message translates to:
  /// **'This is already the name of a theme.'**
  String get tagNameIsTheme;

  /// No description provided for @themeLavoro.
  ///
  /// In en, this message translates to:
  /// **'Work'**
  String get themeLavoro;

  /// No description provided for @themeSalute.
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get themeSalute;

  /// No description provided for @themeFamiglia.
  ///
  /// In en, this message translates to:
  /// **'Family'**
  String get themeFamiglia;

  /// No description provided for @themeCrescitaPersonale.
  ///
  /// In en, this message translates to:
  /// **'Personal growth'**
  String get themeCrescitaPersonale;

  /// No description provided for @themeSonno.
  ///
  /// In en, this message translates to:
  /// **'Sleep'**
  String get themeSonno;

  /// No description provided for @themeAmicizia.
  ///
  /// In en, this message translates to:
  /// **'Friendship'**
  String get themeAmicizia;

  /// No description provided for @themeAmore.
  ///
  /// In en, this message translates to:
  /// **'Love'**
  String get themeAmore;

  /// No description provided for @themeStress.
  ///
  /// In en, this message translates to:
  /// **'Stress'**
  String get themeStress;

  /// No description provided for @tags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tags;

  /// No description provided for @addTag.
  ///
  /// In en, this message translates to:
  /// **'Add tag'**
  String get addTag;

  /// No description provided for @addTagAfterSave.
  ///
  /// In en, this message translates to:
  /// **'Write something to add tags'**
  String get addTagAfterSave;

  /// No description provided for @removeTagNamed.
  ///
  /// In en, this message translates to:
  /// **'Remove tag {name}'**
  String removeTagNamed(String name);

  /// No description provided for @noteTagsLabel.
  ///
  /// In en, this message translates to:
  /// **'Tags: {names}'**
  String noteTagsLabel(String names);

  /// No description provided for @searchByMeaning.
  ///
  /// In en, this message translates to:
  /// **'By meaning'**
  String get searchByMeaning;

  /// No description provided for @mostFrequentThemes.
  ///
  /// In en, this message translates to:
  /// **'Most frequent themes'**
  String get mostFrequentThemes;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'it'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'it':
      return AppLocalizationsIt();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
