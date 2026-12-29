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

  File get _badFile =>
      File('${root.path}${Platform.pathSeparator}$badFileName');

  Organizer get current => _current;

  /// Whether [current] came from a clean [load]: the file decoded, or it is
  /// absent and none was ever set aside (a new diary). False before the first
  /// load, after [clear], after a load that set the file aside or failed, and
  /// for as long as a set-aside file exists and no other file replaced it.
  ///
  /// Then [current] may be empty while the user's favorites and albums are
  /// still safe in the backup, and only the user may save over them (as in
  /// 1.3): automatic writers (the model's tags) check this first. A user's
  /// [update] does not change it; the next [load] reads that file cleanly.
  bool get loadedCleanly => _loadedCleanly;
  bool _loadedCleanly = false;

  Stream<void> get changes => _changes.stream;

  /// An absent file loads as [Organizer.empty]. So does an unreadable one,
  /// which is renamed to [badFileName] at once, so that it is never uploaded
  /// over a good remote copy.
  ///
  /// Any other error is rethrown; the file is left as it is.
  Future<void> load() async {
    final generation = _generation;
    _loadedCleanly = false;
    final file = _file;
    var loaded = Organizer.empty;
    var clean = false;
    try {
      if (await file.exists()) {
        loaded = await decodeOrganizer(await file.readAsBytes(), dek());
        clean = true;
      } else {
        clean = !await _badFile.exists();
      }
    } on DecryptionFailed {
      if (generation == _generation) await _setAside(file);
    } on FileSystemException {
      if (generation == _generation) await _setAside(file);
    }
    if (generation == _generation) {
      _current = loaded;
      _loadedCleanly = clean;
    }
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
    _loadedCleanly = false;
    _changes.add(null);
  }

  Future<void> _setAside(File file) async {
    try {
      await file.rename(_badFile.path);
    } on FileSystemException {
      // Left in place; loading must not fail.
    }
  }
}
