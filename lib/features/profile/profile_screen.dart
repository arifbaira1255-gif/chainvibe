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

/// Creator profile.
///
/// The header leads with Impact Score rather than follower count, because in a
/// remix network the thing that matters is how much your Sparks got picked up —
/// not how many people passively follow you.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, this.userId});

  /// Null means "my own profile".
  final String? userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentProfileProvider).value;
    final targetId = userId ?? me?.id;

    if (targetId == null) {
      // No session and no id in the route. An endless spinner here is a dead
      // end — the user has no way to know that signing in is what unblocks it.
      return Scaffold(
        backgroundColor: CvColors.obsidian,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: CvColors.slate,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: CvColors.hairline),
                    ),
                    child: const Icon(Icons.person_outline_rounded,
                        color: CvColors.textTertiary, size: 30),
                  ),
                  const SizedBox(height: 20),
                  Text('Your profile lives here',
                      textAlign: TextAlign.center, style: CvTypography.displaySm),
                  const SizedBox(height: 8),
                  Text(
                    'Sign in to see your Impact Score, your Sparks and '
                    'everything you have chained.',
                    textAlign: TextAlign.center,
                    style: CvTypography.muted,
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: () => context.go('/auth'),
                      child: const Text('Sign in'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final isMe = me?.id == targetId;
    final profileAsync = isMe
        ? ref.watch(currentProfileProvider)
        : ref.watch(profileByIdProvider(targetId));
    final sparksAsync = ref.watch(creatorSparksProvider(targetId));

    return Scaffold(
      backgroundColor: CvColors.obsidian,
      body: SafeArea(
        bottom: false,
        child: profileAsync.when(
          loading: () => const ProfileSkeleton(),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text('Could not load this profile.\n$e',
                  textAlign: TextAlign.center, style: CvTypography.mutedSm),
            ),
          ),
          data: (profile) {
            if (profile == null) {
              return Center(
                child: Text('Profile not found', style: CvTypography.muted),
              );
            }
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: _Header(
                    profile: profile,
                    isMe: isMe,
                    onBack: () => context.pop(),
                  ),
                ),
                SliverToBoxAdapter(
                  child: sparksAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (e, _) => Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text('Could not load Sparks: $e',
                          style: CvTypography.mutedSm),
                    ),
                    data: (sparks) => _SparksGrid(sparks: sparks),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Fetch any profile by id. Separate from [currentProfileProvider] so viewing
/// someone else never overwrites the cached "me".
final profileByIdProvider =
    FutureProvider.autoDispose.family<Profile?, String>((ref, id) async {
  return ref.watch(repositoryProvider).profileById(id);
});

class _Header extends ConsumerWidget {
  const _Header({
    required this.profile,
    required this.isMe,
    required this.onBack,
  });

  final Profile profile;
  final bool isMe;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final followingAsync = isMe
        ? const AsyncValue<bool>.data(false)
        : ref.watch(isFollowingProvider(profile.id));

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded, size: 22),
              ),
              const Spacer(),
              if (isMe)
                IconButton(
                  onPressed: () => _showEditSheet(context, ref, profile),
                  icon: const Icon(Icons.settings_outlined, size: 20),
                ),
            ],
          ),
          const SizedBox(height: 4),

          CvAvatar(profile: profile, size: 92, showRing: true),
          const SizedBox(height: 14),

          Text(
            profile.displayName.isNotEmpty ? profile.displayName : profile.username,
            style: CvTypography.displaySm,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 3),
          Text('@${profile.username}', style: CvTypography.muted),

          if (profile.bio != null && profile.bio!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                profile.bio!,
                textAlign: TextAlign.center,
                style: CvTypography.bodyMd.copyWith(color: CvColors.textSecondary),
              ),
            ),
          ],

          const SizedBox(height: 20),

          // Impact score — the headline metric.
          GlassPanel(
            blur: 18,
            opacity: 0.6,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _Metric(
                  value: _compact(profile.impactScore),
                  label: 'Impact',
                  color: CvColors.violetSoft,
                  highlight: true,
                ),
                _MetricDivider(),
                _Metric(
                  value: '—',
                  label: 'Sparks',
                  color: CvColors.textPrimary,
                ),
                _MetricDivider(),
                _Metric(
                  value: '—',
                  label: 'Chains',
                  color: CvColors.cyanSoft,
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          if (!isMe)
            followingAsync.when(
              loading: () => const SizedBox(height: 44),
              error: (_, __) => const SizedBox.shrink(),
              data: (following) => SizedBox(
                width: double.infinity,
                height: 44,
                child: following
                    ? OutlinedButton(
                        onPressed: () async {
                          await ref.read(repositoryProvider).toggleFollow(profile.id);
                          ref.invalidate(isFollowingProvider(profile.id));
                        },
                        child: const Text('Following'),
                      )
                    : FilledButton(
                        onPressed: () async {
                          await ref.read(repositoryProvider).toggleFollow(profile.id);
                          ref.invalidate(isFollowingProvider(profile.id));
                        },
                        child: const Text('Follow'),
                      ),
              ),
            ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }

  void _showEditSheet(BuildContext context, WidgetRef ref, Profile profile) {
    final name = TextEditingController(text: profile.displayName);
    final bio = TextEditingController(text: profile.bio ?? '');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Edit profile', style: CvTypography.titleLg),
            const SizedBox(height: 18),
            TextField(
              controller: name,
              decoration: const InputDecoration(hintText: 'Display name'),
              style: CvTypography.bodyMd,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: bio,
              maxLines: 3,
              maxLength: 160,
              decoration: const InputDecoration(hintText: 'Bio'),
              style: CvTypography.bodyMd,
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                await ref.read(repositoryProvider).updateProfile(
                      displayName: name.text.trim(),
                      bio: bio.text.trim(),
                    );
                ref.invalidate(currentProfileProvider);
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.value,
    required this.label,
    required this.color,
    this.highlight = false,
  });

  final String value;
  final String label;
  final Color color;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: (highlight ? CvTypography.displaySm : CvTypography.titleLg)
              .copyWith(color: color),
        ),
        const SizedBox(height: 2),
        Text(label, style: CvTypography.mutedSm),
      ],
    );
  }
}

