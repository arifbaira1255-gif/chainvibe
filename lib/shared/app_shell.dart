import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/providers.dart';
import '../../core/theme/cv_colors.dart';
import '../../core/theme/cv_typography.dart';
import '../../shared/widgets/glass_panel.dart';

/// The app shell: five destinations behind a floating glass nav bar.
///
/// The bar floats rather than sitting flush, because a flush bar on a
/// full-bleed media feed cuts the frame and makes the video feel boxed in.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child});

  final Widget child;

  static const _tabs = <_TabSpec>[
    _TabSpec(path: '/feed', icon: Icons.bolt_outlined, activeIcon: Icons.bolt_rounded, label: 'Pulse'),
    _TabSpec(path: '/explore', icon: Icons.hub_outlined, activeIcon: Icons.hub_rounded, label: 'Explore'),
    _TabSpec(path: '/create', icon: Icons.add_rounded, activeIcon: Icons.add_rounded, label: 'Create', isCenter: true),
    _TabSpec(path: '/activity', icon: Icons.notifications_none_rounded, activeIcon: Icons.notifications_rounded, label: 'Activity'),
    _TabSpec(path: '/profile', icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'You'),
  ];

  int _indexFor(String location) {
    // Longest-prefix match so /spark/... and /profile/... resolve sensibly.
    for (var i = _tabs.length - 1; i >= 0; i--) {
      if (location.startsWith(_tabs[i].path)) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).uri.path;
    final index = _indexFor(location);
    final unread = ref.watch(unreadCountProvider);

    // The feed is full-bleed: no nav bar over it, and no bottom padding.
    final isFeed = location.startsWith('/feed');

    return Scaffold(
      backgroundColor: CvColors.obsidian,
      extendBody: true,
      body: child,
      bottomNavigationBar: isFeed
          ? null
          : Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                bottom: MediaQuery.of(context).padding.bottom + 10,
              ),
              child: GlassPanel(
                blur: 28,
                opacity: 0.78,
                borderRadius: BorderRadius.circular(CvRadius.xl),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (var i = 0; i < _tabs.length; i++)
                      _NavItem(
                        spec: _tabs[i],
                        selected: i == index,
                        badge: _tabs[i].path == '/activity' ? unread : 0,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          context.go(_tabs[i].path);
                        },
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _TabSpec {
  const _TabSpec({
    required this.path,
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.isCenter = false,
  });

  final String path;
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool isCenter;
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.spec,
    required this.selected,
    required this.badge,
    required this.onTap,
  });

  final _TabSpec spec;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // The centre action is a filled gradient circle — it is the primary verb
    // of the whole product, so it should not look like a peer of the others.
    if (spec.isCenter) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            gradient: CvColors.brandGradient,
            shape: BoxShape.circle,
            boxShadow: CvShadows.glow(CvColors.violet, strength: 0.45),
          ),
          child: const Icon(Icons.add_rounded, color: Colors.white, size: 26),
        ),
      );
    }

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 58,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedSwitcher(
                  duration: CvMotion.fast,
                  child: Icon(
                    selected ? spec.activeIcon : spec.icon,
                    key: ValueKey(selected),
                    size: 22,
                    color: selected ? CvColors.textPrimary : CvColors.textTertiary,
                  ),
                ),
                if (badge > 0)
                  Positioned(
                    right: -6,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      constraints: const BoxConstraints(minWidth: 15),
                      decoration: BoxDecoration(
                        color: CvColors.danger,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: CvColors.obsidian, width: 1.5),
                      ),
                      child: Text(
                        badge > 9 ? '9+' : '$badge',
                        textAlign: TextAlign.center,
                        style: CvTypography.labelSm.copyWith(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              spec.label,
              style: CvTypography.labelSm.copyWith(
                fontSize: 9,
                color: selected ? CvColors.textPrimary : CvColors.textTertiary,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
