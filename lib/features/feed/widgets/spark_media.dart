import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/models/models.dart';
import '../../../core/theme/cv_colors.dart';
import '../../../core/theme/cv_typography.dart';

/// Video controller pool.
///
/// Zero-lag feed scrolling comes from keeping a small window of controllers
/// warm: the visible item plus its immediate neighbours. Creating a
/// `VideoPlayerController` per item as it scrolls into view guarantees a visible
/// stall on every swipe, because the network fetch starts only then.
///
/// The pool is bounded at [maxLive]. Beyond that the furthest controller is
/// disposed — an unbounded pool is how a feed like this ends up holding thirty
/// decoders and getting OOM-killed on a mid-range phone.
class VideoPool {
  VideoPool({this.maxLive = 3});

  final int maxLive;
  final Map<String, VideoPlayerController> _controllers = {};
  final Map<String, Future<void>> _pending = {};

  VideoPlayerController? controllerFor(String url) => _controllers[url];

  bool isReady(String url) {
    final c = _controllers[url];
    return c != null && c.value.isInitialized;
  }

  /// Ensure a controller exists and is initialised. Idempotent and safe to call
  /// from `didChangeDependencies`; the in-flight future is cached so a rebuild
  /// does not start a second initialisation for the same URL.
  Future<void> ensure(String url) {
    if (_controllers.containsKey(url)) return _pending[url] ?? Future.value();
    final existing = _pending[url];
    if (existing != null) return existing;

    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    _controllers[url] = controller;

    final future = controller.initialize().then((_) {
      // Looping is what makes a 15-second Spark feel like a feed, not a clip.
      controller.setLooping(true);
      controller.setVolume(0);
    }).catchError((Object e) {
      // A failed video must not take the feed down; the card falls back to a
      // poster + play affordance.
      debugPrint('VideoPool: failed to initialise $url — $e');
    }).whenComplete(() {
      _pending.remove(url);
    });

    _pending[url] = future;
    _evictBeyond(maxLive);
    return future;
  }

  void _evictBeyond(int keep) {
    if (_controllers.length <= keep) return;
    // Evict the oldest-inserted non-playing controller. Map preserves insertion
    // order, which is a good enough proxy for "least recently needed" here.
    final keys = _controllers.keys.toList();
    for (final key in keys) {
      if (_controllers.length <= keep) break;
      final c = _controllers[key];
      if (c == null) continue;
      if (c.value.isPlaying) continue;
      unawaited(c.dispose());
      _controllers.remove(key);
      _pending.remove(key);
    }
  }

  /// Play [url] and pause everything else. Only one item is ever audible or
  /// visible at a time in a full-screen vertical feed.
  Future<void> playExclusive(String url) async {
    for (final entry in _controllers.entries) {
      if (entry.key == url) continue;
      if (entry.value.value.isPlaying) {
        await entry.value.pause();
      }
    }
    final target = _controllers[url];
    if (target != null && target.value.isInitialized) {
      await target.play();
    }
  }

  Future<void> pauseAll() async {
    for (final c in _controllers.values) {
      if (c.value.isPlaying) await c.pause();
    }
  }

  Future<void> dispose() async {
    for (final c in _controllers.values) {
      await c.dispose();
    }
    _controllers.clear();
    _pending.clear();
  }
}

/// Renders video / image / audio media for a Spark.
///
/// Each media type gets a genuinely different presentation:
///  * video — autoplaying, looping, muted, cover-fit
///  * image — cover-fit with a slow Ken Burns drift so a still frame does not
///    look like a broken video
///  * audio — a large animated waveform, since there is no picture to show
class SparkMedia extends StatefulWidget {
  const SparkMedia({
    super.key,
    required this.spark,
    required this.pool,
    required this.isActive,
    this.borderRadius = 0,
  });

  final Spark spark;
  final VideoPool pool;
  final bool isActive;
  final double borderRadius;

  @override
  State<SparkMedia> createState() => _SparkMediaState();
}

class _SparkMediaState extends State<SparkMedia> {
  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(SparkMedia old) {
    super.didUpdateWidget(old);
    if (old.isActive != widget.isActive || old.spark.id != widget.spark.id) {
      _sync();
    }
  }

  void _sync() {
    final url = widget.spark.mediaUrl;
    if (url.isEmpty) return;

    if (widget.spark.mediaType == MediaType.video || widget.spark.mediaType == MediaType.audio) {
      unawaited(widget.pool.ensure(url));
    }

    if (widget.isActive) {
      unawaited(widget.pool.playExclusive(url));
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = switch (widget.spark.mediaType) {
      MediaType.video => _VideoLayer(spark: widget.spark, pool: widget.pool),
      MediaType.image => _ImageLayer(url: widget.spark.mediaUrl),
      MediaType.audio => _AudioLayer(spark: widget.spark, isActive: widget.isActive),
    };

    if (widget.borderRadius == 0) return content;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: content,
    );
  }
}

class _VideoLayer extends StatelessWidget {
  const _VideoLayer({required this.spark, required this.pool});

  final Spark spark;
  final VideoPool pool;

