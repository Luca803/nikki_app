/// Longest accepted personal tag name, after trimming.
const personalTagNameMaxLength = 30;

/// The themes the app tags on its own; [id] is what gets stored, the display
/// name comes from l10n.
enum ThemeTag {
  lavoro('lavoro'),
  salute('salute'),
  famiglia('famiglia'),
  crescitaPersonale('crescita_personale'),
  sonno('sonno'),
  amicizia('amicizia'),
  amore('amore'),
  stress('stress');

  const ThemeTag(this.id);

  final String id;

  static ThemeTag? fromId(String id) {
    for (final theme in values) {
      if (theme.id == id) return theme;
    }
    return null;
  }
}

/// A tag created by the user and applied by hand. [createdAt] is a UTC instant.
class PersonalTag {
  const PersonalTag({
    required this.id,
    required this.name,
    required this.createdAt,
  });

  final String id;
  final String name;
  final DateTime createdAt;
}

/// The tags of one note, as tag keys: theme ids or personal tag ids. The model
/// writes only [auto]; the user's choices are [added] and [removed].
class NoteTags {
  NoteTags({
    Set<String> auto = const {},
    Set<String> added = const {},
    Set<String> removed = const {},
  }) : auto = Set.unmodifiable(auto),
       added = Set.unmodifiable(added),
       removed = Set.unmodifiable(removed);

  final Set<String> auto;
  final Set<String> added;
  final Set<String> removed;

  Set<String> get visible => auto.union(added).difference(removed);

  bool get isEmpty => auto.isEmpty && added.isEmpty && removed.isEmpty;
}
