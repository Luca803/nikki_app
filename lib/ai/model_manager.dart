import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../util/atomic_file.dart';
import 'model_spec.dart';

enum ModelState { absent, downloading, verifying, ready, error }

/// Values of [ModelStatus.errorKind].
abstract final class ModelError {
  /// Wi-Fi only was asked and there is no Wi-Fi.
  static const noWifi = 'noWifi';

  /// The download failed; what arrived is kept and can be resumed.
  static const network = 'network';

  /// A file does not match its pinned size or SHA-256; it was deleted.
  static const corrupt = 'corrupt';

  /// A file could not be read or written.
  static const storage = 'storage';
}

class ModelStatus {
  const ModelStatus(this.state, {this.progress, this.errorKind});

  final ModelState state;

  /// From 0 to 1, while downloading.
  final double? progress;

  /// One of [ModelError], when [state] is [ModelState.error].
  final String? errorKind;
}

/// Downloads, verifies and deletes the files of [spec] under
/// `root/models/`. The download is the only network request: it runs only
/// when [download] is called, to the URLs of [spec], and nothing personal is
/// sent. No method throws; failures are reported in [status].
///
/// `manifest.json` is written after every file has matched its SHA-256, so its
/// presence means a complete download.
class ModelManager {
  ModelManager({
    required this.root,
    required this.spec,
    HttpClient Function()? httpClient,
    Future<bool> Function()? isOnWifi,
    @visibleForTesting this.allowLoopbackHttp = false,
  }) : _httpClient = httpClient ?? HttpClient.new,
       _isOnWifi = isOnWifi ?? _connectivityWifi;

  static const _manifestName = 'manifest.json';
  static const _partSuffix = '.part';
  static const _maxRedirects = 5;
  static const _timeout = Duration(seconds: 60);

  final Directory root;
  final ModelSpec spec;

  /// Lets tests serve the files over plain http from a loopback address.
  /// Otherwise every URL, redirects included, must be https.
  final bool allowLoopbackHttp;

  final HttpClient Function() _httpClient;
  final Future<bool> Function() _isOnWifi;

  final _status = StreamController<ModelStatus>.broadcast();
  ModelStatus _current = const ModelStatus(ModelState.absent);

  /// Bumped by [cancel].
  int _cancellations = 0;

  /// The client of the running download, closed by [cancel].
  HttpClient? _client;

  Future<void>? _download;
  int _downloadCancellations = 0;

  /// Completes when the last queued operation is done.
  Future<void> _lastOperation = Future.value();

  Stream<ModelStatus> get status => _status.stream;

  ModelStatus get current => _current;

  Directory get modelDir => Directory(
    [root.path, 'models', spec.dirName].join(Platform.pathSeparator),
  );

  File _file(String name) =>
      File('${modelDir.path}${Platform.pathSeparator}$name');

  /// Checks the files on disk. Sizes and mtimes equal to the manifest's mean
  /// ready; any difference re-hashes the files, and if one does not match they
  /// are all deleted. Without a manifest the model is absent.
  Future<void> refresh() => _enqueue(() async {
    try {
      final manifest = _file(_manifestName);
      if (!await manifest.exists()) {
        _set(ModelState.absent);
        return;
      }
      if (await _matchesManifest()) {
        _set(ModelState.ready);
        return;
      }
      _set(ModelState.verifying);
      for (final file in spec.files) {
        if (!await _matchesHash(_file(file.name), file)) {
          await _deleteDir();
          _fail(ModelError.corrupt);
          return;
        }
      }
      await _writeManifest();
      _set(ModelState.ready);
    } on FileSystemException {
      _fail(ModelError.storage);
    }
  });

  /// Downloads the missing files, resuming partial ones, and verifies them.
  /// With [wifiOnly] nothing is requested unless on Wi-Fi. While a download is
  /// running, returns that one.
  Future<void> download({required bool wifiOnly}) {
    final running = _download;
    if (running != null && _downloadCancellations == _cancellations) {
      return running;
    }
    final cancellations = _cancellations;
    _downloadCancellations = cancellations;
    late final Future<void> result;
    result = _enqueue(() => _run(wifiOnly, cancellations)).whenComplete(() {
      if (identical(_download, result)) _download = null;
    });
    return _download = result;
  }

