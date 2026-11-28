import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:timeago/timeago.dart' as timeago;

import '../../core/config/cv_config.dart';
import '../../core/models/models.dart';
import '../../core/providers/providers.dart';
import '../../core/theme/cv_colors.dart';
import '../../core/theme/cv_typography.dart';
import '../../shared/widgets/cv_avatar.dart';
import '../../shared/widgets/glass_panel.dart';
import '../feed/widgets/spark_media.dart';

/// Spark detail.
///
/// This is the deep-link target: a shared link opens straight here. It shows the
/// Spark, its direct chains, and the full tree below — so a visitor arriving
/// cold immediately understands that this is a thread, not a single post.
class SparkDetailScreen extends ConsumerStatefulWidget {
  const SparkDetailScreen({super.key, required this.sparkId});

  final String sparkId;

  @override
  ConsumerState<SparkDetailScreen> createState() => _SparkDetailScreenState();
}

class _SparkDetailScreenState extends ConsumerState<SparkDetailScreen> {
  final _pool = VideoPool(maxLive: 2);

  @override
  void dispose() {
    _pool.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(sparkProvider(widget.sparkId));

    return Scaffold(
      backgroundColor: CvColors.obsidian,
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorView(
          message: '$e',
          onBack: () => context.pop(),
        ),
        data: (spark) {
          if (spark.mediaType == MediaType.video ||
              spark.mediaType == MediaType.audio) {
            _pool.ensure(spark.mediaUrl);
          }
          return CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                backgroundColor: CvColors.obsidian.withValues(alpha: 0.92),
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () => context.pop(),
                ),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.ios_share_rounded, size: 20),
                    onPressed: () => _share(spark),
                  ),
                ],
              ),

              // Media.
              SliverToBoxAdapter(
                child: AspectRatio(
                  aspectRatio: 9 / 13,
                  child: SparkMedia(
                    spark: spark,
                    pool: _pool,
                    isActive: true,
                  ),
                ),
              ),

              // Meta + actions.
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CreatorRow(
                        profile: spark.creator,
                        avatarSize: 42,
                        onTap: () => context.push('/profile/${spark.creatorId}'),
                        trailing: spark.createdAt != null
                            ? Text(
                                timeago.format(spark.createdAt!),
                                style: CvTypography.mutedSm,
                              )
                            : null,
                      ),
                      if (spark.caption != null &&
                          spark.caption!.trim().isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(spark.caption!, style: CvTypography.bodyLg),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          _ActionChip(
                            icon: spark.likedByMe
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            label: '${spark.likeCount}',
                            color: spark.likedByMe
                                ? CvColors.danger
                                : CvColors.textSecondary,
                            onTap: () async {
                              HapticFeedback.lightImpact();
                              await ref
                                  .read(repositoryProvider)
                                  .toggleLike(spark);
                              ref.invalidate(sparkProvider(widget.sparkId));
                            },
                          ),
                          const SizedBox(width: 10),
                          _ActionChip(
                            icon: Icons.hub_rounded,
                            label: '${spark.chainCount} chains',
                            color: CvColors.cyanSoft,
                            onTap: () {},
                          ),
                          const Spacer(),
                          FilledButton.icon(
                            onPressed: () =>
                                context.push('/create?parent=${spark.id}'),
                            icon: const Icon(Icons.add_link_rounded, size: 17),
                            label: const Text('Chain This'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 42),
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),

              // Direct chains.
              SliverToBoxAdapter(
                child: _DirectChains(sparkId: spark.id),
              ),

              // Full tree.
              SliverToBoxAdapter(
                child: _TreeSection(rootId: spark.rootSparkId ?? spark.id),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 60)),
            ],
          );
        },
      ),
    );
  }

  Future<void> _share(Spark spark) async {
    final url = CvConfig.shareUrlForSpark(spark.id);
    final caption = spark.caption?.trim();
    await SharePlus.instance.share(
      ShareParams(
        text: caption == null || caption.isEmpty
            ? 'Watch this Spark on ChainVibe — $url'
            : '"$caption"\n\nWatch this Spark on ChainVibe — $url',
        subject: 'A Spark on ChainVibe',
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: CvColors.slate,
          borderRadius: BorderRadius.circular(CvRadius.pill),
          border: Border.all(color: CvColors.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Text(label, style: CvTypography.labelMd.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}

class _DirectChains extends ConsumerWidget {
  const _DirectChains({required this.sparkId});

  final String sparkId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(chainsProvider(sparkId));

    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (chains) {
        if (chains.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GlassPanel(
              blur: 14,
              opacity: 0.5,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.add_link_rounded,
                      color: CvColors.violetSoft, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'No chains yet. Be the first to answer this Spark.',
                      style: CvTypography.mutedSm,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(
                'Direct chains (${chains.length})',
                style: CvTypography.titleMd,
              ),
            ),
            SizedBox(
              height: 168,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: chains.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) => _ChainThumb(spark: chains[i]),
              ),
            ),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}

class _ChainThumb extends StatelessWidget {
  const _ChainThumb({required this.spark});

  final Spark spark;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/spark/${spark.id}'),
      child: SizedBox(
        width: 108,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(CvRadius.md),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (spark.mediaType == MediaType.image)
                      Image.network(
                        spark.mediaUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const ColoredBox(color: CvColors.slate),
                      )
                    else
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              CvColors.cyan.withValues(alpha: 0.30),
                              CvColors.obsidian,
                            ],
                          ),
                        ),
                        child: Center(
                          child: Icon(
                            spark.mediaType == MediaType.audio
                                ? Icons.graphic_eq_rounded
                                : Icons.play_arrow_rounded,
                            color: Colors.white70,
                            size: 24,
                          ),
                        ),
                      ),
                    Positioned(
                      left: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${spark.likeCount}',
                          style: CvTypography.labelSm.copyWith(
                            color: Colors.white,
                            fontSize: 9,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '@${spark.creator?.username ?? 'unknown'}',
              style: CvTypography.labelSm.copyWith(color: CvColors.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _TreeSection extends ConsumerWidget {
  const _TreeSection({required this.rootId});

  final String rootId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(chainTreeProvider(rootId));

    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (roots) {
        if (roots.isEmpty) return const SizedBox.shrink();
        final root = roots.first;
        final flat = root.flatten();
        if (flat.length <= 1) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Chain tree', style: CvTypography.titleMd),
                  const SizedBox(width: 8),
                  Text(
                    '${flat.length} nodes · ${root.height} deep',
                    style: CvTypography.mutedSm,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ..._rows(root, 0),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _rows(ChainNode node, int depth) {
    return [
      Padding(
        padding: EdgeInsets.only(left: depth * 16.0, bottom: 6),
        child: Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: depth == 0 ? CvColors.violet : CvColors.cyan,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '@${node.spark.creator?.username ?? 'unknown'}'
                '${node.spark.caption != null ? ' — ${node.spark.caption}' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CvTypography.mutedSm.copyWith(
                  color: depth == 0 ? CvColors.textPrimary : CvColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
      for (final child in node.children) ..._rows(child, depth + 1),
    ];
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onBack});

  final String message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.link_off_rounded,
                color: CvColors.textTertiary, size: 40),
            const SizedBox(height: 16),
            Text('This Spark could not be loaded',
                style: CvTypography.titleLg, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(message,
                textAlign: TextAlign.center,
                style: CvTypography.mutedSm,
                maxLines: 4,
                overflow: TextOverflow.ellipsis),
            const SizedBox(height: 22),
            OutlinedButton(onPressed: onBack, child: const Text('Go back')),
          ],
        ),
      ),
    );
  }
}
