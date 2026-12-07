import 'package:material_ui/material_ui.dart';

/// The 24 recovery words in two numbered columns, read top to bottom.
///
/// Each word's [Text] has the key `phrase-word-<n>` (1-based).
class PhraseGrid extends StatelessWidget {
  const PhraseGrid({super.key, required this.words});

  final List<String> words;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final half = (words.length + 1) ~/ 2;

    Widget cell(int i) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Text(
              '${i + 1}.',
              textAlign: TextAlign.right,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              words[i],
              key: ValueKey('phrase-word-${i + 1}'),
              style: theme.textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(children: [for (var i = 0; i < half; i++) cell(i)]),
          ),
          Expanded(
            child: Column(
              children: [for (var i = half; i < words.length; i++) cell(i)],
            ),
          ),
        ],
      ),
    );
  }
}
