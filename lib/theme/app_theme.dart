import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  static TextStyle get display => _style(40, FontWeight.w700, 1.15, spacing: -0.6);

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

/// The app theme for the current [Palette] mode.
ThemeData buildTheme() {
  final dark = Palette.dark;
  final scheme = ColorScheme(
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: Palette.slate,
    onPrimary: Palette.chalk,
    secondary: Palette.accent,
    onSecondary: Palette.onAccent,
    tertiary: Palette.accent2,
    onTertiary: Palette.onAccent,
    surface: Palette.chalk,
    onSurface: Palette.slate,
    surfaceContainerHighest: Palette.inset,
    surfaceContainerHigh: Palette.surface,
    surfaceContainer: Palette.surface,
    surfaceContainerLow: Palette.surface,
    onSurfaceVariant: Palette.graphite,
    error: Palette.fault,
    onError: Palette.onAccent,
    outline: Palette.rule,
    outlineVariant: Palette.rule,
  );

  final overlay = dark
      ? SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent)
      : SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent);

  return ThemeData(
    useMaterial3: true,
    brightness: scheme.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: Palette.chalk,
    canvasColor: Palette.chalk,
    splashFactory: InkRipple.splashFactory,
    // Presses and hovers: burnt orange in dark mode.
    splashColor: Palette.press.withValues(alpha: dark ? 0.22 : 0.12),
    highlightColor: Palette.press.withValues(alpha: dark ? 0.12 : 0.06),
    hoverColor: Palette.press.withValues(alpha: 0.08),
    focusColor: Palette.accent.withValues(alpha: 0.3),
    textTheme: TextTheme(
      displayLarge: AppType.display,
      titleLarge: AppType.title,
      titleMedium: AppType.heading,
      bodyLarge: AppType.body,
      bodyMedium: AppType.body,
      bodySmall: AppType.small,
      labelLarge: AppType.bodyStrong,
    ),
    iconTheme: IconThemeData(color: Palette.slate),
    dividerTheme: DividerThemeData(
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
      systemOverlayStyle: overlay,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Palette.accent,
        foregroundColor: Palette.onAccent,
        disabledBackgroundColor: Palette.inset,
        disabledForegroundColor: Palette.graphite,
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        textStyle: AppType.bodyStrong,
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Palette.slate,
        side: BorderSide(color: Palette.rule),
        minimumSize: const Size.fromHeight(52),
        shape: const StadiumBorder(),
        textStyle: AppType.bodyStrong,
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
    chipTheme: ChipThemeData(
      backgroundColor: Palette.surface,
      selectedColor: Palette.accent,
      labelStyle: AppType.small.copyWith(color: Palette.slate, fontWeight: FontWeight.w600),
      secondaryLabelStyle: AppType.small.copyWith(
        color: Palette.onAccent,
        fontWeight: FontWeight.w600,
      ),
      checkmarkColor: Palette.onAccent,
      side: BorderSide(color: Palette.rule),
      shape: const StadiumBorder(),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Palette.accent : Palette.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Palette.onAccent : Palette.slate,
        ),
        side: WidgetStatePropertyAll(BorderSide(color: Palette.rule)),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Palette.onAccent : Palette.graphite,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Palette.accent : Palette.inset,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      labelStyle: AppType.small,
      hintStyle: AppType.body.copyWith(color: Palette.graphite),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Palette.accent,
      selectionColor: Palette.accent.withValues(alpha: 0.35),
      selectionHandleColor: Palette.accent,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: Palette.accent),
    dialogTheme: DialogThemeData(
      backgroundColor: Palette.surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: AppType.heading,
      contentTextStyle: AppType.body,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: Palette.chalk,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: dark ? Palette.surface : Fixed.slate,
      contentTextStyle: AppType.body.copyWith(color: dark ? Palette.slate : Fixed.chalk),
      actionTextColor: Palette.accent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Palette.surface,
      elevation: 8,
      shadowColor: const Color(0x33000000),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.inner)),
      textStyle: AppType.body,
    ),
  );
}
