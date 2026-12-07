import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../notes/note.dart';
import '../../notes/reading_order.dart';
import '../dates.dart';
import '../editor/markdown_styler.dart';
import '../preferences.dart';
import '../theme.dart';

const _palette = MarkdownPalette(
  text: NikkiColors.text,
  dim: NikkiColors.textDim,
  accent: NikkiColors.accent,
);

/// All notes one after another with their full text, oldest first unless
/// [newestFirst]. Lazy: an entry is built only when it scrolls near.
class ReadingView extends ConsumerWidget {
  const ReadingView({
    super.key,
    required this.notes,
    required this.newestFirst,
    required this.onOpen,
  });

  final List<Note> notes;
  final bool newestFirst;
  final void Function(String id) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordered = readingOrder(notes, newestFirst: newestFirst);
    if (ordered.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            AppLocalizations.of(context).timelineEmpty,
            textAlign: TextAlign.center,
            style: const TextStyle(color: NikkiColors.textDim, fontSize: 16),
          ),
        ),
      );
    }
    return ListView.builder(
      key: const ValueKey('reading-list'),
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: ordered.length,
      itemBuilder: (context, i) =>
          _ReadingEntry(note: ordered[i], onTap: () => onOpen(ordered[i].id)),
    );
  }
}

class _ReadingEntry extends ConsumerWidget {
  const _ReadingEntry({required this.note, required this.onTap});

  final Note note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context).textTheme;
    final locale = appDateLocale(context);
    final format = ref.watch(displayPrefsProvider).dateFormat;
    final head =
        '${formatDayHeader(note.entryDate, format, locale)}'
        ' · ${formatTime(note.createdAt, locale)}';
    final bodyStyle = (theme.bodyLarge ?? const TextStyle()).copyWith(
      color: NikkiColors.text,
      height: 1.5,
    );
    return Semantics(
      button: true,
      child: InkWell(
        key: ValueKey('reading-${note.id}'),
        onTap: onTap,
        child: Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: NikkiColors.surfaceHigh)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                head,
                style: theme.labelMedium?.copyWith(color: NikkiColors.accent),
              ),
              if (note.title.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  note.title,
                  style: theme.titleLarge?.copyWith(
                    color: NikkiColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (note.body.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text.rich(styleMarkdown(note.body, bodyStyle, _palette)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
