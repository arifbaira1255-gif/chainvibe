/// Domain models.
///
/// These are hand-written rather than generated: the schema is small and
/// stable, and a hand-written `fromJson` lets us be explicit about the one
/// thing that actually bites in practice — Postgres `null` vs Dart `null` on
/// joined relations, which arrive as either `null` or an empty map depending
/// on the embed.
library;

enum MediaType {
  video,
  audio,
  image;

  static MediaType parse(String? raw) {
    switch (raw) {
      case 'audio':
        return MediaType.audio;
      case 'image':
        return MediaType.image;
      case 'video':
      default:
        return MediaType.video;
    }
  }

  String get wire => name;

  String get label => switch (this) {
        MediaType.video => 'Video',
        MediaType.audio => 'Audio',
        MediaType.image => 'Image',
      };
}

enum NotificationType {
  chain,
  like,
  follow;

  static NotificationType parse(String? raw) {
    switch (raw) {
      case 'like':
        return NotificationType.like;
      case 'follow':
        return NotificationType.follow;
      case 'chain':
      default:
        return NotificationType.chain;
    }
  }
}

class Profile {
  const Profile({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.bio,
    this.impactScore = 0,
    this.createdAt,
  });

  final String id;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final String? bio;
  final int impactScore;
  final DateTime? createdAt;

  String get initials {
    final source = displayName.trim().isNotEmpty ? displayName.trim() : username;
    if (source.isEmpty) return '?';
    final parts = source.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }

