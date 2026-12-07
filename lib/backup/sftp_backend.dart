import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import '../crypto/random.dart';
import 'backup_backend.dart';
import 'sftp_config.dart';

/// [BackupBackend] over SFTP (Hetzner Storage Box).
///
/// Host key fingerprint: dartssh2 4.3 passes `onVerifyHostKey` a precomputed
/// OpenSSH-style fingerprint (UTF-8 bytes of `SHA256:<base64>`); we use that
/// string verbatim, so it matches `ssh-keygen -l`.
class SftpBackend implements BackupBackend {
  SftpBackend._(this._client, this._sftp, String baseDir, this.destination)
    : _base = baseDir.endsWith('/') && baseDir.length > 1
          ? baseDir.substring(0, baseDir.length - 1)
          : baseDir;

  static const _timeout = Duration(seconds: 15);

  final SSHClient _client;
  final SftpClient _sftp;
  final String _base;

  @override
  final String destination;

  static Future<SftpBackend> connect(
    SftpConfig config, {
    required Future<void> Function(String fingerprint) onFirstFingerprint,
  }) async {
    SSHSocket? socket;
    SSHClient? client;
    var mismatch = false;
    String? firstFingerprint;
    String? presented;
    try {
      socket = await SSHSocket.connect(
        config.host,
        config.port,
        timeout: _timeout,
      );
      client = SSHClient(
        socket,
        username: config.username,
        onPasswordRequest: () => config.password,
        onVerifyHostKey: (type, fp) {
          final fingerprint = utf8.decode(fp, allowMalformed: true);
          presented = fingerprint;
          final pinned = config.hostKeyFingerprint;
          if (pinned == null) {
            firstFingerprint = fingerprint;
            return true;
          }
          if (pinned == fingerprint) return true;
          mismatch = true;
          return false;
        },
      );
      await client.authenticated.timeout(_timeout);
      final sftp = await client.sftp().timeout(_timeout);
      if (firstFingerprint != null) {
        await onFirstFingerprint(firstFingerprint!);
      }
      return SftpBackend._(client, sftp, config.baseDir, config.destination);
    } catch (e) {
      client?.close();
      unawaited(socket?.close());
      throw mapSftpError(
        e,
        hostKeyMismatch: mismatch,
        presentedFingerprint: presented,
      );
    }
  }

  /// Limit for every operation except [put] and [get].
  static const _opTimeout = Duration(seconds: 20);

  /// Runs [f] with a timeout ([_opTimeout] by default). A half-open
  /// connection never answers, so on a timeout the client is closed and the
  /// operation fails as a network error.
  Future<T> _guard<T>(Future<T> Function() f, {Duration? timeout}) =>
      sftpOperation(f, timeout: timeout ?? _opTimeout, onTimeout: close);

  String _p(String path) => path.isEmpty ? _base : '$_base/$path';

  bool _isNoSuchFile(Object e) =>
      e is SftpStatusError && e.code == SftpStatusCode.noSuchFile;

  @override
  Future<void> testConnection() => _guard(() async {
    try {
      await _sftp.stat(_base);
    } catch (e) {
      // The base dir may not exist yet; the login dir must.
      if (!_isNoSuchFile(e)) rethrow;
      await _sftp.stat('.');
    }
  });

  Future<void> _mkdirIfMissing(String path) async {
    try {
      await _sftp.mkdir(path);
    } catch (e) {
      try {
        final st = await _sftp.stat(path);
        if (st.isDirectory) return;
      } catch (_) {}
      rethrow;
    }
  }

  @override
  Future<void> ensureLayout() => _guard(() async {
    await _mkdirIfMissing(_base);
    await _mkdirIfMissing(_p('notes'));
  });

  @override
  Future<void> put(String path, Uint8List bytes) =>
      _guard(() => _put(path, bytes), timeout: putTimeout(bytes.length));

