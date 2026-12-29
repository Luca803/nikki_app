import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ai/model_manager.dart';
import 'package:nikki/ai/model_spec.dart';

/// Invented model files.
final _contents = <String, Uint8List>{
  'model.onnx': _bytes(3000, 1),
  'model.onnx_data': _bytes(200000, 7),
  'tokenizer.json': _bytes(5000, 13),
};

Uint8List _bytes(int length, int seed) => Uint8List.fromList(
  List.generate(length, (i) => (i * 31 + seed + i ~/ 251) & 0xff),
);

/// A loopback server for [_contents], with switches to misbehave.
class _Server {
  _Server._(this._server) {
    _server.listen((request) => _handle(request).catchError((Object _) {}));
  }

  static Future<_Server> start() async =>
      _Server._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;

  /// Path and Range header of every request.
  final requests = <({String path, String? range})>[];

  final served = <String, Uint8List>{..._contents};

  /// Drop the connection after half of this file, once.
  String? interrupt;

  /// Send half of this file and then nothing, once.
  String? stall;

  bool ignoreRange = false;

  /// Path to Location of a 302 answer.
  final redirects = <String, String>{};

  String url(String path) => 'http://127.0.0.1:${_server.port}/$path';

  Future<void> close() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path.substring(1);
    final range = request.headers.value(HttpHeaders.rangeHeader);
    requests.add((path: path, range: range));
    final response = request.response;
    final location = redirects[path];
    if (location != null) {
      response.statusCode = HttpStatus.found;
      response.headers.set(HttpHeaders.locationHeader, location);
      await response.close();
      return;
    }
    final body = served[path.split('/').last];
    if (body == null) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    var start = 0;
    if (range != null && !ignoreRange) {
      start = int.parse(RegExp(r'^bytes=(\d+)-$').firstMatch(range)!.group(1)!);
      response.statusCode = HttpStatus.partialContent;
      response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-${body.length - 1}/${body.length}',
      );
    }
    final rest = Uint8List.sublistView(body, start);
    response.contentLength = rest.length;
    final half = Uint8List.sublistView(rest, 0, rest.length ~/ 2);
    if (interrupt == path) {
      interrupt = null;
      final socket = await response.detachSocket();
      socket.add(half);
      await socket.flush();
      socket.destroy();
      return;
    }
    if (stall == path) {
      stall = null;
      response.bufferOutput = false;
      response.add(half);
      await response.flush();
      return;
    }
    response.add(rest);
    await response.close();
  }
}

