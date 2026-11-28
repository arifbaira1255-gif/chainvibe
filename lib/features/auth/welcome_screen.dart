import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/cv_colors.dart';
import '../../core/theme/cv_typography.dart';

/// The entry screen.
///
/// This is the first frame a user ever sees, so it does the work of establishing
/// the product's whole aesthetic in about three seconds. Four things happen in
/// sequence, never simultaneously — simultaneous animation reads as noise:
///
///  1. The obsidian canvas fades in.
///  2. The chain mark draws itself (a stroke path, not a scale-up).
///  3. The wordmark rises and settles.
///  4. The tagline and CTA arrive last.
///
/// Tapping anywhere skips to the end, because a returning user should not have
/// to sit through the same three seconds every launch.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen>
    with TickerProviderStateMixin {
  late final AnimationController _master;
  bool _skipped = false;

  @override
  void initState() {
    super.initState();
    _master = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..forward();
    // Haptic on entry reinforces that this is a native app, not a web view.
    HapticFeedback.lightImpact();
  }

  @override
  void dispose() {
    _master.dispose();
    super.dispose();
  }

  void _skip() {
    if (_skipped) return;
    setState(() => _skipped = true);
    _master.animateTo(1.0, duration: const Duration(milliseconds: 400));
  }

  /// A staggered interval: [start] and [end] are fractions of the master
  /// timeline, mapped to a 0→1 value with the app's ease-out curve.
  Animation<double> _stage(double start, double end) {
    return CurvedAnimation(
      parent: _master,
      curve: Interval(start, end, curve: CvMotion.easeOut),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fade = _stage(0.0, 0.25);
    final mark = _stage(0.15, 0.62);
    final wordmark = _stage(0.42, 0.78);
    final tagline = _stage(0.58, 0.90);
    final cta = _stage(0.70, 1.0);

    return Scaffold(
      backgroundColor: CvColors.obsidian,
      body: GestureDetector(
        onTap: _skip,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          children: [
            // Ambient glow — two soft radial washes, off-centre so the
            // composition is not symmetrical.
            Positioned.fill(
              child: FadeTransition(
                opacity: fade,
                child: const _AmbientGlow(),
              ),
            ),

            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  children: [
                    const Spacer(flex: 3),

                    // The mark: a branching chain, drawn stroke by stroke.
                    SizedBox(
                      height: 132,
                      width: 132,
                      child: AnimatedBuilder(
                        animation: mark,
                        builder: (context, _) => CustomPaint(
                          painter: _ChainMarkPainter(
                            progress: mark.value,
                            opacity: mark.value,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 40),

                    // Wordmark.
                    FadeTransition(
                      opacity: wordmark,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.28),
                          end: Offset.zero,
                        ).animate(wordmark),
                        child: ShaderMask(
                          shaderCallback: (bounds) => CvColors.brandGradientSoft
                              .createShader(bounds),
                          blendMode: BlendMode.srcIn,
                          child: Text(
                            'ChainVibe',
                            style: CvTypography.displayXl.copyWith(
                              fontSize: 46,
                              color: Colors.white,
                              letterSpacing: -1.8,
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 14),

                    FadeTransition(
                      opacity: tagline,
                      child: Text(
                        'Start a Spark.\nLet the chain grow.',
                        textAlign: TextAlign.center,
                        style: CvTypography.bodyLg.copyWith(
                          color: CvColors.textSecondary,
                          height: 1.55,
                        ),
                      ),
                    ),

                    const Spacer(flex: 4),

                    FadeTransition(
                      opacity: cta,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.35),
                          end: Offset.zero,
                        ).animate(cta),
                        child: _EnterButton(
                          onPressed: () => context.go('/feed'),
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    FadeTransition(
                      opacity: cta,
                      child: Text(
                        'You can change everything later.',
                        style: CvTypography.mutedSm.copyWith(
                          color: CvColors.textTertiary,
                        ),
                      ),
                    ),

                    const SizedBox(height: 32),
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

/// Two soft radial washes that give the flat obsidian canvas depth.
class _AmbientGlow extends StatelessWidget {
  const _AmbientGlow();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          top: -120,
          left: -80,
          child: _Blob(
            size: 380,
            color: CvColors.violet.withValues(alpha: 0.20),
          ),
        ),
        Positioned(
          bottom: -140,
          right: -100,
          child: _Blob(
            size: 420,
            color: CvColors.cyan.withValues(alpha: 0.14),
          ),
        ),
      ],
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ),
      ),
    );
  }
}

/// The primary CTA. Full-width, gradient, with a glow that breathes.
class _EnterButton extends StatefulWidget {
  const _EnterButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_EnterButton> createState() => _EnterButtonState();
}

class _EnterButtonState extends State<_EnterButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        // Glow breathes between 0.25 and 0.5 — subtle enough to read as
        // "alive" rather than as a loading state.
        final glow = 0.25 + (_pulse.value * 0.25);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(CvRadius.md),
            boxShadow: CvShadows.glow(CvColors.violet, strength: glow),
          ),
          child: child,
        );
      },
      child: SizedBox(
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: CvColors.brandGradient,
            borderRadius: BorderRadius.circular(CvRadius.md),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(CvRadius.md),
            child: InkWell(
              onTap: () {
                HapticFeedback.mediumImpact();
                widget.onPressed();
              },
              borderRadius: BorderRadius.circular(CvRadius.md),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 17),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Enter the Vibe',
                      style: CvTypography.titleMd.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward_rounded,
                        color: Colors.white, size: 18),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws the ChainVibe mark: one node branching into three, with the branches
/// drawing progressively and the nodes popping in at their turn.
///
/// Hand-painted rather than an asset so it can animate continuously over any
/// colour and scale crisply at any DPI.
class _ChainMarkPainter extends CustomPainter {
  _ChainMarkPainter({required this.progress, required this.opacity});

  final double progress;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final root = Offset(center.dx, size.height * 0.80);
    final nodeR = size.width * 0.055;

    // Trunk grows first (0 → 0.35 of progress).
    final trunkT = (progress / 0.35).clamp(0.0, 1.0);
    final trunkTop = Offset(center.dx, size.height * 0.46);
    final trunkCurrent = Offset.lerp(root, trunkTop, trunkT)!;

    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.022
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          CvColors.violet.withValues(alpha: opacity),
          CvColors.cyan.withValues(alpha: opacity),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    // Branches (0.35 → 0.85).
    final branchT = ((progress - 0.35) / 0.5).clamp(0.0, 1.0);

    final targets = [
      Offset(size.width * 0.20, size.height * 0.16),
      Offset(size.width * 0.50, size.height * 0.10),
      Offset(size.width * 0.80, size.height * 0.22),
    ];

    if (branchT > 0) {
      for (var i = 0; i < targets.length; i++) {
        // Stagger the three branches so they do not all grow at once.
        final local = ((branchT - i * 0.12) / (1 - 0.24)).clamp(0.0, 1.0);
        if (local <= 0) continue;
        final end = Offset.lerp(trunkTop, targets[i], local)!;

        // A quadratic curve bows each branch outward, which reads organic
        // instead of like a straight-line diagram.
        final control = Offset(
          (trunkTop.dx + targets[i].dx) / 2 + (i - 1) * size.width * 0.06,
          trunkTop.dy - size.height * 0.12,
        );
        final path = Path()
          ..moveTo(trunkTop.dx, trunkTop.dy)
          ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
        canvas.drawPath(path, linePaint);

        // Node pops in once its branch is ~70% drawn.
        if (local > 0.7) {
          final pop = ((local - 0.7) / 0.3).clamp(0.0, 1.0);
          _drawNode(canvas, targets[i], nodeR * pop, opacity);
        }
      }
    }

    // Trunk, drawn last so it overlaps the branch roots cleanly.
    canvas.drawLine(root, trunkCurrent, linePaint);

    // Root node.
    if (trunkT > 0.5) {
      final pop = ((trunkT - 0.5) / 0.5).clamp(0.0, 1.0);
      _drawNode(canvas, root, nodeR * 1.25 * pop, opacity);
    }
  }

  void _drawNode(Canvas canvas, Offset center, double radius, double alpha) {
    if (radius <= 0) return;
    final fill = Paint()..color = CvColors.obsidian;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.42
      ..color = CvColors.cyan.withValues(alpha: alpha);

    canvas.drawCircle(center, radius, fill);
    canvas.drawCircle(center, radius, ring);

    // A tiny inner core, so the node reads as a point of light.
    canvas.drawCircle(
      center,
      radius * 0.28,
      Paint()..color = Colors.white.withValues(alpha: alpha * 0.9),
    );
  }

  @override
  bool shouldRepaint(_ChainMarkPainter old) =>
      old.progress != progress || old.opacity != opacity;
}
