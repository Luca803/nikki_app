import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../organizer_update.dart';
import '../services.dart';
import '../theme.dart';
import 'tag_chips.dart';
import 'tag_name_dialog.dart';

/// A bottom sheet listing the themes and personal tags with a checkbox each:
/// checked when every note of [noteIds] shows the tag, mixed when some do.
/// Toggling adds or removes it on [noteIds] at once. "New tag" creates a tag
/// and puts it on them.
Future<void> showTagPickerSheet(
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
        final organizer =
            ref.watch(organizerProvider).value ?? services.organizer.current;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final tag in allTagLabels(l, organizer))
                CheckboxListTile(
                  key: ValueKey('pick-tag-${tag.key}'),
                  tristate: true,
                  value: switch (noteIds
                      .where(
                        (id) => organizer.visibleTags(id).contains(tag.key),
                      )
                      .length) {
                    0 => false,
                    final n when n == noteIds.length => true,
                    _ => null,
                  },
                  title: Text(tag.name),
                  // A mixed box fills up first.
                  onChanged: (_) => updateOrganizer(
                    sheet,
                    services,
                    (o) =>
                        noteIds.every(
                          (id) => o.visibleTags(id).contains(tag.key),
                        )
                        ? o.removeTag(noteIds, tag.key)
                        : o.addTag(noteIds, tag.key),
                  ),
                ),
              ListTile(
                leading: const Icon(Icons.add),
                title: Text(l.newTag),
                onTap: () async {
                  final name = await showTagNameDialog(
                    sheet,
                    organizer: services.organizer.current,
                  );
                  if (name == null || !sheet.mounted) return;
                  await updateOrganizer(sheet, services, (o) {
                    final next = o.addPersonalTag(name: name);
                    final id = next.personalTags
                        .firstWhere((t) => t.name == name)
                        .id;
                    return next.addTag(noteIds, id);
                  });
                },
              ),
            ],
          ),
        );
      },
    ),
  );
}
