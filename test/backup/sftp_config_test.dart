import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/backup/sftp_config.dart';
import 'package:nikki/vault/secret_store.dart';

void main() {
  test('defaults', () {
    const c = SftpConfig(host: 'h', username: 'u', password: 'p');
    expect(c.port, 23);
    expect(c.baseDir, 'nikki');
    expect(c.hostKeyFingerprint, isNull);
  });

  test('json round trip', () {
    const c = SftpConfig(
      host: 'h',
      username: 'u',
      password: 'p',
      port: 22,
      baseDir: '/x',
      hostKeyFingerprint: 'SHA256:abc',
    );
    final back = SftpConfig.fromJson(c.toJson());
    expect(back.host, 'h');
    expect(back.username, 'u');
    expect(back.password, 'p');
    expect(back.port, 22);
    expect(back.baseDir, '/x');
    expect(back.hostKeyFingerprint, 'SHA256:abc');
  });

  test('toString hides password', () {
    const c = SftpConfig(host: 'h', username: 'u', password: 'secret-pw');
    expect(c.toString(), isNot(contains('secret-pw')));
  });

  test('copyWith', () {
    const c = SftpConfig(host: 'h', username: 'u', password: 'p');
    final d = c.copyWith(hostKeyFingerprint: 'SHA256:z', port: 2222);
    expect(d.hostKeyFingerprint, 'SHA256:z');
    expect(d.port, 2222);
    expect(d.host, 'h');
  });

  test('store save/load/clear', () async {
    final mem = MemorySecretStore();
    final store = SftpConfigStore(mem);
    expect(await store.load(), isNull);
    await store.save(const SftpConfig(host: 'h', username: 'u', password: 'p'));
    expect(await mem.read('nikki.sftp_config'), isNotNull);
    final loaded = await store.load();
    expect(loaded!.password, 'p');
    await store.clear();
    expect(await store.load(), isNull);
  });
}
