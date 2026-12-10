import 'package:flutter/material.dart';

/// Design tokens. Every colour, size, radius and shadow in the app comes from here.
///
/// Light: soft light-grey surfaces, white rounded cards that float on gentle
/// shadows, near-black type, and one warm orange accent.
/// Dark (warm tones): soft black background, warm beige type, muted coral as
/// the accent, golden yellow as the second accent, burnt orange for presses.
///
/// [Palette] follows the current mode; [Fixed] never changes, for the camera
/// and 3D stages that are dark in both modes.
abstract final class Palette {
  /// True in dark mode. Set by the theme before the app is built.
  static bool dark = false;

  /// App background.
  static Color get chalk => dark ? const Color(0xFF1C1C1C) : Fixed.chalk;

  /// Cards and raised surfaces.
  static Color get surface => dark ? const Color(0xFF2A2725) : Fixed.surface;

  /// Recessed panels inside the background.
  static Color get inset => dark ? const Color(0xFF353130) : Fixed.inset;

  /// Ink: text, and the "inverted" surfaces (dark in light mode, beige in dark).
  static Color get slate => dark ? const Color(0xFFF5E8D8) : Fixed.slate;

  /// Panels on inverted surfaces.
  static Color get slateRaised => dark ? const Color(0xFFE2D3C0) : Fixed.slateRaised;

  /// Secondary text and inactive marks.
  static Color get graphite => dark ? const Color(0xFFB8AA99) : Fixed.graphite;

  /// Hairlines, inactive bars, short reps.
  static Color get rule => dark ? const Color(0xFF4A4541) : Fixed.rule;

  /// The accent: warm orange in light mode, muted coral in dark.
  static Color get accent => dark ? const Color(0xFFFF6F61) : Fixed.accent;

  /// Lighter (in dark mode, dimmer) tints of the accent, for chart steps.
  static Color get accentSoft => dark ? const Color(0xFFB8574E) : Fixed.accentSoft;
  static Color get accentPale => dark ? const Color(0xFF5E332E) : Fixed.accentPale;

  /// Second accent: golden yellow in dark mode, amber in light.
  static Color get accent2 => dark ? const Color(0xFFDAA520) : const Color(0xFFE39B2D);

  /// Rings and progress bars: the accent.
  static Color get ring => accent;

  /// Soft highlight behind chips and featured cards: a tint of the accent.
  static Color get highlight => accent.withValues(alpha: dark ? 0.14 : 0.12);

  /// Pressed and hovered states: burnt orange.
  static Color get press => dark ? const Color(0xFFFF4500) : Fixed.accent;

  /// Text and icons on the accent.
  static Color get onAccent => dark ? const Color(0xFF1C1C1C) : Fixed.onAccent;

  /// Form faults and warnings.
  static Color get fault => dark ? const Color(0xFFFF4500) : Fixed.fault;
}

/// The light-mode colours as constants, for the parts that look the same in
/// both modes: the live camera screen, the 3D demo stage and the skeleton.
abstract final class Fixed {
  static const chalk = Color(0xFFECECEC);
  static const surface = Color(0xFFF8F8F8);
  static const inset = Color(0xFFE2E2E2);
  static const slate = Color(0xFF1C1C1E);
  static const slateRaised = Color(0xFF3A3A3C);
  static const graphite = Color(0xFF7C7C80);
  static const rule = Color(0xFFD2D2D4);
  static const accent = Color(0xFFE5603B);
  static const accentSoft = Color(0xFFF09A7E);
  static const accentPale = Color(0xFFF6C7B6);
  static const onAccent = Color(0xFFFFFFFF);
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
  /// The soft float under cards. In dark mode a deeper shadow and no light rim.
  static List<BoxShadow> get card => Palette.dark
      ? const [BoxShadow(color: Color(0x73000000), blurRadius: 24, offset: Offset(0, 10))]
      : const [
          BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, 10)),
          BoxShadow(color: Color(0xCCFFFFFF), blurRadius: 2, offset: Offset(0, -1)),
        ];

  /// Stronger, for the floating navigation bar and the accent card.
  static List<BoxShadow> get lifted => Palette.dark
      ? const [BoxShadow(color: Color(0x99000000), blurRadius: 30, offset: Offset(0, 14))]
      : const [BoxShadow(color: Color(0x2E000000), blurRadius: 30, offset: Offset(0, 14))];
}

abstract final class Motion {
  static const quick = Duration(milliseconds: 180);
  static const cueHold = Duration(milliseconds: 2500);
}
