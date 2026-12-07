import 'dart:convert';
import 'dart:typed_data';

import '../crypto/kdf.dart';

/// Contents of the local `<root>/vault.json`. Never leaves the device.
class LocalVault {
  LocalVault({
    this.version = 1,
    required this.kdf,
    required this.saltPin,
    required this.pinWrap,
    required this.recoveryWrap,
    required this.phraseWrap,
  });

  final int version;
  final KdfParams kdf;

  /// 16-byte Argon2id salt for the PIN.
  final Uint8List saltPin;

  /// seal(PK, DEK, 'nikki-wrap:pin').
  final Uint8List pinWrap;

  /// seal(RK, DEK, 'nikki-wrap:recovery'). Also stored remotely.
  final Uint8List recoveryWrap;

  /// seal(DEK, entropy, 'nikki-wrap:phrase').
  final Uint8List phraseWrap;

  Map<String, dynamic> toJson() => {
    'version': version,
    'kdf': kdf.toJson(),
    'saltPin': base64.encode(saltPin),
    'pinWrap': base64.encode(pinWrap),
    'recoveryWrap': base64.encode(recoveryWrap),
    'phraseWrap': base64.encode(phraseWrap),
  };

  factory LocalVault.fromJson(Map<String, dynamic> json) => LocalVault(
    version: json['version'] as int,
    kdf: KdfParams.fromJson(json['kdf'] as Map),
    saltPin: base64.decode(json['saltPin'] as String),
    pinWrap: base64.decode(json['pinWrap'] as String),
    recoveryWrap: base64.decode(json['recoveryWrap'] as String),
    phraseWrap: base64.decode(json['phraseWrap'] as String),
  );
}

/// Contents of the remote `<baseDir>/vault.json`: only the recovery wrap.
class RemoteVault {
  RemoteVault({this.version = 1, required this.recoveryWrap});

  final int version;
  final Uint8List recoveryWrap;

  /// JSON with exactly the keys `version` and `recoveryWrap`, in that order.
  String toJsonString() => jsonEncode({
    'version': version,
    'recoveryWrap': base64.encode(recoveryWrap),
  });

  /// Parses [toJsonString] output. Throws [FormatException] on bad input.
  static RemoteVault parse(String source) {
    final Object? json;
    try {
      json = jsonDecode(source);
    } on FormatException {
      throw const FormatException('remote vault.json is not valid JSON');
    }
    if (json is! Map) {
      throw const FormatException('remote vault.json is not an object');
    }
    final version = json['version'];
    final wrap = json['recoveryWrap'];
    if (version is! int || wrap is! String) {
      throw const FormatException('remote vault.json is missing fields');
    }
    return RemoteVault(version: version, recoveryWrap: base64.decode(wrap));
  }
}
