import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../ai/ai_service.dart';
import '../../l10n/app_localizations.dart';
import '../../notes/grouping.dart';
import '../../notes/note.dart';
import '../../notes/search.dart';
import '../../organizer/organizer.dart';
import '../dates.dart';
import '../preferences.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets/album_picker_sheet.dart';
import '../widgets/day_calendar.dart';
import '../widgets/highlighted_text.dart';
import '../widgets/note_selection.dart';
import '../widgets/search_filter_bar.dart';
import '../widgets/selection_app_bar.dart';
import '../widgets/tag_chips.dart';
import 'note_preview.dart';
import 'reading_view.dart';

/// What a "By meaning" search is for.
typedef _MeaningKey = ({
  String query,
  bool favorites,
  String? albumId,
  int? year,
  String? tag,
});

/// How long the typing has to pause before the model is asked.
const _meaningDebounce = Duration(milliseconds: 300);

/// Whether there is something to search: the whole index, or part of it while
/// the notes are being indexed.
bool _canSearchByMeaning(AiStatus? s) => switch (s?.phase) {
  AiPhase.ready => true,
  AiPhase.indexing || AiPhase.paused => s!.indexed > 0,
  _ => false,
};

/// Home screen: notes grouped under day headers (newest day first), with
/// search, a calendar to jump to a day, and a button for a new note.
class TimelineScreen extends ConsumerStatefulWidget {
  const TimelineScreen({super.key});

  @override
  ConsumerState<TimelineScreen> createState() => _TimelineScreenState();
}

/// One row of the timeline: a day header or a note.
sealed class _Item {}

class _Header extends _Item {
  _Header(this.day);
  final DateTime day;
}

class _NoteItem extends _Item {
  _NoteItem(this.note);
  final Note note;
}