  @override
  Widget build(BuildContext context) {
    final controller = pool.controllerFor(spark.mediaUrl);
    if (controller == null) {
      // The pool is still constructing this controller.
      return const ColoredBox(
        color: CvColors.slate,
        child: Center(
          child: SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        if (!value.isInitialized || value.hasError) {
          if (value.hasError) {
            return const ColoredBox(
              color: CvColors.slate,
              child: Center(
                child: Icon(Icons.videocam_off_outlined,
                    color: CvColors.textTertiary, size: 30),
              ),
            );
          }
          return const ColoredBox(
            color: CvColors.slate,
            child: Center(
              child: SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }

        // Cover-fit: fill the frame, crop the overflow. Letterboxing in a
        // full-screen feed reads as a bug.
        return FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: value.size.width,
            height: value.size.height,
            child: VideoPlayer(controller),
          ),
        );
      },
    );
  }
}

class _ImageLayer extends StatefulWidget {
  const _ImageLayer({required this.url});

  final String url;

  @override
  State<_ImageLayer> createState() => _ImageLayerState();
}

class _ImageLayerState extends State<_ImageLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift;

  @override
  void initState() {
    super.initState();
    // A 20-second slow zoom. Long enough that it never reads as an animation
    // loop, short enough that a user who lands on the card sees movement.
    _drift = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _drift,
      builder: (context, child) {
        final t = _drift.value;
        return Transform.scale(
          scale: 1.02 + (t * 0.06),
          alignment: Alignment(
            -0.3 + (t * 0.6),
            -0.3 + (t * 0.6),
          ),
          child: child,
        );
      },
      child: Image.network(
        widget.url,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => const ColoredBox(
          color: CvColors.slate,
          child: Center(
            child: Icon(Icons.broken_image_outlined,
                color: CvColors.textTertiary, size: 32),
          ),
        ),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return const ColoredBox(
            color: CvColors.slate,
            child: Center(
              child: SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Audio presentation: a large, animated, deterministic waveform.
///
/// The bar heights are derived from a hash of the spark id, so the same Spark
/// always shows the same waveform. A random waveform would look like real data
/// while meaning nothing, and would change on every rebuild.
class _AudioLayer extends StatelessWidget {
  const _AudioLayer({required this.spark, required this.isActive});

  final Spark spark;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            CvColors.violet.withValues(alpha: 0.22),
            CvColors.obsidian,
            CvColors.cyan.withValues(alpha: 0.14),
          ],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Waveform(
                seed: spark.id.hashCode,
                active: isActive,
                bars: 34,
              ),
              const SizedBox(height: 28),
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: CvColors.brandGradient,
                  boxShadow: CvShadows.glow(CvColors.violet, strength: 0.45),
                ),
                child: Icon(
                  isActive ? Icons.graphic_eq_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'AUDIO SPARK',
                style: CvTypography.labelSm.copyWith(
                  color: CvColors.textTertiary,
                  letterSpacing: 2.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Waveform extends StatefulWidget {
  const _Waveform({
    required this.seed,
    required this.active,
    required this.bars,
  });

  final int seed;
  final bool active;
  final int bars;

  @override
  State<_Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<_Waveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  late final List<double> _heights;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    if (widget.active) _anim.repeat(reverse: true);

    // Deterministic pseudo-random heights from the seed.
    var state = widget.seed.abs() | 1;
    final out = <double>[];
    for (var i = 0; i < widget.bars; i++) {
      state = (state * 1103515245 + 12345) & 0x7FFFFFFF;
      final normalised = (state % 1000) / 1000.0;
      // Bias toward the middle so the silhouette reads like speech.
      final shaped = 0.25 + (normalised * 0.55) +
          (1 - (i - widget.bars / 2).abs() / (widget.bars / 2)) * 0.25;
      out.add(shaped.clamp(0.12, 1.0));
    }
    _heights = out;
  }

  @override
  void didUpdateWidget(_Waveform old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      if (widget.active) {
        _anim.repeat(reverse: true);
      } else {
        _anim.stop();
      }
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 110,
      child: AnimatedBuilder(
        animation: _anim,
        builder: (context, _) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(widget.bars, (i) {
              // Each bar breathes on its own phase offset.
              final phase = _anim.value * 2 * 3.14159 + i * 0.42;
              final wobble = widget.active
                  ? 0.72 + (0.28 * (0.5 + 0.5 * _sin(phase)))
                  : 0.65;
              final h = (110 * _heights[i] * wobble).clamp(6.0, 110.0);
              final mid = i / (widget.bars - 1);
              final color = Color.lerp(CvColors.violet, CvColors.cyan, mid)!;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.6),
                child: Container(
                  width: 4.2,
                  height: h,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: widget.active ? 0.95 : 0.55),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }

  /// Local sine so the file does not pull in dart:math for one call.
  double _sin(double x) {
    // Normalise to [-pi, pi] then use the Taylor series; adequate for the 3
    // terms that matter in a bar-height wobble.
    const twoPi = 6.283185307179586;
    var t = x % twoPi;
    if (t > 3.141592653589793) t -= twoPi;
    final t2 = t * t;
    return t * (1 - t2 / 6 + (t2 * t2) / 120 - (t2 * t2 * t2) / 5040);
  }
}
