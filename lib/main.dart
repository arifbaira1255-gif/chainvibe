import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';

import 'core/config/cv_config.dart';
import 'core/router/app_router.dart';
import 'core/session/cv_session.dart';
import 'core/theme/cv_colors.dart';
import 'core/theme/cv_theme.dart';
import 'core/theme/cv_typography.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Clean web URLs: /spark/abc instead of /#/spark/abc. This is what makes a
  // shared deep link resolve to the right screen.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  usePathUrlStrategy();

  // Portrait only — the feed is a vertical medium.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: CvColors.obsidian,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  // Restore a persisted session before the first frame, so a returning user
  // lands on the feed rather than flashing the sign-in screen.
  await CvSession.restore();

  // Warm the font cache so the first real text frame does not flash a
  // fallback face. Failures are swallowed inside prefetch().
  await CvTypography.prefetch();

  runApp(const ProviderScope(child: ChainVibeApp()));
}

class ChainVibeApp extends StatelessWidget {
  const ChainVibeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'ChainVibe',
      debugShowCheckedModeBanner: false,
      theme: CvTheme.dark,
      darkTheme: CvTheme.dark,
      themeMode: ThemeMode.dark,
      routerConfig: router,
      builder: (context, child) {
        // Clamp text scaling: a feed overlay breaks past ~1.3x, and letting it
        // run unbounded is how captions end up covering the whole frame.
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: media.textScaler.clamp(
              minScaleFactor: 0.9,
              maxScaleFactor: 1.3,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}

/// Exposed for the settings/debug surface and for tests.
bool get isDemoBuild => !CvConfig.hasApi;
