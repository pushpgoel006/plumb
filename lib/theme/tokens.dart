import 'package:flutter/material.dart';

/// Design tokens. Every colour, size, radius and shadow in the app comes from here.
///
/// The look: soft light-grey surfaces, white rounded cards that float on
/// gentle shadows, near-black type, and one warm orange accent used for the
/// thing that matters on each screen.
abstract final class Palette {
  /// App background.
  static const chalk = Color(0xFFECECEC);

  /// Cards and raised surfaces.
  static const surface = Color(0xFFF8F8F8);

  /// Recessed panels inside the background (the rings panel on the dashboard).
  static const inset = Color(0xFFE2E2E2);

  /// Ink: text, dark surfaces (live camera screen, navigation bar).
  static const slate = Color(0xFF1C1C1E);

  /// Panels on dark surfaces.
  static const slateRaised = Color(0xFF3A3A3C);

  /// Secondary text and inactive marks.
  static const graphite = Color(0xFF7C7C80);

  /// Hairlines, inactive bars, short reps.
  static const rule = Color(0xFFD2D2D4);

  /// The one accent: warm orange.
  static const accent = Color(0xFFE5603B);

  /// Lighter tints of the accent, for chart segments after the first.
  static const accentSoft = Color(0xFFF09A7E);
  static const accentPale = Color(0xFFF6C7B6);

  /// Text and icons on the accent.
  static const onAccent = Color(0xFFFFFFFF);

  /// Form faults on the live screen and summary.
  static const fault = Color(0xFFC62F2F);
}

abstract final class Space {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 48.0;
  static const huge = 64.0;

  /// Left/right page margin.
  static const gutter = 20.0;
}

abstract final class Radii {
  /// Buttons, chips, the navigation bar: fully rounded pills.
  static const control = 999.0;

  /// Cards.
  static const card = 28.0;

  /// Small cards inside cards.
  static const inner = 20.0;

  static const sheet = 32.0;
}

abstract final class Stroke {
  static const hairline = 1.0;
  static const bold = 2.0;
}

abstract final class Shadows {
  /// The soft float under cards.
  static const card = [
    BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, 10)),
    BoxShadow(color: Color(0xCCFFFFFF), blurRadius: 2, offset: Offset(0, -1)),
  ];

  /// Stronger, for the floating navigation bar and the accent card.
  static const lifted = [
    BoxShadow(color: Color(0x2E000000), blurRadius: 30, offset: Offset(0, 14)),
  ];
}

abstract final class Motion {
  static const quick = Duration(milliseconds: 180);
  static const cueHold = Duration(milliseconds: 2500);
}
