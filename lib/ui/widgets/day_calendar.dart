import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../l10n/app_localizations.dart';
import '../../notes/note.dart';
import '../dates.dart';
import '../theme.dart';

/// Month calendar; days with notes carry an accent dot. Calls [onSelected]
/// with the chosen day (local, date-only).
class DayCalendar extends StatefulWidget {
  const DayCalendar({
    super.key,
    this.selected,
    required this.onSelected,
    this.markers = const {},
  });

  /// The day shown as selected, if any; its month is shown first and
  /// whenever it changes.
  final DateTime? selected;
  final Map<DateTime, List<Note>> markers;
  final ValueChanged<DateTime> onSelected;

  @override
  State<DayCalendar> createState() => _DayCalendarState();
}

class _DayCalendarState extends State<DayCalendar> {
  late DateTime _focused = widget.selected ?? DateTime.now();
  PageController? _pages;

  @override
  void didUpdateWidget(DayCalendar old) {
    super.didUpdateWidget(old);
    final selected = widget.selected;
    if (selected != null && selected != old.selected) _focused = selected;
  }

  List<Note> _events(DateTime d) =>
      widget.markers[DateTime(d.year, d.month, d.day)] ?? const [];

  @override
  Widget build(BuildContext context) {
    const text = TextStyle(color: NikkiColors.text);
    const dim = TextStyle(color: NikkiColors.textDim);
    // table_calendar's own header is built from package:flutter/material
    // widgets, which need that library's Material ancestor; ours is drawn
    // with material_ui instead.
    final locale = appDateLocale(context);
    final l = AppLocalizations.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: l.previousMonth,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _pages?.previousPage(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                  ),
                ),
                Expanded(
                  child: Text(
                    DateFormat.yMMMM(locale).format(_focused),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: NikkiColors.text,
                      fontSize: 17,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l.nextMonth,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => _pages?.nextPage(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                  ),
                ),
              ],
            ),
            TableCalendar<Note>(
              locale: locale,
              firstDay: firstEntryDay,
              lastDay: lastEntryDay,
              focusedDay: _focused,
              headerVisible: false,
              startingDayOfWeek: StartingDayOfWeek.monday,
              availableGestures: AvailableGestures.horizontalSwipe,
              eventLoader: _events,
              onCalendarCreated: (c) => _pages = c,
              onPageChanged: (d) => setState(() => _focused = d),
              selectedDayPredicate: (d) => isSameDay(d, widget.selected),
              onDaySelected: (selected, _) => widget.onSelected(
                DateTime(selected.year, selected.month, selected.day),
              ),
              daysOfWeekStyle: const DaysOfWeekStyle(
                weekdayStyle: dim,
                weekendStyle: dim,
              ),
              calendarStyle: CalendarStyle(
                defaultTextStyle: text,
                weekendTextStyle: text,
                outsideTextStyle: dim,
                todayTextStyle: const TextStyle(
                  color: NikkiColors.accent,
                  fontWeight: FontWeight.w700,
                ),
                selectedTextStyle: const TextStyle(
                  color: NikkiColors.background,
                  fontWeight: FontWeight.w700,
                ),
                selectedDecoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: NikkiColors.accent,
                ),
                todayDecoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: NikkiColors.accent),
                ),
              ),
              calendarBuilders: CalendarBuilders<Note>(
                markerBuilder: (context, day, events) => events.isEmpty
                    ? null
                    : Positioned(
                        bottom: 6,
                        child: Container(
                          key: const ValueKey('calendar-dot'),
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: NikkiColors.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
