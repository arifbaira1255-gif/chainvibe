import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' as http_parser;

import '../config/cv_config.dart';
import '../models/models.dart';
import '../session/cv_session.dart';

/// Data access.
///
/// Every read and write the app performs goes through this class. Two
/// implementations exist behind [CvRepository]:
///
///  * [ApiRepository] — our own Node/PostgreSQL API.
///  * [DemoRepository] — an in-memory mirror with the same semantics, used
///    when no API base URL was compiled in.
///
/// Keeping both behind one interface means the UI never branches on "am I in
/// demo mode", which is what usually rots into a second, untested code path.
abstract class CvRepository {
  bool get isDemo;

  // Auth
  Future<Profile> signUp({required String email, required String password, String? displayName});
  Future<Profile> signIn({required String email, required String password});
  Future<void> signOut();

  Future<Profile?> currentProfile();
  Future<Profile> profileById(String id);
  Future<Profile> updateProfile({String? displayName, String? bio, String? avatarUrl});

  Future<List<Spark>> feed({required bool followingOnly, int limit = 20, int offset = 0});
  Future<Spark> sparkById(String id);
  Future<List<Spark>> chainsOf(String sparkId);
  Future<List<Spark>> sparksByCreator(String creatorId, {int limit = 30});
  Future<List<TrendingChain>> trendingChains({int limit = 20});
  Future<List<ChainNode>> chainTree(String rootSparkId);

  Future<Spark> createSpark({
    required String mediaUrl,
    required MediaType mediaType,
    String? caption,
    String? parentSparkId,
  });

  Future<void> toggleLike(Spark spark);
  Future<void> toggleFollow(String targetUserId);
  Future<bool> isFollowing(String targetUserId);

  Future<List<CvNotification>> notifications({int limit = 50});
  Future<void> markNotificationsRead();
  Stream<CvNotification> watchNotifications();

  Future<String> uploadMedia({
    required List<int> bytes,
    required String fileName,
    required String contentType,
    required bool isAvatar,
  });

  Future<void> reportSpark(String sparkId, String reason);
}

/// Factory: picks the implementation once, at startup.
CvRepository createRepository() {
  if (CvConfig.hasApi) return ApiRepository();
  return DemoRepository();
}

/// Thrown for any non-2xx response, carrying the server's own message.
///
/// The API returns `{"error": "..."}` for every failure, and those strings are
/// written for humans ("Email or password is incorrect"). Surfacing them
/// directly is better than mapping status codes to generic text, because the
/// server knows more about what went wrong than the client does.
class CvApiException implements Exception {
  CvApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

// ---------------------------------------------------------------------------
// Real backend
// ---------------------------------------------------------------------------

class ApiRepository implements CvRepository {
  ApiRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  @override
  bool get isDemo => false;

  String get _base => CvConfig.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');

  Map<String, String> _headers({bool json = true}) {
    final headers = <String, String>{'Accept': 'application/json'};
    if (json) headers['Content-Type'] = 'application/json';
    final token = CvSession.token;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  /// Decode a response, throwing [CvApiException] on any non-2xx status.
  dynamic _decode(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (res.body.isEmpty) return null;
      return jsonDecode(res.body);
    }

    var message = 'Request failed (${res.statusCode})';
    try {
      final body = jsonDecode(res.body);
      if (body is Map && body['error'] is String) {
        message = body['error'] as String;
      }
    } catch (_) {
      // Non-JSON error body; keep the status-code message.
    }
    throw CvApiException(res.statusCode, message);
  }

  Future<dynamic> _get(String path) async {
    final res = await _client.get(Uri.parse('$_base$path'), headers: _headers());
    return _decode(res);
  }

  Future<dynamic> _post(String path, [Map<String, dynamic>? body]) async {
    final res = await _client.post(
      Uri.parse('$_base$path'),
      headers: _headers(),
      body: body == null ? null : jsonEncode(body),
    );
    return _decode(res);
  }

