import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../organizer/organizer.dart';
import '../theme.dart';

/// The filter chips selected in search. Null and false mean off.
class SearchFilterState {
  const SearchFilterState({this.favorites = false, this.albumId, this.year});

  final bool favorites;
  final String? albumId;
  final int? year;

  bool get isEmpty => !favorites && albumId == null && year == null;
}

/// A horizontally scrolling row of filter chips: favorites, one per album and
/// one per year in [years]. At most one album and one year are selected;
/// tapping a selected chip clears it.
class SearchFilterBar extends StatelessWidget {
  const SearchFilterBar({
    super.key,
    required this.value,
    required this.onChanged,
    required this.organizer,
    required this.years,
  });

  final SearchFilterState value;
  final ValueChanged<SearchFilterState> onChanged;
  final Organizer organizer;

  /// In display order.
  final List<int> years;

  Widget _chip(
    String key,
    String label,
    bool selected,
    SearchFilterState Function(bool selected) next,
  ) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: FilterChip(
      key: ValueKey('filter-$key'),
      label: Text(label),
      // The default label color is dark on the dark selected color.
      labelStyle: const TextStyle(color: NikkiColors.text),
      selected: selected,
      // The default is the scheme's unset secondary color.
      selectedColor: Color.alphaBlend(
        NikkiColors.accent.withValues(alpha: 0.18),
        NikkiColors.surface,
      ),
      checkmarkColor: NikkiColors.accent,
      onSelected: (on) => onChanged(next(on)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final SearchFilterState(:favorites, :albumId, :year) = value;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          _chip(
            'favorites',
            AppLocalizations.of(context).favorites,
            favorites,
            (on) =>
                SearchFilterState(favorites: on, albumId: albumId, year: year),
          ),
          for (final a in organizer.albums)
            _chip(
              'album-${a.id}',
              '${a.emoji} ${a.name}',
              a.id == albumId,
              (on) => SearchFilterState(
                favorites: favorites,
                albumId: on ? a.id : null,
                year: year,
              ),
            ),
          for (final y in years)
            _chip(
              'year-$y',
              '$y',
              y == year,
              (on) => SearchFilterState(
                favorites: favorites,
                albumId: albumId,
                year: on ? y : null,
              ),
            ),
        ],
      ),
    );
  }
}