class _TimelineScreenState extends ConsumerState<TimelineScreen>
    with NoteSelection {
  final _scroll = ItemScrollController();
  final _query = TextEditingController();
  // Focused when search opens, not each time the field is rebuilt (as after
  // selection mode), so ending a selection does not raise the keyboard.
  final _queryFocus = FocusNode();
  bool _searching = false;
  SearchFilterState _filter = const SearchFilterState();
  // Session-only; not persisted.
  bool _newestFirst = false;

  // The "By meaning" results of [_meaningKey]; empty until they arrive.
  _MeaningKey? _meaningKey;
  List<String> _meaningIds = const [];
  Timer? _meaningTimer;

  /// Whether the answer for [_meaningKey] is still to come.
  bool _meaningPending = false;

  /// Bumped with [_meaningKey]: older answers are dropped.
  int _meaningRequest = 0;

  @override
  void initState() {
    super.initState();
    // A jump requested before this tab was first built.
    _handleJumpRequest();
  }

  /// After the next frame (when this tab is shown), consumes a
  /// [diaryJumpProvider] request: switches from the reading view to the day
  /// view (the reading view has no day list), leaves search and scrolls to
  /// the day.
  void _handleJumpRequest() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final day = ref.read(diaryJumpProvider);
      if (day == null) return;
      ref.read(diaryJumpProvider.notifier).clear();
      final reading =
          ref.read(displayPrefsProvider).homeView == HomeView.reading;
      if (reading || _searching) {
        if (reading) unawaited(_setHomeView(HomeView.days));
        if (_searching) _closeSearch();
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
      }
      final notes = ref.read(notesProvider).value ?? const <Note>[];
      await _scrollToDay(groupByEntryDate(notes), day);
    });
  }

  @override
  void dispose() {
    _meaningTimer?.cancel();
    _query.dispose();
    _queryFocus.dispose();
    super.dispose();
  }

  void _openNote(String id) => context.push('/note/$id');

  void _startSearch() {
    setState(() => _searching = true);
    _queryFocus.requestFocus();
  }

  void _closeSearch() => setState(() {
    _searching = false;
    _query.clear();
    _filter = const SearchFilterState();
  });

  Future<void> _openCalendar(List<DayGroup> groups) async {
    final byDay = {for (final g in groups) g.date: g.notes};
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      // Above the bottom bar, as dialogs are.
      useRootNavigator: true,
      showDragHandle: true,
      backgroundColor: NikkiColors.surface,
      builder: (sheet) => DayCalendar(
        markers: byDay,
        onSelected: (d) => Navigator.of(sheet).pop(d),
      ),
    );
    if (picked == null || !mounted) return;
    await _scrollToDay(groups, picked);
  }

  /// Scrolls the timeline to [day], or the nearest earlier day with notes.
  Future<void> _scrollToDay(List<DayGroup> groups, DateTime day) async {
    final g = jumpTargetIndex([for (final g in groups) g.date], day);
    if (g == null || !_scroll.isAttached) return;
    // Each header is followed by its notes.
    var index = 0;
    for (var i = 0; i < g; i++) {
      index += 1 + groups[i].notes.length;
    }
    await _scroll.scrollTo(
      index: index,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _setHomeView(HomeView v) async {
    try {
      await ref.read(displayPrefsProvider.notifier).setHomeView(v);
    } catch (_) {
      // The choice still applies for this session.
    }
  }

  /// Schedules the search for [key] if it is not the current one, dropping
  /// the results of the previous one; null stops searching. [exclude] are the
  /// keyword hits and [allowed] the notes passing the filters.
  void _syncMeaning(
    _MeaningKey? key, {
    Set<String> exclude = const {},
    Set<String> allowed = const {},
  }) {
    if (key == _meaningKey) return;
    _meaningKey = key;
    _meaningIds = const [];
    _meaningPending = key != null;
    _meaningTimer?.cancel();
    final request = ++_meaningRequest;
    if (key == null) return;
    _meaningTimer = Timer(_meaningDebounce, () async {
      var ids = const <String>[];
      try {
        ids = await ref.read(semanticSearchProvider)(
          key.query,
          exclude: exclude,
          passesFilters: allowed.contains,
        );
      } catch (_) {
        // As if nothing was close: the keyword results stand alone.
      }
      if (!mounted || request != _meaningRequest) return;
      setState(() {
        _meaningIds = ids;
        _meaningPending = false;
      });
    });
  }

  /// [_filter] without the album, year or tag that no longer has a chip.
  SearchFilterState _activeFilter(
    Organizer organizer,
    List<int> years,
    List<TagLabel> tags,
  ) {
    final albumId = _filter.albumId;
    return SearchFilterState(
      favorites: _filter.favorites,
      albumId: albumId != null && organizer.albumById(albumId) != null
          ? albumId
          : null,
      year: years.contains(_filter.year) ? _filter.year : null,
      tag: tags.any((t) => t.key == _filter.tag) ? _filter.tag : null,
    );
  }

  SearchFilters _searchFilters(SearchFilterState f, Organizer organizer) =>
      SearchFilters(
        favoriteIds: f.favorites ? organizer.favorites : null,
        albumNoteIds: f.albumId == null
            ? null
            : organizer.albumById(f.albumId!)?.noteIds,
        year: f.year,
        tagNoteIds: f.tag == null
            ? null
            : {
                for (final MapEntry(:key, :value) in organizer.noteTags.entries)
                  if (value.visible.contains(f.tag)) key,
              },
      );

  PreferredSizeWidget _appBar(
    List<DayGroup> groups,
    HomeView view, {
    required Widget filterBar,
  }) {
    final l = AppLocalizations.of(context);
    if (_searching) {
      return AppBar(
        leading: IconButton(
          tooltip: l.closeSearch,
          icon: const Icon(Icons.arrow_back),
          onPressed: _closeSearch,
        ),
        title: TextField(
          key: const ValueKey('search-field'),
          controller: _query,
          focusNode: _queryFocus,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: l.searchNotesHint,
            border: InputBorder.none,
          ),
          onChanged: (_) => setState(() {}),
        ),
        actions: [
          if (_query.text.isNotEmpty)
            IconButton(
              tooltip: l.clearSearch,
              icon: const Icon(Icons.close),
              onPressed: () => setState(_query.clear),
            ),
        ],
        bottom: PreferredSize(
          // Taller with large text, so the chips are not clipped.
          preferredSize: Size.fromHeight(
            42 + MediaQuery.textScalerOf(context).scale(14),
          ),
          child: filterBar,
        ),
      );
    }
    return AppBar(
      title: const Text('Nikki'),
      actions: [
        if (view == HomeView.reading)
          IconButton(
            tooltip: _newestFirst ? l.oldestFirst : l.newestFirst,
            icon: Icon(
              _newestFirst ? Icons.arrow_upward : Icons.arrow_downward,
            ),
            onPressed: () => setState(() => _newestFirst = !_newestFirst),
          )
        else ...[
          IconButton(
            tooltip: l.search,
            icon: const Icon(Icons.search),
            onPressed: _startSearch,
          ),
          IconButton(
            tooltip: l.calendar,
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () => _openCalendar(groups),
          ),
        ],
        IconButton(
          tooltip: view == HomeView.reading ? l.dayView : l.readingView,
          icon: Icon(
            view == HomeView.reading
                ? Icons.view_agenda_outlined
                : Icons.menu_book_outlined,
          ),
          onPressed: () => _setHomeView(
            view == HomeView.reading ? HomeView.days : HomeView.reading,
          ),
        ),
        IconButton(
          tooltip: l.settings,
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => context.push('/settings'),
        ),
      ],
    );
  }

  PreferredSizeWidget _selectionBar(Set<String> ids, Organizer? organizer) =>
      SelectionAppBar(
        count: ids.length,
        onClose: clearSelection,
        actions: [
          favoriteAction(ids, organizer),
          IconButton(
            tooltip: AppLocalizations.of(context).addToAlbum,
            icon: const Icon(Icons.photo_album_outlined),
            onPressed: () async {
              final saved = await showAlbumPickerSheet(context, ref, ids);
              if (saved && mounted) clearSelection();
            },
          ),
          tagsAction(ids),
          exportAction(ids),
        ],
      );

  Widget _card(
    Note note,
    Organizer? organizer,
    Set<String> selected, {
    bool showDate = false,
    String? highlightQuery,
  }) => selectableCard(
    note,
    selected,
    favorite: organizer?.isFavorite(note.id) ?? false,
    showDate: showDate,
    highlightQuery: highlightQuery,
  );

  Widget _timeline(
    List<DayGroup> groups,
    Organizer? organizer,
    Set<String> selected,
  ) {
    if (groups.isEmpty) {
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
    final items = <_Item>[
      for (final g in groups) ...[
        _Header(g.date),
        for (final n in g.notes) _NoteItem(n),
      ],
    ];
    return ScrollablePositionedList.builder(
      itemScrollController: _scroll,
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: items.length,
      itemBuilder: (context, i) => switch (items[i]) {
        _Header(:final day) => _DayHeader(day: day),
        _NoteItem(:final note) => _card(note, organizer, selected),
      },
    );
  }

  /// The keyword results [found], then the notes close [byMeaning].
  Widget _results(
    List<Note> found,
    List<Note> byMeaning,
    Organizer? organizer,
    Set<String> selected,
  ) {
    final l = AppLocalizations.of(context);
    if (found.isEmpty && byMeaning.isEmpty) {
      // Not "No notes match." yet: the model may still find some.
      if (_meaningPending) return const SizedBox.shrink();
      return Center(
        child: Text(
          l.noNotesMatch,
          style: const TextStyle(color: NikkiColors.textDim, fontSize: 16),
        ),
      );
    }
    // A null is the "By meaning" header.
    final items = <Note?>[
      ...found,
      if (byMeaning.isNotEmpty) ...[null, ...byMeaning],
    ];
    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 96),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final note = items[i];
        if (note == null) return _SectionHeader(l.searchByMeaning);
        return _card(
          note,
          organizer,
          selected,
          showDate: true,
          // The words of a "By meaning" result need not match.
          highlightQuery: i < found.length ? _query.text : null,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<DateTime?>(diaryJumpProvider, (_, day) {
      if (day != null) _handleJumpRequest();
    });
    final notes = ref.watch(notesProvider).value ?? const <Note>[];
    final groups = groupByEntryDate(notes);
    final view = ref.watch(displayPrefsProvider).homeView;
    final reading = view == HomeView.reading;
    final organizer = ref.watch(organizerProvider).value;
    final chips = organizer ?? Organizer.empty;
    final years = [
      ...{
        for (final n in notes)
          if (!n.deleted) n.entryDate.year,
      },
    ]..sort((a, b) => b.compareTo(a));
    final usedTags = {
      for (final n in notes)
        if (!n.deleted) ...chips.visibleTags(n.id),
    };
    final tags = [
      for (final t in allTagLabels(AppLocalizations.of(context), chips))
        if (usedTags.contains(t.key)) t,
    ];
    final filter = _activeFilter(chips, years, tags);
    final filters = _searchFilters(filter, chips);
    // The search results, newest first; null to show the timeline: not
    // searching, or nothing typed and no chip selected.
    final found =
        !reading &&
            _searching &&
            (_query.text.trim().isNotEmpty || !filter.isEmpty)
        ? [
            for (final g in groupByEntryDate(
              searchNotes(notes, _query.text, filters: filters),
            ))
              ...g.notes.reversed,
          ]
        : null;
    // Watched even while not searching, so it is known at the first keystroke.
    final canSearchByMeaning = ref.watch(
      aiStatusProvider.select((s) => _canSearchByMeaning(s.value)),
    );
    var byMeaning = const <Note>[];
    final query = _query.text.trim();
    if (found != null && canSearchByMeaning && query.length >= 2) {
      final exclude = {for (final n in found) n.id};
      final allowed = {
        for (final n in searchNotes(notes, '', filters: filters)) n.id: n,
      };
      _syncMeaning(
        (
          query: query,
          favorites: filter.favorites,
          albumId: filter.albumId,
          year: filter.year,
          tag: filter.tag,
        ),
        exclude: exclude,
        allowed: allowed.keys.toSet(),
      );
      // Checked again: notes may have changed since the search.
      byMeaning = [
        for (final id in _meaningIds)
          if (!exclude.contains(id)) ?allowed[id],
      ];
    } else {
      _syncMeaning(null);
    }
    // A note that left the view is no longer selected, even if it returns.
    final selected = visibleSelection([
      for (final n in found ?? notes) n.id,
      for (final n in byMeaning) n.id,
    ]);
    final selecting = selected.isNotEmpty;
    return selectionBackScope(
      selecting: selecting,
      onBack: !reading && _searching ? _closeSearch : null,
      child: Scaffold(
        key: const ValueKey('timeline'),
        appBar: selecting
            ? _selectionBar(selected, organizer)
            : _appBar(
                groups,
                view,
                filterBar: SearchFilterBar(
                  value: filter,
                  onChanged: (f) => setState(() => _filter = f),
                  organizer: chips,
                  years: years,
                  tags: tags,
                ),
              ),
        body: reading
            ? ReadingView(
                notes: notes,
                newestFirst: _newestFirst,
                onOpen: _openNote,
              )
            : found != null
            ? _results(found, byMeaning, organizer, selected)
            : _timeline(groups, organizer, selected),
        floatingActionButton: selecting
            ? null
            : FloatingActionButton(
                tooltip: AppLocalizations.of(context).newNote,
                onPressed: () => _openNote('new'),
                child: const Icon(Icons.add),
              ),
      ),
    );
  }
}

class _DayHeader extends ConsumerWidget {
  const _DayHeader({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _SectionHeader(
    formatDayHeader(
      day,
      ref.watch(displayPrefsProvider).dateFormat,
      appDateLocale(context),
    ),
  );
}

/// The heading of a group of notes.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(color: NikkiColors.accent, fontWeight: FontWeight.w600),
      ),
    ),
  );
}

