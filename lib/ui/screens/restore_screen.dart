import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backup/backup_backend.dart';
import '../../backup/sftp_config.dart';
import '../../crypto/errors.dart';
import '../../l10n/app_localizations.dart';
import '../../vault/vault_file.dart';
import '../../vault/vault_service.dart';
import '../messages.dart';
import '../services.dart';
import '../widgets/flow_scaffold.dart';
import '../widgets/phrase_entry.dart';
import '../widgets/sftp_form.dart';

enum _Step { server, phrase, choosePin, confirmPin, restoring, failed }

/// Sets up this phone from an existing backup: server, then recovery
/// phrase, then a new PIN, then download.
///
/// "Test connection" connects through [AppServices.connectBackend], checks
/// the connection and downloads `vault.json`. The config (with the host key
/// fingerprint seen on first connect) is saved only once the vault has been
/// restored from that server, so this phone's diary is the server's diary
/// before any backup can run (and backups refuse another diary's folder).
///
/// A restore marker is set before the vault is restored and cleared after
/// the last note is downloaded. If the app is killed in between, the next
/// unlock offers to finish the download ([FinishRestoreScreen]).
class RestoreScreen extends ConsumerStatefulWidget {
  const RestoreScreen({super.key});

  @override
  ConsumerState<RestoreScreen> createState() => _RestoreScreenState();
}

class _RestoreScreenState extends ConsumerState<RestoreScreen> {
  _Step _step = _Step.server;
  bool _busy = false;
  String? _serverError;
  String? _phraseError;
  String? _pinError;
  String? _failure;

  SftpConfig? _config;
  RemoteVault? _remote;
  String _phrase = '';
  String _pin = '';
  bool _pinConfirmed = false;
  bool _vaultRestored = false;
  int _done = 0;
  int _total = 0;

  AppServices get _services => ref.read(appServicesProvider);

  Future<void> _testConnection(SftpConfig config) async {
    final l = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _serverError = null;
    });
    String? fingerprint;
    try {
      final backend = await _services.connectBackend(
        config,
        onFirstFingerprint: (fp) async => fingerprint = fp,
      );
      final RemoteVault remote;
      try {
        await backend.testConnection();
        remote = await _services.backup.fetchRemoteVault(backend);
      } finally {
        await backend.close();
      }
      if (!mounted) return;
      setState(() {
        _config = fingerprint == null
            ? config
            : config.copyWith(hostKeyFingerprint: fingerprint);
        _remote = remote;
        _busy = false;
        _step = _Step.phrase;
      });
    } on BackupException catch (e) {
      _showServerError(backupErrorMessage(l, e.kind, restoring: true));
    } on FormatException {
      _showServerError(l.backupUnreadable);
    } catch (_) {
      _showServerError(backupErrorMessage(l, BackupErrorKind.other));
    }
  }

  void _showServerError(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _serverError = message;
    });
  }

  void _onPhrase(String phrase) {
    setState(() {
      _phrase = phrase;
      _phraseError = null;
      _step = _pinConfirmed ? _Step.restoring : _Step.choosePin;
    });
    if (_pinConfirmed) _restore();
  }

  void _onPin(String pin) => setState(() {
    _pin = pin;
    _pinError = null;
    _step = _Step.confirmPin;
  });

  void _onConfirmPin(String pin) {
    if (pin != _pin) {
      setState(() {
        _pin = '';
        _pinError = AppLocalizations.of(context).pinsDoNotMatch;
        _step = _Step.choosePin;
      });
      return;
    }
    setState(() {
      _pinConfirmed = true;
      _step = _Step.restoring;
    });
    _restore();
  }

  Future<void> _restore() async {
    final l = AppLocalizations.of(context);
    setState(() {
      _step = _Step.restoring;
      _failure = null;
      _done = 0;
      _total = 0;
    });
    final s = _services;
    if (!_vaultRestored) {
      try {
        await s.backup.markRestorePending();
        await s.vault.restore(_remote!, _phrase, _pin);
        _vaultRestored = true;
        _pin = '';
      } on Object catch (e) {
        if (!await s.vault.exists()) {
          try {
            await s.backup.clearRestorePending();
          } catch (_) {}
        }
        if (!mounted) return;
        if (e is InvalidRecoveryPhrase || e is WrongRecoveryPhrase) {
          setState(() {
            _phraseError = recoveryPhraseMessage(l, e);
            _step = _Step.phrase;
          });
        } else {
          _fail(l.restoreSetupFailed);
        }
        return;
      }
    }
    try {
      // Saved before the download, so an interrupted restore can be
      // finished with it after the next unlock.
      await s.sftp.save(_config!);
      final backend = await s.connectBackend(
        _config!,
        onFirstFingerprint: (_) async {},
      );
      try {
        await s.backup.restoreNotes(
          backend,
          () => s.vault.dek,
          onProgress: (done, total) {
            if (mounted) {
              setState(() {
                _done = done;
                _total = total;
              });
            }
          },
        );
      } finally {
        await backend.close();
      }
      await s.backup.clearRestorePending();
    } on BackupException catch (e) {
      _fail(backupErrorMessage(l, e.kind, restoring: true));
      return;
    } catch (_) {
      _fail(l.notesDownloadFailed);
      return;
    }
    if (!mounted) return;
    try {
      await ref.read(lockProvider.notifier).markUnlocked();
    } catch (_) {
      _fail(l.errorGeneric);
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _failure = message;
      _step = _Step.failed;
    });
  }

  VoidCallback? get _back => switch (_step) {
    _Step.server => () => context.go('/welcome'),
    _Step.phrase => () => setState(() {
      _step = _Step.server;
    }),
    _Step.choosePin || _Step.confirmPin => () => setState(() {
      _pin = '';
      _step = _Step.phrase;
    }),
    _Step.failed when !_vaultRestored => () => setState(() {
      _step = _Step.phrase;
    }),
    _ => null,
  };

  /// Android Back: one step back. Blocked while restoring, and after the
  /// diary was set up on this phone (only "Try again" leads on).
  void _onSystemBack() {
    final back = _back;
    if (back != null) {
      back();
      return;
    }
    final l = AppLocalizations.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            _step == _Step.restoring
                ? l.waitForDownload
                : l.tapTryAgainToFinish,
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _onSystemBack();
    },
    child: _buildStep(context),
  );

  Widget _buildStep(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context);
    return FlowScaffold(
      title: l.restoreFromBackup,
      onBack: _back,
      child: switch (_step) {
        _Step.server => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.backupServer, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              l.restoreServerHelp,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            SftpForm(
              initial: _config,
              busy: _busy,
              error: _serverError,
              onSubmit: _testConnection,
            ),
          ],
        ),
        _Step.phrase => PhraseEntry(
          initial: _phrase,
          error: _phraseError,
          onSubmit: _onPhrase,
        ),
        _Step.choosePin => PinPrompt(
          title: l.chooseNewPin,
          subtitle: l.restorePinSubtitle,
          error: _pinError,
          onSubmit: _onPin,
        ),
        _Step.confirmPin => PinPrompt(
          title: l.confirmNewPin,
          onSubmit: _onConfirmPin,
        ),
        _Step.restoring => BusyIndicator(
          label: _total == 0
              ? l.restoringDiary
              : l.downloadingNotes(_done, _total),
          value: _total == 0 ? null : _done / _total,
        ),
        _Step.failed => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _failure ?? '',
              style: TextStyle(color: theme.colorScheme.error),
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _restore, child: Text(l.tryAgain)),
          ],
        ),
      },
    );
  }
}