void main() {
  late _Server server;
  late Directory root;
  late List<ModelStatus> seen;

  setUp(() async {
    server = await _Server.start();
    root = await Directory.systemTemp.createTemp('model_manager_test');
  });

  tearDown(() async {
    await server.close();
    await root.delete(recursive: true);
  });

  ModelSpec spec() => ModelSpec(
    id: 'test-model-v1',
    dims: 4,
    files: [
      for (final entry in _contents.entries)
        ModelFile(
          name: entry.key,
          url: server.url(entry.key),
          size: entry.value.length,
          sha256: sha256.convert(entry.value).toString(),
        ),
    ],
  );

  ModelManager manager({
    bool allowLoopbackHttp = true,
    bool onWifi = true,
    HttpClient Function()? httpClient,
  }) {
    final result = ModelManager(
      root: root,
      spec: spec(),
      allowLoopbackHttp: allowLoopbackHttp,
      httpClient: httpClient ?? () => HttpClient()..findProxy = null,
      isOnWifi: () async => onWifi,
    );
    seen = [];
    result.status.listen(seen.add);
    return result;
  }

  File file(ModelManager m, String name) => File('${m.modelDir.path}/$name');

  void expectState(ModelManager m, ModelState state, [String? errorKind]) {
    expect(m.current.state, state);
    expect(m.current.errorKind, errorKind);
  }

  Future<void> expectInstalled(ModelManager m) async {
    expectState(m, ModelState.ready);
    for (final entry in _contents.entries) {
      expect(await file(m, entry.key).readAsBytes(), entry.value);
      expect(await file(m, '${entry.key}.part').exists(), isFalse);
    }
    expect(await file(m, 'manifest.json').exists(), isTrue);
  }

  test('the model directory is under root/models, without the version', () {
    expect(manager().modelDir.path, '${root.path}/models/test-model');
  });

  test('downloads, verifies and becomes ready', () async {
    final m = manager();
    expectState(m, ModelState.absent);

    await m.download(wifiOnly: true);
    await pumpEventQueue();

    await expectInstalled(m);
    final manifest = jsonDecode(
      await file(m, 'manifest.json').readAsString(),
    ) as Map<String, dynamic>;
    expect(manifest['id'], 'test-model-v1');
    final entry = (manifest['files'] as Map)['model.onnx'] as Map;
    expect(entry['size'], 3000);
    expect(
      entry['sha256'],
      sha256.convert(_contents['model.onnx']!).toString(),
    );
    expect(entry['mtime'], isA<int>());

    expect(
      seen.map((s) => s.state),
      containsAllInOrder([
        ModelState.downloading,
        ModelState.verifying,
        ModelState.ready,
      ]),
    );
    final progress = [
      for (final s in seen)
        if (s.state == ModelState.downloading) s.progress!,
    ];
    expect(progress, [...progress]..sort());
    expect(progress.last, 1);
  });

  test('a wrong hash is an error and leaves no file', () async {
    server.served['model.onnx_data'] = _bytes(200000, 99);
    final m = manager();

    await m.download(wifiOnly: false);

    expectState(m, ModelState.error, 'corrupt');
    expect(await file(m, 'model.onnx_data').exists(), isFalse);
    expect(await file(m, 'model.onnx_data.part').exists(), isFalse);
    expect(await file(m, 'manifest.json').exists(), isFalse);
  });

  test('a body longer than the pinned size is rejected', () async {
    server.served['model.onnx'] = _bytes(4000, 1);
    final m = manager();

    await m.download(wifiOnly: false);

    expectState(m, ModelState.error, 'corrupt');
    expect(await file(m, 'model.onnx').exists(), isFalse);
    expect(await file(m, 'model.onnx.part').exists(), isFalse);
  });

  test('an interrupted download resumes with a Range request', () async {
    server.interrupt = 'model.onnx_data';
    final m = manager();

    await m.download(wifiOnly: false);
    expectState(m, ModelState.error, 'network');
    final have = await file(m, 'model.onnx_data.part').length();
    expect(have, greaterThan(0));
    expect(have, lessThan(200000));
    server.requests.clear();

    await m.download(wifiOnly: false);

    await expectInstalled(m);
    expect(server.requests, [
      (path: 'model.onnx_data', range: 'bytes=$have-'),
      (path: 'tokenizer.json', range: null),
    ]);
  });

  test('a server that ignores Range restarts the file', () async {
    server.interrupt = 'model.onnx_data';
    server.ignoreRange = true;
    final m = manager();
    await m.download(wifiOnly: false);

    await m.download(wifiOnly: false);

    await expectInstalled(m);
  });

  test('cancel keeps the partial file for later', () async {
    server.stall = 'model.onnx_data';
    final m = manager();
    final half = Completer<void>();
    m.status.listen((s) {
      if ((s.progress ?? 0) > 0.4 && !half.isCompleted) half.complete();
    });

    final download = m.download(wifiOnly: false);
    await half.future;
    m.cancel();
    await download;

    expectState(m, ModelState.absent);
    expect(await file(m, 'model.onnx_data.part').length(), greaterThan(0));
    await m.download(wifiOnly: false);
    await expectInstalled(m);
  });

  test('cancel right after download starts makes no request', () async {
    final m = manager();

    final download = m.download(wifiOnly: false);
    m.cancel();
    await download;

    expectState(m, ModelState.absent);
    expect(server.requests, isEmpty);
  });

  test('Wi-Fi only without Wi-Fi never touches the network', () async {
    var clients = 0;
    final m = manager(
      onWifi: false,
      httpClient: () {
        clients++;
        return HttpClient();
      },
    );

    await m.download(wifiOnly: true);

    expectState(m, ModelState.error, 'noWifi');
    expect(clients, 0);
    expect(server.requests, isEmpty);
  });

  test('without Wi-Fi only, mobile data is used', () async {
    final m = manager(onWifi: false);
    await m.download(wifiOnly: false);
    await expectInstalled(m);
  });

  test('follows redirects', () async {
    server.redirects['model.onnx'] = '/objects/model.onnx';
    final m = manager();

    await m.download(wifiOnly: false);

    await expectInstalled(m);
    expect(server.requests.map((r) => r.path), contains('objects/model.onnx'));
  });

  test('refuses a redirect to plain http', () async {
    server.redirects['model.onnx'] = 'http://example.invalid/model.onnx';
    final hosts = <String>[];
    final m = manager(
      httpClient: () => HttpClient()
        ..findProxy = (url) {
          hosts.add(url.host);
          return 'DIRECT';
        },
    );

    await m.download(wifiOnly: false);

    expectState(m, ModelState.error, 'network');
    expect(hosts, ['127.0.0.1']);
  });

  test('plain http is refused unless a test allows loopback', () async {
    final m = manager(allowLoopbackHttp: false);

    await m.download(wifiOnly: false);

    expectState(m, ModelState.error, 'network');
    expect(server.requests, isEmpty);
  });

  test('an unwritable directory is a storage error', () async {
    await File('${root.path}/models').writeAsString('in the way');
    final m = manager();

    await m.download(wifiOnly: false);

    expectState(m, ModelState.error, 'storage');
  });

  test('delete removes the model, partial files included', () async {
    final m = manager();
    await m.download(wifiOnly: false);

    await m.delete();

    expectState(m, ModelState.absent);
    expect(await m.modelDir.exists(), isFalse);
  });

  test('delete during a download leaves nothing behind', () async {
    server.stall = 'model.onnx_data';
    final m = manager();
    final download = m.download(wifiOnly: false);

    await m.delete();
    await download;

    expectState(m, ModelState.absent);
    expect(await m.modelDir.exists(), isFalse);
  });

  test('refresh finds nothing, then an installed model', () async {
    final m = manager();
    await m.refresh();
    expectState(m, ModelState.absent);
    await m.download(wifiOnly: false);
    server.requests.clear();

    final next = manager();
    await next.refresh();
    await pumpEventQueue();

    expectState(next, ModelState.ready);
    expect(seen.map((s) => s.state), isNot(contains(ModelState.verifying)));
    expect(server.requests, isEmpty);
  });

  test('refresh: a tampered size is re-hashed and removed', () async {
    final m = manager();
    await m.download(wifiOnly: false);
    await file(m, 'model.onnx').writeAsBytes([0], mode: FileMode.append);
    seen.clear();

    await m.refresh();
    await pumpEventQueue();

    expectState(m, ModelState.error, 'corrupt');
    expect(seen.map((s) => s.state), contains(ModelState.verifying));
    expect(await m.modelDir.exists(), isFalse);
  });

  test('refresh: same size, other bytes and mtime is removed', () async {
    final m = manager();
    await m.download(wifiOnly: false);
    final target = file(m, 'tokenizer.json');
    await target.writeAsBytes(_bytes(5000, 99));
    await target.setLastModified(DateTime(2001));

    await m.refresh();

    expectState(m, ModelState.error, 'corrupt');
    expect(await m.modelDir.exists(), isFalse);
  });

  test('refresh: a missing file is corrupt', () async {
    final m = manager();
    await m.download(wifiOnly: false);
    await file(m, 'tokenizer.json').delete();

    await m.refresh();

    expectState(m, ModelState.error, 'corrupt');
    expect(await m.modelDir.exists(), isFalse);
  });

  test('refresh: a new mtime on good bytes rewrites the manifest', () async {
    final m = manager();
    await m.download(wifiOnly: false);
    await file(m, 'model.onnx').setLastModified(DateTime(2001));

    await m.refresh();
    expectState(m, ModelState.ready);
    await pumpEventQueue();
    seen.clear();
    await m.refresh();
    await pumpEventQueue();

    expectState(m, ModelState.ready);
    expect(seen.map((s) => s.state), isNot(contains(ModelState.verifying)));
  });

  test('files without a manifest are verified, not fetched again', () async {
    final m = manager();
    await m.download(wifiOnly: false);
    await file(m, 'manifest.json').delete();
    server.requests.clear();

    await m.refresh();
    expectState(m, ModelState.absent);
    await m.download(wifiOnly: false);

    await expectInstalled(m);
    expect(server.requests, isEmpty);
  });

  test('the shipped model is pinned to the release assets', () {
    expect(embeddingGemma2Q4.id, 'embeddinggemma2-q4-v1');
    expect(embeddingGemma2Q4.dims, 256);
    expect(embeddingGemma2Q4.dirName, 'embeddinggemma2-q4');
    expect(
      [for (final f in embeddingGemma2Q4.files) '${f.url}'],
      [
        for (final name in _contents.keys)
          'https://github.com/Luca803/nikki_app/releases/download/'
              'model-embeddinggemma2-q4-v1/$name',
      ],
    );
    expect(
      [for (final f in embeddingGemma2Q4.files) (f.name, f.size, f.sha256)],
      [
        (
          'model.onnx',
          488771,
          '0243df4e184b3292e8d8270a7db917c506c5229110fb36b7181859798761cb2e',
        ),
        (
          'model.onnx_data',
          174028800,
          'c3975f2d1ab7a1878ae31a7d7a9b7804a827aff3800b60dfceafce21cac3df49',
        ),
        (
          'tokenizer.json',
          32170510,
          '4d777ef5bdc1aa36227abdfb77c3e49e7b9c892d16e1b6bda41c393504828be4',
        ),
      ],
    );
  });
}
