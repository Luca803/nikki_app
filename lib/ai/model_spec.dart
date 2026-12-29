/// The files of an on-device model, pinned by size and SHA-256.
class ModelFile {
  const ModelFile({
    required this.name,
    required this._url,
    required this.size,
    required this.sha256,
  });

  /// File name in the model directory.
  final String name;

  // A string, because Uri has no const constructor.
  final String _url;

  Uri get url => Uri.parse(_url);

  /// Length in bytes.
  final int size;

  /// Lowercase hex.
  final String sha256;
}

class ModelSpec {
  const ModelSpec({required this.id, required this.dims, required this.files});

  /// Name and version, e.g. `name-v1`.
  final String id;

  /// Length of the stored vectors.
  final int dims;

  final List<ModelFile> files;

  /// [id] without its version: the name of the model directory.
  String get dirName => id.replaceFirst(RegExp(r'-v\d+$'), '');
}

const _release =
    'https://github.com/Luca803/nikki_app/releases/download/'
    'model-embeddinggemma2-q4-v1';

/// EmbeddingGemma 2, text only, q4 ONNX: the exact bytes of the release
/// assets.
const embeddingGemma2Q4 = ModelSpec(
  id: 'embeddinggemma2-q4-v1',
  dims: 256,
  files: [
    ModelFile(
      name: 'model.onnx',
      url: '$_release/model.onnx',
      size: 488771,
      sha256:
          '0243df4e184b3292e8d8270a7db917c506c5229110fb36b7181859798761cb2e',
    ),
    ModelFile(
      name: 'model.onnx_data',
      url: '$_release/model.onnx_data',
      size: 174028800,
      sha256:
          'c3975f2d1ab7a1878ae31a7d7a9b7804a827aff3800b60dfceafce21cac3df49',
    ),
    ModelFile(
      name: 'tokenizer.json',
      url: '$_release/tokenizer.json',
      size: 32170510,
      sha256:
          '4d777ef5bdc1aa36227abdfb77c3e49e7b9c892d16e1b6bda41c393504828be4',
    ),
  ],
);