  /// Stops the running download, keeping the partial file for a later one.
  void cancel() {
    _cancellations++;
    _client?.close(force: true);
  }

  /// Cancels any download and removes the model files. What was computed with
  /// the model (the semantic index) is the caller's to delete.
  Future<void> delete() {
    cancel();
    return _enqueue(() async {
      try {
        await _deleteDir();
        _set(ModelState.absent);
      } on FileSystemException {
        _fail(ModelError.storage);
      }
    });
  }

  Future<void> _run(bool wifiOnly, int cancellations) async {
    bool cancelled() => cancellations != _cancellations;
    void checkCancelled() {
      if (cancelled()) throw const _Cancelled();
    }

    HttpClient? client;
    try {
      checkCancelled();
      if (await _matchesManifest()) {
        _set(ModelState.ready);
        return;
      }
      if (wifiOnly && !await _onWifi()) throw const _Failure(ModelError.noWifi);
      checkCancelled();
      await modelDir.create(recursive: true);
      // Gone until every file has been verified again.
      if (await _file(_manifestName).exists()) {
        await _file(_manifestName).delete();
      }

      final total = spec.files.fold(0, (sum, file) => sum + file.size);
      var done = 0;
      _progress(0);
      for (final file in spec.files) {
        checkCancelled();
        final target = _file(file.name);
        if (await target.exists()) {
          _set(ModelState.verifying);
          if (await _matchesHash(target, file, check: checkCancelled)) {
            done += file.size;
            _progress(done / total);
            continue;
          }
          await target.delete();
        }
        final part = _file('${file.name}$_partSuffix');
        var have = await part.exists() ? await part.length() : 0;
        if (have > file.size) {
          await part.delete();
          have = 0;
        }
        _progress((done + have) / total);
        if (have < file.size) {
          if (wifiOnly && !await _onWifi()) {
            throw const _Failure(ModelError.noWifi);
          }
          checkCancelled();
          if (client == null) {
            client = _httpClient()
              ..autoUncompress = false
              ..connectionTimeout = _timeout;
            _client = client;
          }
          await _fetch(
            client,
            file,
            part,
            have,
            check: checkCancelled,
            onBytes: (received) => _progress((done + received) / total),
          );
        }
        _set(ModelState.verifying);
        if (!await _matchesHash(part, file, check: checkCancelled)) {
          await part.delete();
          throw const _Failure(ModelError.corrupt);
        }
        await part.rename(target.path);
        done += file.size;
        _progress(done / total);
      }
      checkCancelled();
      await _writeManifest();
      _set(ModelState.ready);
    } catch (error) {
      // A cancelled request fails in whatever way the closed client makes it.
      if (cancelled()) {
        _set(ModelState.absent);
      } else if (error is _Failure) {
        _fail(error.kind);
      } else if (error is FileSystemException) {
        _fail(ModelError.storage);
      } else {
        _fail(ModelError.network);
      }
    } finally {
      client?.close(force: true);
      _client = null;
    }
  }

  /// Appends to [part], which holds [have] bytes, the rest of [file]. Returns
  /// only when [part] has the pinned length.
  Future<void> _fetch(
    HttpClient client,
    ModelFile file,
    File part,
    int have, {
    required void Function() check,
    required void Function(int received) onBytes,
  }) async {
    final response = await _get(client, file.url, have, check);
    final resumed =
        have > 0 &&
        response.statusCode == HttpStatus.partialContent &&
        (response.headers
                .value(HttpHeaders.contentRangeHeader)
                ?.startsWith('bytes $have-') ??
            false);
    if (!resumed && response.statusCode != HttpStatus.ok) {
      // A partial file the server cannot continue would fail for ever.
      if (have > 0 && await part.exists()) await part.delete();
      throw const _Failure(ModelError.network);
    }
    var received = resumed ? have : 0;
    final out = await part.open(
      mode: resumed ? FileMode.append : FileMode.write,
    );
    var tooLong = false;
    try {
      await for (final chunk in response.timeout(_timeout)) {
        check();
        if (received + chunk.length > file.size) {
          tooLong = true;
          break;
        }
        await out.writeFrom(chunk);
        received += chunk.length;
        onBytes(received);
      }
      await out.flush();
    } finally {
      await out.close();
    }
    if (tooLong) {
      await part.delete();
      throw const _Failure(ModelError.corrupt);
    }
    if (received < file.size) throw const _Failure(ModelError.network);
  }

