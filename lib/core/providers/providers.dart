import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../data/cv_repository.dart';
import '../models/models.dart';
import '../session/cv_session.dart';

/// Providers.
///
/// Riverpod 3 keeps `Provider`/`FutureProvider`/`StreamProvider` as the
/// workhorses; the only thing worth calling out is that every provider that
/// touches the network is `autoDispose` so a screen that is popped does not
/// keep a live subscription or a polling timer alive.

/// The repository, created once.
final repositoryProvider = Provider<CvRepository>((ref) {
  final repo = createRepository();
  ref.onDispose(() {
    if (repo is DemoRepository) repo.dispose();
  });
  return repo;
});

/// Whether the app is running against a real backend.
final isDemoModeProvider = Provider<bool>((ref) => ref.watch(repositoryProvider).isDemo);

/// Auth state.
///
/// A simple counter rather than a stream: the session lives in [CvSession],
/// and sign-in/sign-out are the only two transitions. Bumping it is enough to
/// invalidate everything that depends on it.
class AuthNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final authRevisionProvider = NotifierProvider<AuthNotifier, int>(AuthNotifier.new);

/// True when a session token is present.
///
/// In demo mode there is always a signed-in user, so the router never sends the
/// demo build to the login screen.
final isSignedInProvider = Provider<bool>((ref) {
  ref.watch(authRevisionProvider);
  if (ref.watch(isDemoModeProvider)) return true;
  return CvSession.isSignedIn;
});

/// The signed-in user's profile.
final currentProfileProvider = FutureProvider<Profile?>((ref) async {
  ref.watch(authRevisionProvider);
  return ref.watch(repositoryProvider).currentProfile();
});

/// Feed tab: For You vs Following.
enum FeedTab { forYou, following }

final feedTabProvider = StateProvider<FeedTab>((ref) => FeedTab.forYou);

/// The Pulse feed.
///
/// `autoDispose` + a watch on the tab means switching tabs refetches rather
/// than showing stale rows from the other tab.
final feedProvider = FutureProvider.autoDispose<List<Spark>>((ref) async {
  final tab = ref.watch(feedTabProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.feed(followingOnly: tab == FeedTab.following);
});

/// A single spark.
final sparkProvider = FutureProvider.autoDispose.family<Spark, String>((ref, id) async {
  return ref.watch(repositoryProvider).sparkById(id);
});

/// Direct children of a spark.
final chainsProvider = FutureProvider.autoDispose.family<List<Spark>, String>((ref, id) async {
  return ref.watch(repositoryProvider).chainsOf(id);
});

/// The full tree for a root spark.
final chainTreeProvider = FutureProvider.autoDispose.family<List<ChainNode>, String>((ref, rootId) async {
  return ref.watch(repositoryProvider).chainTree(rootId);
});

/// Trending chains for the Explorer.
final trendingProvider = FutureProvider.autoDispose<List<TrendingChain>>((ref) async {
  return ref.watch(repositoryProvider).trendingChains();
});

/// A creator's sparks.
final creatorSparksProvider = FutureProvider.autoDispose.family<List<Spark>, String>((ref, creatorId) async {
  return ref.watch(repositoryProvider).sparksByCreator(creatorId);
});

/// Notifications.
final notificationsProvider = FutureProvider.autoDispose<List<CvNotification>>((ref) async {
  return ref.watch(repositoryProvider).notifications();
});

/// Live notification stream, for the unread badge.
final liveNotificationsProvider = StreamProvider.autoDispose<CvNotification>((ref) {
  return ref.watch(repositoryProvider).watchNotifications();
});

/// Unread count, derived from the fetched list plus any live arrivals.
final unreadCountProvider = Provider.autoDispose<int>((ref) {
  final list = ref.watch(notificationsProvider).value ?? const <CvNotification>[];
  final live = ref.watch(liveNotificationsProvider).value;
  var count = list.where((n) => !n.isRead).length;
  if (live != null && !live.isRead && !list.any((n) => n.id == live.id)) {
    count += 1;
  }
  return count;
});

/// Follow state for a given creator.
final isFollowingProvider = FutureProvider.autoDispose.family<bool, String>((ref, userId) async {
  return ref.watch(repositoryProvider).isFollowing(userId);
});

/// Local optimistic like state.
///
/// The feed holds a list of sparks; a like has to update the row in place
/// without a refetch, or the feed jumps. This notifier owns that mutation and
/// rolls it back if the write fails.
class FeedNotifier extends AsyncNotifier<List<Spark>> {
  @override
  Future<List<Spark>> build() async {
    final tab = ref.watch(feedTabProvider);
    return ref.watch(repositoryProvider).feed(followingOnly: tab == FeedTab.following);
  }

  Future<void> toggleLike(String sparkId) async {
    final current = state.value;
    if (current == null) return;

    final index = current.indexWhere((s) => s.id == sparkId);
    if (index < 0) return;
    final spark = current[index];

    // Optimistic flip.
    final optimistic = List<Spark>.from(current);
    optimistic[index] = spark.copyWith(
      likedByMe: !spark.likedByMe,
      likeCount: spark.likeCount + (spark.likedByMe ? -1 : 1),
    );
    state = AsyncData(optimistic);

    try {
      await ref.read(repositoryProvider).toggleLike(spark);
    } catch (_) {
      // Roll back to the pre-tap list.
      state = AsyncData(current);
      rethrow;
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      final tab = ref.read(feedTabProvider);
      return ref.read(repositoryProvider).feed(followingOnly: tab == FeedTab.following);
    });
  }
}

final feedNotifierProvider =
    AsyncNotifierProvider<FeedNotifier, List<Spark>>(FeedNotifier.new);

/// Chain-tree expansion state for the Explorer's node graph.
///
/// Kept as a set of expanded node ids so the tree can be collapsed without
/// refetching.
class ChainExpansionNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => <String>{};

  void toggle(String id) {
    final next = Set<String>.from(state);
    if (!next.remove(id)) next.add(id);
    state = next;
  }

  void expandAll(Iterable<String> ids) {
    state = {...state, ...ids};
  }

  void collapseAll() {
    state = <String>{};
  }
}

final chainExpansionProvider =
    NotifierProvider<ChainExpansionNotifier, Set<String>>(ChainExpansionNotifier.new);
