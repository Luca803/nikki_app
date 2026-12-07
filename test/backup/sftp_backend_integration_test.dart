@Tags(['integration'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/backup/backup_backend.dart';
import 'package:nikki/backup/sftp_backend.dart';
import 'package:nikki/backup/sftp_config.dart';

void main() {
  final env = Platform.environment;
  final host = env['NIKKI_SFTP_HOST'];
  final user = env['NIKKI_SFTP_USER'];
  final pass = env['NIKKI_SFTP_PASS'];
  final port = int.tryParse(env['NIKKI_SFTP_PORT'] ?? '') ?? 23;
  final skip = (host == null || user == null || pass == null)
      ? 'set NIKKI_SFTP_* to run'
      : null;
  final baseDir = 'nikki-test-${DateTime.now().millisecondsSinceEpoch}';

  SftpConfig cfg({String? password, String? fp}) => SftpConfig(
    host: host ?? '',
    username: user ?? '',
    password: password ?? pass ?? '',
    port: port,
    baseDir: baseDir,
    hostKeyFingerprint: fp,
  );

  Uint8List b(String s) => Uint8List.fromList(utf8.encode(s));

  test('ensureLayout, put/get, overwrite, list', () async {
    String? fp;
    final be = await SftpBackend.connect(
      cfg(),
      onFirstFingerprint: (f) async => fp = f,
    );
    try {
      expect(fp, startsWith('SHA256:'));
      await be.testConnection();
      await be.ensureLayout();
      await be.ensureLayout();
      expect(await be.list('notes'), isEmpty);
      await be.put('notes/a.nikki', b('one'));
      await be.put('notes/a.nikki', b('two'));
      expect(utf8.decode(await be.get('notes/a.nikki')), 'two');
      expect(await be.list('notes'), ['a.nikki']);
      await expectLater(
        be.get('notes/missing.nikki'),
        throwsA(
          isA<BackupException>().having(
            (e) => e.kind,
            'kind',
            BackupErrorKind.notFound,
          ),
        ),
      );
    } finally {
      await be.close();
    }
  }, skip: skip);

  test('wrong password -> auth', () async {
    await expectLater(
      SftpBackend.connect(
        cfg(password: 'definitely-wrong'),
        onFirstFingerprint: (_) async {},
      ),
      throwsA(
        isA<BackupException>().having(
          (e) => e.kind,
          'kind',
          BackupErrorKind.auth,
        ),
      ),
    );
  }, skip: skip);

  test('wrong pinned fingerprint -> hostKeyMismatch', () async {
    await expectLater(
      SftpBackend.connect(
        cfg(fp: 'SHA256:wrong'),
        onFirstFingerprint: (_) async {},
      ),
      throwsA(
        isA<BackupException>().having(
          (e) => e.kind,
          'kind',
          BackupErrorKind.hostKeyMismatch,
        ),
      ),
    );
  }, skip: skip);
}
