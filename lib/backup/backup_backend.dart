import 'dart:typed_data';

enum BackupErrorKind {
  auth,
  network,
  hostKeyMismatch,
  notFound,

  /// The folder holds a `vault.json` of another diary (or one that cannot
  /// be read). Nikki never overwrites it.
  foreignBackup,
  other,
}

/// Message of the [BackupErrorKind.foreignBackup] exception.
const foreignBackupMessage =
    "This folder already holds a different diary's "
    'backup.';

class BackupException implements Exception {
  const BackupException(this.kind, this.message, {this.presentedFingerprint});

  final BackupErrorKind kind;
  final String message;

  /// For [BackupErrorKind.hostKeyMismatch]: the host key fingerprint the
  /// server presented (`SHA256:<base64>`), so the user can compare it.
  final String? presentedFingerprint;

  @override
  String toString() => 'BackupException(${kind.name}): $message';
}

/// A remote store for ciphertext. Paths are relative to the base directory,
/// for example `vault.json` and `notes/<id>.nikki`.
abstract class BackupBackend {
  /// Identifies where the files go (server, port, user and folder). Upload
  /// records are kept per destination.
  String get destination;

  Future<void> testConnection();

  /// Creates the base directory and its `notes/` subdirectory.
  Future<void> ensureLayout();

  /// Atomic: after it returns, [path] holds exactly [bytes].
  Future<void> put(String path, Uint8List bytes);

  Future<Uint8List> get(String path);

  /// File names (not paths) directly under [dir].
  Future<List<String>> list(String dir);

  Future<void> close();
}
