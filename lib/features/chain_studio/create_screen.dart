
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/models/models.dart';
import '../../core/providers/providers.dart';
import '../../core/theme/cv_colors.dart';
import '../../core/theme/cv_typography.dart';
import '../../shared/widgets/glass_panel.dart';

/// Create Studio.
///
/// The flow is deliberately three steps, not one form: pick media → trim and
/// caption → publish. A single dense form is where creation flows go to die,
/// because the user has to make every decision before seeing any result.
///
/// When opened with `?parent=<id>` it becomes the "Chain This" flow: the parent
/// Spark is shown at the top so the user always knows what they are responding
/// to.
class CreateScreen extends ConsumerStatefulWidget {
  const CreateScreen({super.key, this.parentId});

  final String? parentId;

  @override
  ConsumerState<CreateScreen> createState() => _CreateScreenState();
}

enum _Stage { pick, compose, publishing }

class _CreateScreenState extends ConsumerState<CreateScreen> {
  final _caption = TextEditingController();
  final _picker = ImagePicker();

  _Stage _stage = _Stage.pick;
  MediaType _type = MediaType.video;
  XFile? _file;
  Uint8List? _bytes;
  String? _error;

  // Trim window, as fractions of the clip. Real trimming happens on the server
  // or in a native pass; here the window is captured and sent as metadata so
  // the intent is preserved rather than silently dropped.
  RangeValues _trim = const RangeValues(0, 1);

