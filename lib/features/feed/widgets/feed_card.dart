import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:timeago/timeago.dart' as timeago;

import '../../../core/config/cv_config.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/cv_colors.dart';
import '../../../core/theme/cv_typography.dart';
import '../../../shared/widgets/cv_avatar.dart';
import '../../../shared/widgets/glass_panel.dart';
import 'spark_media.dart';

/// One full-screen item in the Pulse feed.
///
/// Layout is a stack: media fills the frame, a scrim makes the bottom third
/// readable, and the overlay content sits on top. The right-hand action rail is
/// deliberately narrow and bottom-anchored so it never covers the subject of a
/// vertical video.
class FeedCard extends StatelessWidget {
  const FeedCard({
    super.key,
    required this.spark,
    required this.pool,
    required this.isActive,
    required this.onLike,
    required this.onChain,
    required this.onProfile,
    required this.onComments,
  });

  final Spark spark;
  final VideoPool pool;
  final bool isActive;
  final VoidCallback onLike;
  final VoidCallback onChain;
  final VoidCallback onProfile;
  final VoidCallback onComments;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Media.
        SparkMedia(spark: spark, pool: pool, isActive: isActive),

        // Scrim.
        const Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: CvColors.mediaScrim),
            ),
          ),
        ),

        // Top: chain depth badge.
        Positioned(
          top: MediaQuery.of(context).padding.top + 12,
          left: 16,
          child: _ChainDepthBadge(spark: spark),
        ),

        // Right rail.
        Positioned(
          right: 12,
          bottom: 132,
          child: _ActionRail(
            spark: spark,
            onLike: onLike,
            onChain: onChain,
            onComments: onComments,
            onShare: () => _share(context),
          ),
        ),

        // Bottom: creator + caption + CTA.
        Positioned(
          left: 16,
          right: 76,
          bottom: 28,
          child: _BottomOverlay(
            spark: spark,
            onProfile: onProfile,
            onChain: onChain,
          ),
        ),
      ],
    );
  }

  Future<void> _share(BuildContext context) async {
    final url = CvConfig.shareUrlForSpark(spark.id);
    final caption = spark.caption?.trim();
    final text = caption == null || caption.isEmpty
        ? 'Watch this Spark on ChainVibe — $url'
        : '"$caption"\n\nWatch this Spark on ChainVibe — $url';

    HapticFeedback.selectionClick();
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: 'A Spark on ChainVibe',
      ),
    );
  }
}

/// "42 Chains" / "Original Spark" badge.
class _ChainDepthBadge extends StatelessWidget {
  const _ChainDepthBadge({required this.spark});

  final Spark spark;

  @override
  Widget build(BuildContext context) {
    final isOriginal = spark.isOriginal;
    return GlassPanel(
      blur: 18,
      opacity: 0.55,
      borderRadius: BorderRadius.circular(CvRadius.pill),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isOriginal ? Icons.bolt_rounded : Icons.hub_rounded,
            size: 13,
            color: isOriginal ? CvColors.violetSoft : CvColors.cyanSoft,
          ),
          const SizedBox(width: 5),
          Text(
            isOriginal
                ? (spark.chainCount == 0
                    ? 'ORIGINAL SPARK'
                    : '${_compact(spark.chainCount)} CHAINS')
                : 'CHAIN · DEPTH ${spark.depth}',
            style: CvTypography.labelSm.copyWith(
              color: CvColors.textPrimary,
              letterSpacing: 0.7,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionRail extends StatelessWidget {
  const _ActionRail({
    required this.spark,
    required this.onLike,
    required this.onChain,
    required this.onComments,
    required this.onShare,
  });

  final Spark spark;
  final VoidCallback onLike;
  final VoidCallback onChain;
  final VoidCallback onComments;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _RailButton(
          icon: spark.likedByMe ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          color: spark.likedByMe ? CvColors.danger : Colors.white,
          label: _compact(spark.likeCount),
          onTap: onLike,
          animate: spark.likedByMe,
        ),
        const SizedBox(height: 18),
        _RailButton(
          icon: Icons.hub_rounded,
          color: CvColors.cyanSoft,
          label: _compact(spark.chainCount),
          onTap: onChain,
        ),
        const SizedBox(height: 18),
        _RailButton(
          icon: Icons.mode_comment_outlined,
          color: Colors.white,
          label: 'Reply',
          onTap: onComments,
        ),
        const SizedBox(height: 18),
        _RailButton(
          icon: Icons.ios_share_rounded,
          color: Colors.white,
          label: 'Share',
          onTap: onShare,
        ),
      ],
    );
  }
}

class _RailButton extends StatefulWidget {
  const _RailButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
    this.animate = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  final bool animate;

