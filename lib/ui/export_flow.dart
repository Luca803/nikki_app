import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;

import '../l10n/app_localizations.dart';
import '../notes/export.dart';
import '../notes/note.dart';
import '../vault/vault_service.dart';
import 'services.dart';
import 'widgets/flow_scaffold.dart';

/// Lets the user save [bytes] as [fileName] where they choose. Returns the
/// saved path, or null if they cancelled.
typedef SaveFileFn = Future<String?> Function({
  required Uint8List bytes,
  required String fileName,
});

/// The system "save as" dialog (Android: ACTION_CREATE_DOCUMENT, no
/// permission needed).
Future<String?> saveWithFileDialog({
  required Uint8List bytes,
  required String fileName,
}) => FlutterFileDialog.saveFile(
  params: SaveFileDialogParams(
    data: bytes,
    fileName: fileName,
    mimeTypesFilter: const ['application/json'],
  ),
);

/// Deletes the temporary copies that flutter_file_dialog leaves in the cache
/// directory (Android writes them as `nikki-export-*`). They hold the
/// plaintext export. Errors are swallowed: this must never block startup.
Future<void> deleteStaleExports(Directory cacheDir) async {
  try {
    await for (final e in cacheDir.list()) {
      try {
        if (e is File && e.uri.pathSegments.last.startsWith('nikki-export-')) {
          await e.delete();
        }
      } catch (_) {}
    }
  } catch (_) {}
}

/// How the export is saved; overridden in tests.
final saveFileProvider = Provider<SaveFileFn>((ref) => saveWithFileDialog);

/// Exports the notes [ids], or the whole diary if null: warns that the file is
/// not encrypted, asks for the PIN, lets the user choose where to save it and
/// says how it went. True if it was saved.
Future<bool> exportNotes(BuildContext context, {Set<String>? ids}) async {
  // The app may lock on the way, taking [context] with it; the result is
  // still reported on whatever screen is showing then.
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final l = AppLocalizations.of(context);
  if (!await _confirmExport(context, ids?.length) || !navigator.mounted) {
    return false;
  }
  final allowed = await navigator.push(
    MaterialPageRoute<bool>(builder: (_) => const _ExportPinScreen()),
  );
  if (allowed != true) return false;
  var saved = false;
  String? message;
  try {
    if (container.read(lockProvider) != LockState.unlocked) {
      throw StateError('locked');
    }
    final notes = container.read(appServicesProvider).notes.notes;
    saved = await saveExport(
      notes: ids == null ? notes : notes.where((n) => ids.contains(n.id)),
      save: container.read(saveFileProvider),
    );
    if (saved) {
      message = ids == null ? l.notesExported : l.countExported(ids.length);
    }
  } catch (_) {
    message = l.exportFailed;
  }
  if (message != null) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
  return saved;
}

/// Warns that the export of [count] notes (all if null) is not encrypted.
/// True if the user continues.
Future<bool> _confirmExport(BuildContext context, int? count) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) {
      final l = AppLocalizations.of(context);
      return AlertDialog(
        title: Text(
          count == null ? l.exportWarningTitle : l.exportCountTitle(count),
        ),
        content: Text(l.exportWarningBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l.continueButton),
          ),
        ],
      );
    },
  );
  return ok == true;
}

/// Exports [notes] (see [exportJson]) and hands the file to [save]. Returns
/// true if it was saved, false if the user cancelled; throws if saving
/// failed. Nothing is kept: the bytes are zeroed once [save] is done.
Future<bool> saveExport({
  required Iterable<Note> notes,
  required SaveFileFn save,
  DateTime Function() now = DateTime.now,
}) async {
  final t = now();
  final bytes = utf8.encode(exportJson(notes, t));
  try {
    return await save(bytes: bytes, fileName: exportFileName(t)) != null;
  } finally {
    bytes.fillRange(0, bytes.length, 0);
  }
}

/// Asks for the PIN; pops with true once it is right.
class _ExportPinScreen extends ConsumerStatefulWidget {
  const _ExportPinScreen();

  @override
  ConsumerState<_ExportPinScreen> createState() => _ExportPinScreenState();
}

class _ExportPinScreenState extends ConsumerState<_ExportPinScreen> {
  bool _checking = false;
  String? _error;

  Future<void> _check(String pin) async {
    final l = AppLocalizations.of(context);
    setState(() {
      _checking = true;
      _error = null;
    });
    String? error;
    try {
      await ref.read(appServicesProvider).vault.verifyPin(pin);
    } on IncorrectPin {
      error = l.wrongPin;
    } on DeviceSecretMissingError {
      error = l.errorDeviceSecretMissing;
    } catch (_) {
      error = l.errorGeneric;
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _checking = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PopScope(
      canPop: !_checking,
      child: FlowScaffold(
        title: l.exportNotes,
        onBack: _checking ? null : () => Navigator.of(context).pop(),
        child: PinPrompt(
          title: l.enterYourPin,
          subtitle: l.exportPinSubtitle,
          error: _error,
          enabled: !_checking,
          onSubmit: _check,
        ),
      ),
    );
  }
}