  /// GET of [url] from byte [offset], following redirects by hand so that each
  /// hop is checked.
  Future<HttpClientResponse> _get(
    HttpClient client,
    Uri url,
    int offset,
    void Function() check,
  ) async {
    var target = url;
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      if (!_allowed(target)) break;
      check();
      final request = await client.getUrl(target).timeout(_timeout);
      request.followRedirects = false;
      // The pinned sizes and ranges are those of the plain bytes.
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      if (offset > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
      }
      final response = await request.close().timeout(_timeout);
      if (!const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
        return response;
      }
      final location = response.headers.value(HttpHeaders.locationHeader);
      await response.drain<void>().timeout(_timeout);
      if (location == null) break;
      target = target.resolve(location);
    }
    throw const _Failure(ModelError.network);
  }

  bool _allowed(Uri url) {
    if (url.scheme == 'https') return true;
    return allowLoopbackHttp &&
        url.scheme == 'http' &&
        (InternetAddress.tryParse(url.host)?.isLoopback ?? false);
  }

  Future<bool> _onWifi() async {
    try {
      return await _isOnWifi();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _connectivityWifi() async =>
      (await Connectivity().checkConnectivity()).contains(
        ConnectivityResult.wifi,
      );

  Future<bool> _matchesHash(
    File file,
    ModelFile expected, {
    void Function()? check,
  }) async {
    if (!await file.exists() || await file.length() != expected.size) {
      return false;
    }
    final bytes = file.openRead().map((chunk) {
      check?.call();
      return chunk;
    });
    return (await sha256.bind(bytes).first).toString() == expected.sha256;
  }

  /// Whether every file has the size and mtime recorded when it was verified.
  Future<bool> _matchesManifest() async {
    try {
      final manifest = jsonDecode(await _file(_manifestName).readAsString());
      if (manifest case {'id': final id, 'files': final Map<String, dynamic> m}
          when id == spec.id) {
        for (final file in spec.files) {
          final stat = await _file(file.name).stat();
          final entry = m[file.name];
          if (stat.type != FileSystemEntityType.file ||
              stat.size != file.size ||
              entry is! Map ||
              entry['size'] != file.size ||
              entry['sha256'] != file.sha256 ||
              entry['mtime'] != stat.modified.millisecondsSinceEpoch) {
            return false;
          }
        }
        return true;
      }
      return false;
    } on FileSystemException {
      return false;
    } on FormatException {
      return false;
    }
  }

  Future<void> _writeManifest() async {
    final files = <String, Object>{};
    for (final file in spec.files) {
      final stat = await _file(file.name).stat();
      files[file.name] = {
        'size': file.size,
        'mtime': stat.modified.millisecondsSinceEpoch,
        'sha256': file.sha256,
      };
    }
    await writeAtomic(
      _file(_manifestName),
      utf8.encode(jsonEncode({'id': spec.id, 'files': files})),
    );
  }

  Future<void> _deleteDir() async {
    if (await modelDir.exists()) await modelDir.delete(recursive: true);
  }

  void _set(ModelState state) => _emit(ModelStatus(state));

  void _fail(String kind) =>
      _emit(ModelStatus(ModelState.error, errorKind: kind));

  /// Reports download progress, skipping steps too small to show.
  void _progress(double progress) {
    final last = _current.state == ModelState.downloading
        ? _current.progress
        : null;
    if (last != null && progress < 1 && progress - last < 0.005) return;
    _emit(ModelStatus(ModelState.downloading, progress: progress));
  }

  void _emit(ModelStatus status) {
    _current = status;
    _status.add(status);
  }

  /// Runs operations on the files one at a time, in call order.
  Future<void> _enqueue(Future<void> Function() operation) {
    final result = _lastOperation.then((_) => operation());
    _lastOperation = result.catchError((Object _) {});
    return result;
  }
}

class _Failure implements Exception {
  const _Failure(this.kind);

  final String kind;
}

class _Cancelled implements Exception {
  const _Cancelled();
}
