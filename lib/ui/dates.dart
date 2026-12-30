import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart'
    show BuildContext, Locale, Localizations;

import 'preferences.dart' show DateFormatChoice;

/// The first of [locale]'s `intl` names whose date data is initialised
/// (`initializeDateFormatting` in `main`), or null.
String? _knownDateLocale(Locale locale) {
  for (final c in [
    locale.toLanguageTag().replaceAll('-', '_'),
    locale.languageCode,
  ]) {
    try {
      if (DateFormat.localeExists(c)) return c;
    } catch (_) {
      // Unknown locale: try the next name.
    }
  }
  return null;
}

/// The device locale for `intl` date formats, if its data is initialised;
/// otherwise null (intl's default).
String? deviceDateLocale() =>
    _knownDateLocale(PlatformDispatcher.instance.locale);

/// The `intl` locale for dates in the app's language
/// ([Localizations.localeOf]); the device locale if that has no date data.
String? appDateLocale(BuildContext context) =>
    _knownDateLocale(Localizations.localeOf(context)) ?? deviceDateLocale();

/// The date in the chosen format, e.g. "07/12/2026".
String formatDate(DateTime day, DateFormatChoice f) =>
    DateFormat(f.pattern).format(day);

/// Day header: weekday name and date, e.g. "Monday 07/12/2026".
String formatDayHeader(DateTime day, DateFormatChoice f, String? locale) =>
    '${DateFormat.EEEE(locale).format(day)} ${formatDate(day, f)}';

/// Local time of day, e.g. "18:05".
String formatTime(DateTime instant, String? locale) =>
    DateFormat.Hm(locale).format(instant.toLocal());

/// Local date and time, e.g. "07/12/2026, 18:05".
String formatDateTime(DateTime instant, DateFormatChoice f, String? locale) {
  final local = instant.toLocal();
  return '${formatDate(local, f)}, ${DateFormat.Hm(locale).format(local)}';
}

/// The days a note can have, both included.
final firstEntryDay = DateTime(1900);
final lastEntryDay = DateTime(2100, 12, 31);

/// The local day typed as [text] in the format [f]; days and months may have
/// one digit. Null if it is unfinished, does not exist or is not between
/// [firstEntryDay] and [lastEntryDay].
DateTime? parseDate(String text, DateFormatChoice f) {
  final parts = text.split(f.separator);
  final units = f.pattern.split(f.separator);
  if (parts.length != units.length) return null;
  final values = <String, int>{};
  for (final (i, unit) in units.indexed) {
    final part = parts[i];
    final shortest = unit.length == 4 ? 4 : 1;
    if (part.length < shortest || part.length > unit.length) return null;
    final value = int.tryParse(part);
    if (value == null) return null;
    values[unit] = value;
  }
  final (y, m, d) = (values['yyyy']!, values['MM']!, values['dd']!);
  final day = DateTime(y, m, d);
  // DateTime rolls 31 February over to March.
  if (day.year != y || day.month != m || day.day != d) return null;
  return day.isBefore(firstEntryDay) || day.isAfter(lastEntryDay) ? null : day;
}

/// Lets a date be typed as digits only: adds the separators of [format]
/// while text is added at the end. Edits elsewhere, and deletions, are left
/// as they are.
class DateInputFormatter extends TextInputFormatter {
  DateInputFormatter(this.format);

  final DateFormatChoice format;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    final atEnd = newValue.selection.extentOffset >= text.length;
    if (atEnd && !oldValue.text.startsWith(text)) {
      final formatted = _format(text);
      return TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
    final allowed = RegExp('^[0-9${RegExp.escape(format.separator)}]*\$');
    return text.length <= format.pattern.length && allowed.hasMatch(text)
        ? newValue
        : oldValue;
  }

  /// Any character that is not a digit or a letter counts as a separator.
  String _format(String text) {
    final sizes = [
      for (final unit in format.pattern.split(format.separator)) unit.length,
    ];
    final out = StringBuffer();
    var group = 0;
    var digits = '';
    void next(String value) {
      out
        ..write(value)
        ..write(format.separator);
      group++;
      digits = '';
    }

    for (final c in text.split('')) {
      final last = group == sizes.length - 1;
      if (RegExp('[0-9]').hasMatch(c)) {
        if (digits.length < sizes[group]) digits += c;
        if (!last && digits.length == sizes[group]) next(digits);
      } else if (!last &&
          digits.isNotEmpty &&
          sizes[group] == 2 &&
          !RegExp('[A-Za-z]').hasMatch(c)) {
        next(digits.padLeft(2, '0'));
      }
    }
    return '$out$digits';
  }
}
