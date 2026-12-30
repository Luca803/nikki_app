// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String get back => 'Indietro';

  @override
  String get cancel => 'Annulla';

  @override
  String get confirm => 'Conferma';

  @override
  String get continueButton => 'Continua';

  @override
  String get pinsDoNotMatch => 'I PIN non coincidono.';

  @override
  String get wrongPin => 'PIN errato. Riprova.';

  @override
  String get enterYourPin => 'Inserisci il PIN';

  @override
  String get chooseNewPin => 'Scegli un nuovo PIN';

  @override
  String get confirmNewPin => 'Conferma il nuovo PIN';

  @override
  String get pinMinimum => 'Almeno 6 cifre.';

  @override
  String get errorGeneric => 'Qualcosa è andato storto. Riprova.';

  @override
  String get errorDeviceSecretMissing =>
      'Questo telefono ha perso la sua chiave. Usa la frase di recupero.';

  @override
  String get phraseWrongWordCount => 'La frase deve avere 24 parole.';

  @override
  String phraseUnknownWord(String word) {
    return '\'$word\' non è una parola valida per la frase di recupero.';
  }

  @override
  String get phraseBadChecksum =>
      'Alcune parole sono sbagliate o nell\'ordine sbagliato.';

  @override
  String get phraseWrongDiary =>
      'Questa frase non corrisponde a questo diario.';

  @override
  String get phraseUnusable => 'Questa frase non si può usare.';

  @override
  String get backupErrorAuth => 'Nome utente o password errati.';

  @override
  String get backupErrorNetwork => 'Impossibile raggiungere il server.';

  @override
  String get backupErrorHostKey => 'L\'identità del server è cambiata.';

  @override
  String get backupErrorNotFoundRestoring =>
      'In questa cartella non ci sono backup del diario.';

  @override
  String get backupErrorNotFoundWriting =>
      'Impossibile creare o scrivere la cartella di backup.';

  @override
  String get backupErrorForeign =>
      'Questa cartella contiene già il backup di un altro diario.';

  @override
  String get welcomeTagline =>
      'Un diario privato. Tutto ciò che scrivi viene cifrato su questo telefono prima di essere salvato o incluso nel backup.';

  @override
  String get createNewDiary => 'Crea un nuovo diario';

  @override
  String get restoreFromBackup => 'Ripristina da backup';

  @override
  String get lockOpenFailed =>
      'Impossibile aprire il diario. Se continua a succedere, tocca \"PIN dimenticato?\".';

  @override
  String get useRecoveryPhrase => 'Usa la frase di recupero';

  @override
  String get forgotPinQuestion => 'PIN dimenticato?';

  @override
  String get forgotPinTitle => 'PIN dimenticato';

  @override
  String get recoverFailed => 'Impossibile recuperare il diario. Riprova.';

  @override
  String get openingDiary => 'Apertura del diario...';

  @override
  String get newDiaryTitle => 'Nuovo diario';

  @override
  String get choosePin => 'Scegli un PIN';

  @override
  String get confirmPin => 'Conferma il PIN';

  @override
  String get setupPinSubtitle =>
      'Almeno 6 cifre. Ti servirà per aprire il diario.';

  @override
  String get creatingDiary => 'Creazione del diario...';

  @override
  String get createFailed => 'Impossibile creare il diario. Riprova.';

  @override
  String get wordsDoNotMatch =>
      'Queste parole non corrispondono alla frase di recupero. Controlla la lista e riprova.';

  @override
  String get writeDownPhraseFirst => 'Prima scrivi la frase di recupero.';

  @override
  String get yourRecoveryPhrase => 'La tua frase di recupero';

  @override
  String get recoveryPhraseWarning =>
      'Scrivi queste 24 parole su carta e conservale in un posto sicuro. Sono l\'unico modo per recuperare il diario se dimentichi il PIN o perdi questo telefono. Non condividerle mai.';

  @override
  String get wroteThemDown => 'Le ho scritte';

  @override
  String get checkYourPhrase => 'Controlla la frase';

  @override
  String get typeTheseWords =>
      'Scrivi queste parole prendendole dalla tua lista.';

  @override
  String wordNumber(int number) {
    return 'Parola n. $number';
  }

  @override
  String pinTryAgainIn(String time) {
    return 'Riprova tra $time';
  }

  @override
  String pinDigitsEntered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cifre inserite',
      one: '1 cifra inserita',
    );
    return '$_temp0';
  }

  @override
  String get pinBackspace => 'Cancella';

  @override
  String get pinSubmit => 'OK';

  @override
  String get enterRecoveryPhrase => 'Inserisci la frase di recupero';

  @override
  String get phraseEntryHelp =>
      'Scrivi le 24 parole in ordine, separate da spazi o a capo.';

  @override
  String get phraseEntryHint => 'parola1 parola2 parola3 ...';

  @override
  String get timelineEmpty =>
      'Il diario è vuoto. Tocca + per scrivere la tua prima nota.';

  @override
  String get closeSearch => 'Chiudi ricerca';

  @override
  String get searchNotesHint => 'Cerca nelle note';

  @override
  String get clearSearch => 'Cancella';

  @override
  String get search => 'Cerca';

  @override
  String get calendar => 'Calendario';

  @override
  String get readingView => 'Modalità lettura';

  @override
  String get dayView => 'Vista per giorni';

  @override
  String get newestFirst => 'Prima le più recenti';

  @override
  String get oldestFirst => 'Prima le più vecchie';

  @override
  String get settings => 'Impostazioni';

  @override
  String get noNotesMatch => 'Nessuna nota trovata.';

  @override
  String get newNote => 'Nuova nota';

  @override
  String get emptyNote => 'Nota vuota';

  @override
  String get previousMonth => 'Mese precedente';

  @override
  String get nextMonth => 'Mese successivo';

  @override
  String get delete => 'Elimina';

  @override
  String get saveFailed =>
      'Salvataggio non riuscito. Il testo non è andato perso.';

  @override
  String get deleteNoteTitle => 'Eliminare questa nota?';

  @override
  String get deleteNoteBody => 'Verrà eliminata anche dal backup.';

  @override
  String get deleteFailed => 'Impossibile eliminare la nota.';

  @override
  String get noteMissing => 'Questa nota non esiste più.';

  @override
  String get moreOptions => 'Altre opzioni';

  @override
  String get noteTitle => 'Titolo';

  @override
  String get changeDate => 'Cambia data';

  @override
  String get noteDate => 'Data';

  @override
  String dateHint(String format) {
    String _temp0 = intl.Intl.selectLogic(format, {
      'dmy': 'GG/MM/AAAA',
      'mdy': 'MM/GG/AAAA',
      'other': 'AAAA-MM-GG',
    });
    return '$_temp0';
  }

  @override
  String get invalidDate => 'Inserisci una data valida tra il 1900 e il 2100';

  @override
  String noteCreatedEdited(String created, String edited) {
    return 'Creata il $created · Modificata il $edited';
  }

  @override
  String get noteBody => 'Nota';

  @override
  String get noteBodyHint => 'Scrivi qualcosa…';

  @override
  String get formatHeading1 => 'Titolo 1';

  @override
  String get formatHeading2 => 'Titolo 2';

  @override
  String get formatBold => 'Grassetto';

  @override
  String get formatItalic => 'Corsivo';

  @override
  String get formatStrikethrough => 'Barrato';

  @override
  String get formatBulletedList => 'Elenco puntato';

  @override
  String get formatNumberedList => 'Elenco numerato';

  @override
  String get formatCheckbox => 'Casella di spunta';

  @override
  String get save => 'Salva';

  @override
  String get done => 'Fatto';

  @override
  String get tryAgain => 'Riprova';

  @override
  String get sftpRequired => 'Obbligatorio';

  @override
  String get sftpInvalidPort => 'Inserisci un numero di porta';

  @override
  String get sftpServer => 'Server';

  @override
  String get sftpPort => 'Porta';

  @override
  String get sftpUsername => 'Nome utente';

  @override
  String get sftpPassword => 'Password';

  @override
  String get sftpKeepPassword =>
      'Lascia vuoto per mantenere la password salvata';

  @override
  String get showPassword => 'Mostra password';

  @override
  String get hidePassword => 'Nascondi password';

  @override
  String get sftpFolder => 'Cartella';

  @override
  String get testConnection => 'Prova connessione';

  @override
  String get changePin => 'Cambia PIN';

  @override
  String get enterCurrentPin => 'Inserisci il PIN attuale';

  @override
  String get changingPin => 'Cambio del PIN...';

  @override
  String get pinChanged => 'PIN cambiato.';

  @override
  String get recoveryPhrase => 'Frase di recupero';

  @override
  String get revealPhraseSubtitle => 'Verrà mostrata la frase di recupero.';

  @override
  String get phraseShownInfo =>
      'Queste 24 parole aprono il diario su qualsiasi telefono. Tienile per te, in un posto sicuro.';

  @override
  String get connectionWorks => 'La connessione funziona.';

  @override
  String get saved => 'Salvato.';

  @override
  String savedButUnchecked(String problem) {
    return 'Salvato, ma non è stato possibile verificare il server. $problem';
  }

  @override
  String get backupNotConfigured => 'Prima configura il server di backup.';

  @override
  String get backupAlreadyRunning =>
      'C\'è già un backup in corso. Riprova tra un minuto.';

  @override
  String get backupUpToDate => 'È già tutto nel backup.';

  @override
  String get serverKeyMatches =>
      'La chiave del server corrisponde a quella salvata.';

  @override
  String get trustKeyTitle => 'Fidarsi della nuova chiave del server?';

  @override
  String get trustKeyWarning =>
      'Fallo solo se sai che il server è stato cambiato o reinstallato. Altrimenti qualcuno potrebbe intercettare la connessione.';

  @override
  String savedKey(String fingerprint) {
    return 'Chiave salvata:\n$fingerprint';
  }

  @override
  String presentedKey(String fingerprint) {
    return 'Chiave presentata ora dal server:\n$fingerprint';
  }

  @override
  String get trust => 'Fidati';

  @override
  String get newKeyTrusted => 'La nuova chiave del server è ora attendibile.';

  @override
  String get sectionBackup => 'Backup';

  @override
  String get backupExplanation =>
      'Le note vengono cifrate su questo telefono prima dell\'invio. Il server non vede mai il tuo testo.';

  @override
  String serverKey(String fingerprint) {
    return 'Chiave del server: $fingerprint';
  }

  @override
  String get noBackupYet => 'Ancora nessun backup.';

  @override
  String lastBackup(String when) {
    return 'Ultimo backup: $when';
  }

  @override
  String get lastAttemptFailed => 'L\'ultimo tentativo non è riuscito:';

  @override
  String get details => 'Dettagli';

  @override
  String get backUpNow => 'Esegui backup ora';

  @override
  String get trustNewServerKey => 'Fidati della nuova chiave del server';

  @override
  String get finishRestoring => 'Completa il ripristino';

  @override
  String get notesNotDownloadedYet =>
      'Alcune note non sono ancora state scaricate.';

  @override
  String get sectionAppearance => 'Aspetto';

  @override
  String get language => 'Lingua';

  @override
  String get dateFormat => 'Formato data';

  @override
  String get languageSystem => 'Sistema';

  @override
  String get sectionSecurity => 'Sicurezza';

  @override
  String get showRecoveryPhrase => 'Mostra frase di recupero';

  @override
  String get autoLock => 'Blocco automatico';

  @override
  String get autoLockExplanation =>
      'Blocca il diario dopo che l\'app è rimasta in background per:';

  @override
  String get autoLockImmediately => 'Subito';

  @override
  String get sectionAbout => 'Informazioni';

  @override
  String get aboutText => 'Nikki, un diario privato e cifrato.';

  @override
  String aboutAuthor(String name) {
    return 'Realizzata da $name';
  }

  @override
  String unreadableNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Impossibile leggere $count note.',
      one: 'Impossibile leggere 1 nota.',
    );
    return '$_temp0';
  }

  @override
  String get backupUnreadable => 'Il backup su questo server non è leggibile.';

  @override
  String get restoreSetupFailed =>
      'Impossibile configurare il diario su questo telefono.';

  @override
  String get notesDownloadFailed => 'Impossibile scaricare le note.';

  @override
  String get waitForDownload => 'Attendi che le note siano scaricate.';

  @override
  String get tapTryAgainToFinish =>
      'Tocca \"Riprova\" per completare il ripristino.';

  @override
  String get restorePinSubtitle =>
      'Almeno 6 cifre. Vale solo su questo telefono.';

  @override
  String get backupServer => 'Server di backup';

  @override
  String get restoreServerHelp =>
      'Inserisci l\'account SFTP che contiene il backup del diario.';

  @override
  String get restoringDiary => 'Ripristino del diario...';

  @override
  String downloadingNotes(int done, int total) {
    return 'Download delle note: $done di $total';
  }

  @override
  String get restoreNotFinished => 'Ripristino non completato';

  @override
  String get connecting => 'Connessione in corso...';

  @override
  String get finishRestoreHelp =>
      'Collegati al server di backup per scaricare il resto. Le note già su questo telefono restano.';

  @override
  String get notNow => 'Non ora';

  @override
  String get sectionData => 'Dati';

  @override
  String get exportNotes => 'Esporta note';

  @override
  String get exportNotesSubtitle => 'Salva tutte le note in un file JSON';

  @override
  String get exportNote => 'Esporta nota';

  @override
  String exportCountTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Esportare $count note?',
      one: 'Esportare 1 nota?',
    );
    return '$_temp0';
  }

  @override
  String countExported(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count note esportate',
      one: '1 nota esportata',
    );
    return '$_temp0';
  }

  @override
  String get exportWarningTitle => 'Esportare le note?';

  @override
  String get exportWarningBody =>
      'Il file esportato non è cifrato: chiunque lo apra può leggere le tue note.';

  @override
  String get exportPinSubtitle => 'Serve per esportare le tue note.';

  @override
  String get notesExported => 'Note esportate';

  @override
  String get exportFailed => 'Esportazione non riuscita';

  @override
  String get navDiary => 'Diario';

  @override
  String get navAlbums => 'Album';

  @override
  String get navStats => 'Statistiche';

  @override
  String get favorites => 'Preferite';

  @override
  String selectedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selezionate',
      one: '1 selezionata',
    );
    return '$_temp0';
  }

  @override
  String get addToFavorites => 'Aggiungi alle preferite';

  @override
  String get removeFromFavorites => 'Togli dalle preferite';

  @override
  String get favoritesEmpty => 'Tocca il cuore su una nota per trovarla qui.';

  @override
  String get newAlbum => 'Nuovo album';

  @override
  String get editAlbum => 'Modifica';

  @override
  String get deleteAlbum => 'Elimina album';

  @override
  String get deleteAlbumBody => 'Le note non verranno eliminate.';

  @override
  String get albumName => 'Nome dell\'album';

  @override
  String get addToAlbum => 'Aggiungi ad album';

  @override
  String addCountTo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aggiungi $count note a',
      one: 'Aggiungi 1 nota a',
    );
    return '$_temp0';
  }

  @override
  String addedToAlbum(int count, String album) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count note aggiunte a $album',
      one: '1 nota aggiunta a $album',
    );
    return '$_temp0';
  }

  @override
  String removedFromAlbum(int count, String album) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count note tolte da $album',
      one: '1 nota tolta da $album',
    );
    return '$_temp0';
  }

  @override
  String get albumsUpdated => 'Album aggiornati';

  @override
  String get removeFromAlbum => 'Togli dall\'album';

  @override
  String get addNotes => 'Aggiungi note';

  @override
  String get allNotes => 'Tutte le note';

  @override
  String get aPeriod => 'Un periodo';

  @override
  String get chooseNotes => 'Scegli le note';

  @override
  String get from => 'Dal';

  @override
  String get to => 'Al';

  @override
  String get albumEmpty => 'Ancora nessuna nota in questo album.';

  @override
  String noteCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count note',
      one: '1 nota',
    );
    return '$_temp0';
  }

  @override
  String albumColor(int number) {
    return 'Colore $number';
  }

  @override
  String get statsEmpty =>
      'Ancora nessuna statistica. Scrivi la tua prima nota e compariranno qui.';

  @override
  String get statNotes => 'Note';

  @override
  String get statWords => 'Parole';

  @override
  String get statAverageWords => 'Parole per nota';

  @override
  String get statDaysWritten => 'Giorni di scrittura';

  @override
  String get statCurrentStreak => 'Serie attuale';

  @override
  String get statLongestStreak => 'Serie più lunga';

  @override
  String dayCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count giorni',
      one: '1 giorno',
    );
    return '$_temp0';
  }

  @override
  String get heatmapTitle => 'Attività';

  @override
  String heatmapSummaryRecent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hai scritto in $count giorni negli ultimi 12 mesi',
      one: 'Hai scritto in 1 giorno negli ultimi 12 mesi',
      zero: 'Nessun giorno di scrittura negli ultimi 12 mesi',
    );
    return '$_temp0';
  }

  @override
  String heatmapSummaryYear(int count, String year) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hai scritto in $count giorni nel $year',
      one: 'Hai scritto in 1 giorno nel $year',
      zero: 'Nessun giorno di scrittura nel $year',
    );
    return '$_temp0';
  }

  @override
  String get previousYear => 'Anno precedente';

  @override
  String get nextYear => 'Anno successivo';

  @override
  String get notesPerMonth => 'Note per mese';

  @override
  String get notesPerWeekday => 'Per giorno della settimana';

  @override
  String get notesPerTimeOfDay => 'Per momento della giornata';

  @override
  String get timeNight => 'Notte';

  @override
  String get timeMorning => 'Mattina';

  @override
  String get timeAfternoon => 'Pomeriggio';

  @override
  String get timeEvening => 'Sera';

  @override
  String get curiosities => 'Curiosità';

  @override
  String get longestNote => 'Nota più lunga';

  @override
  String wordCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count parole',
      one: '1 parola',
    );
    return '$_temp0';
  }

  @override
  String get firstNote => 'Prima nota';

  @override
  String get largestAlbum => 'Album più grande';

  @override
  String get heatmapLess => 'Meno';

  @override
  String get heatmapMore => 'Più';

  @override
  String get sectionSmartSearch => 'Ricerca intelligente e tag';

  @override
  String get smartSearch => 'Ricerca intelligente';

  @override
  String get smartSearchSubtitle =>
      'Cerca per significato e aggiunge i temi in automatico.';

  @override
  String get smartSearchExplanation =>
      'Trova le note per significato, non solo per parole, e aggiunge loro i temi in automatico.';

  @override
  String smartSearchDownloadSize(int size) {
    return 'Serve scaricare una sola volta circa $size MB.';
  }

  @override
  String get smartSearchPrivacy =>
      'Tutto avviene sul telefono: il testo delle note non esce mai da qui.';

  @override
  String get downloadWifiOnly => 'Scarica solo con il Wi-Fi';

  @override
  String get turnOn => 'Attiva';

  @override
  String get aiNeedsDownload => 'Il modello non è ancora stato scaricato.';

  @override
  String get aiDownload => 'Scarica';

  @override
  String aiDownloading(int percent) {
    return 'Scaricamento $percent%';
  }

  @override
  String get aiVerifying => 'Controllo del download…';

  @override
  String get aiStarting => 'Preparazione…';

  @override
  String aiIndexing(int indexed, int total) {
    return 'Indicizzazione $indexed di $total';
  }

  @override
  String get aiPaused => 'In pausa';

  @override
  String aiPausedAt(int indexed, int total) {
    return 'In pausa a $indexed di $total';
  }

  @override
  String get aiReady => 'Pronta';

  @override
  String get aiPause => 'Pausa';

  @override
  String get aiResume => 'Riprendi';

  @override
  String get retry => 'Riprova';

  @override
  String get aiErrorNoWifi =>
      'Nessun Wi-Fi. Collegati e riprova, oppure disattiva e riattiva la ricerca intelligente per usare i dati mobili.';

  @override
  String get aiErrorNetwork =>
      'Download non riuscito. Controlla la connessione e riprova.';

  @override
  String get aiErrorCorrupt => 'Il file scaricato era danneggiato. Riprova.';

  @override
  String get aiErrorStorage =>
      'Impossibile salvare il modello. Controlla lo spazio libero sul telefono.';

  @override
  String get aiErrorModel =>
      'La ricerca intelligente non è riuscita ad avviarsi su questo telefono. La ricerca normale funziona ancora.';

  @override
  String get deleteModel => 'Elimina modello e indice';

  @override
  String get deleteModelTitle => 'Eliminare modello e indice?';

  @override
  String get deleteModelBody =>
      'La ricerca intelligente verrà disattivata. Note e tag restano. Per usarla di nuovo dovrai riscaricare il modello.';

  @override
  String get myTags => 'I miei tag';

  @override
  String get myTagsSubtitle => 'I tag creati da te, da aggiungere a mano.';

  @override
  String get noTagsYet =>
      'Ancora nessun tag. Creane uno e aggiungilo alle tue note.';

  @override
  String get newTag => 'Nuovo tag';

  @override
  String get editTag => 'Rinomina tag';

  @override
  String get tagName => 'Nome';

  @override
  String renameTagNamed(String name) {
    return 'Rinomina il tag $name';
  }

  @override
  String deleteTagNamed(String name) {
    return 'Elimina il tag $name';
  }

  @override
  String deleteTagTitle(String name) {
    return 'Eliminare il tag \"$name\"?';
  }

  @override
  String get deleteTagBody =>
      'Verrà tolto dalle note. Le note non vengono eliminate.';

  @override
  String get tagNameTaken => 'Hai già un tag con questo nome.';

  @override
  String get tagNameIsTheme => 'È già il nome di un tema.';

  @override
  String get themeLavoro => 'Lavoro';

  @override
  String get themeSalute => 'Salute';

  @override
  String get themeFamiglia => 'Famiglia';

  @override
  String get themeCrescitaPersonale => 'Crescita personale';

  @override
  String get themeSonno => 'Sonno';

  @override
  String get themeAmicizia => 'Amicizia';

  @override
  String get themeAmore => 'Amore';

  @override
  String get themeStress => 'Stress';

  @override
  String get tags => 'Tag';

  @override
  String get addTag => 'Aggiungi tag';

  @override
  String get addTagAfterSave => 'Scrivi qualcosa per aggiungere tag';

  @override
  String removeTagNamed(String name) {
    return 'Rimuovi il tag $name';
  }

  @override
  String noteTagsLabel(String names) {
    return 'Tag: $names';
  }

  @override
  String get searchByMeaning => 'Per significato';

  @override
  String get mostFrequentThemes => 'Temi più frequenti';
}
