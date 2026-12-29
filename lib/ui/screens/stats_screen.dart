import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../notes/note.dart';
import '../../organizer/organizer.dart';
import '../../stats/diary_stats.dart';
import '../dates.dart';
import '../preferences.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets/stats/bar_charts.dart';
import '../widgets/stats/heatmap.dart';
import '../widgets/tag_chips.dart';
import 'note_preview.dart';

/// The most tags in the themes chart.
const _themeBars = 8;

/// The Statistics tab: read-only figures computed in memory from the live
/// notes and the organizer.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  // Rebuild at midnight and on resume, so "today" is never stale.
  Timer? _midnight;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _scheduleMidnight();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = ref.read(clockProvider)();
    final next = DateTime(now.year, now.month, now.day + 1);
    // A second late, so the clock is surely past midnight.
    _midnight = Timer(
      next.difference(now) + const Duration(seconds: 1),
      _refresh,
    );
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {});
    _scheduleMidnight();
  }

  /// The year shown by the heatmap and the month chart; null for this year.
  int? _year;

  // The last computation and what it was computed from.
  List<Note>? _notes;
  Organizer? _organizer;
  DateTime? _today;
  DiaryStats? _stats;

  DiaryStats _compute(List<Note> notes, Organizer? organizer, DateTime today) {
    if (_stats == null ||
        !identical(notes, _notes) ||
        !identical(organizer, _organizer) ||
        today != _today) {
      _stats = computeStats(notes, today: today, organizer: organizer);
      _notes = notes;
      _organizer = organizer;
      _today = today;
    }
    return _stats!;
  }

  void _openDay(DateTime day) {
    ref.read(diaryJumpProvider.notifier).request(day);
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final notes = ref.watch(notesProvider).value ?? const <Note>[];
    final organizer = ref.watch(organizerProvider).value;
    final now = ref.watch(clockProvider)();
    final today = DateTime(now.year, now.month, now.day);
    final stats = _compute(notes, organizer, today);
    return Scaffold(
      key: const ValueKey('stats'),
      appBar: AppBar(title: Text(l.navStats)),
      body: stats.noteCount == 0
          ? _empty(l)
          : _content(context, l, stats, today),
    );
  }

  Widget _empty(AppLocalizations l) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.insights_outlined,
            size: 64,
            color: NikkiColors.textDim,
          ),
          const SizedBox(height: 16),
          Text(
            l.statsEmpty,
            textAlign: TextAlign.center,
            style: const TextStyle(color: NikkiColors.textDim, fontSize: 16),
          ),
        ],
      ),
    ),
  );

  Widget _content(
    BuildContext context,
    AppLocalizations l,
    DiaryStats stats,
    DateTime today,
  ) {
    final locale = appDateLocale(context);
    final number = NumberFormat.decimalPattern(locale);
    // This year first, then the earlier years with notes.
    final years = {today.year, ...stats.years}.toList()
      ..sort((a, b) => b.compareTo(a));
    final year = years.contains(_year) ? _year! : today.year;
    final index = years.indexOf(year);
    final range = heatmapRange(year, today);
    final written = daysWrittenIn(range, stats.notesPerDay);
    final months = DateFormat.MMM(locale);
    final weekdays = DateFormat.E(locale);
    // Most used first; ties in the order of the tag chips.
    final tags =
        [
          for (final (i, tag) in allTagLabels(
            l,
            _organizer ?? Organizer.empty,
          ).indexed)
            if (stats.themeCounts[tag.key] case final count?)
              (index: i, name: tag.name, count: count),
        ]..sort(
          (a, b) => a.count != b.count ? b.count - a.count : a.index - b.index,
        );
    final themes = tags.take(_themeBars).toList();
    return SingleChildScrollView(
      key: const ValueKey('stats-scroll'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _tileRow(
            _SummaryTile(
              key: const ValueKey('stat-notes'),
              label: l.statNotes,
              value: number.format(stats.noteCount),
            ),
            _SummaryTile(
              key: const ValueKey('stat-words'),
              label: l.statWords,
              value: number.format(stats.wordCount),
            ),
          ),
          _tileRow(
            _SummaryTile(
              key: const ValueKey('stat-average'),
              label: l.statAverageWords,
              value: number.format(stats.averageWords),
            ),
            _SummaryTile(
              key: const ValueKey('stat-days'),
              label: l.statDaysWritten,
              value: number.format(stats.daysWritten),
            ),
          ),
          _tileRow(
            _SummaryTile(
              key: const ValueKey('stat-current-streak'),
              label: l.statCurrentStreak,
              value: l.dayCount(stats.currentStreak),
            ),
            _SummaryTile(
              key: const ValueKey('stat-longest-streak'),
              label: l.statLongestStreak,
              value: l.dayCount(stats.longestStreak),
            ),
          ),
          const SizedBox(height: 8),
          _Section(
            title: l.heatmapTitle,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: l.previousYear,
                    icon: const Icon(Icons.chevron_left),
                    onPressed: index < years.length - 1
                        ? () => setState(() => _year = years[index + 1])
                        : null,
                  ),
                  Text(
                    '$year',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: NikkiColors.text),
                  ),
                  IconButton(
                    tooltip: l.nextYear,
                    icon: const Icon(Icons.chevron_right),
                    onPressed: index > 0
                        ? () => setState(() => _year = years[index - 1])
                        : null,
                  ),
                ],
              ),
              Heatmap(
                key: ValueKey('heatmap-$year'),
                range: range,
                notesPerDay: stats.notesPerDay,
                onDayTap: _openDay,
                lessLabel: l.heatmapLess,
                moreLabel: l.heatmapMore,
                scrollToEnd: year == today.year,
                locale: locale,
              ),
              const SizedBox(height: 8),
              // The heatmap's summary for screen readers, in its own node.
              Semantics(
                container: true,
                child: Text(
                  year == today.year
                      ? l.heatmapSummaryRecent(written)
                      : l.heatmapSummaryYear(written, '$year'),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: NikkiColors.textDim),
                ),
              ),
            ],
          ),
          _Section(
            title: l.notesPerMonth,
            children: [
              VerticalBarChart(
                values: stats.notesPerMonth(year),
                labels: [
                  for (var m = 1; m <= 12; m++)
                    months.format(DateTime(2000, m)),
                ],
              ),
            ],
          ),
          _Section(
            title: l.notesPerWeekday,
            children: [
              HorizontalBarChart(
                values: stats.weekdayCounts,
                // 1 January 2024 was a Monday.
                labels: [
                  for (var d = 0; d < 7; d++)
                    weekdays.format(DateTime(2024, 1, 1 + d)),
                ],
              ),
            ],
          ),
          _Section(
            title: l.notesPerTimeOfDay,
            children: [
              HorizontalBarChart(
                values: stats.timeOfDayCounts,
                labels: [
                  for (final band in DayBand.values)
                    switch (band) {
                      DayBand.night => l.timeNight,
                      DayBand.morning => l.timeMorning,
                      DayBand.afternoon => l.timeAfternoon,
                      DayBand.evening => l.timeEvening,
                    },
                ],
              ),
            ],
          ),
          if (themes.isNotEmpty)
            _Section(
              title: l.mostFrequentThemes,
              children: [
                HorizontalBarChart(
                  values: [for (final t in themes) t.count],
                  labels: [for (final t in themes) t.name],
                ),
              ],
            ),
          _curiosities(context, l, stats),
        ],
      ),
    );
  }

  Widget _tileRow(Widget a, Widget b) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: a),
          const SizedBox(width: 8),
          Expanded(child: b),
        ],
      ),
    ),
  );

  Widget _curiosities(BuildContext context, AppLocalizations l, DiaryStats s) {
    final longest = s.longestNote;
    final first = s.firstNote;
    final album = s.largestAlbum;
    final dateFormat = ref.watch(displayPrefsProvider).dateFormat;
    String titleOf(Note n) {
      final t = cardText(n, previewLines: 0).title;
      return t.isEmpty ? l.emptyNote : t;
    }

    final rows = [
      if (longest != null)
        _CuriosityRow(
          key: const ValueKey('curiosity-longest'),
          leading: const Icon(Icons.notes, color: NikkiColors.accent),
          title: l.longestNote,
          subtitle: '${titleOf(longest)} · ${l.wordCount(s.longestNoteWords)}',
          onTap: () => context.push('/note/${longest.id}'),
        ),
      if (first != null)
        _CuriosityRow(
          key: const ValueKey('curiosity-first'),
          leading: const Icon(Icons.flag_outlined, color: NikkiColors.accent),
          title: l.firstNote,
          subtitle: formatDate(first.entryDate, dateFormat),
          onTap: () => context.push('/note/${first.id}'),
        ),
      if (album != null)
        _CuriosityRow(
          key: const ValueKey('curiosity-album'),
          leading: Text(album.emoji, style: const TextStyle(fontSize: 24)),
          title: l.largestAlbum,
          subtitle: '${album.name} · ${l.noteCount(s.largestAlbumCount)}',
          onTap: () => context.go('/albums/${album.id}'),
        ),
      if (s.favoriteCount > 0)
        _CuriosityRow(
          key: const ValueKey('curiosity-favorites'),
          leading: const Icon(Icons.favorite, color: NikkiColors.accent),
          title: l.favorites,
          subtitle: l.noteCount(s.favoriteCount),
          onTap: () => context.go('/albums/favorites'),
        ),
    ];
    return _Section(title: l.curiosities, padded: false, children: rows);
  }
}

/// A card with a heading and [children].
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.children,
    this.padded = true,
  });

  final String title;
  final List<Widget> children;

  /// Whether [children] are inset; list rows bring their own padding.
  final bool padded;

  @override
  Widget build(BuildContext context) => Card(
    color: NikkiColors.surface,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 8),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: EdgeInsets.symmetric(vertical: 16, horizontal: padded ? 16 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: padded ? 0 : 16),
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: NikkiColors.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );
}

/// A summary figure: a large [value] over its [label].
class _SummaryTile extends StatelessWidget {
  const _SummaryTile({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Card(
      color: NikkiColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Shrinks rather than breaking a long number.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: theme.headlineSmall?.copyWith(
                    color: NikkiColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: theme.bodyMedium?.copyWith(color: NikkiColors.textDim),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tappable curiosity: [leading], [title] and [subtitle], at least 48dp
/// tall.
class _CuriosityRow extends StatelessWidget {
  const _CuriosityRow({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 56,
    leading: leading,
    title: Text(title, style: const TextStyle(color: NikkiColors.text)),
    subtitle: Text(
      subtitle,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: NikkiColors.textDim),
    ),
    trailing: const Icon(Icons.chevron_right, color: NikkiColors.textDim),
    onTap: onTap,
  );
}
