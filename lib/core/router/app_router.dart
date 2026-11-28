import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/activity/activity_screen.dart';
import '../../features/auth/auth_screen.dart';
import '../../features/auth/welcome_screen.dart';
import '../../features/chain_studio/create_screen.dart';
import '../../features/chain_studio/explorer_screen.dart';
import '../../features/feed/feed_screen.dart';
import '../../features/feed/spark_detail_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../shared/app_shell.dart';

/// Routing.
///
/// `usePathUrlStrategy` is set in main() so web URLs are clean (`/spark/abc`
/// rather than `/#/spark/abc`). Deep links therefore work as real paths, which
/// is what makes a shared link open the right Spark.
///
/// The shell wraps the five tab destinations; detail routes sit outside it so
/// they can be full-screen without the nav bar.
final router = GoRouter(
  initialLocation: '/welcome',
  routes: [
    GoRoute(
      path: '/welcome',
      builder: (context, state) => const WelcomeScreen(),
    ),
    GoRoute(
      path: '/auth',
      builder: (context, state) => AuthScreen(
        startOnSignUp: state.uri.queryParameters['mode'] == 'signup',
      ),
    ),

    // Tabbed shell.
    ShellRoute(
      builder: (context, state, child) => AppShell(child: child),
      routes: [
        GoRoute(
          path: '/feed',
          builder: (context, state) => const FeedScreen(),
        ),
        GoRoute(
          path: '/explore',
          builder: (context, state) => const ExplorerScreen(),
        ),
        GoRoute(
          path: '/create',
          builder: (context, state) => CreateScreen(
            parentId: state.uri.queryParameters['parent'],
          ),
        ),
        GoRoute(
          path: '/activity',
          builder: (context, state) => const ActivityScreen(),
        ),
        GoRoute(
          path: '/profile',
          builder: (context, state) => const ProfileScreen(),
        ),
      ],
    ),

    // Full-screen detail routes (no nav bar).
    GoRoute(
      path: '/spark/:id',
      builder: (context, state) => SparkDetailScreen(
        sparkId: state.pathParameters['id']!,
      ),
    ),
    GoRoute(
      path: '/profile/:id',
      builder: (context, state) => ProfileScreen(
        userId: state.pathParameters['id'],
      ),
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    backgroundColor: const Color(0xFF0A0A0F),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.explore_off_rounded,
                color: Color(0xFF63637A), size: 40),
            const SizedBox(height: 16),
            const Text(
              'That link does not point anywhere',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Color(0xFFF4F4F8),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              state.uri.toString(),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Color(0xFF9A9AB0)),
            ),
            const SizedBox(height: 22),
            OutlinedButton(
              onPressed: () => context.go('/feed'),
              child: const Text('Go to the feed'),
            ),
          ],
        ),
      ),
    ),
  ),
);
