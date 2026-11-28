import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/models.dart';
import '../../core/providers/providers.dart';
import '../../core/theme/cv_colors.dart';
import '../../core/theme/cv_typography.dart';
import '../../shared/widgets/cv_avatar.dart';
import '../../shared/widgets/cv_skeleton.dart';
import '../../shared/widgets/glass_panel.dart';

/// Chain Explorer.
///
/// Two views of the same data:
///  * Trending — roots ranked by recency-decayed chain count.
///  * Tree — the actual branching structure of one thread, drawn as a node
///    graph. This is the app's signature visual: it is what makes "co-creation"
///    legible rather than just a list of replies.
class ExplorerScreen extends ConsumerStatefulWidget {
  const ExplorerScreen({super.key});

  @override
  ConsumerState<ExplorerScreen> createState() => _ExplorerScreenState();
}

class _ExplorerScreenState extends ConsumerState<ExplorerScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CvColors.obsidian,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                children: [
                  Text('Explorer', style: CvTypography.displayMd),
                  const Spacer(),
                  IconButton(
                    onPressed: () => ref.invalidate(trendingProvider),
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    tooltip: 'Refresh',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            TabBar(
              controller: _tabs,
              tabs: const [
                Tab(text: 'Trending'),
                Tab(text: 'Chain Tree'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: const [
                  _TrendingTab(),
                  _TreeTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Trending
// ---------------------------------------------------------------------------

class _TrendingTab extends ConsumerWidget {
  const _TrendingTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(trendingProvider);

    return async.when(
      loading: () => ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 6,
        itemBuilder: (_, __) => const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: ListRowSkeleton(),
        ),
      ),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text('Could not load trending chains.\n$e',
              textAlign: TextAlign.center, style: CvTypography.mutedSm),
        ),
      ),
      data: (chains) {
        if (chains.isEmpty) {
          return Center(
            child: Text('No chains yet — start one.',
                style: CvTypography.muted),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          itemCount: chains.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, i) => _TrendingCard(
            chain: chains[i],
            rank: i + 1,
          ),
        );
      },
    );
  }
}

class _TrendingCard extends StatelessWidget {
  const _TrendingCard({required this.chain, required this.rank});

  final TrendingChain chain;
  final int rank;

  @override
  Widget build(BuildContext context) {
    final root = chain.root;
    return CvCard(
      padding: const EdgeInsets.all(14),
      onTap: () => context.push('/spark/${root.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Rank badge — the top three get the brand gradient.
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: rank <= 3 ? CvColors.brandGradient : null,
                  color: rank <= 3 ? null : CvColors.slateRaised,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$rank',
                  style: CvTypography.labelSm.copyWith(
                    color: rank <= 3 ? Colors.white : CvColors.textSecondary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: CreatorRow(
                  profile: root.creator,
                  avatarSize: 32,
                  subtitle: '@${root.creator?.username ?? 'unknown'}',
                ),
              ),
              if (chain.heat > 0)
                CvPill(
                  label: 'HOT',
                  icon: Icons.local_fire_department_rounded,
                  color: CvColors.warning,
                  dense: true,
                ),
            ],
          ),
          if (root.caption != null && root.caption!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              root.caption!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: CvTypography.bodyMd,
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              _Stat(
                icon: Icons.hub_rounded,
                value: '${chain.totalChains}',
                label: 'chains',
                color: CvColors.cyanSoft,
              ),
              const SizedBox(width: 18),
              _Stat(
                icon: Icons.people_alt_outlined,
                value: '${chain.participants}',
                label: 'creators',
                color: CvColors.violetSoft,
              ),
              const Spacer(),
              const Icon(Icons.chevron_right_rounded,
                  color: CvColors.textTertiary, size: 20),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 5),
        Text(value, style: CvTypography.counter),
        const SizedBox(width: 3),
        Text(label, style: CvTypography.mutedSm),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Chain tree
// ---------------------------------------------------------------------------

class _TreeTab extends ConsumerStatefulWidget {
  const _TreeTab();

  @override
  ConsumerState<_TreeTab> createState() => _TreeTabState();
}

class _TreeTabState extends ConsumerState<_TreeTab> {
  String? _selectedRootId;

  @override
  Widget build(BuildContext context) {
    final trending = ref.watch(trendingProvider);

    return trending.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text('Could not load chains.\n$e',
            textAlign: TextAlign.center, style: CvTypography.mutedSm),
      ),
      data: (chains) {
        if (chains.isEmpty) {
          return Center(
            child: Text('No chains to explore yet.', style: CvTypography.muted),
          );
        }

        // Default to the hottest chain.
        final rootId = _selectedRootId ?? chains.first.root.id;
        final selected = chains.firstWhere(
          (c) => c.root.id == rootId,
          orElse: () => chains.first,
        );

        return Column(
          children: [
            // Root selector.
            SizedBox(
              height: 46,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: chains.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final c = chains[i];
                  final isSelected = c.root.id == selected.root.id;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedRootId = c.root.id),
                    child: AnimatedContainer(
                      duration: CvMotion.fast,
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                      decoration: BoxDecoration(
                        color: isSelected ? CvColors.violet : CvColors.slate,
                        borderRadius: BorderRadius.circular(CvRadius.pill),
                        border: Border.all(
                          color: isSelected ? CvColors.violet : CvColors.hairline,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '@${c.root.creator?.username ?? 'unknown'}',
                            style: CvTypography.labelMd.copyWith(
                              color: isSelected ? Colors.white : CvColors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${c.totalChains}',
                            style: CvTypography.labelSm.copyWith(
                              color: isSelected ? Colors.white70 : CvColors.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Expanded(
              child: _ChainTreeView(rootId: selected.root.id),
            ),
          ],
        );
      },
    );
  }
}

/// The node graph.
///
/// Rendered as an indented tree with connector lines rather than a free-form
/// force layout. A force layout looks impressive in a demo and becomes
/// unreadable the moment a thread has more than about fifteen nodes — which is
/// exactly when a user most wants to understand the structure. Indentation
/// scales to any depth and stays legible.
class _ChainTreeView extends ConsumerWidget {
  const _ChainTreeView({required this.rootId});

  final String rootId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(chainTreeProvider(rootId));

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text('Could not build the tree.\n$e',
            textAlign: TextAlign.center, style: CvTypography.mutedSm),
      ),
      data: (roots) {
        if (roots.isEmpty) {
          return Center(
            child: Text('This chain has no nodes.', style: CvTypography.muted),
          );
        }
        final root = roots.first;
        final flat = root.flatten();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            // Summary header.
            GlassPanel(
              blur: 16,
              opacity: 0.6,
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  _SummaryStat(
                    value: '${flat.length}',
                    label: 'nodes',
                    color: CvColors.textPrimary,
                  ),
                  _Divider(),
                  _SummaryStat(
                    value: '${root.height}',
                    label: 'deep',
                    color: CvColors.cyanSoft,
                  ),
                  _Divider(),
                  _SummaryStat(
                    value: '${flat.map((n) => n.spark.creatorId).toSet().length}',
                    label: 'creators',
                    color: CvColors.violetSoft,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ..._buildRows(context, root, 0),
          ],
        );
      },
    );
  }

  /// Depth-first rows with connector geometry.
  List<Widget> _buildRows(BuildContext context, ChainNode node, int depth) {
    final rows = <Widget>[
      _TreeNodeRow(node: node, depth: depth),
    ];
    for (var i = 0; i < node.children.length; i++) {
      final child = node.children[i];
      final isLast = i == node.children.length - 1;
      rows.addAll(_buildRows(context, child, depth + 1));
      // The connector is drawn by the child row itself via its depth, so
      // nothing extra is needed here — kept as a hook for future edge labels.
      if (isLast) continue;
    }
    return rows;
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 26,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      color: CvColors.hairline,
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.value,
    required this.label,
    required this.color,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: CvTypography.displaySm.copyWith(color: color),
          ),
          const SizedBox(height: 2),
          Text(label, style: CvTypography.mutedSm),
        ],
      ),
    );
  }
}

