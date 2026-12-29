import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../organizer_update.dart';
import '../services.dart';
import '../theme.dart';
import 'album_dialog.dart';

/// A bottom sheet listing the albums with a checkbox each: checked when
/// every note of [noteIds] is in the album, mixed when some are. Toggling
/// adds or removes [noteIds] at once. "+ New album" creates an album that
/// holds them.
Future<void> showAlbumPickerSheet(
  BuildContext context,
  WidgetRef ref,
  Set<String> noteIds,
) {
  final services = ref.read(appServicesProvider);
  return showModalBottomSheet<void>(
    context: context,
    // Above the bottom bar, as dialogs are, and below the status bar.
    useRootNavigator: true,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: NikkiColors.surface,
    builder: (sheet) => Consumer(
      builder: (sheet, ref, _) {
        final l = AppLocalizations.of(sheet);
        final albums = ref.watch(organizerProvider).value?.albums ?? const [];
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final album in albums)
                CheckboxListTile(
                  key: ValueKey('pick-album-${album.id}'),
                  tristate: true,
                  value: switch (noteIds.where(album.noteIds.contains).length) {
                    0 => false,
                    final n when n == noteIds.length => true,
                    _ => null,
                  },
                  secondary: Text(
                    album.emoji,
                    style: const TextStyle(fontSize: 24),
                  ),
                  title: Text(album.name),
                  // A mixed box fills up first.
                  onChanged: (_) => updateOrganizer(
                    sheet,
                    services,
                    (o) =>
                        o.albumById(album.id)?.noteIds.containsAll(noteIds) ??
                            false
                        ? o.removeFromAlbum(album.id, noteIds)
                        : o.addToAlbum(album.id, noteIds),
                  ),
                ),
              ListTile(
                leading: const Icon(Icons.add),
                title: Text(l.newAlbum),
                onTap: () async {
                  final draft = await showAlbumDialog(sheet);
                  if (draft == null || !sheet.mounted) return;
                  await updateOrganizer(
                    sheet,
                    services,
                    (o) => addAlbumWithNotes(o, draft, noteIds),
                  );
                },
              ),
            ],
          ),
        );
      },
    ),
  );
}