/// A note in the timeline: title (or first body line), up to three lines
/// of plain-text preview, its tags, and the time (with the day when
/// [showDate]), with a small heart when [favorite].
class NoteCard extends ConsumerWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    this.showDate = false,
    this.highlightQuery,
    this.favorite = false,
    this.selected = false,
    this.onLongPress,
  });

  final Note note;
  final VoidCallback onTap;
  final bool showDate;

  /// Search text whose terms are highlighted in the title and preview.
  final String? highlightQuery;
  final bool favorite;
  final bool selected;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = cardText(note);
    final theme = Theme.of(context).textTheme;
    final locale = appDateLocale(context);
    final time = formatTime(note.createdAt, locale);
    final organizer = ref.watch(organizerProvider).value;
    final tags = organizer == null
        ? const <TagLabel>[]
        : noteTagLabels(AppLocalizations.of(context), organizer, note.id);
    return Card(
      key: ValueKey('note-${note.id}'),
      color: selected
          ? Color.alphaBlend(
              NikkiColors.accent.withValues(alpha: 0.18),
              NikkiColors.surface,
            )
          : NikkiColors.surface,
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: selected
            ? const BorderSide(color: NikkiColors.accent, width: 2)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      // InkWell adds a tap action but no role: announce the card as a button.
      child: Semantics(
        button: true,
        selected: selected ? true : null,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (text.title.isEmpty)
                  Text(
                    AppLocalizations.of(context).emptyNote,
                    style: theme.titleMedium?.copyWith(
                      color: NikkiColors.textDim,
                      fontStyle: FontStyle.italic,
                    ),
                  )
                else
                  HighlightedText(
                    text.title,
                    highlightQuery ?? '',
                    maxLines: 2,
                    style: theme.titleMedium?.copyWith(
                      color: NikkiColors.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (text.preview.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  HighlightedText(
                    text.preview,
                    highlightQuery ?? '',
                    maxLines: 3,
                    style: theme.bodyMedium?.copyWith(color: NikkiColors.text),
                  ),
                ],
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  CardTagChips(
                    tags: tags,
                    color: selected ? NikkiColors.text : null,
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        showDate
                            ? '${formatDate(note.entryDate, ref.watch(displayPrefsProvider).dateFormat)}'
                                  ' · $time'
                            : time,
                        // Dimmed text is too faint on the selected color.
                        style: theme.labelMedium?.copyWith(
                          color: selected
                              ? NikkiColors.text
                              : NikkiColors.textDim,
                        ),
                      ),
                    ),
                    if (favorite) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.favorite,
                        size: 14,
                        color: NikkiColors.accent,
                        semanticLabel: AppLocalizations.of(context).favorites,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
