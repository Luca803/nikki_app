import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../l10n/app_localizations.dart';
import '../../notes/grouping.dart';
import '../../notes/note.dart';
import '../../notes/search.dart';
import '../../organizer/organizer.dart';
import '../dates.dart';
import '../organizer_update.dart';
import '../preferences.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets/day_calendar.dart';
import '../widgets/selection_app_bar.dart';
import 'note_preview.dart';
import 'reading_view.dart';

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

class _TimelineScreenState extends ConsumerState<TimelineScreen> {
  final _scroll = ItemScrollController();
  final _query = TextEditingController();
  bool _searching = false;
  // Session-only; not persisted.
  bool _newestFirst = false;
  // Selection mode is on while this is not empty.
  final Set<String> _selected = {};

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _openNote(String id) => context.push('/note/$id');

  void _toggle(String id) => setState(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  void _clearSelection() => setState(_selected.clear);

  void _startSearch() => setState(() => _searching = true);

  void _closeSearch() => setState(() {
    _searching = false;
    _query.clear();
  });

  Future<void> _openCalendar(List<DayGroup> groups) async {
    final byDay = {for (final g in groups) g.date: g.notes};
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      backgroundColor: NikkiColors.surface,
      builder: (sheet) => DayCalendar(
        markers: byDay,
        onSelected: (d) => Navigator.of(sheet).pop(d),
      ),
    );
    if (picked == null || !mounted) return;
    final g = jumpTargetIndex([for (final g in groups) g.date], picked);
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

  PreferredSizeWidget _appBar(List<DayGroup> groups, HomeView view) {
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
          autofocus: true,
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

  /// Adds the heart to [ids], or removes it when they all have it.
  PreferredSizeWidget _selectionBar(Set<String> ids, Organizer? organizer) {
    final l = AppLocalizations.of(context);
    final allFavorites = ids.every((id) => organizer?.isFavorite(id) ?? false);
    return SelectionAppBar(
      count: ids.length,
      onClose: _clearSelection,
      actions: [
        IconButton(
          tooltip: allFavorites ? l.removeFromFavorites : l.addToFavorites,
          icon: Icon(
            allFavorites ? Icons.favorite : Icons.favorite_border,
            color: NikkiColors.accent,
          ),
          onPressed: () => updateOrganizer(
            context,
            ref.read(appServicesProvider),
            (o) => o.setFavorite(ids, !allFavorites),
          ),
        ),
      ],
    );
  }

  Widget _card(
    Note note,
    Organizer? organizer,
    Set<String> selected, {
    bool showDate = false,
  }) => NoteCard(
    note: note,
    showDate: showDate,
    favorite: organizer?.isFavorite(note.id) ?? false,
    selected: selected.contains(note.id),
    onTap: () => selected.isEmpty ? _openNote(note.id) : _toggle(note.id),
    onLongPress: () => _toggle(note.id),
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

  Widget _results(
    List<Note> found,
    Organizer? organizer,
    Set<String> selected,
  ) {
    if (found.isEmpty) {
      return Center(
        child: Text(
          AppLocalizations.of(context).noNotesMatch,
          style: const TextStyle(color: NikkiColors.textDim, fontSize: 16),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 96),
      itemCount: found.length,
      itemBuilder: (context, i) =>
          _card(found[i], organizer, selected, showDate: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(notesProvider).value ?? const <Note>[];
    final groups = groupByEntryDate(notes);
    final view = ref.watch(displayPrefsProvider).homeView;
    final reading = view == HomeView.reading;
    final organizer = ref.watch(organizerProvider).value;
    // The search results, newest first; null when not searching.
    final found = !reading && _searching
        ? [
            for (final g in groupByEntryDate(searchNotes(notes, _query.text)))
              ...g.notes.reversed,
          ]
        : null;
    // A note that left the view is no longer selected, even if it returns.
    final visible = {for (final n in found ?? notes) n.id};
    _selected.retainAll(visible);
    final selected = {..._selected};
    final selecting = selected.isNotEmpty;
    return PopScope(
      canPop: !selecting && (reading || !_searching),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (selecting) {
          _clearSelection();
        } else if (!reading && _searching) {
          _closeSearch();
        }
      },
      child: Scaffold(
        key: const ValueKey('timeline'),
        appBar: selecting
            ? _selectionBar(selected, organizer)
            : _appBar(groups, view),
        body: reading
            ? ReadingView(
                notes: notes,
                newestFirst: _newestFirst,
                onOpen: _openNote,
              )
            : found != null
            ? _results(found, organizer, selected)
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
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
    child: Semantics(
      header: true,
      child: Text(
        formatDayHeader(
          day,
          ref.watch(displayPrefsProvider).dateFormat,
          appDateLocale(context),
        ),
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(color: NikkiColors.accent, fontWeight: FontWeight.w600),
      ),
    ),
  );
}

/// A note in the timeline: title (or first body line), up to three lines
/// of plain-text preview, and the time (with the day when [showDate]), with
/// a small heart when [favorite].
class NoteCard extends ConsumerWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    this.showDate = false,
    this.favorite = false,
    this.selected = false,
    this.onLongPress,
  });

  final Note note;
  final VoidCallback onTap;
  final bool showDate;
  final bool favorite;
  final bool selected;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = cardText(note);
    final theme = Theme.of(context).textTheme;
    final locale = appDateLocale(context);
    final time = formatTime(note.createdAt, locale);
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
                  Text(
                    text.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.titleMedium?.copyWith(
                      color: NikkiColors.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (text.preview.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    text.preview,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.bodyMedium?.copyWith(color: NikkiColors.text),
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
                        style: theme.labelMedium?.copyWith(
                          color: NikkiColors.textDim,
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
