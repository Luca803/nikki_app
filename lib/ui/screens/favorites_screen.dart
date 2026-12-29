import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../notes/grouping.dart';
import '../../notes/note.dart';
import '../organizer_update.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets/selection_app_bar.dart';
import 'timeline_screen.dart';

/// The favorite notes, newest first. Long-press selects notes whose heart to
/// remove.
class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  final Set<String> _selected = {};

  void _toggle(String id) => setState(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  void _clearSelection() => setState(_selected.clear);

  Future<void> _remove(Set<String> ids) async {
    final removed = await updateOrganizer(
      context,
      ref.read(appServicesProvider),
      (o) => o.setFavorite(ids, false),
    );
    if (removed && mounted) _clearSelection();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final notes = ref.watch(notesProvider).value ?? const <Note>[];
    final organizer = ref.watch(organizerProvider).value;
    final favorites = [
      for (final g in groupByEntryDate(
        notes.where((n) => organizer?.isFavorite(n.id) ?? false),
      ))
        ...g.notes.reversed,
    ];
    // A note that left the list is no longer selected, even if it returns.
    _selected.retainAll({for (final n in favorites) n.id});
    final selected = {..._selected};
    final selecting = selected.isNotEmpty;
    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _clearSelection();
      },
      child: Scaffold(
        appBar: selecting
            ? SelectionAppBar(
                count: selected.length,
                onClose: _clearSelection,
                actions: [
                  IconButton(
                    tooltip: l.removeFromFavorites,
                    icon: const Icon(Icons.favorite, color: NikkiColors.accent),
                    onPressed: () => _remove(selected),
                  ),
                ],
              )
            : AppBar(title: Text(l.favorites)),
        body: favorites.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    l.favoritesEmpty,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: NikkiColors.textDim,
                      fontSize: 16,
                    ),
                  ),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: favorites.length,
                itemBuilder: (context, i) {
                  final id = favorites[i].id;
                  return NoteCard(
                    note: favorites[i],
                    showDate: true,
                    favorite: true,
                    selected: selected.contains(id),
                    onTap: () =>
                        selecting ? _toggle(id) : context.push('/note/$id'),
                    onLongPress: () => _toggle(id),
                  );
                },
              ),
      ),
    );
  }
}
