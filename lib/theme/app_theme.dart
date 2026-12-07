import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';

/// Type scale, all in Plus Jakarta Sans: a rounded geometric sans with
/// tight, heavy headlines and calm body text.
abstract final class AppType {
  static const _tabular = [FontFeature.tabularFigures()];

  static TextStyle _style(double size, FontWeight weight, double height, {double spacing = 0}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        height: height,
        letterSpacing: spacing,
        color: Palette.slate,
        fontFeatures: _tabular,
      );

  /// Live rep count.
  static TextStyle get counter => _style(112, FontWeight.w800, 0.9, spacing: -4);

  /// One per screen: the headline.
  static TextStyle get display => _style(40, FontWeight.w700, 1.05, spacing: -0.6);

  /// Exercise names, set results, big numbers in cards.
  static TextStyle get title => _style(26, FontWeight.w700, 1.1, spacing: -0.3);

  /// Figures in cards and the dial readout.
  static TextStyle get figure => _style(22, FontWeight.w700, 1.1, spacing: -0.4);

  static TextStyle get heading => _style(19, FontWeight.w700, 1.3, spacing: -0.2);
  static TextStyle get body => _style(16, FontWeight.w400, 1.45);
  static TextStyle get bodyStrong => _style(16, FontWeight.w600, 1.45);
  static TextStyle get small =>
      _style(13.5, FontWeight.w500, 1.4).copyWith(color: Palette.graphite);
}

ThemeData buildTheme() {
  const scheme = ColorScheme.light(
    primary: Palette.slate,
    onPrimary: Palette.surface,
    secondary: Palette.accent,
    onSecondary: Palette.onAccent,
    surface: Palette.chalk,
    onSurface: Palette.slate,
    error: Palette.fault,
    outline: Palette.rule,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Palette.chalk,
    splashFactory: InkRipple.splashFactory,
    textTheme: TextTheme(
      displayLarge: AppType.display,
      titleLarge: AppType.title,
      titleMedium: AppType.heading,
      bodyLarge: AppType.body,
      bodyMedium: AppType.body,
      bodySmall: AppType.small,
      labelLarge: AppType.bodyStrong,
    ),
    dividerTheme: const DividerThemeData(
      color: Palette.rule,
      thickness: Stroke.hairline,
      space: Stroke.hairline,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Palette.chalk,
      foregroundColor: Palette.slate,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: AppType.heading,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Palette.accent,
        foregroundColor: Palette.onAccent,
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        textStyle: AppType.bodyStrong,
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Palette.slate,
        minimumSize: const Size(64, 56),
        shape: const StadiumBorder(),
        textStyle: AppType.bodyStrong,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Palette.surface,
      elevation: 8,
      shadowColor: const Color(0x33000000),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.inner)),
      textStyle: AppType.body,
    ),
    focusColor: Palette.accent.withValues(alpha: 0.3),
  );
}
