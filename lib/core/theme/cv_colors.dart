import 'package:flutter/material.dart';

/// ChainVibe design tokens.
///
/// The palette is dark-mode-first: a near-black obsidian canvas so that media
/// is the only thing that glows, with two accents that carry meaning rather
/// than decoration — violet for creation (a Spark), cyan for connection (a
/// Chain). Keeping that split consistent is what makes the chain tree legible
/// at a glance.
abstract final class CvColors {
  // Canvas
  static const obsidian = Color(0xFF0A0A0F);
  static const slate = Color(0xFF14141F);
  static const slateRaised = Color(0xFF1C1C2B);
  static const hairline = Color(0xFF2A2A3D);

  // Accents
  static const violet = Color(0xFF7C3AED);
  static const violetSoft = Color(0xFF9F67FF);
  static const cyan = Color(0xFF06B6D4);
  static const cyanSoft = Color(0xFF3DDCEE);

  // Text
  static const textPrimary = Color(0xFFF4F4F8);
  static const textSecondary = Color(0xFF9A9AB0);
  static const textTertiary = Color(0xFF63637A);

  // Semantic
  static const success = Color(0xFF22C55E);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFEF4444);

  /// The signature gradient. Used sparingly — primary CTAs and the chain
  /// connector lines only, so it keeps its impact.
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [violet, cyan],
  );

  static const brandGradientSoft = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [violetSoft, cyanSoft],
  );

  /// Scrim for text over media. Two stops because a single linear fade leaves
  /// captions unreadable on bright frames.
  static const mediaScrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x00000000), Color(0x66000000), Color(0xE6000000)],
    stops: [0.0, 0.45, 1.0],
  );
}

abstract final class CvSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const huge = 48.0;
}

abstract final class CvRadius {
  static const sm = 8.0;
  static const md = 14.0;
  static const lg = 20.0;
  static const xl = 28.0;
  static const pill = 999.0;
}

/// Motion constants. Durations are deliberately short: a feed that animates
/// slowly feels broken, not premium.
abstract final class CvMotion {
  static const fast = Duration(milliseconds: 140);
  static const base = Duration(milliseconds: 240);
  static const slow = Duration(milliseconds: 420);
  static const entrance = Duration(milliseconds: 700);

  static const easeOut = Cubic(0.16, 1, 0.3, 1);
  static const easeInOut = Cubic(0.65, 0, 0.35, 1);
}

abstract final class CvShadows {
  static const card = [
    BoxShadow(color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 8)),
  ];

  static List<BoxShadow> glow(Color color, {double strength = 0.45}) => [
    BoxShadow(
      color: color.withValues(alpha: strength),
      blurRadius: 28,
      spreadRadius: -4,
      offset: const Offset(0, 6),
    ),
  ];
}
