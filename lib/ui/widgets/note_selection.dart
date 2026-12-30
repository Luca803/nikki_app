import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../notes/note.dart';
import '../../organizer/organizer.dart';
import '../export_flow.dart';
import '../organizer_update.dart';
import '../services.dart';
import '../screens/timeline_screen.dart';
import '../theme.dart';
import 'tag_picker_sheet.dart';

/// Selection mode of a list of note cards: long-press starts it, tapping a
/// card toggles it, back or X ends it. Selection mode is on while some note
/// is selected.
mixin NoteSelection<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final Set<String> _selected = {};

  void toggleSelected(String id) => setState(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  void clearSelection() => setState(_selected.clear);

  /// Forgets the selected notes not in [visibleIds], so a note that left the
  /// view is no longer selected even if it returns, and returns a copy of
  /// the selection. Call once per build.
  Set<String> visibleSelection(Iterable<String> visibleIds) {
    _selected.retainAll(visibleIds.toSet());
    return {..._selected};
  }

  /// Back ends selection mode first; otherwise it runs [onBack] if given,
  /// or pops.
  Widget selectionBackScope({
    required bool selecting,
    VoidCallback? onBack,
    required Widget child,
  }) => PopScope(
    canPop: !selecting && onBack == null,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      if (selecting) {
        clearSelection();
      } else {
        onBack?.call();
      }
    },
    child: child,
  );

  /// A card that opens its note, or toggles it while selecting.
  Widget selectableCard(
    Note note,
    Set<String> selected, {
    bool favorite = false,
    bool showDate = false,
    String? highlightQuery,
  }) => NoteCard(
    note: note,
    showDate: showDate,
    highlightQuery: highlightQuery,
    favorite: favorite,
    selected: selected.contains(note.id),
    onTap: () => selected.isEmpty
        ? context.push('/note/${note.id}')
        : toggleSelected(note.id),
    onLongPress: () => toggleSelected(note.id),
  );

  /// The action that puts tags on [ids] or takes them off.
  Widget tagsAction(Set<String> ids) => IconButton(
    tooltip: AppLocalizations.of(context).tags,
    icon: const Icon(Icons.label_outline),
    onPressed: () => showTagPickerSheet(context, ref, ids),
  );

  /// The action that exports [ids]; ends selection mode once they are saved.
  Widget exportAction(Set<String> ids) => IconButton(
    tooltip: AppLocalizations.of(context).exportNotes,
    icon: const Icon(Icons.file_download_outlined),
    onPressed: () async {
      final saved = await exportNotes(context, ids: ids);
      if (saved && mounted) clearSelection();
    },
  );

  /// The heart action: adds the heart to [ids], or removes it when they all
  /// have it.
  Widget favoriteAction(Set<String> ids, Organizer? organizer) {
    final l = AppLocalizations.of(context);
    final allFavorites = ids.every((id) => organizer?.isFavorite(id) ?? false);
    return IconButton(
      tooltip: allFavorites ? l.removeFromFavorites : l.addToFavorites,
      icon: Icon(
        allFavorites ? Icons.favorite : Icons.favorite_border,
        color: NikkiColors.accent,
      ),
      onPressed: () => updateOrganizer(
        context,
        ref.read(appServicesProvider),
        (o) => o.setFavorite(ids, !allFavorites),
      ),
    );
  }
}
