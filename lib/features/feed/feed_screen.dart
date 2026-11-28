import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/models.dart';
import '../../core/providers/providers.dart';
import '../../core/theme/cv_colors.dart';
import '../../core/theme/cv_typography.dart';
import '../../shared/widgets/cv_skeleton.dart';
import '../../shared/widgets/glass_panel.dart';
import 'widgets/feed_card.dart';
import 'widgets/spark_media.dart';

/// The Pulse feed.
///
/// A `PageView` with vertical scroll physics, one full-screen card per page.
/// The pool is owned here (not per card) so the pre-cache window can span the
/// page boundary — that is the whole point of pre-caching.
class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final _pageController = PageController();
  final _pool = VideoPool(maxLive: 3);

  int _index = 0;

  @override
  void dispose() {
    _pageController.dispose();
    _pool.dispose();
    super.dispose();
  }

  /// Warm the controllers for the current page and its neighbours.
  void _precacheAround(int index, List<Spark> sparks) {
    for (var i = index - 1; i <= index + 1; i++) {
      if (i < 0 || i >= sparks.length) continue;
      final s = sparks[i];
      if (s.mediaType == MediaType.video || s.mediaType == MediaType.audio) {
        _pool.ensure(s.mediaUrl);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final feedAsync = ref.watch(feedNotifierProvider);
    final tab = ref.watch(feedTabProvider);

    return Scaffold(
      backgroundColor: CvColors.obsidian,
      body: feedAsync.when(
        loading: () => const FeedCardSkeleton(),
        error: (e, _) => _FeedError(
          message: '$e',
          onRetry: () => ref.read(feedNotifierProvider.notifier).refresh(),
        ),
        data: (sparks) {
          if (sparks.isEmpty) {
            return _EmptyFeed(tab: tab);
          }
          // Clamp the index if the list shrank under us (e.g. after a refresh).
          final safeIndex = _index.clamp(0, sparks.length - 1);
          if (safeIndex != _index) {
            _index = safeIndex;
          }
          _precacheAround(_index, sparks);

          return Stack(
            children: [
              PageView.builder(
                controller: _pageController,
                scrollDirection: Axis.vertical,
                itemCount: sparks.length,
                onPageChanged: (i) {
                  setState(() => _index = i);
                  _precacheAround(i, sparks);
                  HapticFeedback.selectionClick();
                },
                itemBuilder: (context, i) {
                  final spark = sparks[i];
                  return FeedCard(
                    spark: spark,
                    pool: _pool,
                    isActive: i == _index,
                    onLike: () => _like(spark),
                    onChain: () => _chain(spark),
                    onProfile: () => context.push('/profile/${spark.creatorId}'),
                    onComments: () => context.push('/spark/${spark.id}'),
                  );
                },
              ),

              // Top chrome: tabs + brand.
              Positioned(
                top: MediaQuery.of(context).padding.top + 8,
                left: 0,
                right: 0,
                child: _TopBar(
                  tab: tab,
                  onTab: (t) {
                    ref.read(feedTabProvider.notifier).state = t;
                    _pageController.jumpToPage(0);
                    setState(() => _index = 0);
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _like(Spark spark) async {
    try {
      await ref.read(feedNotifierProvider.notifier).toggleLike(spark.id);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save that like: $e')),
      );
    }
  }

  void _chain(Spark spark) {
    context.push('/create?parent=${spark.id}');
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.tab, required this.onTab});

  final FeedTab tab;
  final ValueChanged<FeedTab> onTab;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          // Brand mark.
          ShaderMask(
            shaderCallback: (b) => CvColors.brandGradientSoft.createShader(b),
            blendMode: BlendMode.srcIn,
            child: Text(
              'ChainVibe',
              style: CvTypography.titleLg.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const Spacer(),
          GlassPanel(
            blur: 20,
            opacity: 0.5,
            borderRadius: BorderRadius.circular(CvRadius.pill),
            padding: const EdgeInsets.all(3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TabChip(
                  label: 'For You',
                  selected: tab == FeedTab.forYou,
                  onTap: () => onTab(FeedTab.forYou),
                ),
                _TabChip(
                  label: 'Following',
                  selected: tab == FeedTab.following,
                  onTap: () => onTab(FeedTab.following),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: CvMotion.fast,
        curve: CvMotion.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(CvRadius.pill),
        ),
        child: Text(
          label,
          style: CvTypography.labelMd.copyWith(
            color: selected ? CvColors.obsidian : Colors.white70,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _EmptyFeed extends StatelessWidget {
  const _EmptyFeed({required this.tab});

  final FeedTab tab;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CvColors.slate,
                border: Border.all(color: CvColors.hairline),
              ),
              child: Icon(
                tab == FeedTab.following
                    ? Icons.people_outline_rounded
                    : Icons.bolt_outlined,
                color: CvColors.textTertiary,
                size: 32,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              tab == FeedTab.following
                  ? 'Nothing from people you follow yet'
                  : 'No Sparks yet',
              textAlign: TextAlign.center,
              style: CvTypography.titleLg,
            ),
            const SizedBox(height: 8),
            Text(
              tab == FeedTab.following
                  ? 'Follow a few creators and their Sparks will land here.'
                  : 'Be the first — start a Spark and let the chain grow.',
              textAlign: TextAlign.center,
              style: CvTypography.muted,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => context.push('/create'),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Start a Spark'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedError extends StatelessWidget {
  const _FeedError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded,
                color: CvColors.textTertiary, size: 40),
            const SizedBox(height: 16),
            Text('Could not load the feed',
                style: CvTypography.titleLg, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: CvTypography.mutedSm,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 22),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