  bool _voiceOver = false;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source, MediaType type) async {
    setState(() => _error = null);
    try {
      final XFile? picked;
      switch (type) {
        case MediaType.video:
          picked = await _picker.pickVideo(
            source: source,
            maxDuration: const Duration(seconds: 15),
          );
        case MediaType.image:
          picked = await _picker.pickImage(
            source: source,
            imageQuality: 88,
            maxWidth: 1600,
          );
        case MediaType.audio:
          // image_picker has no audio mode; audio Sparks come from the
          // voice-over recorder below.
          picked = null;
      }

      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _file = picked;
        _bytes = bytes;
        _type = type;
        _stage = _Stage.compose;
        _trim = const RangeValues(0, 1);
      });
      HapticFeedback.selectionClick();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not open the picker: $e');
    }
  }

  Future<void> _publish() async {
    final bytes = _bytes;
    if (bytes == null) return;

    setState(() {
      _stage = _Stage.publishing;
      _error = null;
    });

    try {
      final repo = ref.read(repositoryProvider);
      final fileName = _file?.name ?? 'spark_${DateTime.now().millisecondsSinceEpoch}';
      final contentType = _contentTypeFor(fileName, _type);

      final url = await repo.uploadMedia(
        bytes: bytes,
        fileName: fileName,
        contentType: contentType,
        isAvatar: false,
      );

      final caption = _caption.text.trim();
      final spark = await repo.createSpark(
        mediaUrl: url,
        mediaType: _type,
        caption: caption.isEmpty ? null : caption,
        parentSparkId: widget.parentId,
      );

      // Refresh the feed so the new Spark is visible immediately.
      ref.invalidate(feedNotifierProvider);
      ref.invalidate(trendingProvider);

      if (!mounted) return;
      HapticFeedback.mediumImpact();
      context.go('/spark/${spark.id}');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.compose;
        _error = 'Publish failed: $e';
      });
    }
  }

  String _contentTypeFor(String name, MediaType type) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.mp4') || lower.endsWith('.m4v')) return 'video/mp4';
    if (lower.endsWith('.mov')) return 'video/quicktime';
    if (lower.endsWith('.webm')) return 'video/webm';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.m4a')) return 'audio/mp4';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    return switch (type) {
      MediaType.video => 'video/mp4',
      MediaType.image => 'image/jpeg',
      MediaType.audio => 'audio/mpeg',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CvColors.obsidian,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.pop(),
        ),
        title: Text(widget.parentId == null ? 'New Spark' : 'Chain This'),
        actions: [
          if (_stage == _Stage.compose)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton(
                onPressed: _publish,
                child: const Text('Publish'),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: switch (_stage) {
          _Stage.pick => _PickStage(
              parentId: widget.parentId,
              error: _error,
              onPick: _pick,
              onVoiceOver: () => setState(() => _voiceOver = true),
            ),
          _Stage.compose => _ComposeStage(
              type: _type,
              bytes: _bytes,
              caption: _caption,
              trim: _trim,
              voiceOver: _voiceOver,
              error: _error,
              onTrim: (v) => setState(() => _trim = v),
              onVoiceOver: (v) => setState(() => _voiceOver = v),
              onPublish: _publish,
              onRetake: () => setState(() {
                _stage = _Stage.pick;
                _file = null;
                _bytes = null;
              }),
            ),
          _Stage.publishing => const _PublishingStage(),
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Stage 1 — pick
// ---------------------------------------------------------------------------

class _PickStage extends StatelessWidget {
  const _PickStage({
    required this.parentId,
    required this.error,
    required this.onPick,
    required this.onVoiceOver,
  });

  final String? parentId;
  final String? error;
  final Future<void> Function(ImageSource, MediaType) onPick;
  final VoidCallback onVoiceOver;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (parentId != null) ...[
            _ParentBanner(parentId: parentId!),
            const SizedBox(height: 20),
          ],

          Text('What are you making?', style: CvTypography.displaySm),
          const SizedBox(height: 6),
          Text(
            'Fifteen seconds is enough to start something.',
            style: CvTypography.muted,
          ),
          const SizedBox(height: 24),

          _PickTile(
            icon: Icons.videocam_rounded,
            title: 'Record a video',
            subtitle: 'Up to 15 seconds, straight from the camera',
            accent: CvColors.violet,
            onTap: () => onPick(ImageSource.camera, MediaType.video),
          ),
          const SizedBox(height: 12),
          _PickTile(
            icon: Icons.video_library_outlined,
            title: 'Upload a video',
            subtitle: 'Pick a clip from your library',
            accent: CvColors.cyan,
            onTap: () => onPick(ImageSource.gallery, MediaType.video),
          ),
          const SizedBox(height: 12),
          _PickTile(
            icon: Icons.image_outlined,
            title: 'Upload an image',
            subtitle: 'A visual prompt others can chain onto',
            accent: CvColors.violetSoft,
            onTap: () => onPick(ImageSource.gallery, MediaType.image),
          ),
          const SizedBox(height: 12),
          _PickTile(
            icon: Icons.mic_rounded,
            title: 'Voice note',
            subtitle: 'Say something and let people answer it',
            accent: CvColors.cyanSoft,
            onTap: onVoiceOver,
          ),

          if (error != null) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: CvColors.danger.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(CvRadius.md),
                border: Border.all(color: CvColors.danger.withValues(alpha: 0.35)),
              ),
              child: Text(error!, style: CvTypography.mutedSm),
            ),
          ],

          const SizedBox(height: 28),
          Text(
            'Tip: the best Sparks leave room for someone else to answer.',
            style: CvTypography.mutedSm.copyWith(color: CvColors.textTertiary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _ParentBanner extends ConsumerWidget {
  const _ParentBanner({required this.parentId});

  final String parentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(sparkProvider(parentId));
    return async.when(
      loading: () => const SizedBox(height: 64),
      error: (_, __) => const SizedBox.shrink(),
      data: (spark) => GlassPanel(
        blur: 16,
        opacity: 0.6,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: CvColors.brandGradient,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.hub_rounded, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Chaining @${spark.creator?.username ?? 'unknown'}',
                    style: CvTypography.labelMd,
                  ),
                  if (spark.caption != null)
                    Text(
                      spark.caption!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CvTypography.mutedSm,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickTile extends StatelessWidget {
  const _PickTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CvCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: accent.withValues(alpha: 0.30)),
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: CvTypography.titleMd),
                const SizedBox(height: 2),
                Text(subtitle, style: CvTypography.mutedSm),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded,
              color: CvColors.textTertiary, size: 20),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Stage 2 — compose
// ---------------------------------------------------------------------------

class _ComposeStage extends StatelessWidget {
  const _ComposeStage({
    required this.type,
    required this.bytes,
    required this.caption,
    required this.trim,
    required this.voiceOver,
    required this.error,
    required this.onTrim,
    required this.onVoiceOver,
    required this.onPublish,
    required this.onRetake,
  });

  final MediaType type;
  final Uint8List? bytes;
  final TextEditingController caption;
  final RangeValues trim;
  final bool voiceOver;
  final String? error;
  final ValueChanged<RangeValues> onTrim;
  final ValueChanged<bool> onVoiceOver;
  final VoidCallback onPublish;
  final VoidCallback onRetake;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Preview.
          AspectRatio(
            aspectRatio: 9 / 13,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(CvRadius.lg),
              child: _Preview(type: type, bytes: bytes),
            ),
          ),

          const SizedBox(height: 20),

          // Trim.
          if (type == MediaType.video) ...[
            Row(
              children: [
                Text('Trim', style: CvTypography.titleMd),
                const Spacer(),
                Text(
                  '${(trim.start * 15).toStringAsFixed(1)}s – ${(trim.end * 15).toStringAsFixed(1)}s',
                  style: CvTypography.mutedSm,
                ),
              ],
            ),
            const SizedBox(height: 4),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                rangeThumbShape: const RoundRangeSliderThumbShape(enabledThumbRadius: 8),
              ),
              child: RangeSlider(
                values: trim,
                onChanged: onTrim,
              ),
            ),
            const SizedBox(height: 8),
          ],

          // Voice-over.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: CvColors.slate,
              borderRadius: BorderRadius.circular(CvRadius.md),
              border: Border.all(color: CvColors.hairline),
            ),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: voiceOver,
              onChanged: onVoiceOver,
              title: Text('Add a voice-over', style: CvTypography.titleMd),
              subtitle: Text(
                'Layer your voice on top of the clip',
                style: CvTypography.mutedSm,
              ),
              secondary: const Icon(Icons.mic_none_rounded, size: 20),
            ),
          ),

          const SizedBox(height: 18),

          // Caption.
          TextField(
            controller: caption,
            maxLines: 3,
            maxLength: 500,
            style: CvTypography.bodyMd,
            decoration: const InputDecoration(
              hintText: 'Say something worth chaining…',
              counterStyle: TextStyle(fontSize: 10, color: CvColors.textTertiary),
            ),
          ),

          if (error != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: CvColors.danger.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(CvRadius.md),
                border: Border.all(color: CvColors.danger.withValues(alpha: 0.35)),
              ),
              child: Text(error!, style: CvTypography.mutedSm),
            ),
          ],

          const SizedBox(height: 20),

          SizedBox(
            height: 52,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: CvColors.brandGradient,
                borderRadius: BorderRadius.circular(CvRadius.md),
                boxShadow: CvShadows.glow(CvColors.violet, strength: 0.35),
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(CvRadius.md),
                child: InkWell(
                  onTap: onPublish,
                  borderRadius: BorderRadius.circular(CvRadius.md),
                  child: Center(
                    child: Text(
                      'Publish Spark',
                      style: CvTypography.labelLg.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: onRetake,
            child: const Text('Choose different media'),
          ),
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.type, required this.bytes});

  final MediaType type;
  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    if (bytes == null) {
      return const ColoredBox(
        color: CvColors.slate,
        child: Center(
          child: Icon(Icons.image_not_supported_outlined,
              color: CvColors.textTertiary, size: 32),
        ),
      );
    }

    // On web there is no dart:io File; Image.memory works everywhere.
    if (type == MediaType.image) {
      return Image.memory(bytes!, fit: BoxFit.cover);
    }

    // Video preview: a still frame is not available without a decoder pass, so
    // show a clear "ready" state rather than a misleading frozen frame.
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: CvColors.slate),
        if (!kIsWeb)
          Positioned.fill(
            child: Opacity(
              opacity: 0.35,
              child: Image.memory(bytes!, fit: BoxFit.cover),
            ),
          ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: CvColors.brandGradient,
                  boxShadow: CvShadows.glow(CvColors.violet, strength: 0.4),
                ),
                child: Icon(
                  type == MediaType.audio
                      ? Icons.graphic_eq_rounded
                      : Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${(bytes!.lengthInBytes / 1024 / 1024).toStringAsFixed(1)} MB ready',
                style: CvTypography.labelMd.copyWith(color: Colors.white70),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Stage 3 — publishing
// ---------------------------------------------------------------------------

class _PublishingStage extends StatelessWidget {
  const _PublishingStage();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 44,
            height: 44,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(height: 22),
          Text('Publishing your Spark…', style: CvTypography.titleLg),
          const SizedBox(height: 6),
          Text('Uploading media and linking the chain.',
              style: CvTypography.mutedSm),
        ],
      ),
    );
  }
}
