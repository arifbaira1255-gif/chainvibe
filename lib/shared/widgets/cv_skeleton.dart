import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../../core/theme/cv_colors.dart';

/// Shimmer loading skeletons.
///
/// A skeleton is not decoration: it tells the user the shape of what is coming,
/// which makes the wait feel shorter than a spinner does. Each variant mirrors
/// the real widget's geometry so the swap to real content does not reflow.
class CvSkeleton extends StatelessWidget {
  const CvSkeleton({
    super.key,
    this.width,
    this.height = 14,
    this.radius = 6,
    this.margin,
  });

  final double? width;
  final double height;
  final double radius;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        color: CvColors.slateRaised,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Wraps children in a single shimmer sweep. One [Shimmer] per screen, not per
/// item — each instance runs its own animation controller.
class CvShimmer extends StatelessWidget {
  const CvShimmer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: CvColors.slateRaised,
      highlightColor: CvColors.hairline,
      period: const Duration(milliseconds: 1400),
      child: child,
    );
  }
}

/// Skeleton for one full-screen feed card.
class FeedCardSkeleton extends StatelessWidget {
  const FeedCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return CvShimmer(
      child: Container(
        color: CvColors.slate,
        child: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: CvColors.slateRaised)),
            Positioned(
              left: 20,
              right: 20,
              bottom: 120,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: const [
                      CvSkeleton(width: 44, height: 44, radius: 22),
                      SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CvSkeleton(width: 120, height: 13),
                          SizedBox(height: 6),
                          CvSkeleton(width: 80, height: 11),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const CvSkeleton(width: 240, height: 15),
                  const SizedBox(height: 8),
                  const CvSkeleton(width: 180, height: 15),
                  const SizedBox(height: 20),
                  const CvSkeleton(width: 150, height: 44, radius: 14),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton for a list row (activity, explorer).
class ListRowSkeleton extends StatelessWidget {
  const ListRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return CvShimmer(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            const CvSkeleton(width: 44, height: 44, radius: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  CvSkeleton(width: 160, height: 12),
                  SizedBox(height: 7),
                  CvSkeleton(width: 100, height: 10),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton for the profile header.
class ProfileSkeleton extends StatelessWidget {
  const ProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return CvShimmer(
      child: Column(
        children: [
          const SizedBox(height: 24),
          const CvSkeleton(width: 88, height: 88, radius: 44),
          const SizedBox(height: 16),
          const CvSkeleton(width: 150, height: 16),
          const SizedBox(height: 8),
          const CvSkeleton(width: 100, height: 12),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(
              3,
              (_) => const Column(
                children: [
                  CvSkeleton(width: 48, height: 18),
                  SizedBox(height: 6),
                  CvSkeleton(width: 60, height: 10),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 3,
            crossAxisSpacing: 3,
            children: List.generate(
              9,
              (_) => const CvSkeleton(height: 0, radius: 4),
            ),
          ),
        ],
      ),
    );
  }
}
