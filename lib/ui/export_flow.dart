import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../notes/export.dart';
import '../notes/note.dart';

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

/// Warns that the export is not encrypted. True if the user continues.
Future<bool> confirmExport(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) {
      final l = AppLocalizations.of(context);
      return AlertDialog(
        title: Text(l.exportWarningTitle),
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