/// One node in the tree.
///
/// The left gutter encodes depth: a vertical rail per ancestor level, plus a
/// short horizontal stub into the node. That is what makes the branching
/// readable without drawing a full graph.
class _TreeNodeRow extends StatelessWidget {
  const _TreeNodeRow({required this.node, required this.depth});

  final ChainNode node;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final spark = node.spark;
    final isRoot = depth == 0;
    final accent = isRoot ? CvColors.violet : CvColors.cyan;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Depth gutter.
          SizedBox(
            width: depth * 18.0,
            child: Row(
              children: List.generate(depth, (i) {
                final isLastLevel = i == depth - 1;
                return SizedBox(
                  width: 18,
                  child: CustomPaint(
                    size: const Size(18, 56),
                    painter: _ConnectorPainter(
                      drawStub: isLastLevel,
                      color: CvColors.hairline,
                      accent: accent,
                    ),
                  ),
                );
              }),
            ),
          ),

          Expanded(
            child: GestureDetector(
              onTap: () => context.push('/spark/${spark.id}'),
              child: Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: isRoot
                      ? CvColors.violet.withValues(alpha: 0.10)
                      : CvColors.slate,
                  borderRadius: BorderRadius.circular(CvRadius.md),
                  border: Border.all(
                    color: isRoot
                        ? CvColors.violet.withValues(alpha: 0.45)
                        : CvColors.hairline,
                  ),
                ),
                child: Row(
                  children: [
                    CvAvatar(profile: spark.creator, size: 30),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '@${spark.creator?.username ?? 'unknown'}',
                                  style: CvTypography.labelMd.copyWith(
                                    color: CvColors.textPrimary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isRoot) ...[
                                const SizedBox(width: 6),
                                CvPill(
                                  label: 'ROOT',
                                  color: CvColors.violetSoft,
                                  dense: true,
                                ),
                              ],
                            ],
                          ),
                          if (spark.caption != null &&
                              spark.caption!.trim().isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              spark.caption!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CvTypography.mutedSm,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Child count, only when there are children.
                    if (node.children.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.subdirectory_arrow_right_rounded,
                              size: 13, color: accent),
                          const SizedBox(width: 2),
                          Text(
                            '${node.children.length}',
                            style: CvTypography.labelSm.copyWith(color: accent),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Draws the vertical rail and the horizontal stub into a node.
class _ConnectorPainter extends CustomPainter {
  _ConnectorPainter({
    required this.drawStub,
    required this.color,
    required this.accent,
  });

  final bool drawStub;
  final Color color;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final rail = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    // Vertical rail down the middle of the gutter.
    final x = size.width / 2;
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), rail);

    if (drawStub) {
      // Horizontal stub into the node, with a small dot at the junction.
      final stub = Paint()
        ..color = accent.withValues(alpha: 0.55)
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke;
      final y = 28.0;
      canvas.drawLine(Offset(x, y), Offset(size.width, y), stub);
      canvas.drawCircle(
        Offset(x, y),
        2.4,
        Paint()..color = accent.withValues(alpha: 0.8),
      );
    }
  }

  @override
  bool shouldRepaint(_ConnectorPainter old) =>
      old.drawStub != drawStub || old.accent != accent;
}
