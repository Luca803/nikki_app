import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Width over height of an [AlbumTile] in the grid: square at the default
/// text size, taller as text grows, so two lines of name, the count and some
/// of the emoji always fit.
double albumTileAspectRatio(BuildContext context) {
  final scale = MediaQuery.textScalerOf(context).scale(1);
  return 1 / (0.6 + 0.4 * (scale < 1 ? 1 : scale));
}

/// A tile of the Albums grid, square at the default text size and taller
/// with large text: a large [leading] (emoji or icon) on
/// [color], the [name] and an optional [subtitle] (the note count). The texts
/// keep the height they need and [leading] shrinks into the rest; the grid
/// makes tiles taller with large text ([albumTileAspectRatio]).
class AlbumTile extends StatelessWidget {
  const AlbumTile({
    super.key,
    required this.leading,
    required this.name,
    required this.onTap,
    this.subtitle,
    this.color = NikkiColors.surface,
  });

  final Widget leading;
  final String name;
  final String? subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final subtitle = this.subtitle;
    return Card(
      color: color,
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
                  Expanded(
                    child: FittedBox(fit: BoxFit.scaleDown, child: leading),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      // Full white: dimmed, it is too faint on some palette
                      // colors.
                      style: theme.labelMedium?.copyWith(color: Colors.white),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