  Future<void> _put(String path, Uint8List bytes) async {
    final target = _p(path);
    final hex = randomBytes(8)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final tmp = '$target.$hex.tmp';
    try {
      final f = await _sftp.open(
        tmp,
        mode:
            SftpFileOpenMode.create |
            SftpFileOpenMode.truncate |
            SftpFileOpenMode.write,
      );
      try {
        await f.writeBytes(bytes);
      } finally {
        await f.close();
      }
      var exists = true;
      try {
        await _sftp.stat(target);
      } catch (e) {
        if (!_isNoSuchFile(e)) rethrow;
        exists = false;
      }
      if (exists) await _sftp.remove(target);
      await _sftp.rename(tmp, target);
    } catch (e) {
      try {
        await _sftp.remove(tmp);
      } catch (_) {}
      rethrow;
    }
  }

  @override
  Future<Uint8List> get(String path) => _guard(() async {
    final f = await _sftp.open(_p(path));
    try {
      return await f.readBytes();
    } finally {
      await f.close();
    }
  }, timeout: _getTimeout);

  static const _getTimeout = Duration(seconds: 60);

  @override
  Future<List<String>> list(String dir) => _guard(() async {
    try {
      final entries = await _sftp.listdir(_p(dir));
      return [
        for (final e in entries)
          if (e.filename != '.' &&
              e.filename != '..' &&
              !e.filename.endsWith('.tmp'))
            e.filename,
      ];
    } catch (e) {
      if (_isNoSuchFile(e)) return <String>[];
      rethrow;
    }
  });

  @override
  Future<void> close() async {
    _sftp.close();
    _client.close();
  }
}

/// Time allowed for one [SftpBackend.put] of [length] bytes: 60 s plus one
/// second per 16 KiB, so a very long note on a slow uplink still fits.
Duration putTimeout(int length) =>
    Duration(seconds: 60 + length ~/ (16 * 1024));

/// Runs [op], mapping its errors with [mapSftpError]. If it takes longer
/// than [timeout], calls [onTimeout] (which should close the connection) and
/// throws a network [BackupException].
Future<T> sftpOperation<T>(
  Future<T> Function() op, {
  required Duration timeout,
  required void Function() onTimeout,
}) async {
  try {
    return await Future.sync(op).timeout(timeout);
  } on TimeoutException {
    try {
      onTimeout();
    } catch (_) {}
    throw const BackupException(
      BackupErrorKind.network,
      'The server stopped responding',
    );
  } catch (e) {
    throw mapSftpError(e);
  }
}

/// Maps dartssh2 / dart:io errors to [BackupException]. Messages never include
/// credentials. [hostKeyMismatch] takes priority over everything else and
/// carries [presentedFingerprint].
BackupException mapSftpError(
  Object e, {
  bool hostKeyMismatch = false,
  String? presentedFingerprint,
}) {
  if (hostKeyMismatch) {
    return BackupException(
      BackupErrorKind.hostKeyMismatch,
      'Server host key changed',
      presentedFingerprint: presentedFingerprint,
    );
  }
  if (e is BackupException) return e;
  if (e is SSHAuthFailError) {
    return const BackupException(BackupErrorKind.auth, 'Authentication failed');
  }
  if (e is SSHAuthAbortError) {
    return const BackupException(
      BackupErrorKind.network,
      'Connection lost during authentication',
    );
  }
  if (e is TimeoutException) {
    return const BackupException(
      BackupErrorKind.network,
      'Connection timed out',
    );
  }
  if (e is SSHSocketError ||
      e is SftpAbortError ||
      e is SSHStateError ||
      e is SocketException) {
    return BackupException(BackupErrorKind.network, e.toString());
  }
  if (e is SftpStatusError && e.code == SftpStatusCode.noSuchFile) {
    return BackupException(BackupErrorKind.notFound, e.message);
  }
  return BackupException(BackupErrorKind.other, e.toString());
}
