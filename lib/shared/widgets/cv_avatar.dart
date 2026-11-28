import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/models/models.dart';
import '../../core/theme/cv_colors.dart';
import '../../core/theme/cv_typography.dart';

/// Avatar with a gradient ring and an initials fallback.
///
/// The ring is doing work: it distinguishes a creator you follow (violet→cyan)
/// from everyone else (flat hairline) without adding another label to the
/// already-dense feed overlay.
class CvAvatar extends StatelessWidget {
  const CvAvatar({
    super.key,
    required this.profile,
    this.size = 44,
    this.showRing = false,
    this.onTap,
  });

  final Profile? profile;
  final double size;
  final bool showRing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final ringWidth = showRing ? 2.0 : 1.0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: showRing ? CvColors.brandGradient : null,
          color: showRing ? null : CvColors.slateRaised,
        ),
        padding: EdgeInsets.all(ringWidth + 0.5),
        child: Container(
          decoration: const BoxDecoration(shape: BoxShape.circle, color: CvColors.slateRaised),
          clipBehavior: Clip.antiAlias,
          child: p?.avatarUrl != null && p!.avatarUrl!.isNotEmpty
              ? CachedNetworkImage(
                  imageUrl: p.avatarUrl!,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => _initials(p),
                  errorWidget: (_, __, ___) => _initials(p),
                )
              : _initials(p),
        ),
      ),
    );
  }

  Widget _initials(Profile? p) {
    return Center(
      child: Text(
        p?.initials ?? '?',
        style: TextStyle(
          fontSize: size * 0.36,
          fontWeight: FontWeight.w700,
          color: CvColors.textPrimary,
          letterSpacing: -0.3,
        ),
      ),
    );
  }
}

/// Compact creator line: avatar, name, handle, optional trailing widget.
class CreatorRow extends StatelessWidget {
  const CreatorRow({
    super.key,
    required this.profile,
    this.onTap,
    this.trailing,
    this.subtitle,
    this.avatarSize = 38,
  });

  final Profile? profile;
  final VoidCallback? onTap;
  final Widget? trailing;
  final String? subtitle;
  final double avatarSize;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(CvRadius.md),
      child: Row(
        children: [
          CvAvatar(profile: profile, size: avatarSize),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  profile?.displayName.isNotEmpty == true
                      ? profile!.displayName
                      : (profile?.username ?? 'Unknown'),
                  style: CvTypography.titleMd,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle ?? '@${profile?.username ?? 'unknown'}',
                  style: CvTypography.mutedSm,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
