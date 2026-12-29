import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;

import '../../backup/backup_backend.dart';
import '../../backup/sftp_config.dart';
import '../../l10n/app_localizations.dart';
import '../messages.dart';
import '../services.dart';
import '../widgets/flow_scaffold.dart';
import '../widgets/sftp_form.dart';

/// Finishes a restore that was interrupted after the diary was set up on
/// this phone: downloads the notes that are still missing. The saved server
/// is filled in; it can be corrected (for example if it was never saved).
class FinishRestoreScreen extends ConsumerStatefulWidget {
  const FinishRestoreScreen({super.key});

  @override
  ConsumerState<FinishRestoreScreen> createState() =>
      _FinishRestoreScreenState();
}

class _FinishRestoreScreenState extends ConsumerState<FinishRestoreScreen> {
  bool _loading = true;
  SftpConfig? _config;
  bool _busy = false;
  String? _error;
  int _done = 0;
  int _total = 0;

  AppServices get _services => ref.read(appServicesProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    SftpConfig? config;
    try {
      config = await _services.sftp.load();
    } catch (_) {
      config = null;
    }
    if (!mounted) return;
    setState(() {
      _config = config;
      _loading = false;
    });
  }

  Future<void> _finish(SftpConfig config) async {
    final l = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
      _done = 0;
      _total = 0;
    });
    final s = _services;
    String? firstSeen;
    try {
      final backend = await s.connectBackend(
        config,
        onFirstFingerprint: (fp) async => firstSeen = fp,
      );
      try {
        // Only this diary's backup may be restored into it.
        if (!await s.backup.checkRemoteVault(backend)) {
          throw const BackupException(BackupErrorKind.notFound, 'no vault');
        }
        // So that no queued update overwrites the restored organizer; smart
        // search writes tags too, so it stops until the organizer is back.
        s.ai.onLocked();
        s.organizer.clear();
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
        } catch (_) {
          // Or the next update would save over the file from an empty one.
          try {
            await s.organizer.load();
            if (s.vault.isUnlocked) unawaited(s.ai.onUnlocked());
          } catch (_) {}
          rethrow;
        }
      } finally {
        await backend.close();
      }
      final fp = firstSeen;
      await s.sftp.save(
        fp == null ? config : config.copyWith(hostKeyFingerprint: fp),
      );
      await s.backup.clearRestorePending();
      // Back up to the saved server (anything written since the restore).
      // Queued once the marker is gone, so the run includes the organizer.
      s.scheduler.notifyChanged();
      await s.notes.loadAll();
      await s.organizer.load();
      // Indexes the restored notes (the index is never backed up). Not if
      // an auto-lock came meanwhile: the next unlock does it.
      if (s.vault.isUnlocked) unawaited(s.ai.onUnlocked());
    } on BackupException catch (e) {
      _fail(backupErrorMessage(l, e.kind, restoring: true));
      return;
    } catch (_) {
      _fail(l.notesDownloadFailed);
      return;
    }
    if (!mounted) return;
    ref.invalidate(notesProvider);
    // Loading does not emit a change.
    ref.invalidate(organizerProvider);
    ref.read(restoreStatusProvider.notifier).set(RestoreStatus.none);
    context.go('/');
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
    });
  }

  void _later() {
    ref.read(restoreStatusProvider.notifier).set(RestoreStatus.deferred);
    context.go('/');
  }

  void _onSystemBack() {
    if (!_busy) {
      _later();
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).waitForDownload)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onSystemBack();
      },
      child: FlowScaffold(
        title: l.restoreNotFinished,
        onBack: _busy ? null : _later,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _busy
            ? BusyIndicator(
                label: _total == 0
                    ? l.connecting
                    : l.downloadingNotes(_done, _total),
                value: _total == 0 ? null : _done / _total,
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l.notesNotDownloadedYet,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l.finishRestoreHelp,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SftpForm(
                    initial: _config,
                    keepPassword: true,
                    submitLabel: l.finishRestoring,
                    error: _error,
                    onSubmit: _finish,
                  ),
                  const SizedBox(height: 8),
                  TextButton(onPressed: _later, child: Text(l.notNow)),
                ],
              ),
      ),
    );
  }
}
