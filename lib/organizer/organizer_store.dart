import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../crypto/errors.dart';
import '../util/atomic_file.dart';
import 'organizer.dart';
import 'organizer_codec.dart';

/// The encrypted organizer file with its in-memory copy, loaded after unlock.
/// The DEK is never cached: [dek] is called on every encode/decode.
///
/// [clear] cancels whatever is in flight: locking zero-fills the DEK buffer,
/// so a pending [load] or [update] must not act on what it did with it.
class OrganizerStore {
  OrganizerStore({
    required this.root,
    required this.dek,
    required this.liveNoteIds,
  });

  static const fileName = 'organizer.nikki';
  static const badFileName = 'organizer.nikki.bad';

  final Directory root;

  /// Supplies the current DEK; invoked on every encode/decode, never cached.
  final Uint8List Function() dek;

  /// Ids of the notes that exist and are not deleted, readable or not.
  final Set<String> Function() liveNoteIds;

  Organizer _current = Organizer.empty;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// Bumped by [clear].
  int _generation = 0;

  /// Completes when the last queued [update] is done, failed or not.
  Future<void> _lastUpdate = Future.value();

  File get _file => File('${root.path}${Platform.pathSeparator}$fileName');

  Organizer get current => _current;

  Stream<void> get changes => _changes.stream;

  /// An absent file loads as [Organizer.empty]. So does an unreadable one,
  /// which is renamed to [badFileName] at once, so that it is never uploaded
  /// over a good remote copy.
  Future<void> load() async {
    final generation = _generation;
    final file = _file;
    var loaded = Organizer.empty;
    try {
      if (await file.exists()) {
        loaded = await decodeOrganizer(await file.readAsBytes(), dek());
      }
    } on DecryptionFailed {
      if (generation == _generation) await _setAside(file);
    } on FileSystemException {
      if (generation == _generation) await _setAside(file);
    }
    if (generation == _generation) _current = loaded;
  }

  /// Applies [change] to [current] and saves the result. Updates run one at a
  /// time, in call order. If saving fails, [current] is unchanged and the
  /// error is rethrown. Throws [StateError] if [clear] ran before the write.
  Future<void> update(Organizer Function(Organizer) change) {
    final generation = _generation;
    final result = _lastUpdate.then((_) => _apply(change, generation));
    _lastUpdate = result.catchError((Object _) {});
    return result;
  }

  Future<void> _apply(
    Organizer Function(Organizer) change,
    int generation,
  ) async {
    void checkNotCleared() {
      if (generation != _generation) {
        throw StateError('organizer was cleared');
      }
    }

    checkNotCleared();
    final next = change(_current).pruned(liveNoteIds()).touched(DateTime.now());
    final bytes = await encodeOrganizer(next, dek());
    checkNotCleared();
    await writeAtomic(_file, bytes);
    if (generation != _generation) return;
    _current = next;
    _changes.add(null);
  }

  /// Forgets the organizer held in memory; the file is not touched.
  void clear() {
    _generation++;
    _current = Organizer.empty;
    _changes.add(null);
  }

  Future<void> _setAside(File file) async {
    try {
      await file.rename('${root.path}${Platform.pathSeparator}$badFileName');
    } on FileSystemException {
      // Left in place; loading must not fail.
    }
  }
}
