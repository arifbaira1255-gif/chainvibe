import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'cv_colors.dart';

/// Typography.
///
/// Plus Jakarta Sans is the display face — its geometric bowls and tight
/// apertures read as "product" rather than "default Material". Inter carries
/// body copy because it stays legible at 12–13px, which is where most of a
/// social feed's text actually lives.
///
/// Both are fetched at runtime by google_fonts, which caches to disk after the
/// first load. [CvTypography.prefetch] warms them during the splash so the
/// first frame of real text never flashes a fallback face.
abstract final class CvTypography {
  static TextStyle _display(double size, FontWeight weight, {double? height, double? spacing}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        height: height,
        letterSpacing: spacing,
        color: CvColors.textPrimary,
      );

  static TextStyle _body(double size, FontWeight weight, {double? height, Color? color}) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        height: height,
        color: color ?? CvColors.textPrimary,
      );

  static TextStyle get displayXl => _display(40, FontWeight.w800, height: 1.05, spacing: -1.2);
  static TextStyle get displayLg => _display(32, FontWeight.w800, height: 1.1, spacing: -0.9);
  static TextStyle get displayMd => _display(24, FontWeight.w700, height: 1.15, spacing: -0.5);
  static TextStyle get displaySm => _display(19, FontWeight.w700, height: 1.2, spacing: -0.3);

  static TextStyle get titleLg => _display(17, FontWeight.w700, height: 1.25);
  static TextStyle get titleMd => _display(15, FontWeight.w600, height: 1.3);

  static TextStyle get bodyLg => _body(15, FontWeight.w400, height: 1.45);
  static TextStyle get bodyMd => _body(13.5, FontWeight.w400, height: 1.45);
  static TextStyle get bodySm => _body(12, FontWeight.w400, height: 1.4);

  static TextStyle get labelLg => _body(13, FontWeight.w600, height: 1.2);
  static TextStyle get labelMd => _body(11.5, FontWeight.w600, height: 1.2);
  static TextStyle get labelSm => _body(10, FontWeight.w700, height: 1.2);

  static TextStyle get muted => _body(13, FontWeight.w400, color: CvColors.textSecondary);
  static TextStyle get mutedSm => _body(11.5, FontWeight.w400, color: CvColors.textSecondary);

  /// Numeric style for counters. Tabular figures stop the "42 Chains" label
  /// from jittering as the number changes.
  static TextStyle get counter => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: CvColors.textPrimary,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  /// Warm the font cache. Failures are non-fatal — the app falls back to the
  /// platform face rather than blocking startup on a network call.
  static Future<void> prefetch() async {
    try {
      await Future.wait([
        GoogleFonts.pendingFonts([
          GoogleFonts.plusJakartaSans(),
          GoogleFonts.inter(),
        ]),
      ]);
    } catch (_) {
      // Offline or blocked: the fallback face is acceptable.
    }
  }
}