class _MetricDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 28, color: CvColors.hairline);
  }
}

class _SparksGrid extends StatelessWidget {
  const _SparksGrid({required this.sparks});

  final List<Spark> sparks;

  @override
  Widget build(BuildContext context) {
    if (sparks.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 32),
        child: Column(
          children: [
            const Icon(Icons.bolt_outlined, color: CvColors.textTertiary, size: 34),
            const SizedBox(height: 12),
            Text('No Sparks yet', style: CvTypography.titleMd),
            const SizedBox(height: 4),
            Text(
              'Sparks this creator starts and chains they contribute will appear here.',
              textAlign: TextAlign.center,
              style: CvTypography.mutedSm,
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('Sparks & Chains', style: CvTypography.titleMd),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 3,
              crossAxisSpacing: 3,
              childAspectRatio: 0.72,
            ),
            itemCount: sparks.length,
            itemBuilder: (context, i) => _GridTile(spark: sparks[i]),
          ),
        ],
      ),
    );
  }
}

class _GridTile extends StatelessWidget {
  const _GridTile({required this.spark});

  final Spark spark;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/spark/${spark.id}'),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (spark.mediaType == MediaType.image)
              Image.network(
                spark.mediaUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const ColoredBox(color: CvColors.slate),
              )
            else
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: spark.mediaType == MediaType.audio
                        ? [
                            CvColors.violet.withValues(alpha: 0.35),
                            CvColors.obsidian,
                          ]
                        : [
                            CvColors.cyan.withValues(alpha: 0.28),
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
                    size: 22,
                  ),
                ),
              ),

            // Chain count badge.
            if (spark.chainCount > 0)
              Positioned(
                left: 5,
                bottom: 5,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.hub_rounded, size: 9, color: Colors.white),
                      const SizedBox(width: 3),
                      Text(
                        '${spark.chainCount}',
                        style: CvTypography.labelSm.copyWith(
                          color: Colors.white,
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _compact(int n) {
  if (n < 1000) return '$n';
  if (n < 1000000) {
    final v = n / 1000;
    return '${v.toStringAsFixed(v < 10 ? 1 : 0)}k';
  }
  final v = n / 1000000;
  return '${v.toStringAsFixed(v < 10 ? 1 : 0)}m';
}
