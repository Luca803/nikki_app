import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../notes/note.dart';
import '../../organizer/organizer.dart';
import '../organizer_update.dart';
import '../services.dart';
import '../theme.dart';
import 'album_dialog.dart';

/// A bottom sheet to choose the albums of [noteIds]. The ticks are a draft:
/// "Done" saves them all at once, closes the sheet and says what changed;
/// leaving it any other way changes nothing. True if something was saved.
Future<bool> showAlbumPickerSheet(
  BuildContext context,
  WidgetRef ref,
  Set<String> noteIds,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final message = await showModalBottomSheet<String>(
    context: context,
    // Above the bottom bar, as dialogs are, and below the status bar.
    useRootNavigator: true,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: NikkiColors.surface,
    builder: (_) => _AlbumPicker(noteIds: noteIds),
  );
  if (message == null) return false;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
  return true;
}

class _AlbumPicker extends ConsumerStatefulWidget {
  const _AlbumPicker({required this.noteIds});

  final Set<String> noteIds;

  @override
  ConsumerState<_AlbumPicker> createState() => _AlbumPickerState();
}

class _AlbumPickerState extends ConsumerState<_AlbumPicker> {
  /// The albums to change: true puts the notes in, false takes them out.
  final Map<String, bool> _changes = {};
  bool _saving = false;

  /// Checked when every note is in [album], null (mixed) when some are.
  bool? _saved(Album album) =>
      switch (widget.noteIds.where(album.noteIds.contains).length) {
        0 => false,
        final n when n == widget.noteIds.length => true,
        _ => null,
      };

  /// A mixed box fills up first, then empties, then is mixed again.
  void _toggle(Album album) => setState(() {
    final saved = _saved(album);
    final now = _changes.containsKey(album.id) ? _changes[album.id] : saved;
    final next = switch (now) {
      null => true,
      true => false,
      false => saved == null ? null : true,
    };
    if (next == null || next == saved) {
      _changes.remove(album.id);
    } else {
      _changes[album.id] = next;
    }
  });

  /// Saves the ticks, and a new album made from [draft] if given. Stays open
  /// if saving fails.
  Future<void> _save([AlbumDraft? draft]) async {
    if (_saving) return;
    setState(() => _saving = true);
    final services = ref.read(appServicesProvider);
    final message = _message(services.organizer.current, draft);
    final saved = await updateOrganizer(context, services, (o) {
      var next = o;
      for (final MapEntry(key: id, value: add) in _changes.entries) {
        next = add
            ? next.addToAlbum(id, widget.noteIds)
            : next.removeFromAlbum(id, widget.noteIds);
      }
      return draft == null
          ? next
          : addAlbumWithNotes(next, draft, widget.noteIds);
    });
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop(message);
    } else {
      setState(() => _saving = false);
    }
  }

  /// Names the album when only one changes, counting the notes that move.
  String _message(Organizer organizer, AlbumDraft? draft) {
    final l = AppLocalizations.of(context);
    final ids = widget.noteIds;
    if (draft != null) {
      return _changes.isEmpty
          ? l.addedToAlbum(ids.length, draft.name)
          : l.albumsUpdated;
    }
    if (_changes.length != 1) return l.albumsUpdated;
    final MapEntry(key: id, value: add) = _changes.entries.single;
    final album = organizer.albumById(id);
    if (album == null) return l.albumsUpdated;
    final already = ids.where(album.noteIds.contains).length;
    return add
        ? l.addedToAlbum(ids.length - already, album.name)
        : l.removedFromAlbum(already, album.name);
  }

  Future<void> _newAlbum() async {
    final draft = await showAlbumDialog(context);
    if (draft != null && mounted) await _save(draft);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final albums = ref.watch(organizerProvider).value?.albums ?? const [];
    final notes = ref.watch(notesProvider).value ?? const <Note>[];
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              l.addCountTo(widget.noteIds.length),
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(color: NikkiColors.text),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final album in albums)
                  CheckboxListTile(
                    key: ValueKey('pick-album-${album.id}'),
                    tristate: true,
                    value: _changes[album.id] ?? _saved(album),
                    secondary: _Badge(
                      color: NikkiColors.albumPalette[album.color],
                      child: Text(
                        album.emoji,
                        style: const TextStyle(fontSize: 22),
                      ),
                    ),
                    title: Text(album.name),
                    // Albums may still name deleted notes.
                    subtitle: Text(
                      l.noteCount(
                        notes.where((n) => album.noteIds.contains(n.id)).length,
                      ),
                    ),
                    onChanged: _saving ? null : (_) => _toggle(album),
                  ),
                ListTile(
                  leading: const _Badge(
                    color: NikkiColors.surfaceHigh,
                    child: Icon(Icons.add, color: NikkiColors.accent),
                  ),
                  title: Text(l.newAlbum),
                  onTap: _saving ? null : _newAlbum,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: FilledButton(
              onPressed: _changes.isEmpty || _saving ? null : _save,
              child: Text(l.done),
            ),
          ),
        ],
      ),
    );
  }
}

/// The rounded square in front of an album's name.
class _Badge extends StatelessWidget {
  const _Badge({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}
