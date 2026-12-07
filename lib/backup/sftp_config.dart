import 'dart:convert';

import '../vault/secret_store.dart';

/// Connection settings for the SFTP backup target. Stored only in a
/// [SecretStore] because it contains the password.
class SftpConfig {
  const SftpConfig({
    required this.host,
    required this.username,
    required this.password,
    this.port = 23,
    this.baseDir = 'nikki',
    this.hostKeyFingerprint,
  });

  final String host;
  final String username;
  final String password;
  final int port;

  /// Relative to the SFTP login directory, or absolute with a leading slash.
  final String baseDir;

  /// `SHA256:<base64>` as passed by dartssh2 (matches `ssh-keygen -l`).
  final String? hostKeyFingerprint;

  /// The backup destination: server, port, user and folder, no secrets.
  String get destination => 'sftp://$username@$host:$port/$baseDir';

  SftpConfig copyWith({
    String? host,
    String? username,
    String? password,
    int? port,
    String? baseDir,
    String? hostKeyFingerprint,
  }) => SftpConfig(
    host: host ?? this.host,
    username: username ?? this.username,
    password: password ?? this.password,
    port: port ?? this.port,
    baseDir: baseDir ?? this.baseDir,
    hostKeyFingerprint: hostKeyFingerprint ?? this.hostKeyFingerprint,
  );

  Map<String, Object?> toJson() => {
    'host': host,
    'username': username,
    'password': password,
    'port': port,
    'baseDir': baseDir,
    'hostKeyFingerprint': hostKeyFingerprint,
  };

  factory SftpConfig.fromJson(Map<String, Object?> j) => SftpConfig(
    host: j['host'] as String,
    username: j['username'] as String,
    password: j['password'] as String,
    port: (j['port'] as int?) ?? 23,
    baseDir: (j['baseDir'] as String?) ?? 'nikki',
    hostKeyFingerprint: j['hostKeyFingerprint'] as String?,
  );

  @override
  String toString() =>
      'SftpConfig(host: $host, port: $port, username: $username, '
      'baseDir: $baseDir, hostKeyFingerprint: $hostKeyFingerprint)';
}

class SftpConfigStore {
  SftpConfigStore(this._store);

  static const key = 'nikki.sftp_config';
  final SecretStore _store;

  Future<SftpConfig?> load() async {
    final raw = await _store.read(key);
    if (raw == null) return null;
    return SftpConfig.fromJson(
      Map<String, Object?>.from(jsonDecode(raw) as Map),
    );
  }

  Future<void> save(SftpConfig c) => _store.write(key, jsonEncode(c.toJson()));

  Future<void> clear() => _store.delete(key);
}
