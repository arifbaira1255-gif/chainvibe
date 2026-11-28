import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chainvibe/core/models/models.dart';
import 'package:chainvibe/core/theme/cv_theme.dart';

/// Unit tests for the domain models.
///
/// These cover the parsing paths that actually break in practice: a null
/// embedded relation, a relation that arrives as a list, and the chain-tree
/// assembly that the Explorer depends on.
void main() {
  // google_fonts touches the ServicesBinding when a theme is built, so the
  // binding must exist before any test constructs one.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Profile', () {
    test('parses a full row', () {
      final p = Profile.fromJson({
        'id': 'abc',
        'username': 'novakim',
        'display_name': 'Nova Kim',
        'avatar_url': 'https://example.com/a.png',
        'bio': 'Sound designer.',
        'impact_score': 4820,
        'created_at': '2026-01-01T00:00:00Z',
      });

      expect(p.id, 'abc');
      expect(p.username, 'novakim');
      expect(p.displayName, 'Nova Kim');
      expect(p.impactScore, 4820);
      expect(p.createdAt, isNotNull);
    });

    test('tolerates missing optional fields', () {
      final p = Profile.fromJson({'id': 'abc', 'username': 'x'});
      expect(p.displayName, '');
      expect(p.impactScore, 0);
      expect(p.avatarUrl, isNull);
    });

    test('derives initials from a two-word name', () {
      const p = Profile(id: 'a', username: 'u', displayName: 'Nova Kim');
      expect(p.initials, 'NK');
    });

    test('derives initials from a single-word name', () {
      const p = Profile(id: 'a', username: 'u', displayName: 'Nova');
      expect(p.initials, 'N');
    });

    test('falls back to the username when the display name is blank', () {
      const p = Profile(id: 'a', username: 'novakim', displayName: '');
      expect(p.initials, 'N');
    });
  });

  group('Spark', () {
    test('parses a root spark', () {
      final s = Spark.fromJson({
        'id': 's1',
        'creator_id': 'u1',
        'media_url': 'https://example.com/a.mp4',
        'media_type': 'video',
        'parent_spark_id': null,
        'root_spark_id': 's1',
        'caption': 'Chain it.',
        'chain_count': 42,
        'like_count': 1284,
        'created_at': '2026-01-01T00:00:00Z',
        'creator': {'id': 'u1', 'username': 'novakim', 'display_name': 'Nova Kim'},
        'liked_by_me': true,
      });

      expect(s.isOriginal, isTrue);
      expect(s.mediaType, MediaType.video);
      expect(s.chainCount, 42);
      expect(s.likeCount, 1284);
      expect(s.likedByMe, isTrue);
      expect(s.creator?.username, 'novakim');
    });

    test('parses a chain', () {
      final s = Spark.fromJson({
        'id': 's2',
        'creator_id': 'u2',
        'media_url': 'x',
        'media_type': 'audio',
        'parent_spark_id': 's1',
        'root_spark_id': 's1',
      });

      expect(s.isOriginal, isFalse);
      expect(s.parentSparkId, 's1');
      expect(s.rootSparkId, 's1');
      expect(s.mediaType, MediaType.audio);
    });

    test('normalises a creator that arrives as a single-element list', () {
      final s = Spark.fromJson({
        'id': 's1',
        'creator_id': 'u1',
        'media_url': 'x',
        'media_type': 'image',
        'creator': [
          {'id': 'u1', 'username': 'novakim'},
        ],
      });

      expect(s.creator?.username, 'novakim');
    });

    test('tolerates a null creator', () {
      final s = Spark.fromJson({
        'id': 's1',
        'creator_id': 'u1',
        'media_url': 'x',
        'media_type': 'image',
        'creator': null,
      });

      expect(s.creator, isNull);
    });

    test('unknown media_type falls back to video', () {
      final s = Spark.fromJson({
        'id': 's1',
        'creator_id': 'u1',
        'media_url': 'x',
        'media_type': 'hologram',
      });

      expect(s.mediaType, MediaType.video);
    });
  });

  group('ChainNode', () {
    Spark spark(String id, {String? parent}) => Spark(
          id: id,
          creatorId: 'u1',
          mediaUrl: 'x',
          mediaType: MediaType.video,
          parentSparkId: parent,
        );

    test('counts descendants excluding itself', () {
      final tree = ChainNode(
        spark: spark('root'),
        children: [
          ChainNode(spark: spark('a', parent: 'root'), children: [
            ChainNode(spark: spark('a1', parent: 'a')),
          ]),
          ChainNode(spark: spark('b', parent: 'root')),
        ],
      );

      expect(tree.descendantCount, 3);
    });

    test('reports the deepest path', () {
      final tree = ChainNode(
        spark: spark('root'),
        children: [
          ChainNode(spark: spark('a', parent: 'root'), children: [
            ChainNode(spark: spark('a1', parent: 'a'), children: [
              ChainNode(spark: spark('a2', parent: 'a1')),
            ]),
          ]),
          ChainNode(spark: spark('b', parent: 'root')),
        ],
      );

      expect(tree.height, 3);
    });

    test('flattens in pre-order', () {
      final tree = ChainNode(
        spark: spark('root'),
        children: [
          ChainNode(spark: spark('a', parent: 'root')),
          ChainNode(spark: spark('b', parent: 'root')),
        ],
      );

      expect(tree.flatten().map((n) => n.spark.id).toList(), ['root', 'a', 'b']);
    });

    test('a leaf has no descendants and no height', () {
      final leaf = ChainNode(spark: spark('x'));
      expect(leaf.descendantCount, 0);
      expect(leaf.height, 0);
    });
  });

  group('TrendingChain', () {
    test('a fresher chain outranks an older one with the same count', () {
      final root = Spark(
        id: 'r',
        creatorId: 'u1',
        mediaUrl: 'x',
        mediaType: MediaType.video,
      );

      final fresh = TrendingChain(
        root: root,
        totalChains: 10,
        participants: 5,
        lastActivity: DateTime.now(),
      );
      final stale = TrendingChain(
        root: root,
        totalChains: 10,
        participants: 5,
        lastActivity: DateTime.now().subtract(const Duration(days: 10)),
      );

      expect(fresh.heat, greaterThan(stale.heat));
    });
  });

  group('theme', () {
    test('the dark theme uses the obsidian background', () {
      final theme = CvTheme.dark;
      expect(theme.scaffoldBackgroundColor, const Color(0xFF0A0A0F));
      expect(theme.brightness, Brightness.dark);
    });
  });
}
