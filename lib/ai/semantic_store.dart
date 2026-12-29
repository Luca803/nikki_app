import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../util/atomic_file.dart';
import 'semantic_index.dart';

/// The encrypted semantic index file with its in-memory copy, loaded after
/// unlock. It is local only: never part of a backup, and rebuildable, so a
/// file that cannot be used is deleted. The DEK is never cached: [dek] is
/// called on every encode/decode.
///
/// [clear] cancels whatever is in flight: locking zero-fills the DEK buffer,
/// so a pending [load] or [flush] must not act on what it did with it.
class SemanticStore {
  SemanticStore({required this.root, required this.dek});

  static const fileName = 'semantic.nikki';

  final Directory root;

  /// Supplies the current DEK; invoked on every encode/decode, never cached.
  final Uint8List Function() dek;

  SemanticIndex? _current;

  /// Whether [_current] has changes that are not in the file.
  bool _dirty = false;

  /// Bumped by [clear].
  int _generation = 0;

  /// Completes when the last queued file operation is done, failed or not.
  Future<void> _lastOperation = Future.value();

  File get _file => File('${root.path}${Platform.pathSeparator}$fileName');

  /// Null until [load] has completed, and after [clear].
  SemanticIndex? get current => _current;

  /// Loads the index of the model [modelId] with vectors of [dims] values.
  /// An absent file gives an empty index. So does one that is unreadable or
  /// was made with another model or size, which is deleted. Never throws; if
  /// the DEK is not available, [current] stays null and the file is kept.
  Future<void> load({required String modelId, required int dims}) {
    final generation = _generation;
    _forget();
    return _enqueue(() async {
      if (generation != _generation) return;
      final empty = SemanticIndex(modelId: modelId, dims: dims, notes: {});
      final file = _file;
      SemanticIndex? loaded;
      var unusable = false;
      Uint8List? bytes;
      try {
        if (await file.exists()) bytes = await file.readAsBytes();
      } on FileSystemException {
        unusable = true;
      }
      if (generation != _generation) return;
      if (bytes != null) {
        final Uint8List key;
        try {
          key = dek();
        } catch (_) {
          return;
        }
        try {
          loaded = await decodeSemanticIndex(bytes, key);
          unusable = loaded.modelId != modelId || loaded.dims != dims;
        } catch (_) {
          unusable = true;
        }
        // A DEK zeroed during the decode says nothing about the file.
        if (generation != _generation) return;
      }
      if (unusable) {
        await _delete(file);
        if (generation != _generation) return;
        loaded = null;
      }
      _current = loaded ?? empty;
    });
  }

  /// Adds or replaces the entry of [noteId] in memory; [flush] saves it. Does
  /// nothing while no index is loaded. Fails with an [ArgumentError] if a
  /// vector does not have the index's length.
  Future<void> put(String noteId, IndexedNote entry) async {
    final index = _current;
    if (index == null) return;
    for (final chunk in entry.chunks) {
      if (chunk.length != index.dims) {
        throw ArgumentError('Vector of ${chunk.length}, not ${index.dims}');
      }
    }
    index.notes[noteId] = entry;
    _dirty = true;
  }

  /// Drops the entry of [noteId] in memory; [flush] saves the change.
  Future<void> remove(String noteId) async {
    if (_current?.notes.remove(noteId) != null) _dirty = true;
  }

  /// Writes the changes, if any. If writing fails they are kept for the next
  /// call and the error is rethrown. Does nothing if [clear] ran before the
  /// write.
  Future<void> flush() {
    final generation = _generation;
    return _enqueue(() async {
      final index = _current;
      if (generation != _generation || index == null || !_dirty) return;
      // Changes made from here on are for the next flush.
      _dirty = false;
      try {
        final bytes = await encodeSemanticIndex(index, dek());
        if (generation != _generation) return;
        await writeAtomic(_file, bytes);
      } catch (_) {
        if (generation != _generation) return;
        _dirty = true;
        rethrow;
      }
    });
  }

  /// Forgets the index held in memory; the file is not touched.
  void clear() {
    _generation++;
    _forget();
  }

  /// [clear], then deletes the file once the operations in flight are done.
  Future<void> deleteFile() {
    clear();
    return _enqueue(() => _delete(_file));
  }

  void _forget() {
    _current = null;
    _dirty = false;
  }

  /// Runs file operations one at a time, in call order.
  Future<void> _enqueue(Future<void> Function() operation) {
    final result = _lastOperation.then((_) => operation());
    _lastOperation = result.catchError((Object _) {});
    return result;
  }

  Future<void> _delete(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // Absent, or left in place; loading must not fail.
    }
  }
}
