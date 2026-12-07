import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/backup/backup_backend.dart';
import 'package:nikki/backup/sftp_backend.dart';

void main() {
  BackupErrorKind k(Object e, {bool mismatch = false}) =>
      mapSftpError(e, hostKeyMismatch: mismatch).kind;

  test('auth failure -> auth', () {
    expect(k(SSHAuthFailError('bad pw hunter2')), BackupErrorKind.auth);
    expect(
      mapSftpError(SSHAuthFailError('bad pw hunter2')).message,
      isNot(contains('hunter2')),
    );
  });

  test('auth abort -> network', () {
    expect(
      k(SSHAuthAbortError('Connection closed before authentication')),
      BackupErrorKind.network,
    );
  });

  test('connection drops -> network', () {
    expect(
      k(SSHSocketError(const SocketException('x'))),
      BackupErrorKind.network,
    );
    expect(k(SftpAbortError('SFTP channel closed')), BackupErrorKind.network);
    expect(k(SSHStateError('closed')), BackupErrorKind.network);
    expect(k(const SocketException('x')), BackupErrorKind.network);
    expect(k(TimeoutException('t')), BackupErrorKind.network);
  });

  test('no such file -> notFound', () {
    expect(
      k(SftpStatusError(SftpStatusCode.noSuchFile, 'nope')),
      BackupErrorKind.notFound,
    );
  });

  test('host key mismatch has priority', () {
    expect(
      k(SSHAuthAbortError('x'), mismatch: true),
      BackupErrorKind.hostKeyMismatch,
    );
  });

  test('anything else -> other', () {
    expect(k(StateError('x')), BackupErrorKind.other);
    expect(
      k(SftpStatusError(SftpStatusCode.permissionDenied, 'denied')),
      BackupErrorKind.other,
    );
  });

  test('host key mismatch carries the fingerprint the server presented', () {
    final e = mapSftpError(
      StateError('closed'),
      hostKeyMismatch: true,
      presentedFingerprint: 'SHA256:new',
    );
    expect(e.kind, BackupErrorKind.hostKeyMismatch);
    expect(e.presentedFingerprint, 'SHA256:new');
  });
}
