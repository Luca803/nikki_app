import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../organizer/organizer.dart';
import '../theme.dart';
import '../theme_names.dart';

/// The most tags a note card draws; the others are only counted.
const _cardTagLimit = 3;

/// A tag as shown: [key] is a theme id or a personal tag id.
typedef TagLabel = ({String key, String name});

/// Every tag that can be put on a note: the themes in [ThemeTag] order, then
/// the personal tags by name.
List<TagLabel> allTagLabels(AppLocalizations l, Organizer organizer) => [
  for (final theme in ThemeTag.values)
    (key: theme.id, name: themeDisplayName(l, theme)),
  ...[for (final t in organizer.personalTags) (key: t.id, name: t.name)]
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
];

/// The tags shown on the note [noteId], in the order of [allTagLabels].
List<TagLabel> noteTagLabels(
  AppLocalizations l,
  Organizer organizer,
  String noteId,
) {
  final visible = organizer.visibleTags(noteId);
  if (visible.isEmpty) return const [];
  return [
    for (final tag in allTagLabels(l, organizer))
      if (visible.contains(tag.key)) tag,
  ];
}

/// The small tags of a note card: the first few of [tags], then how many more
/// there are. Screen readers hear every name.
class CardTagChips extends StatelessWidget {
  const CardTagChips({super.key, required this.tags, this.color});

  final List<TagLabel> tags;

  /// Of the text; dimmed by default.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: color ?? NikkiColors.textDim);
    Widget chip(String text) => DecoratedBox(
      decoration: BoxDecoration(
        color: NikkiColors.surfaceHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
    );
    final more = tags.length - _cardTagLimit;
    return Semantics(
      label: AppLocalizations.of(context)
          .noteTagsLabel([for (final t in tags) t.name].join(', ')),
      excludeSemantics: true,
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final tag in tags.take(_cardTagLimit)) chip(tag.name),
          if (more > 0) chip('+$more'),
        ],
      ),
    );
  }
}

/// The tags of the note in the editor, each removable, and a "+" chip to add
/// more. Without [onAdd] the chip is disabled and [addHint] says why.
class EditorTagChips extends StatelessWidget {
  const EditorTagChips({
    super.key,
    required this.tags,
    required this.onRemove,
    required this.onAdd,
    required this.addHint,
  });

  final List<TagLabel> tags;
  final void Function(String key) onRemove;
  final VoidCallback? onAdd;
  final String addHint;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Wrap(
      spacing: 8,
      children: [
        for (final tag in tags)
          InputChip(
            key: ValueKey('editor-tag-${tag.key}'),
            label: Text(tag.name, overflow: TextOverflow.ellipsis),
            deleteButtonTooltipMessage: l.removeTagNamed(tag.name),
            onDeleted: () => onRemove(tag.key),
          ),
        // A disabled chip drops its own tooltip, and the reason it is
        // disabled must still be reachable: there, a tap shows it.
        Tooltip(
          message: addHint,
          triggerMode: onAdd == null ? TooltipTriggerMode.tap : null,
          child: ActionChip(
            key: const ValueKey('editor-add-tag'),
            avatar: const Icon(Icons.add, size: 18),
            label: Text(l.tags),
            onPressed: onAdd,
          ),
        ),
      ],
    );
  }
}
