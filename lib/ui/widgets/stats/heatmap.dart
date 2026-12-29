import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme.dart';

/// The days a heatmap covers: whole weeks from the Monday [start] to the
/// Sunday [end]; only days from [first] to [last] are drawn.
typedef HeatmapRange = ({
  DateTime start,
  DateTime end,
  DateTime first,
  DateTime last,
});

DateTime _addDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days);

/// For [today]'s year: the last 12 months, up to [today], in the weeks
/// ending this week. For an earlier [year]: that calendar year.
HeatmapRange heatmapRange(int year, DateTime today) {
  final t = DateTime(today.year, today.month, today.day);
  final (first, last) = year == t.year
      ? (_addDays(_sameDayYearBefore(t), 1), t)
      : (DateTime(year), DateTime(year, 12, 31));
  return (
    start: _addDays(first, 1 - first.weekday),
    end: _addDays(last, 7 - last.weekday),
    first: first,
    last: last,
  );
}

/// [d]'s day a year earlier, clamped to the month's end (29 February gives
/// 28 February).
DateTime _sameDayYearBefore(DateTime d) {
  final lastDay = DateTime(d.year - 1, d.month + 1, 0).day;
  return DateTime(d.year - 1, d.month, d.day > lastDay ? lastDay : d.day);
}

/// Days with notes in [range]'s drawn days.
int daysWrittenIn(HeatmapRange range, Map<DateTime, int> notesPerDay) =>
    notesPerDay.keys
        .where((d) => !d.isBefore(range.first) && !d.isAfter(range.last))
        .length;

/// Cell color for [count] notes: four intensity steps of the accent.
Color heatmapColor(int count) => switch (count) {
  0 => NikkiColors.surfaceHigh,
  1 => NikkiColors.accent.withValues(alpha: 0.35),
  2 => NikkiColors.accent.withValues(alpha: 0.65),
  _ => NikkiColors.accent,
};

const _cell = 16.0;
const _gap = 3.0;
const _pitch = _cell + _gap;

/// A GitHub-style grid of [range]: a column per week, Monday at the top,
/// with month labels, Mon/Wed/Fri row labels and an intensity legend.
/// Scrolls sideways; [scrollToEnd] starts at the newest
/// week. Tapping a day with notes calls [onDayTap]. The grid is hidden
/// from screen readers: the caller gives a summary.
class Heatmap extends StatelessWidget {
  const Heatmap({
    super.key,
    required this.range,
    required this.notesPerDay,
    required this.onDayTap,
    required this.lessLabel,
    required this.moreLabel,
    this.scrollToEnd = false,
    this.locale,
  });

  final HeatmapRange range;
  final Map<DateTime, int> notesPerDay;
  final ValueChanged<DateTime> onDayTap;
  final bool scrollToEnd;

  /// The ends of the intensity legend, e.g. "Less" and "More".
  final String lessLabel;
  final String moreLabel;

  /// The `intl` locale for month names.
  final String? locale;

  @override
  Widget build(BuildContext context) {
    final weeks = (range.end.difference(range.start).inHours / 24 / 7).ceil();
    final labelStyle = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: NikkiColors.textDim);
    final labelHeight =
        MediaQuery.textScalerOf(context).scale(labelStyle?.fontSize ?? 11) *
            1.4 +
        4;
    final months = DateFormat.MMM(locale);
    final narrowDays = DateFormat.EEEEE(locale);
    final grid = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: scrollToEnd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: weeks * _pitch,
            height: labelHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (var w = 0; w < weeks; w++)
                  for (var r = 0; r < 7; r++)
                    if (_addDays(range.start, w * 7 + r) case final d
                        when d.day == 1 &&
                            !d.isBefore(range.first) &&
                            !d.isAfter(range.last))
                      Positioned(
                        left: w * _pitch,
                        top: 0,
                        child: Text(
                          months.format(d),
                          maxLines: 1,
                          softWrap: false,
                          style: labelStyle,
                        ),
                      ),
              ],
            ),
          ),
          Row(
            children: [
              for (var w = 0; w < weeks; w++)
                Column(
                  children: [
                    for (var r = 0; r < 7; r++)
                      _day(_addDays(range.start, w * 7 + r)),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
    // Monday, Wednesday and Friday, as narrow names.
    final weekdays = SizedBox(
      key: const ValueKey('heatmap-weekdays'),
      width: 18,
      child: Column(
        children: [
          SizedBox(height: labelHeight),
          for (var r = 0; r < 7; r++)
            SizedBox(
              height: _pitch,
              child: r.isEven && r < 6
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      // 1 January 2024 was a Monday.
                      child: Text(
                        narrowDays.format(DateTime(2024, 1, 1 + r)),
                        style: labelStyle,
                      ),
                    )
                  : null,
            ),
        ],
      ),
    );
    return ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              weekdays,
              const SizedBox(width: 4),
              Expanded(child: grid),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              Text(lessLabel, style: labelStyle),
              for (final count in [0, 1, 2, 3])
                Container(
                  width: _cell,
                  height: _cell,
                  decoration: BoxDecoration(
                    color: heatmapColor(count),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              Text(moreLabel, style: labelStyle),
            ],
          ),
        ],
      ),
    );
  }

  Widget _day(DateTime d) {
    final shown = !d.isBefore(range.first) && !d.isAfter(range.last);
    if (!shown) return const SizedBox(width: _pitch, height: _pitch);
    final count = notesPerDay[d] ?? 0;
    String two(int v) => v.toString().padLeft(2, '0');
    return GestureDetector(
      key: ValueKey('heatmap-day-${d.year}-${two(d.month)}-${two(d.day)}'),
      behavior: HitTestBehavior.opaque,
      onTap: count == 0 ? null : () => onDayTap(d),
      child: Padding(
        padding: const EdgeInsets.all(_gap / 2),
        child: Container(
          width: _cell,
          height: _cell,
          decoration: BoxDecoration(
            color: heatmapColor(count),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
    );
  }
}
