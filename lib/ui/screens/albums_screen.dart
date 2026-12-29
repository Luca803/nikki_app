import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../notes/note.dart';
import '../organizer_update.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets/album_dialog.dart';
import '../widgets/album_tile.dart';

/// The Albums tab: a two-column grid with the Favorites tile, the albums
/// oldest first, and a tile to create one.
class AlbumsScreen extends ConsumerWidget {
  const AlbumsScreen({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final draft = await showAlbumDialog(context);
    if (draft == null || !context.mounted) return;
    await updateOrganizer(
      context,
      ref.read(appServicesProvider),
      (o) =>
          o.addAlbum(name: draft.name, emoji: draft.emoji, color: draft.color),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final notes = ref.watch(notesProvider).value ?? const <Note>[];
    final organizer = ref.watch(organizerProvider).value;
    // Favorites and albums may still name notes deleted since the last load.
    int live(bool Function(String id) inGroup) =>
        notes.where((n) => inGroup(n.id)).length;
    return Scaffold(
      appBar: AppBar(title: Text(l.navAlbums)),
      body: GridView.count(
        crossAxisCount: 2,
        childAspectRatio: albumTileAspectRatio(context),
        padding: const EdgeInsets.all(12),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: [
          AlbumTile(
            key: const ValueKey('favorites-tile'),
            leading: const Icon(
              Icons.favorite,
              size: 48,
              color: NikkiColors.accent,
            ),
            name: l.favorites,
            subtitle: l.noteCount(
              live((id) => organizer?.isFavorite(id) ?? false),
            ),
            onTap: () => context.go('/albums/favorites'),
          ),
          for (final album in organizer?.albums ?? const [])
            AlbumTile(
              key: ValueKey('album-${album.id}'),
              leading: Text(album.emoji, style: const TextStyle(fontSize: 48)),
              name: album.name,
              subtitle: l.noteCount(live(album.noteIds.contains)),
              color: NikkiColors.albumPalette[album.color],
              onTap: () => context.go('/albums/${album.id}'),
            ),
          AlbumTile(
            key: const ValueKey('new-album-tile'),
            leading: const Icon(Icons.add, size: 48, color: NikkiColors.accent),
            name: l.newAlbum,
            onTap: () => _create(context, ref),
          ),
        ],
      ),
    );
  }
}
