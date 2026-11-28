import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:timeago/timeago.dart' as timeago;

import '../../core/models/models.dart';
import '../../core/providers/providers.dart';
import '../../core/theme/cv_colors.dart';
import '../../core/theme/cv_typography.dart';
import '../../shared/widgets/cv_avatar.dart';
import '../../shared/widgets/cv_skeleton.dart';

/// Activity & notifications.
///
/// Reads the fetched list, and also listens to the Realtime stream so a new
/// chain or like appears without a pull-to-refresh. The stream is filtered
/// server-side on `recipient_id` — see the repository.
class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  @override
  void initState() {
    super.initState();
    // Mark read once the user actually looks at the list.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await ref.read(repositoryProvider).markNotificationsRead();
      } catch (_) {
        // Non-fatal: the badge simply stays until the next visit.
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Watching the live stream keeps the list fresh.
    ref.listen(liveNotificationsProvider, (previous, next) {
      if (next.value != null) {
        ref.invalidate(notificationsProvider);
      }
    });

    final async = ref.watch(notificationsProvider);

    return Scaffold(
      backgroundColor: CvColors.obsidian,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Row(
                children: [
                  Text('Activity', style: CvTypography.displayMd),
                  const Spacer(),
                  IconButton(
                    onPressed: () => ref.invalidate(notificationsProvider),
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                ],
              ),
            ),
            Expanded(
              child: async.when(
                loading: () => ListView.builder(
                  itemCount: 8,
                  itemBuilder: (_, __) => const ListRowSkeleton(),
                ),
                error: (e, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text('Could not load activity.\n$e',
                        textAlign: TextAlign.center,
                        style: CvTypography.mutedSm),
                  ),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 40),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.notifications_none_rounded,
                                color: CvColors.textTertiary, size: 40),
                            const SizedBox(height: 16),
                            Text('Nothing yet', style: CvTypography.titleLg),
                            const SizedBox(height: 6),
                            Text(
                              'When someone chains, likes or follows you, it lands here.',
                              textAlign: TextAlign.center,
                              style: CvTypography.muted,
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) => _NotificationTile(item: items[i]),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item});

  final CvNotification item;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (item.type) {
      NotificationType.chain => (Icons.hub_rounded, CvColors.cyanSoft),
      NotificationType.like => (Icons.favorite_rounded, CvColors.danger),
      NotificationType.follow => (Icons.person_add_alt_1_rounded, CvColors.violetSoft),
    };

    return Material(
      color: item.isRead ? CvColors.slate : CvColors.violet.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(CvRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(CvRadius.md),
        onTap: () {
          if (item.sparkId != null) {
            context.push('/spark/${item.sparkId}');
          } else if (item.actor != null) {
            context.push('/profile/${item.actorId}');
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  CvAvatar(profile: item.actor, size: 42),
                  Positioned(
                    right: -3,
                    bottom: -3,
                    child: Container(
                      width: 19,
                      height: 19,
                      decoration: BoxDecoration(
                        color: CvColors.obsidian,
                        shape: BoxShape.circle,
                        border: Border.all(color: CvColors.obsidian, width: 1.5),
                      ),
                      child: Icon(icon, size: 11, color: color),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RichText(
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      text: TextSpan(
                        style: CvTypography.bodyMd,
                        children: [
                          TextSpan(
                            text: item.actor?.displayName.isNotEmpty == true
                                ? item.actor!.displayName
                                : '@${item.actor?.username ?? 'someone'}',
                            style: CvTypography.bodyMd.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          TextSpan(
                            text: ' ${item.headline}',
                            style: CvTypography.bodyMd.copyWith(
                              color: CvColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (item.createdAt != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        timeago.format(item.createdAt!),
                        style: CvTypography.mutedSm.copyWith(
                          color: CvColors.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!item.isRead)
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: CvColors.violet,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
