import 'dart:convert';
import 'dart:io';

import '../util/atomic_file.dart';
import 'backup_backend.dart';

/// What has been uploaded so far. Lives in `<root>/backup_state.json`.
class BackupState {
  BackupState({
    Map<String, String>? uploaded,
    this.lastSuccess,
    this.lastError,
    this.lastErrorKind,
    this.destination,
  }) : uploaded = uploaded ?? {};

  /// Remote path -> sha256 hex of the bytes last uploaded there.
  final Map<String, String> uploaded;

  /// The [BackupBackend.destination] that [uploaded] and [lastSuccess]
  /// describe. Null in state files written before it existed.
  String? destination;
  DateTime? lastSuccess;
  String? lastError;
  BackupErrorKind? lastErrorKind;

  static File _file(Directory root) =>
      File('${root.path}${Platform.pathSeparator}backup_state.json');

  /// A missing or corrupt file yields an empty state.
  static Future<BackupState> load(Directory root) async {
    try {
      final f = _file(root);
      if (!await f.exists()) return BackupState();
      final json = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final kind = json['lastErrorKind'] as String?;
      final success = json['lastSuccess'] as String?;
      return BackupState(
        uploaded: Map<String, String>.from(json['uploaded'] as Map),
        lastSuccess: success == null ? null : DateTime.parse(success).toUtc(),
        lastError: json['lastError'] as String?,
        lastErrorKind: kind == null
            ? null
            : BackupErrorKind.values.byName(kind),
        destination: json['destination'] as String?,
      );
    } catch (_) {
      return BackupState();
    }
  }

  Future<void> save(Directory root) async {
    if (!await root.exists()) await root.create(recursive: true);
    final json = <String, dynamic>{
      'uploaded': uploaded,
      'lastSuccess': lastSuccess?.toUtc().toIso8601String(),
      'lastError': lastError,
      'lastErrorKind': lastErrorKind?.name,
      'destination': destination,
    };
    await writeAtomic(_file(root), utf8.encode(jsonEncode(json)));
  }
}
