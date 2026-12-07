import 'dart:ui' show PlatformDispatcher;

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
