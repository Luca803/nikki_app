import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../organizer/organizer.dart';
import '../organizer_update.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets/tag_name_dialog.dart';

/// The personal tags: create, rename and delete.
class MyTagsScreen extends ConsumerWidget {
  const MyTagsScreen({super.key});

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    PersonalTag? tag,
  ]) async {
    final services = ref.read(appServicesProvider);
    final name = await showTagNameDialog(
      context,
      organizer: services.organizer.current,
      initial: tag,
    );
    if (name == null || !context.mounted) return;
    await updateOrganizer(
      context,
      services,
      (o) => tag == null
          ? o.addPersonalTag(name: name)
          : o.renamePersonalTag(tag.id, name),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    PersonalTag tag,
  ) async {
    final services = ref.read(appServicesProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l = AppLocalizations.of(context);
        return AlertDialog(
          title: Text(l.deleteTagTitle(tag.name)),
          content: Text(l.deleteTagBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l.delete),
            ),
          ],
        );
      },
    );
    if (ok != true || !context.mounted) return;
    await updateOrganizer(
      context,
      services,
      (o) => o.deletePersonalTag(tag.id),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final tags =
        (ref.watch(organizerProvider).value ??
                ref.watch(appServicesProvider).organizer.current)
            .personalTags;
    return Scaffold(
      appBar: AppBar(title: Text(l.myTags)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 8, 32),
          children: [
            if (tags.isEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 12, bottom: 8),
                child: Text(
                  l.noTagsYet,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: NikkiColors.textDim),
                ),
              ),
            for (final tag in tags)
              ListTile(
                key: ValueKey('tag-${tag.id}'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.label_outline),
                title: Text(tag.name),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: l.renameTagNamed(tag.name),
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _edit(context, ref, tag),
                    ),
                    IconButton(
                      tooltip: l.deleteTagNamed(tag.name),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _delete(context, ref, tag),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 12, right: 12),
              child: OutlinedButton.icon(
                onPressed: () => _edit(context, ref),
                icon: const Icon(Icons.add),
                label: Text(l.newTag),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
