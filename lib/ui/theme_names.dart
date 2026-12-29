import '../l10n/app_localizations.dart';
import '../organizer/organizer.dart';

/// The name shown for [theme] in the language of [l].
String themeDisplayName(AppLocalizations l, ThemeTag theme) => switch (theme) {
  ThemeTag.lavoro => l.themeLavoro,
  ThemeTag.salute => l.themeSalute,
  ThemeTag.famiglia => l.themeFamiglia,
  ThemeTag.crescitaPersonale => l.themeCrescitaPersonale,
  ThemeTag.sonno => l.themeSonno,
  ThemeTag.amicizia => l.themeAmicizia,
  ThemeTag.amore => l.themeAmore,
  ThemeTag.stress => l.themeStress,
};