  Future<dynamic> _patch(String path, Map<String, dynamic> body) async {
    final res = await _client.patch(
      Uri.parse('$_base$path'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return _decode(res);
  }

  Future<dynamic> _delete(String path) async {
    final res = await _client.delete(Uri.parse('$_base$path'), headers: _headers());
    return _decode(res);
  }

  // -------------------------------------------------------------------------
  // Auth
  // -------------------------------------------------------------------------

  @override
  Future<Profile> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final body = await _post('/api/auth/signup', {
      'email': email,
      'password': password,
      if (displayName != null && displayName.trim().isNotEmpty)
        'display_name': displayName.trim(),
    });
    return _adoptSession(body as Map<String, dynamic>);
  }

  @override
  Future<Profile> signIn({required String email, required String password}) async {
    final body = await _post('/api/auth/login', {'email': email, 'password': password});
    return _adoptSession(body as Map<String, dynamic>);
  }

  /// Persist the token and return the profile from the same response.
  Future<Profile> _adoptSession(Map<String, dynamic> body) async {
    final token = body['token'] as String;
    final profileJson = body['profile'] as Map<String, dynamic>;
    await CvSession.save(token, profileJson);
    return Profile.fromJson(profileJson);
  }

  @override
  Future<void> signOut() => CvSession.clear();

  // -------------------------------------------------------------------------
  // Profiles
  // -------------------------------------------------------------------------

  @override
  Future<Profile?> currentProfile() async {
    if (!CvSession.isSignedIn) return null;
    try {
      final body = await _get('/api/auth/me');
      final json = body as Map<String, dynamic>;
      await CvSession.updateProfile(json);
      return Profile.fromJson(json);
    } on CvApiException catch (e) {
      // A 401 means the token expired or was revoked. Clear it so the router
      // sends the user to sign in rather than retrying forever.
      if (e.statusCode == 401) {
        await CvSession.clear();
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<Profile> profileById(String id) async {
    final body = await _get('/api/profiles/$id');
    return Profile.fromJson(body as Map<String, dynamic>);
  }

  @override
  Future<Profile> updateProfile({
    String? displayName,
    String? bio,
    String? avatarUrl,
  }) async {
    final patch = <String, dynamic>{};
    if (displayName != null) patch['display_name'] = displayName;
    if (bio != null) patch['bio'] = bio;
    if (avatarUrl != null) patch['avatar_url'] = avatarUrl;
    if (patch.isEmpty) {
      final me = await currentProfile();
      if (me == null) throw CvApiException(401, 'Not signed in');
      return me;
    }
    final body = await _patch('/api/profiles/me', patch);
    final json = body as Map<String, dynamic>;
    await CvSession.updateProfile(json);
    return Profile.fromJson(json);
  }

  // -------------------------------------------------------------------------
  // Feed & sparks
  // -------------------------------------------------------------------------

  @override
  Future<List<Spark>> feed({
    required bool followingOnly,
    int limit = 20,
    int offset = 0,
  }) async {
    final tab = followingOnly ? 'following' : 'forYou';
    final body = await _get('/api/feed?tab=$tab&limit=$limit&offset=$offset');
    return (body as List)
        .map((e) => Spark.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Spark> sparkById(String id) async {
    final body = await _get('/api/sparks/$id');
    return Spark.fromJson(body as Map<String, dynamic>);
  }

  @override
  Future<List<Spark>> chainsOf(String sparkId) async {
    final body = await _get('/api/sparks/$sparkId/chains');
    return (body as List)
        .map((e) => Spark.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<Spark>> sparksByCreator(String creatorId, {int limit = 30}) async {
    final body = await _get('/api/creators/$creatorId/sparks?limit=$limit');
    return (body as List)
        .map((e) => Spark.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Trending comes pre-ranked from the server.
  ///
  /// The heat formula lives in SQL so every client agrees on the ordering;
  /// recomputing it here would let the web and mobile builds disagree about
  /// what is trending.
  @override
  Future<List<TrendingChain>> trendingChains({int limit = 20}) async {
    final body = await _get('/api/trending?limit=$limit');
    return (body as List).map((e) {
      final row = e as Map<String, dynamic>;
      return TrendingChain(
        root: Spark.fromJson(row),
        totalChains: (row['total_chains'] as num?)?.toInt() ?? 0,
        participants: (row['participants'] as num?)?.toInt() ?? 0,
        lastActivity: DateTime.tryParse((row['last_activity'] as String?) ?? ''),
      );
    }).toList();
  }

  /// Builds the full tree for a root.
  ///
  /// The server returns the whole thread flat in one query; assembling the
  /// parent/child structure is O(n) in the thread size, which for a social
  /// chain is bounded by a few thousand rows at most.
  @override
  Future<List<ChainNode>> chainTree(String rootSparkId) async {
    final body = await _get('/api/sparks/$rootSparkId/tree');
    final sparks = (body as List)
        .map((e) => Spark.fromJson(e as Map<String, dynamic>))
        .toList();

    final byParent = <String?, List<Spark>>{};
    for (final s in sparks) {
      byParent.putIfAbsent(s.parentSparkId, () => []).add(s);
    }

    ChainNode build(Spark spark, int depth, Set<String> seen) {
      if (seen.contains(spark.id)) {
        return ChainNode(spark: spark.copyWith(depth: depth));
      }
      seen.add(spark.id);
      final kids = (byParent[spark.id] ?? const <Spark>[])
          .map((c) => build(c, depth + 1, seen))
          .toList();
      return ChainNode(spark: spark.copyWith(depth: depth), children: kids);
    }

    final root = sparks.where((s) => s.id == rootSparkId).firstOrNull;
    if (root == null) return const [];
    return [build(root, 0, <String>{})];
  }

  @override
  Future<Spark> createSpark({
    required String mediaUrl,
    required MediaType mediaType,
    String? caption,
    String? parentSparkId,
  }) async {
    // root_spark_id is resolved server-side by the `set_spark_root` trigger,
    // so the client never has to walk the parent chain.
    final body = await _post('/api/sparks', {
      'media_url': mediaUrl,
      'media_type': mediaType.wire,
      if (caption != null && caption.trim().isNotEmpty) 'caption': caption.trim(),
      'parent_spark_id': ?parentSparkId,
    });
    return Spark.fromJson(body as Map<String, dynamic>);
  }

  @override
  Future<void> toggleLike(Spark spark) async {
    if (spark.likedByMe) {
      await _delete('/api/sparks/${spark.id}/like');
    } else {
      await _post('/api/sparks/${spark.id}/like');
    }
    // like_count is maintained by the `sync_like_count` trigger.
  }

  @override
  Future<void> toggleFollow(String targetUserId) async {
    final following = await isFollowing(targetUserId);
    if (following) {
      await _delete('/api/creators/$targetUserId/follow');
    } else {
      await _post('/api/creators/$targetUserId/follow');
    }
  }

  @override
  Future<bool> isFollowing(String targetUserId) async {
    if (!CvSession.isSignedIn) return false;
    final body = await _get('/api/creators/$targetUserId/following');
    return (body as Map<String, dynamic>)['following'] == true;
  }

  // -------------------------------------------------------------------------
  // Notifications
  // -------------------------------------------------------------------------

  @override
  Future<List<CvNotification>> notifications({int limit = 50}) async {
    if (!CvSession.isSignedIn) return const [];
    final body = await _get('/api/notifications?limit=$limit');
    return (body as List)
        .map((e) => CvNotification.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> markNotificationsRead() async {
    if (!CvSession.isSignedIn) return;
    await _post('/api/notifications/read');
  }

  /// Polling stream for the activity tab.
  ///
  /// The API is plain HTTP, so there is no server push. Polling every 20s
  /// while the tab is open is the honest trade-off: it costs one small query
  /// per interval and it actually works, unlike a websocket the server does
  /// not offer. The timer is cancelled when the stream is cancelled, which
  /// happens when the provider is disposed.
  @override
  Stream<CvNotification> watchNotifications() {
    if (!CvSession.isSignedIn) return const Stream.empty();

    var seen = <String>{};
    Timer? timer;
    late StreamController<CvNotification> controller;

    Future<void> poll() async {
      try {
        final list = await notifications(limit: 20);
        for (final n in list) {
          if (seen.add(n.id)) controller.add(n);
        }
      } catch (_) {
        // A failed poll is not fatal; the next tick retries.
      }
    }

    controller = StreamController<CvNotification>(
      onListen: () async {
        // Seed the seen-set so the first poll does not replay history as if
        // it were new.
        try {
          final existing = await notifications(limit: 20);
          seen = existing.map((n) => n.id).toSet();
        } catch (_) {
          /* the first poll will seed it */
        }
        timer = Timer.periodic(const Duration(seconds: 20), (_) => poll());
      },
      onCancel: () {
        timer?.cancel();
        timer = null;
      },
    );

    return controller.stream;
  }

  // -------------------------------------------------------------------------
  // Media
  // -------------------------------------------------------------------------

  @override
  Future<String> uploadMedia({
    required List<int> bytes,
    required String fileName,
    required String contentType,
    required bool isAvatar,
  }) async {
    final request = http.MultipartRequest('POST', Uri.parse('$_base/api/upload'))
      ..headers.addAll(_headers(json: false))
      ..files.add(http.MultipartFile.fromBytes(
        'file',
        Uint8List.fromList(bytes),
        filename: fileName,
        contentType: http_parser.MediaType.parse(contentType),
      ));

    final streamed = await _client.send(request);
    final res = await http.Response.fromStream(streamed);
    final body = _decode(res) as Map<String, dynamic>;
    return body['url'] as String;
  }

  @override
  Future<void> reportSpark(String sparkId, String reason) async {
    await _post('/api/sparks/$sparkId/report', {'reason': reason});
  }
}

// ---------------------------------------------------------------------------
// Demo backend
// ---------------------------------------------------------------------------

/// In-memory backend used when no API base URL was compiled in.
///
/// It implements the same contract, including the chain-tree assembly and the
/// like/chain counters, so the UI exercises real logic rather than a stub. Data
/// lives for the lifetime of the process.
class DemoRepository implements CvRepository {
  DemoRepository() {
    _seed();
  }

  @override
  bool get isDemo => true;

  final Map<String, Profile> _profiles = {};
  final List<Spark> _sparks = [];
  final Set<String> _likes = {};
  final Set<String> _follows = {};
  final List<CvNotification> _notifications = [];
  final _notificationController = StreamController<CvNotification>.broadcast();

  final String _me = 'me';

  void _seed() {
    final now = DateTime.now();

    final creators = <Profile>[
      Profile(id: 'me', username: 'you', displayName: 'You', impactScore: 128, bio: 'Chaining since day one.', createdAt: now),
      Profile(id: 'u1', username: 'novakim', displayName: 'Nova Kim', impactScore: 4820, bio: 'Sound designer. I start Sparks, you finish them.', createdAt: now),
      Profile(id: 'u2', username: 'dexrivera', displayName: 'Dex Rivera', impactScore: 3110, bio: 'Motion + light.', createdAt: now),
      Profile(id: 'u3', username: 'amara_o', displayName: 'Amara Okafor', impactScore: 6740, bio: 'Voice notes at 3am.', createdAt: now),
      Profile(id: 'u4', username: 'kaito', displayName: 'Kaito Mori', impactScore: 1980, bio: 'Tokyo. Bass.', createdAt: now),
      Profile(id: 'u5', username: 'lumen', displayName: 'Lumen', impactScore: 890, bio: 'Visual prompts.', createdAt: now),
    ];
    for (final p in creators) {
      _profiles[p.id] = p;
    }

    // A deliberately asymmetric tree: one root with a wide first generation and
    // one deep branch, so the tree view has something real to lay out.
    void add({
      required String id,
      required String creatorId,
      required String caption,
      required MediaType type,
      String? parent,
      String? root,
      required int minutesAgo,
      int likes = 0,
      int chains = 0,
    }) {
      _sparks.add(Spark(
        id: id,
        creatorId: creatorId,
        mediaUrl: _demoMedia(type, id),
        mediaType: type,
        parentSparkId: parent,
        rootSparkId: root ?? (parent == null ? id : null),
        caption: caption,
        likeCount: likes,
        chainCount: chains,
        createdAt: now.subtract(Duration(minutes: minutesAgo)),
        creator: _profiles[creatorId],
      ));
    }

    add(id: 's1', creatorId: 'u1', caption: 'A 15-second bassline. Chain it into anything.', type: MediaType.audio, minutesAgo: 42, likes: 1284, chains: 42);
    add(id: 's2', creatorId: 'u2', parent: 's1', root: 's1', caption: 'Slowed it down and added rain.', type: MediaType.video, minutesAgo: 30, likes: 402, chains: 11);
    add(id: 's3', creatorId: 'u3', parent: 's1', root: 's1', caption: 'Sang over it. Sorry neighbours.', type: MediaType.audio, minutesAgo: 26, likes: 611, chains: 8);
    add(id: 's4', creatorId: 'u4', parent: 's2', root: 's1', caption: 'Tokyo at night, same bass.', type: MediaType.video, minutesAgo: 18, likes: 233, chains: 4);
    add(id: 's5', creatorId: 'u5', parent: 's4', root: 's1', caption: 'Turned it into a poster.', type: MediaType.image, minutesAgo: 9, likes: 88, chains: 1);
    add(id: 's6', creatorId: 'u3', parent: 's3', root: 's1', caption: 'Harmony layer.', type: MediaType.audio, minutesAgo: 6, likes: 54, chains: 0);

    add(id: 's7', creatorId: 'u2', caption: 'Prompt: a city that breathes.', type: MediaType.image, minutesAgo: 120, likes: 940, chains: 27);
    add(id: 's8', creatorId: 'u5', parent: 's7', root: 's7', caption: 'My take — glass towers, slow pulse.', type: MediaType.video, minutesAgo: 95, likes: 310, chains: 6);
    add(id: 's9', creatorId: 'u1', parent: 's7', root: 's7', caption: 'Scored it.', type: MediaType.audio, minutesAgo: 70, likes: 190, chains: 3);

    add(id: 's10', creatorId: 'u4', caption: 'Voice note: the last train home.', type: MediaType.audio, minutesAgo: 200, likes: 720, chains: 19);
    add(id: 's11', creatorId: 'u3', parent: 's10', root: 's10', caption: 'Answered it.', type: MediaType.audio, minutesAgo: 150, likes: 260, chains: 5);

    add(id: 's12', creatorId: 'u5', caption: 'Colour study. Steal it.', type: MediaType.image, minutesAgo: 300, likes: 410, chains: 12);

    _follows.addAll({'u1', 'u2', 'u3'});
    _likes.addAll({'s1', 's7'});

    _notifications.addAll([
      CvNotification(
        id: 'n1',
        recipientId: 'me',
        actorId: 'u1',
        type: NotificationType.chain,
        sparkId: 's1',
        createdAt: now.subtract(const Duration(minutes: 4)),
        actor: _profiles['u1'],
        spark: _sparks.firstWhere((s) => s.id == 's1'),
      ),
      CvNotification(
        id: 'n2',
        recipientId: 'me',
        actorId: 'u3',
        type: NotificationType.like,
        sparkId: 's1',
        createdAt: now.subtract(const Duration(minutes: 22)),
        actor: _profiles['u3'],
        spark: _sparks.firstWhere((s) => s.id == 's1'),
      ),
      CvNotification(
        id: 'n3',
        recipientId: 'me',
        actorId: 'u2',
        type: NotificationType.follow,
        createdAt: now.subtract(const Duration(hours: 2)),
        actor: _profiles['u2'],
      ),
    ]);
  }

  /// Demo media. Uses stable public sample assets so the feed shows real
  /// motion rather than grey boxes.
  String _demoMedia(MediaType type, String seed) {
    switch (type) {
      case MediaType.video:
        return 'https://storage.googleapis.com/gtv-videos-bucket/sample/ForBiggerJoyrides.mp4';
      case MediaType.audio:
        return 'https://storage.googleapis.com/gtv-videos-bucket/sample/ForBiggerEscapes.mp4';
      case MediaType.image:
        return 'https://picsum.photos/seed/$seed/900/1600';
    }
  }

  Spark _decorate(Spark s) => s.copyWith(
        likedByMe: _likes.contains(s.id),
        creator: _profiles[s.creatorId],
      );

  // Demo auth: any credentials work, and the session is the seeded "me".
  @override
  Future<Profile> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final me = _profiles[_me]!;
    if (displayName != null && displayName.trim().isNotEmpty) {
      _profiles[_me] = me.copyWith(displayName: displayName.trim());
    }
    return _profiles[_me]!;
  }

  @override
  Future<Profile> signIn({required String email, required String password}) async =>
      _profiles[_me]!;

  @override
  Future<void> signOut() async {}

  @override
  Future<Profile?> currentProfile() async => _profiles[_me];

  @override
  Future<Profile> profileById(String id) async =>
      _profiles[id] ?? (throw StateError('No profile $id'));

  @override
  Future<Profile> updateProfile({String? displayName, String? bio, String? avatarUrl}) async {
    final current = _profiles[_me]!;
    final updated = current.copyWith(displayName: displayName, bio: bio, avatarUrl: avatarUrl);
    _profiles[_me] = updated;
    return updated;
  }

  @override
  Future<List<Spark>> feed({required bool followingOnly, int limit = 20, int offset = 0}) async {
    var list = _sparks.where((s) => s.parentSparkId == null).toList();
    if (followingOnly) {
      list = list.where((s) => _follows.contains(s.creatorId)).toList();
    }
    list.sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    return list.skip(offset).take(limit).map(_decorate).toList();
  }

  @override
  Future<Spark> sparkById(String id) async =>
      _decorate(_sparks.firstWhere((s) => s.id == id));

  @override
  Future<List<Spark>> chainsOf(String sparkId) async {
    final list = _sparks.where((s) => s.parentSparkId == sparkId).toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    return list.map(_decorate).toList();
  }

  @override
  Future<List<Spark>> sparksByCreator(String creatorId, {int limit = 30}) async {
    final list = _sparks.where((s) => s.creatorId == creatorId).toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    return list.take(limit).map(_decorate).toList();
  }

  @override
  Future<List<TrendingChain>> trendingChains({int limit = 20}) async {
    final roots = _sparks.where((s) => s.parentSparkId == null).toList();
    final out = roots.map((root) {
      final descendants = _sparks.where((s) => s.rootSparkId == root.id).toList();
      final participants = descendants.map((s) => s.creatorId).toSet();
      DateTime? last;
      for (final d in descendants) {
        if (last == null || (d.createdAt?.isAfter(last) ?? false)) last = d.createdAt;
      }
      return TrendingChain(
        root: _decorate(root),
        totalChains: descendants.length,
        participants: participants.length,
        lastActivity: last ?? root.createdAt,
      );
    }).toList()
      ..sort((a, b) => b.heat.compareTo(a.heat));
    return out.take(limit).toList();
  }

  @override
  Future<List<ChainNode>> chainTree(String rootSparkId) async {
    final all = _sparks.where((s) => s.id == rootSparkId || s.rootSparkId == rootSparkId).toList();
    final byParent = <String?, List<Spark>>{};
    for (final s in all) {
      byParent.putIfAbsent(s.parentSparkId, () => []).add(s);
    }

    ChainNode build(Spark spark, int depth, Set<String> seen) {
      if (seen.contains(spark.id)) return ChainNode(spark: _decorate(spark).copyWith(depth: depth));
      seen.add(spark.id);
      final kids = (byParent[spark.id] ?? const <Spark>[])
          .map((c) => build(c, depth + 1, seen))
          .toList();
      return ChainNode(spark: _decorate(spark).copyWith(depth: depth), children: kids);
    }

    final root = all.where((s) => s.id == rootSparkId).firstOrNull;
    if (root == null) return const [];
    return [build(root, 0, <String>{})];
  }

  @override
  Future<Spark> createSpark({
    required String mediaUrl,
    required MediaType mediaType,
    String? caption,
    String? parentSparkId,
  }) async {
    final id = 'local_${DateTime.now().microsecondsSinceEpoch}';
    String? root;
    if (parentSparkId != null) {
      final parent = _sparks.firstWhere((s) => s.id == parentSparkId);
      root = parent.rootSparkId ?? parent.id;
      final idx = _sparks.indexWhere((s) => s.id == parentSparkId);
      if (idx >= 0) {
        _sparks[idx] = _sparks[idx].copyWith(chainCount: _sparks[idx].chainCount + 1);
      }
    }
    final spark = Spark(
      id: id,
      creatorId: _me,
      mediaUrl: mediaUrl,
      mediaType: mediaType,
      parentSparkId: parentSparkId,
      rootSparkId: root,
      caption: caption,
      createdAt: DateTime.now(),
      creator: _profiles[_me],
    );
    _sparks.add(spark);
    return _decorate(spark);
  }

  @override
  Future<void> toggleLike(Spark spark) async {
    final idx = _sparks.indexWhere((s) => s.id == spark.id);
    if (idx < 0) return;
    final liked = _likes.contains(spark.id);
    if (liked) {
      _likes.remove(spark.id);
      _sparks[idx] = _sparks[idx].copyWith(likeCount: (_sparks[idx].likeCount - 1).clamp(0, 1 << 31));
    } else {
      _likes.add(spark.id);
      _sparks[idx] = _sparks[idx].copyWith(likeCount: _sparks[idx].likeCount + 1);
    }
  }

  @override
  Future<void> toggleFollow(String targetUserId) async {
    if (targetUserId == _me) return;
    if (_follows.contains(targetUserId)) {
      _follows.remove(targetUserId);
    } else {
      _follows.add(targetUserId);
    }
  }

  @override
  Future<bool> isFollowing(String targetUserId) async => _follows.contains(targetUserId);

  @override
  Future<List<CvNotification>> notifications({int limit = 50}) async {
    final list = List<CvNotification>.from(_notifications)
      ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    return list.take(limit).toList();
  }

  @override
  Future<void> markNotificationsRead() async {
    for (var i = 0; i < _notifications.length; i++) {
      final n = _notifications[i];
      _notifications[i] = CvNotification(
        id: n.id,
        recipientId: n.recipientId,
        actorId: n.actorId,
        type: n.type,
        sparkId: n.sparkId,
        isRead: true,
        createdAt: n.createdAt,
        actor: n.actor,
        spark: n.spark,
      );
    }
  }

  @override
  Stream<CvNotification> watchNotifications() => _notificationController.stream;

  @override
  Future<String> uploadMedia({
    required List<int> bytes,
    required String fileName,
    required String contentType,
    required bool isAvatar,
  }) async {
    // No storage in demo mode: hand back a local object URL so the preview
    // still renders the media the user just picked.
    return 'demo://local/$fileName';
  }

  @override
  Future<void> reportSpark(String sparkId, String reason) async {
    // Accepted and discarded — there is no moderation queue in demo mode.
  }

  void dispose() {
    _notificationController.close();
  }
}
