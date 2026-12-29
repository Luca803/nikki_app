import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../notes/note.dart';
import '../services.dart';
import '../theme.dart';

/// The Albums tab: a two-column grid, starting with the Favorites tile.
class AlbumsScreen extends ConsumerWidget {
  const AlbumsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final notes = ref.watch(notesProvider).value ?? const <Note>[];
    final organizer = ref.watch(organizerProvider).value;
    // Favorites may still name notes that were deleted since the last load.
    final favorites = notes
        .where((n) => organizer?.isFavorite(n.id) ?? false)
        .length;
    return Scaffold(
      appBar: AppBar(title: Text(l.navAlbums)),
      body: GridView.count(
        crossAxisCount: 2,
        padding: const EdgeInsets.all(12),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: [
          _Tile(
            key: const ValueKey('favorites-tile'),
            icon: const Icon(
              Icons.favorite,
              size: 48,
              color: NikkiColors.accent,
            ),
            name: l.favorites,
            count: favorites,
            onTap: () => context.go('/albums/favorites'),
          ),
        ],
      ),
    );
  }
}

/// A grid tile: large icon, name and note count.
class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.icon,
    required this.name,
    required this.count,
    required this.onTap,
  });

  final Widget icon;
  final String name;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Card(
      color: NikkiColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: MergeSemantics(
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  icon,
                  const SizedBox(height: 12),
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.titleMedium?.copyWith(
                      color: NikkiColors.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$count',
                    style: theme.labelMedium?.copyWith(
                      color: NikkiColors.textDim,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