  factory Profile.fromJson(Map<String, dynamic> json) {
    return Profile(
      id: json['id'] as String,
      username: (json['username'] as String?) ?? 'unknown',
      displayName: (json['display_name'] as String?) ?? '',
      avatarUrl: json['avatar_url'] as String?,
      bio: json['bio'] as String?,
      impactScore: (json['impact_score'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse((json['created_at'] as String?) ?? ''),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'display_name': displayName,
        'avatar_url': avatarUrl,
        'bio': bio,
        'impact_score': impactScore,
      };

  Profile copyWith({
    String? username,
    String? displayName,
    String? avatarUrl,
    String? bio,
    int? impactScore,
  }) {
    return Profile(
      id: id,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: bio ?? this.bio,
      impactScore: impactScore ?? this.impactScore,
      createdAt: createdAt,
    );
  }
}

class Spark {
  const Spark({
    required this.id,
    required this.creatorId,
    required this.mediaUrl,
    required this.mediaType,
    this.parentSparkId,
    this.rootSparkId,
    this.caption,
    this.chainCount = 0,
    this.likeCount = 0,
    this.createdAt,
    this.creator,
    this.likedByMe = false,
    this.depth = 0,
  });

  final String id;
  final String creatorId;
  final String mediaUrl;
  final MediaType mediaType;
  final String? parentSparkId;
  final String? rootSparkId;
  final String? caption;
  final int chainCount;
  final int likeCount;
  final DateTime? createdAt;

  /// Joined creator profile. Null when the embed was not requested.
  final Profile? creator;

  /// Whether the signed-in user has liked this spark. Populated by the feed
  /// query, not stored on the row.
  final bool likedByMe;

  /// How many hops from the root. 0 = an original Spark.
  final int depth;

  bool get isOriginal => parentSparkId == null;

  factory Spark.fromJson(Map<String, dynamic> json, {bool likedByMe = false, int depth = 0}) {
    // The API embeds the creator as a JSON object, but a to-one relation can
    // also arrive as `null` when the FK is null, and as a single-element list
    // from some serialisers. Normalise all three.
    Profile? creator;
    final rawCreator = json['creator'] ?? json['profiles'];
    if (rawCreator is Map<String, dynamic>) {
      creator = Profile.fromJson(rawCreator);
    } else if (rawCreator is List && rawCreator.isNotEmpty) {
      final first = rawCreator.first;
      if (first is Map<String, dynamic>) creator = Profile.fromJson(first);
    }

    return Spark(
      id: json['id'] as String,
      creatorId: json['creator_id'] as String,
      mediaUrl: (json['media_url'] as String?) ?? '',
      mediaType: MediaType.parse(json['media_type'] as String?),
      parentSparkId: json['parent_spark_id'] as String?,
      rootSparkId: json['root_spark_id'] as String?,
      caption: json['caption'] as String?,
      chainCount: (json['chain_count'] as num?)?.toInt() ?? 0,
      likeCount: (json['like_count'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse((json['created_at'] as String?) ?? ''),
      creator: creator,
      // The API computes this per request and sends it on the row. Reading it
      // here matters: without it every Spark renders as unliked even when the
      // signed-in user has liked it, and the first tap then tries to like it
      // again instead of unliking.
      likedByMe: likedByMe || json['liked_by_me'] == true,
      depth: depth,
    );
  }

  Spark copyWith({
    int? chainCount,
    int? likeCount,
    bool? likedByMe,
    Profile? creator,
    int? depth,
  }) {
    return Spark(
      id: id,
      creatorId: creatorId,
      mediaUrl: mediaUrl,
      mediaType: mediaType,
      parentSparkId: parentSparkId,
      rootSparkId: rootSparkId,
      caption: caption,
      chainCount: chainCount ?? this.chainCount,
      likeCount: likeCount ?? this.likeCount,
      createdAt: createdAt,
      creator: creator ?? this.creator,
      likedByMe: likedByMe ?? this.likedByMe,
      depth: depth ?? this.depth,
    );
  }
}

class CvNotification {
  const CvNotification({
    required this.id,
    required this.recipientId,
    required this.actorId,
    required this.type,
    this.sparkId,
    this.isRead = false,
    this.createdAt,
    this.actor,
    this.spark,
  });

  final String id;
  final String recipientId;
  final String actorId;
  final NotificationType type;
  final String? sparkId;
  final bool isRead;
  final DateTime? createdAt;
  final Profile? actor;
  final Spark? spark;

  factory CvNotification.fromJson(Map<String, dynamic> json) {
    Profile? actor;
    final rawActor = json['actor'];
    if (rawActor is Map<String, dynamic>) actor = Profile.fromJson(rawActor);

    Spark? spark;
    final rawSpark = json['spark'];
    if (rawSpark is Map<String, dynamic>) spark = Spark.fromJson(rawSpark);

    return CvNotification(
      id: json['id'] as String,
      recipientId: json['recipient_id'] as String,
      actorId: json['actor_id'] as String,
      type: NotificationType.parse(json['type'] as String?),
      sparkId: json['spark_id'] as String?,
      isRead: (json['is_read'] as bool?) ?? false,
      createdAt: DateTime.tryParse((json['created_at'] as String?) ?? ''),
      actor: actor,
      spark: spark,
    );
  }

  String get headline => switch (type) {
        NotificationType.chain => 'chained your Spark',
        NotificationType.like => 'liked your Spark',
        NotificationType.follow => 'started following you',
      };
}

/// One node in a chain tree, with its children resolved.
///
/// Built client-side from a flat list of sparks sharing a `root_spark_id` —
/// one query instead of a recursive round-trip per level.
class ChainNode {
  ChainNode({required this.spark, this.children = const []});

  final Spark spark;
  final List<ChainNode> children;

  /// Total descendants, excluding this node.
  int get descendantCount {
    var total = 0;
    for (final child in children) {
      total += 1 + child.descendantCount;
    }
    return total;
  }

  /// Deepest path below this node.
  int get height {
    if (children.isEmpty) return 0;
    var max = 0;
    for (final child in children) {
      final h = child.height;
      if (h > max) max = h;
    }
    return max + 1;
  }

  /// Flattened pre-order traversal — the order the tree view renders in.
  List<ChainNode> flatten() {
    final out = <ChainNode>[this];
    for (final child in children) {
      out.addAll(child.flatten());
    }
    return out;
  }
}

/// A trending chain summary for the Explorer.
class TrendingChain {
  const TrendingChain({
    required this.root,
    required this.totalChains,
    required this.participants,
    required this.lastActivity,
  });

  final Spark root;
  final int totalChains;
  final int participants;
  final DateTime? lastActivity;

  /// A crude but effective heat score: chains weighted by recency decay.
  /// Deliberately simple — a real ranking would need engagement velocity, but
  /// this is enough to surface genuinely active threads over old ones.
  double get heat {
    final age = lastActivity == null
        ? const Duration(days: 30)
        : DateTime.now().difference(lastActivity!);
    final hours = age.inMinutes / 60.0;
    final decay = 1.0 / (1.0 + hours / 24.0);
    return totalChains * decay;
  }
}
