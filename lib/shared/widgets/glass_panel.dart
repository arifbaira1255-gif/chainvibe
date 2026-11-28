import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/theme/cv_colors.dart';
import '../../core/theme/cv_typography.dart';

/// A frosted-glass panel.
///
/// [BackdropFilter] is the expensive part of any glassmorphic UI, so this
/// widget is deliberately narrow: it blurs only what is behind it, and callers
/// are expected to use it for chrome (nav bars, sheets, floating controls) —
/// never inside a scrolling list, where a blur per item would drop the frame
/// rate below 60fps on mid-range phones.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.blur = 24,
    this.opacity = 0.72,
    this.borderRadius,
    this.border,
    this.padding,
    this.margin,
    this.tint,
  });

  final Widget child;
  final double blur;
  final double opacity;
  final BorderRadius? borderRadius;
  final BoxBorder? border;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(CvRadius.lg);
    return Container(
      margin: margin,
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: (tint ?? CvColors.slate).withValues(alpha: opacity),
              borderRadius: radius,
              border: border ?? Border.all(color: Colors.white.withValues(alpha: 0.07)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A card with the app's standard surface treatment.
class CvCard extends StatelessWidget {
  const CvCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(CvSpace.lg),
    this.margin,
    this.onTap,
    this.radius = CvRadius.lg,
    this.color,
    this.borderColor,
    this.glow,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final Color? glow;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: color ?? CvColors.slate,
        borderRadius: r,
        border: Border.all(color: borderColor ?? CvColors.hairline),
        boxShadow: glow == null ? CvShadows.card : CvShadows.glow(glow!),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: r,
        child: InkWell(
          onTap: onTap,
          borderRadius: r,
          splashColor: CvColors.violet.withValues(alpha: 0.12),
          highlightColor: CvColors.violet.withValues(alpha: 0.06),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// The brand gradient, as a paintable surface.
class GradientSurface extends StatelessWidget {
  const GradientSurface({
    super.key,
    required this.child,
    this.gradient = CvColors.brandGradient,
    this.radius = CvRadius.md,
    this.padding,
    this.onTap,
  });

  final Widget child;
  final Gradient gradient;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: r,
        boxShadow: CvShadows.glow(CvColors.violet, strength: 0.35),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: r,
        child: InkWell(
          onTap: onTap,
          borderRadius: r,
          child: Padding(
            padding: padding ?? const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A small pill label — used for chain depth, media type, "LIVE", etc.
class CvPill extends StatelessWidget {
  const CvPill({
    super.key,
    required this.label,
    this.icon,
    this.color,
    this.background,
    this.dense = false,
  });

  final String label;
  final IconData? icon;
  final Color? color;
  final Color? background;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? CvColors.textPrimary;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 7 : 10, vertical: dense ? 3 : 5),
      decoration: BoxDecoration(
        color: background ?? Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(CvRadius.pill),
        border: Border.all(color: fg.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 10 : 12, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: (dense ? CvTypography.labelSm : CvTypography.labelMd).copyWith(color: fg),
          ),
        ],
      ),
    );
  }
}
