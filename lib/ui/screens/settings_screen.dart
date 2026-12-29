import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;

import '../../backup/backup_backend.dart';
import '../../backup/backup_service.dart';
import '../../backup/backup_state.dart';
import '../../backup/sftp_config.dart';
import '../../l10n/app_localizations.dart';
import '../../vault/vault_service.dart';
import '../auto_lock.dart';
import '../dates.dart';
import '../export_flow.dart';
import '../messages.dart';
import '../preferences.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets/ai_settings_section.dart';
import '../widgets/flow_scaffold.dart';
import '../widgets/phrase_grid.dart';
import '../widgets/sftp_form.dart';

enum _Mode { main, changePin, phrase, export }

enum _PinStep { current, choose, confirm, working }

/// Backup server, language, smart search, PIN, recovery phrase, auto-lock and
/// export.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  _Mode _mode = _Mode.main;

  // Backup section.
  bool _loading = true;
  SftpConfig? _config;
  BackupState _backup = BackupState();

  /// Bumped on save so the form restarts from the saved config.
  int _formGeneration = 0;
  bool _serverBusy = false;
  String? _serverMessage;
  bool _serverMessageIsError = false;
  BackupErrorKind? _testErrorKind;
  bool _backingUp = false;
  String? _backupNote;

  /// Set once the user trusted the presented key (or it matched again), so
  /// the last run's mismatch no longer offers to trust.
  bool _keyTrusted = false;

  // Change PIN.
  _PinStep _pinStep = _PinStep.current;
  String _currentPin = '';
  String _newPin = '';
  String? _pinError;

  // Recovery phrase.
  List<String>? _words;
  bool _revealing = false;
  String? _phraseError;

  // Export.
  bool _exporting = false;
  String? _exportError;

  AppServices get _services => ref.read(appServicesProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = _services;
    SftpConfig? config;
    try {
      config = await s.sftp.load();
    } catch (_) {
      config = null;
    }
    final backup = await BackupState.load(s.root);
    if (!mounted) return;
    setState(() {
      _config = config;
      _backup = backup;
      _loading = false;
    });
  }

  /// [entered] with the stored host key pin when it is the same server
  /// (host, port, username and folder), without it otherwise.
  SftpConfig _withPin(SftpConfig entered) {
    final old = _config;
    return SftpConfig(
      host: entered.host,
      port: entered.port,
      username: entered.username,
      password: entered.password,
      baseDir: entered.baseDir,
      hostKeyFingerprint: _sameServer(old, entered)
          ? old!.hostKeyFingerprint
          : null,
    );
  }

  static bool _sameServer(SftpConfig? a, SftpConfig b) =>
      a != null &&
      a.host == b.host &&
      a.port == b.port &&
      a.username == b.username &&
      a.baseDir == b.baseDir;

  void _serverResult(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _serverBusy = false;
      _serverMessage = message;
      _serverMessageIsError = error;
    });
  }

  /// Connects with [config], checks the connection and that the folder
  /// holds no other diary's backup. Returns the server's host key
  /// fingerprint if [config] had none pinned. Throws [BackupException] (a
  /// [BackupErrorKind.foreignBackup] one for another diary).
  Future<String?> _checkServer(SftpConfig config) async {
    final s = _services;
    String? firstSeen;
    final backend = await s.connectBackend(
      config,
      onFirstFingerprint: (fp) async => firstSeen = fp,
    );
    try {
      await backend.testConnection();
      await s.backup.checkRemoteVault(backend);
    } finally {
      await backend.close();
    }
    return firstSeen;
  }

  Future<void> _testConnection(SftpConfig entered) async {
    final l = AppLocalizations.of(context);
    setState(() {
      _serverBusy = true;
      _serverMessage = null;
      _testErrorKind = null;
    });
    try {
      final firstSeen = await _checkServer(_withPin(entered));
      final stored = _config;
      if (firstSeen != null &&
          stored != null &&
          stored.hostKeyFingerprint == null &&
          _sameServer(stored, entered)) {
        // Trust on first use: pin the key of the saved server now.
        final pinned = stored.copyWith(hostKeyFingerprint: firstSeen);
        await _services.sftp.save(pinned);
        if (mounted) setState(() => _config = pinned);
      }
      _serverResult(l.connectionWorks);
    } on BackupException catch (e) {
      if (mounted) setState(() => _testErrorKind = e.kind);
      _serverResult(backupErrorMessage(l, e.kind), error: true);
    } catch (_) {
      _serverResult(backupErrorMessage(l, BackupErrorKind.other), error: true);
    }
  }

  Future<void> _saveServer(SftpConfig entered) async {
    final l = AppLocalizations.of(context);
    final s = _services;
    var config = _withPin(entered);
    setState(() {
      _serverBusy = true;
      _serverMessage = null;
    });
    // Another diary's backup must never be overwritten: refuse to save.
    // Any other problem is reported, but the settings are still saved
    // (every backup run checks the folder again before uploading).
    String? problem;
    BackupErrorKind? problemKind;
    try {
      final firstSeen = await _checkServer(config);
      if (firstSeen != null) {
        config = config.copyWith(hostKeyFingerprint: firstSeen);
      }
    } on BackupException catch (e) {
      if (e.kind == BackupErrorKind.foreignBackup) {
        if (mounted) setState(() => _testErrorKind = null);
        _serverResult(backupErrorMessage(l, e.kind), error: true);
        return;
      }
      problemKind = e.kind;
      problem = backupErrorMessage(l, e.kind);
    } catch (_) {
      problem = backupErrorMessage(l, BackupErrorKind.other);
    }
    try {
      // The backup state is kept per destination, so a new server gets
      // everything uploaded at the next run, which saving triggers.
      await s.sftp.save(config);
      s.scheduler.notifyChanged();
      final backup = await BackupState.load(s.root);
      if (!mounted) return;
      setState(() {
        _config = config;
        _backup = backup;
        _testErrorKind = problemKind;
        _formGeneration++;
      });
      _serverResult(
        problem == null ? l.saved : l.savedButUnchecked(problem),
        error: problem != null,
      );
    } catch (_) {
      _serverResult(l.errorGeneric, error: true);
    }
  }

  Future<void> _backUpNow() async {
    final l = AppLocalizations.of(context);
    setState(() {
      _backingUp = true;
      _backupNote = null;
      _keyTrusted = false;
    });
    final s = _services;
    String? note;
    try {
      final result = await s.scheduler.runNow();
      if (result.outcome == BackupOutcome.notConfigured) {
        note = l.backupNotConfigured;
      } else if (result.outcome == BackupOutcome.skipped) {
        note = l.backupAlreadyRunning;
      } else if (result.outcome == BackupOutcome.upToDate) {
        // Back up now forces a run; kept for completeness.
        note = l.backupUpToDate;
      }
    } catch (_) {
      note = l.errorGeneric;
    }
    final backup = await BackupState.load(s.root);
    if (!mounted) return;
    setState(() {
      _backingUp = false;
      _backupNote = note;
      _backup = backup;
    });
  }

  bool get _showTrust {
    final c = _config;
    if (c == null || c.hostKeyFingerprint == null) return false;
    return _testErrorKind == BackupErrorKind.hostKeyMismatch ||
        (!_keyTrusted &&
            _backup.lastErrorKind == BackupErrorKind.hostKeyMismatch);
  }

  /// Connects once to learn the key the server presents now, shows it next
  /// to the pinned one, and pins exactly that key if the user trusts it.
  Future<void> _trustNewKey() async {
    final l = AppLocalizations.of(context);
    final c = _config;
    if (c == null) return;
    setState(() {
      _serverBusy = true;
      _serverMessage = null;
    });
    final String presented;
    try {
      final backend = await _services.connectBackend(
        c,
        onFirstFingerprint: (_) async {},
      );
      await backend.close();
      if (mounted) {
        setState(() {
          _testErrorKind = null;
          _keyTrusted = true;
        });
      }
      _serverResult(l.serverKeyMatches);
      return;
    } on BackupException catch (e) {
      final fp = e.presentedFingerprint;
      if (e.kind != BackupErrorKind.hostKeyMismatch || fp == null) {
        _serverResult(backupErrorMessage(l, e.kind), error: true);
        return;
      }
      presented = fp;
    } catch (_) {
      _serverResult(backupErrorMessage(l, BackupErrorKind.other), error: true);
      return;
    }
    if (!mounted) return;
    setState(() => _serverBusy = false);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l = AppLocalizations.of(context);
        return AlertDialog(
          title: Text(l.trustKeyTitle),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.trustKeyWarning),
                const SizedBox(height: 12),
                Text(l.savedKey(c.hostKeyFingerprint ?? '')),
                const SizedBox(height: 8),
                Text(l.presentedKey(presented)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l.trust),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    final pinned = c.copyWith(hostKeyFingerprint: presented);
    try {
      await _services.sftp.save(pinned);
    } catch (_) {
      _serverResult(l.errorGeneric, error: true);
      return;
    }
    if (!mounted) return;
    setState(() {
      _config = pinned;
      _testErrorKind = null;
      _keyTrusted = true;
      _formGeneration++;
    });
    _serverResult(l.newKeyTrusted);
  }

  // --- Change PIN ---------------------------------------------------------

  void _openChangePin() => setState(() {
    _mode = _Mode.changePin;
    _pinStep = _PinStep.current;
    _currentPin = '';
    _newPin = '';
    _pinError = null;
  });

  void _onCurrentPin(String pin) => setState(() {
    _currentPin = pin;
    _pinError = null;
    _pinStep = _PinStep.choose;
  });

  void _onNewPin(String pin) => setState(() {
    _newPin = pin;
    _pinError = null;
    _pinStep = _PinStep.confirm;
  });

  Future<void> _onConfirmPin(String pin) async {
    final l = AppLocalizations.of(context);
    if (pin != _newPin) {
      setState(() {
        _newPin = '';
        _pinError = l.pinsDoNotMatch;
        _pinStep = _PinStep.choose;
      });
      return;
    }
    setState(() => _pinStep = _PinStep.working);
    String? error;
    try {
      await _services.vault.changePin(currentPin: _currentPin, newPin: pin);
    } on IncorrectPin {
      error = l.wrongPin;
    } on DeviceSecretMissingError {
      error = l.errorDeviceSecretMissing;
    } catch (_) {
      error = l.errorGeneric;
    }
    if (!mounted) return;
    setState(() {
      _currentPin = '';
      _newPin = '';
      if (error == null) {
        _mode = _Mode.main;
      } else {
        _pinError = error;
        _pinStep = _PinStep.current;
      }
    });
    if (error == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l.pinChanged)));
    }
  }

  // --- Recovery phrase ----------------------------------------------------

  void _openPhrase() => setState(() {
    _mode = _Mode.phrase;
    _words = null;
    _phraseError = null;
  });

  Future<void> _reveal(String pin) async {
    final l = AppLocalizations.of(context);
    setState(() {
      _revealing = true;
      _phraseError = null;
    });
    List<String>? words;
    String? error;
    try {
      words = await _services.vault.revealPhrase(pin);
    } on IncorrectPin {
      error = l.wrongPin;
    } on DeviceSecretMissingError {
      error = l.errorDeviceSecretMissing;
    } catch (_) {
      error = l.errorGeneric;
    }
    if (!mounted) return;
    setState(() {
      _revealing = false;
      // Shown only while this view is open.
      if (_mode == _Mode.phrase) _words = words;
      _phraseError = error;
    });
  }

  // --- Export -------------------------------------------------------------

  /// Warns that the file is not encrypted, then asks for the PIN.
  Future<void> _openExport() async {
    if (!await confirmExport(context) || !mounted) return;
    setState(() {
      _mode = _Mode.export;
      _exporting = false;
      _exportError = null;
    });
  }

  Future<void> _export(String pin) async {
    final l = AppLocalizations.of(context);
    setState(() {
      _exporting = true;
      _exportError = null;
    });
    String? error;
    try {
      await _services.vault.verifyPin(pin);
    } on IncorrectPin {
      error = l.wrongPin;
    } on DeviceSecretMissingError {
      error = l.errorDeviceSecretMissing;
    } catch (_) {
      error = l.errorGeneric;
    }
    if (!mounted) return;
    setState(() {
      _exporting = false;
      _exportError = error;
      if (error == null) _mode = _Mode.main;
    });
    if (error != null) return;
    // The app may lock while the system dialog is open; the result is still
    // reported on whatever screen is showing then.
    final messenger = ScaffoldMessenger.of(context);
    String? message;
    try {
      if (ref.read(lockProvider) != LockState.unlocked) {
        throw StateError('locked');
      }
      final saved = await saveExport(
        notes: _services.notes.notes,
        save: ref.read(saveFileProvider),
      );
      if (saved) message = l.notesExported;
    } catch (_) {
      message = l.exportFailed;
    }
    if (message != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _backToMain() => setState(() {
    _mode = _Mode.main;
    _words = null;
    _currentPin = '';
    _newPin = '';
  });

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  // --- Build --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PopScope(
      canPop: _mode == _Mode.main,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backToMain();
      },
      child: switch (_mode) {
        _Mode.main => _buildMain(context),
        _Mode.changePin => FlowScaffold(
          title: l.changePin,
          onBack: _pinStep == _PinStep.working ? null : _backToMain,
          child: switch (_pinStep) {
            _PinStep.current => PinPrompt(
              title: l.enterCurrentPin,
              error: _pinError,
              onSubmit: _onCurrentPin,
            ),
            _PinStep.choose => PinPrompt(
              title: l.chooseNewPin,
              subtitle: l.pinMinimum,
              error: _pinError,
              onSubmit: _onNewPin,
            ),
            _PinStep.confirm => PinPrompt(
              title: l.confirmNewPin,
              onSubmit: _onConfirmPin,
            ),
            _PinStep.working => BusyIndicator(label: l.changingPin),
          },
        ),
        _Mode.phrase => FlowScaffold(
          title: l.recoveryPhrase,
          onBack: _backToMain,
          child: _words == null
              ? PinPrompt(
                  title: l.enterYourPin,
                  subtitle: l.revealPhraseSubtitle,
                  error: _phraseError,
                  enabled: !_revealing,
                  onSubmit: _reveal,
                )
              : _buildPhrase(context, _words!),
        ),
        _Mode.export => FlowScaffold(
          title: l.exportNotes,
          onBack: _exporting ? null : _backToMain,
          child: PinPrompt(
            title: l.enterYourPin,
            subtitle: l.exportPinSubtitle,
            error: _exportError,
            enabled: !_exporting,
            onSubmit: _export,
          ),
        ),
      },
    );
  }

  Widget _buildPhrase(BuildContext context, List<String> words) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.phraseShownInfo,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        PhraseGrid(words: words),
        const SizedBox(height: 20),
        FilledButton(onPressed: _backToMain, child: Text(l.done)),
      ],
    );
  }

  Widget _buildMain(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final dim = theme.textTheme.bodyMedium?.copyWith(
      color: NikkiColors.textDim,
    );
    final error = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.error,
    );
    ref.watch(notesProvider);
    final unreadable = _services.notes.unreadableIds.length;
    final autoLock = ref.watch(autoLockSecondsProvider);
    final language = ref.watch(displayPrefsProvider.select((p) => p.language));
    final dateFormat = ref.watch(
      displayPrefsProvider.select((p) => p.dateFormat),
    );
    // The error detail is recorded in English by the backup code.
    final en = lookupAppLocalizations(const Locale('en'));
    final b = _backup;

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(
        text,
        style: theme.textTheme.titleMedium?.copyWith(color: NikkiColors.accent),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: l.back,
          icon: const Icon(Icons.arrow_back),
          onPressed: _close,
        ),
        title: Text(l.settings),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    heading(l.sectionBackup),
                    Text(l.backupExplanation, style: dim),
                    const SizedBox(height: 16),
                    SftpForm(
                      key: ValueKey('sftp-form-$_formGeneration'),
                      initial: _config,
                      keepPassword: true,
                      busy: _serverBusy,
                      submitLabel: l.save,
                      onSubmit: _saveServer,
                      secondaryLabel: l.testConnection,
                      onSecondary: _testConnection,
                    ),
                    if (_config?.hostKeyFingerprint != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        l.serverKey(_config!.hostKeyFingerprint!),
                        key: const ValueKey('pinned-fingerprint'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: NikkiColors.textDim,
                        ),
                      ),
                    ],
                    if (_serverMessage != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _serverMessage!,
                        style: _serverMessageIsError ? error : dim,
                      ),
                    ],
                    const SizedBox(height: 20),
                    Text(
                      b.lastSuccess == null
                          ? l.noBackupYet
                          : l.lastBackup(
                              formatDateTime(
                                b.lastSuccess!,
                                dateFormat,
                                appDateLocale(context),
                              ),
                            ),
                    ),
                    if (b.lastErrorKind != null) ...[
                      const SizedBox(height: 8),
                      Text(l.lastAttemptFailed, style: dim),
                      Text(
                        backupErrorMessage(l, b.lastErrorKind!),
                        style: error,
                      ),
                      if (b.lastError != null &&
                          b.lastError !=
                              backupErrorMessage(en, b.lastErrorKind!))
                        Theme(
                          // No divider lines around the expander.
                          data: theme.copyWith(
                            dividerColor: Colors.transparent,
                          ),
                          child: ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            childrenPadding: EdgeInsets.zero,
                            expandedAlignment: Alignment.centerLeft,
                            title: Text(l.details, style: dim),
                            children: [
                              Text(
                                b.lastError!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: NikkiColors.textDim,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    if (_backupNote != null) ...[
                      const SizedBox(height: 8),
                      Text(_backupNote!, style: error),
                    ],
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _backingUp || _serverBusy ? null : _backUpNow,
                      child: _backingUp
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(l.backUpNow),
                    ),
                    if (_showTrust) ...[
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _serverBusy ? null : _trustNewKey,
                        child: Text(l.trustNewServerKey),
                      ),
                    ],
                    if (ref.watch(restoreStatusProvider) !=
                        RestoreStatus.none) ...[
                      const SizedBox(height: 8),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.cloud_download_outlined),
                        title: Text(l.finishRestoring),
                        subtitle: Text(l.notesNotDownloadedYet),
                        onTap: () => context.push('/finish-restore'),
                      ),
                    ],
                    heading(l.sectionAppearance),
                    Text(l.language),
                    const SizedBox(height: 8),
                    SegmentedButton<AppLanguage>(
                      key: const ValueKey('language'),
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: AppLanguage.system,
                          label: Text(l.languageSystem),
                        ),
                        // Each language is named in itself, never translated.
                        const ButtonSegment(
                          value: AppLanguage.italian,
                          label: Text('Italiano'),
                        ),
                        const ButtonSegment(
                          value: AppLanguage.english,
                          label: Text('English'),
                        ),
                      ],
                      selected: {language},
                      onSelectionChanged: (v) => ref
                          .read(displayPrefsProvider.notifier)
                          .setLanguage(v.single)
                          .catchError((Object _) {}),
                    ),
                    const SizedBox(height: 16),
                    Text(l.dateFormat),
                    const SizedBox(height: 8),
                    SegmentedButton<DateFormatChoice>(
                      key: const ValueKey('date-format'),
                      showSelectedIcon: false,
                      segments: [
                        for (final f in DateFormatChoice.values)
                          ButtonSegment(
                            value: f,
                            label: Text(formatDate(DateTime.now(), f)),
                          ),
                      ],
                      selected: {dateFormat},
                      onSelectionChanged: (v) => ref
                          .read(displayPrefsProvider.notifier)
                          .setDateFormat(v.single)
                          .catchError((Object _) {}),
                    ),
                    heading(l.sectionSmartSearch),
                    const AiSettingsSection(),
                    heading(l.sectionSecurity),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.pin_outlined),
                      title: Text(l.changePin),
                      onTap: _openChangePin,
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.key_outlined),
                      title: Text(l.showRecoveryPhrase),
                      onTap: _openPhrase,
                    ),
                    const SizedBox(height: 8),
                    Text(l.autoLock),
                    const SizedBox(height: 4),
                    Text(l.autoLockExplanation, style: dim),
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      key: const ValueKey('autolock'),
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: 0,
                          label: Text(l.autoLockImmediately),
                        ),
                        // Unit symbols read the same in both languages.
                        const ButtonSegment(value: 30, label: Text('30 s')),
                        const ButtonSegment(value: 60, label: Text('1 min')),
                        const ButtonSegment(value: 300, label: Text('5 min')),
                      ],
                      selected: {autoLock},
                      onSelectionChanged: (v) => ref
                          .read(autoLockSecondsProvider.notifier)
                          .set(v.single)
                          .catchError((Object _) {}),
                    ),
                    heading(l.sectionData),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.file_download_outlined),
                      title: Text(l.exportNotes),
                      subtitle: Text(l.exportNotesSubtitle),
                      onTap: _openExport,
                    ),
                    heading(l.sectionAbout),
                    Text(l.aboutText, style: dim),
                    Text(l.aboutAuthor('Luca Marinelli'), style: dim),
                    SelectableText('luca8marinelli@gmail.com', style: dim),
                    if (unreadable > 0) ...[
                      const SizedBox(height: 8),
                      Text(l.unreadableNotes(unreadable), style: error),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}
