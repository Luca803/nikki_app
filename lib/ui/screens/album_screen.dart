import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
// Flutter's keyboard LockState clashes with ours.
import 'package:material_ui/material_ui.dart' hide LockState;

import '../../l10n/app_localizations.dart';
import '../../notes/grouping.dart';
import '../../notes/note.dart';
import '../../organizer/organizer.dart';
import '../export_flow.dart';
import '../organizer_update.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets/add_notes_sheet.dart';
import '../widgets/album_dialog.dart';
import '../widgets/note_selection.dart';
import '../widgets/selection_app_bar.dart';

/// The notes of the album [albumId], newest first. Long-press selects notes
/// to remove from it or to heart. An album that does not exist (or was just
/// deleted) goes back to the grid.
class AlbumScreen extends ConsumerStatefulWidget {
  const AlbumScreen({super.key, required this.albumId});

  final String albumId;

  @override
  ConsumerState<AlbumScreen> createState() => _AlbumScreenState();
}

class _AlbumScreenState extends ConsumerState<AlbumScreen> with NoteSelection {
  Future<void> _remove(Set<String> ids) async {
    final removed = await updateOrganizer(
      context,
      ref.read(appServicesProvider),
      (o) => o.removeFromAlbum(widget.albumId, ids),
    );
    if (removed && mounted) clearSelection();
  }

  Future<void> _edit(Album album) async {
    final draft = await showAlbumDialog(context, initial: album);
    if (draft == null || !mounted) return;
    await updateOrganizer(
      context,
      ref.read(appServicesProvider),
      (o) => o.updateAlbum(
        album.id,
        name: draft.name,
        emoji: draft.emoji,
        color: draft.color,
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l = AppLocalizations.of(context);
        return AlertDialog(
          title: Text(l.deleteAlbum),
          content: Text(l.deleteAlbumBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l.cancel),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: NikkiColors.danger),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l.delete),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    // Once it is gone, build() leaves the screen.
    await updateOrganizer(
      context,
      ref.read(appServicesProvider),
      (o) => o.deleteAlbum(widget.albumId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final organizer = ref.watch(organizerProvider).value;
    final album = organizer?.albumById(widget.albumId);
    if (album == null) {
      // Not while the organizer is still loading, nor when locking emptied it.
      if (organizer != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && ref.read(lockProvider) == LockState.unlocked) {
            context.go('/albums');
          }
        });
      }
      return const Scaffold();
    }
    final all = ref.watch(notesProvider).value ?? const <Note>[];
    final notes = [
      for (final g in groupByEntryDate(
        all.where((n) => album.noteIds.contains(n.id)),
      ))
        ...g.notes.reversed,
    ];
    final selected = visibleSelection([for (final n in notes) n.id]);
    final selecting = selected.isNotEmpty;
    return selectionBackScope(
      selecting: selecting,
      child: Scaffold(
        appBar: selecting
            ? SelectionAppBar(
                count: selected.length,
                onClose: clearSelection,
                actions: [
                  favoriteAction(selected, organizer),
                  IconButton(
                    tooltip: l.removeFromAlbum,
                    icon: const Icon(Icons.playlist_remove),
                    onPressed: () => _remove(selected),
                  ),
                  tagsAction(selected),
                  exportAction(selected),
                ],
              )
            : AppBar(
                title: Text('${album.emoji} ${album.name}'),
                actions: [
                  PopupMenuButton<void>(
                    tooltip: l.moreOptions,
                    itemBuilder: (_) => [
                      PopupMenuItem<void>(
                        onTap: () => showAddNotesSheet(context, album.id),
                        child: Text(l.addNotes),
                      ),
                      PopupMenuItem<void>(
                        enabled: notes.isNotEmpty,
                        onTap: () => exportNotes(
                          context,
                          ids: {for (final n in notes) n.id},
                        ),
                        child: Text(l.exportNotes),
                      ),
                      PopupMenuItem<void>(
                        onTap: () => _edit(album),
                        child: Text(l.editAlbum),
                      ),
                      PopupMenuItem<void>(
                        onTap: _confirmDelete,
                        child: Text(l.deleteAlbum),
                      ),
                    ],
                  ),
                ],
              ),
        body: notes.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    l.albumEmpty,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: NikkiColors.textDim,
                      fontSize: 16,
                    ),
                  ),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.only(top: 8, bottom: 96),
                itemCount: notes.length,
                itemBuilder: (context, i) => selectableCard(
                  notes[i],
                  selected,
                  favorite: organizer?.isFavorite(notes[i].id) ?? false,
                  showDate: true,
                ),
              ),
        floatingActionButton: selecting
            ? null
            : FloatingActionButton(
                // The diary's button stays in the tree on its own tab.
                heroTag: 'album-new-note',
                tooltip: l.newNote,
                onPressed: () => context.push('/note/new?album=${album.id}'),
                child: const Icon(Icons.add),
              ),
      ),
    );
  }
}
