import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A square tile of the Albums grid: a large [leading] (emoji or icon) on
/// [color], the [name] and an optional [subtitle] (the note count). Every
/// part shrinks or ellipsizes, so long names and large text sizes fit.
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
                  Flexible(
                    flex: 2,
                    child: FittedBox(fit: BoxFit.scaleDown, child: leading),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Flexible(
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        // Full white: dimmed, it is too faint on some
                        // palette colors.
                        style: theme.labelMedium?.copyWith(color: Colors.white),
                      ),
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
