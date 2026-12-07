import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/backup/backup_backend.dart';
import 'package:nikki/backup/sftp_backend.dart';

void main() {
  test('an operation that never completes fails as network after the '
      'timeout and closes the connection', () {
    fakeAsync((async) {
      var closed = 0;
      Object? error;
      sftpOperation<void>(
        () => Completer<void>().future,
        timeout: const Duration(seconds: 20),
        onTimeout: () => closed++,
      ).then<void>(
        (_) {},
        onError: (Object e) {
          error = e;
        },
      );
      async.elapse(const Duration(seconds: 19));
      expect(error, isNull);
      expect(closed, 0);
      async.elapse(const Duration(seconds: 2));
      expect(
        error,
        isA<BackupException>().having(
          (e) => e.kind,
          'kind',
          BackupErrorKind.network,
        ),
      );
      expect(closed, 1);
    });
  });

  test('a fast operation returns its value; errors are mapped', () async {
    final v = await sftpOperation(
      () async => 42,
      timeout: const Duration(seconds: 1),
      onTimeout: () => fail('no timeout expected'),
    );
    expect(v, 42);
    await expectLater(
      sftpOperation<void>(
        () async => throw const BackupException(BackupErrorKind.auth, 'x'),
        timeout: const Duration(seconds: 1),
        onTimeout: () => fail('no timeout expected'),
      ),
      throwsA(isA<BackupException>()),
    );
  });

  test('put timeout grows with the payload size', () {
    expect(putTimeout(0), const Duration(seconds: 60));
    expect(putTimeout(16 * 1024 * 30), const Duration(seconds: 90));
  });
}
