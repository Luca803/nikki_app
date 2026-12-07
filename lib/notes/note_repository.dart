import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../crypto/errors.dart';
import '../util/atomic_file.dart';
import 'note.dart';
import 'note_codec.dart';

/// Encrypted per-note file store with an in-memory index built after unlock.
/// The DEK is never cached: [dek] is called on every encode/decode.
class NoteRepository {
  NoteRepository({required this.root, required this.dek});

  final Directory root;

  /// Supplies the current DEK; invoked on every encode/decode, never cached.
  final Uint8List Function() dek;
  final Map<String, Note> _notes = {};
  final List<String> _unreadable = [];
  final StreamController<void> _changes = StreamController<void>.broadcast();

  Directory get _dir => Directory('${root.path}${Platform.pathSeparator}notes');

  File _file(String id) =>
      File('${_dir.path}${Platform.pathSeparator}$id.nikki');

  /// Live (non-deleted) notes.
  List<Note> get notes =>
      List.unmodifiable(_notes.values.where((n) => !n.deleted));

  List<String> get unreadableIds => List.unmodifiable(_unreadable);

  Stream<void> get changes => _changes.stream;

  Note? byId(String id) {
    final n = _notes[id];
    return (n == null || n.deleted) ? null : n;
  }

  Future<void> loadAll() async {
    final dir = _dir;
    if (!await dir.exists()) await dir.create(recursive: true);
    final files = <File>[];
    await for (final e in dir.list(followLinks: false)) {
      if (e.path.endsWith('.nikki')) files.add(File(e.path));
    }
    final loaded = <Note>[];
    final bad = <String>[];
    await Future.wait(
      files.map((f) async {
        final name = f.uri.pathSegments.last;
        final id = name.substring(0, name.length - '.nikki'.length);
        try {
          loaded.add(await decodeNote(await f.readAsBytes(), id, dek()));
        } on DecryptionFailed {
          bad.add(id);
        } on FileSystemException {
          bad.add(id);
        }
      }),
    );
    bad.sort();
    _notes
      ..clear()
      ..addEntries(loaded.map((n) => MapEntry(n.id, n)));
    _unreadable
      ..clear()
      ..addAll(bad);
  }

  Future<void> save(Note note) async {
    final dir = _dir;
    if (!await dir.exists()) await dir.create(recursive: true);
    final bytes = await encodeNote(note, dek());
    await writeAtomic(_file(note.id), bytes);
    _notes[note.id] = note;
    _changes.add(null);
  }

  /// Replaces the note with a tombstone (empty title and body).
  Future<void> delete(String id) async {
    final existing = _notes[id];
    if (existing == null) return;
    await save(
      existing.copyWith(
        title: '',
        body: '',
        deleted: true,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  void clear() {
    _notes.clear();
    _unreadable.clear();
  }
}
