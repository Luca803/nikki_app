import 'dart:typed_data';

import 'package:nikki/backup/backup_backend.dart';

/// In-memory [BackupBackend] for tests.
class MemoryBackend implements BackupBackend {
  MemoryBackend({this.destination = 'memory'});

  @override
  final String destination;

  final Map<String, Uint8List> files = {};
  int putCount = 0;
  bool closed = false;
  int? _failAt;

  /// Optional hook awaited at the start of every put.
  Future<void> Function()? onPut;

  /// The [n]-th put from now (1-based) throws a network [BackupException].
  void failOnPut(int n) => _failAt = putCount + n;

  @override
  Future<void> testConnection() async {}

  @override
  Future<void> ensureLayout() async {}

  @override
  Future<void> put(String path, Uint8List bytes) async {
    await onPut?.call();
    putCount++;
    if (_failAt == putCount) {
      _failAt = null;
      throw const BackupException(BackupErrorKind.network, 'simulated');
    }
    files[path] = Uint8List.fromList(bytes);
  }

  /// Optional hook awaited at the start of every get.
  Future<void> Function(String path)? onGet;

  @override
  Future<Uint8List> get(String path) async {
    await onGet?.call(path);
    final f = files[path];
    if (f == null) {
      throw BackupException(BackupErrorKind.notFound, 'missing $path');
    }
    return Uint8List.fromList(f);
  }

  @override
  Future<List<String>> list(String dir) async {
    final prefix = '$dir/';
    return files.keys
        .where(
          (k) =>
              k.startsWith(prefix) && !k.substring(prefix.length).contains('/'),
        )
        .map((k) => k.substring(prefix.length))
        .toList();
  }

  @override
  Future<void> close() async => closed = true;
}
