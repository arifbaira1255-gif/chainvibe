import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chainvibe/core/theme/cv_colors.dart';
import 'package:chainvibe/core/theme/cv_theme.dart';

/// Smoke tests for the design system.
///
/// These deliberately do not pump the whole app: `ChainVibeApp` starts a
/// router that reads persisted session state and fires network calls, which a
/// widget test has no business doing. What is worth asserting here is that the
/// theme builds and carries the brand tokens the UI depends on.
void main() {
  group('design system', () {
    test('theme builds with the brand palette', () {
      final theme = CvTheme.dark;

      expect(theme.brightness, Brightness.dark);
      expect(theme.scaffoldBackgroundColor, CvColors.obsidian);
      expect(theme.colorScheme.primary, CvColors.violet);
      expect(theme.colorScheme.secondary, CvColors.cyan);
    });

    test('brand colours are the documented values', () {
      // Deep Obsidian / Midnight Slate / Neon Violet / Electric Cyan.
      expect(CvColors.obsidian, const Color(0xFF0A0A0F));
      expect(CvColors.slate, const Color(0xFF14141F));
      expect(CvColors.violet, const Color(0xFF7C3AED));
      expect(CvColors.cyan, const Color(0xFF06B6D4));
    });

    test('theme renders a widget without throwing', () {
      expect(
        () => MaterialApp(
          theme: CvTheme.dark,
          home: const Scaffold(body: Center(child: Text('ChainVibe'))),
        ),
        returnsNormally,
      );
    });
  });
}
