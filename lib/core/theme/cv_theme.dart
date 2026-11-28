import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'cv_colors.dart';
import 'cv_typography.dart';

/// The app theme.
///
/// Everything is derived from [CvColors] so a palette change propagates. The
/// Material defaults that most often look "off" in a dark premium app are
/// overridden explicitly: surface tints (Material 3's elevation overlay makes
/// dark cards go muddy), splash colour, and the divider colour.
abstract final class CvTheme {
  static ThemeData get dark {
    const scheme = ColorScheme.dark(
      primary: CvColors.violet,
      onPrimary: Colors.white,
      primaryContainer: CvColors.violet,
      secondary: CvColors.cyan,
      onSecondary: CvColors.obsidian,
      secondaryContainer: CvColors.cyan,
      surface: CvColors.obsidian,
      onSurface: CvColors.textPrimary,
      surfaceContainerHighest: CvColors.slateRaised,
      error: CvColors.danger,
      onError: Colors.white,
      outline: CvColors.hairline,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: CvColors.obsidian,
      canvasColor: CvColors.obsidian,
      // Material 3 tints surfaces by elevation; in a near-black palette that
      // reads as grey haze. Flat surfaces keep the obsidian depth.
      applyElevationOverlayColor: false,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
    );

    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        displayLarge: CvTypography.displayXl,
        displayMedium: CvTypography.displayLg,
        displaySmall: CvTypography.displayMd,
        headlineMedium: CvTypography.displaySm,
        titleLarge: CvTypography.titleLg,
        titleMedium: CvTypography.titleMd,
        bodyLarge: CvTypography.bodyLg,
        bodyMedium: CvTypography.bodyMd,
        bodySmall: CvTypography.bodySm,
        labelLarge: CvTypography.labelLg,
        labelMedium: CvTypography.labelMd,
        labelSmall: CvTypography.labelSm,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: CvTypography.titleLg,
        iconTheme: const IconThemeData(color: CvColors.textPrimary, size: 22),
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      dividerTheme: const DividerThemeData(
        color: CvColors.hairline,
        thickness: 1,
        space: 1,
      ),
      iconTheme: const IconThemeData(color: CvColors.textSecondary, size: 22),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: CvColors.slate,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        hintStyle: CvTypography.muted,
        labelStyle: CvTypography.muted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CvRadius.md),
          borderSide: const BorderSide(color: CvColors.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CvRadius.md),
          borderSide: const BorderSide(color: CvColors.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CvRadius.md),
          borderSide: const BorderSide(color: CvColors.violet, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CvRadius.md),
          borderSide: const BorderSide(color: CvColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CvRadius.md),
          borderSide: const BorderSide(color: CvColors.danger, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: CvColors.violet,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 52),
          textStyle: CvTypography.labelLg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CvRadius.md)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: CvColors.cyanSoft,
          textStyle: CvTypography.labelLg,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: CvColors.textPrimary,
          minimumSize: const Size(0, 52),
          side: const BorderSide(color: CvColors.hairline),
          textStyle: CvTypography.labelLg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CvRadius.md)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: CvColors.slateRaised,
        contentTextStyle: CvTypography.bodyMd,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CvRadius.md)),
        insetPadding: const EdgeInsets.all(CvSpace.lg),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: CvColors.slate,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(CvRadius.xl)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: CvColors.slate,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CvRadius.lg)),
        titleTextStyle: CvTypography.titleLg,
        contentTextStyle: CvTypography.bodyMd,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: CvColors.violet,
        linearTrackColor: CvColors.slateRaised,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: CvColors.textPrimary,
        unselectedLabelColor: CvColors.textTertiary,
        labelStyle: CvTypography.labelLg,
        unselectedLabelStyle: CvTypography.labelLg,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        indicator: const UnderlineTabIndicator(
          borderSide: BorderSide(color: CvColors.violet, width: 2.5),
          insets: EdgeInsets.symmetric(horizontal: 4),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : CvColors.textTertiary,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? CvColors.violet : CvColors.slateRaised,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: CvColors.violet,
        inactiveTrackColor: CvColors.slateRaised,
        thumbColor: Colors.white,
        overlayColor: Color(0x337C3AED),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: CvColors.slateRaised,
        selectedColor: CvColors.violet,
        labelStyle: CvTypography.labelMd,
        secondaryLabelStyle: CvTypography.labelMd,
        side: const BorderSide(color: CvColors.hairline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(CvRadius.pill)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: CvColors.textSecondary,
        textColor: CvColors.textPrimary,
        titleTextStyle: CvTypography.titleMd,
        subtitleTextStyle: CvTypography.mutedSm,
        contentPadding: const EdgeInsets.symmetric(horizontal: CvSpace.lg, vertical: 4),
      ),
    );
  }
}
