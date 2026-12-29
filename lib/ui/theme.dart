import 'package:material_ui/material_ui.dart';

/// Nikki's fixed dark palette.
class NikkiColors {
  const NikkiColors._();

  static const background = Color(0xFF0E0F11);
  static const surface = Color(0xFF17191C);
  static const surfaceHigh = Color(0xFF202327);
  static const text = Color(0xFFE8E6E3);
  static const textDim = Color(0xFF8A8F98);
  static const accent = Color(0xFFE0B15C);
  static const danger = Color(0xFFE5484D);

  /// Album tile backgrounds, indexed by `Album.color`: muted, deep tones
  /// that sit on the dark background and keep white text readable.
  static const albumPalette = [
    Color(0xFF9C4A3A), // terracotta
    Color(0xFF8A6420), // ochre
    Color(0xFF5E6B2E), // olive
    Color(0xFF2F6B4F), // forest
    Color(0xFF1F6B6E), // teal
    Color(0xFF2F5D8C), // ocean
    Color(0xFF4A4F9A), // indigo
    Color(0xFF6E4A8E), // plum
    Color(0xFF9A3F66), // rose
    Color(0xFF4E5964), // slate
  ];
}

/// Material 3 dark theme; Nikki has no light theme.
ThemeData buildDarkTheme() {
  final scheme = const ColorScheme.dark(
    primary: NikkiColors.accent,
    onPrimary: NikkiColors.background,
    surface: NikkiColors.background,
    onSurface: NikkiColors.text,
    onSurfaceVariant: NikkiColors.textDim,
    surfaceContainer: NikkiColors.surface,
    surfaceContainerHigh: NikkiColors.surfaceHigh,
    error: NikkiColors.danger,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: NikkiColors.background,
    // The default indicator is the scheme's unset secondary color.
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: NikkiColors.surface,
      indicatorColor: NikkiColors.surfaceHigh,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? NikkiColors.accent
              : NikkiColors.textDim,
        ),
      ),
    ),
  );
}
