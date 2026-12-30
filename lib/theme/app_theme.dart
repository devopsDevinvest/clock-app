import 'package:flutter/material.dart';

/// Status colors that read well on both the light and the dark theme.
class AppColors {
  static const success = Color(0xFF4F8A66);
  static const danger = Color(0xFFC4554B);
  static const warning = Color(0xFFC08A2E);
  static const info = Color(0xFF4A7FA8);
  static const leave = Color(0xFF8A72AB);
}

/// Shared look: flat surfaces, hairline borders and one accent color.
ThemeData buildAppTheme(Map<String, Color> colors, {required bool isDark}) {
  final accent = colors['accent']!;
  final onAccent = colors['onAccent']!;
  final surface = colors['cardBackground']!;
  final text = colors['textColor']!;
  final border = colors['border']!;
  final muted = colors['muted']!;

  final base = isDark ? const ColorScheme.dark() : const ColorScheme.light();
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 16);
  const buttonText = TextStyle(
      fontFamily: 'SchibstedGrotesk', fontSize: 14, fontWeight: FontWeight.w600);

  OutlineInputBorder inputBorder(Color color, [double width = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    fontFamily: 'SchibstedGrotesk',
    colorScheme: base.copyWith(
      primary: accent,
      onPrimary: onAccent,
      secondary: accent,
      onSecondary: onAccent,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: muted,
      outline: border,
      outlineVariant: border,
      error: AppColors.danger,
      surfaceTint: Colors.transparent,
    ),
    scaffoldBackgroundColor: colors['background'],
    cardColor: surface,
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: border),
      ),
    ),
    dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: border),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: onAccent,
        disabledBackgroundColor: border,
        disabledForegroundColor: muted,
        elevation: 0,
        shape: buttonShape,
        padding: buttonPadding,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: text,
        side: BorderSide(color: border),
        shape: buttonShape,
        padding: buttonPadding,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
          foregroundColor: accent, shape: buttonShape, textStyle: buttonText),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        foregroundColor: muted,
        selectedForegroundColor: accent,
        selectedBackgroundColor: accent.withValues(alpha: 0.1),
        side: BorderSide(color: border),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: inputBorder(border),
      enabledBorder: inputBorder(border),
      focusedBorder: inputBorder(accent, 1.5),
      labelStyle: TextStyle(color: muted),
      hintStyle: TextStyle(color: muted),
      prefixIconColor: muted,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: onAccent,
      elevation: 0,
      highlightElevation: 0,
      shape: buttonShape,
    ),
  );
}