  @override
  State<_RailButton> createState() => _RailButtonState();
}

class _RailButtonState extends State<_RailButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop;

  @override
  void initState() {
    super.initState();
    _pop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      lowerBound: 0,
      upperBound: 1,
    );
    if (widget.animate) _pop.value = 1;
  }

  @override
  void didUpdateWidget(_RailButton old) {
    super.didUpdateWidget(old);
    // Only pop on the transition into "liked", not on every rebuild.
    if (!old.animate && widget.animate) {
      _pop.forward(from: 0);
    } else if (old.animate && !widget.animate) {
      _pop.value = 0;
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          AnimatedBuilder(
            animation: _pop,
            builder: (context, child) {
              // A quick overshoot then settle — the standard "like" feel.
              final t = _pop.value;
              final scale = 1.0 + (0.35 * (t < 0.5 ? t * 2 : (1 - t) * 2));
              return Transform.scale(scale: scale, child: child);
            },
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black.withValues(alpha: 0.32),
                border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
              ),
              child: Icon(widget.icon, color: widget.color, size: 23),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            widget.label,
            style: CvTypography.labelSm.copyWith(
              color: Colors.white,
              shadows: const [
                Shadow(color: Colors.black54, blurRadius: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomOverlay extends StatelessWidget {
  const _BottomOverlay({
    required this.spark,
    required this.onProfile,
    required this.onChain,
  });

  final Spark spark;
  final VoidCallback onProfile;
  final VoidCallback onChain;

  @override
  Widget build(BuildContext context) {
    final caption = spark.caption?.trim();
    final created = spark.createdAt;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onProfile,
          child: Row(
            children: [
              CvAvatar(profile: spark.creator, size: 40, showRing: true),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      spark.creator?.displayName.isNotEmpty == true
                          ? spark.creator!.displayName
                          : '@${spark.creator?.username ?? 'unknown'}',
                      style: CvTypography.titleMd.copyWith(
                        color: Colors.white,
                        shadows: const [Shadow(color: Colors.black87, blurRadius: 6)],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (created != null)
                      Text(
                        timeago.format(created),
                        style: CvTypography.labelSm.copyWith(
                          color: Colors.white70,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),

        if (caption != null && caption.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            caption,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: CvTypography.bodyMd.copyWith(
              color: Colors.white,
              height: 1.4,
              shadows: const [Shadow(color: Colors.black87, blurRadius: 6)],
            ),
          ),
        ],

        const SizedBox(height: 16),

        // The signature CTA.
        _ChainThisButton(onTap: onChain),
      ],
    );
  }
}

/// The glowing "Chain This" button.
class _ChainThisButton extends StatefulWidget {
  const _ChainThisButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_ChainThisButton> createState() => _ChainThisButtonState();
}

class _ChainThisButtonState extends State<_ChainThisButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glow;

  @override
  void initState() {
    super.initState();
    _glow = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _glow,
      builder: (context, child) {
        final strength = 0.30 + (_glow.value * 0.30);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(CvRadius.pill),
            boxShadow: CvShadows.glow(CvColors.violet, strength: strength),
          ),
          child: child,
        );
      },
      child: GestureDetector(
        onTap: () {
          HapticFeedback.mediumImpact();
          widget.onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          decoration: BoxDecoration(
            gradient: CvColors.brandGradient,
            borderRadius: BorderRadius.circular(CvRadius.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add_link_rounded, color: Colors.white, size: 17),
              const SizedBox(width: 7),
              Text(
                'Chain This',
                style: CvTypography.labelLg.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 1.2k / 3.4m style compaction. Keeps the rail narrow.
String _compact(int n) {
  if (n < 1000) return '$n';
  if (n < 1000000) {
    final v = n / 1000;
    return '${v.toStringAsFixed(v < 10 ? 1 : 0)}k';
  }
  final v = n / 1000000;
  return '${v.toStringAsFixed(v < 10 ? 1 : 0)}m';
}
