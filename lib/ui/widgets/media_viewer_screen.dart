import 'dart:async';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../controllers/hero5_controller.dart';
import '../../models/media_item.dart';
import '../../theme/app_theme.dart';
import 'media_stack_sheet.dart';
import 'media_thumbnail.dart';

/// Full-screen media viewer:
/// - Pinch-to-zoom InteractiveViewer for photos
/// - Smooth `.LRV` low-res proxy streaming playback via ExoPlayer (with `.MP4` fallback)
///   plus interactive demo playback when in Demo Camera mode.
class MediaViewerScreen extends StatefulWidget {
  const MediaViewerScreen({
    super.key,
    required this.controller,
    required this.file,
  });

  final Hero5Controller controller;
  final MediaFile file;

  @override
  State<MediaViewerScreen> createState() => _MediaViewerScreenState();
}

class _MediaViewerScreenState extends State<MediaViewerScreen> {
  VideoPlayerController? _videoController;
  bool _videoInitializing = false;
  bool _usingFallbackMp4 = false;
  String? _videoError;

  // Interactive simulated player for Demo Mode
  bool _demoPlaying = true;
  double _demoPosition = 0.25;
  Timer? _demoTimer;

  @override
  void initState() {
    super.initState();
    if (widget.file.type == MediaType.video) {
      if (widget.file.isDemo) {
        _startDemoPlayback();
      } else {
        _initVideoPlayer(useFallbackMp4: false);
      }
    }
  }

  void _startDemoPlayback() {
    _demoTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!_demoPlaying || !mounted) return;
      setState(() {
        _demoPosition += 0.015;
        if (_demoPosition >= 1.0) _demoPosition = 0.0;
      });
    });
  }

  Future<void> _initVideoPlayer({required bool useFallbackMp4}) async {
    setState(() {
      _videoInitializing = true;
      _videoError = null;
      _usingFallbackMp4 = useFallbackMp4;
    });

    final url = useFallbackMp4 ? widget.file.fullResUrl : widget.file.playbackUrl;
    final ctrl = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await ctrl.initialize();
      await ctrl.play();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      _videoController?.dispose();
      setState(() {
        _videoController = ctrl;
        _videoInitializing = false;
      });
      ctrl.addListener(() {
        if (mounted) setState(() {});
      });
    } catch (e) {
      await ctrl.dispose();
      // If `.LRV` proxy wasn't found on SD card, automatically fall back to `.MP4`
      if (!useFallbackMp4 && widget.file.hasLrv && mounted) {
        await _initVideoPlayer(useFallbackMp4: true);
        return;
      }
      if (mounted) {
        setState(() {
          _videoInitializing = false;
          _videoError = 'Could not stream video from HERO5 Black: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    _demoTimer?.cancel();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final file = widget.file;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final isSaved = widget.controller.isFileSaved(file);
        return Scaffold(
          backgroundColor: const Color(0xFF05070A),
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.filename,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                Text(
                  '${file.formattedSize} · '
                  '${file.type == MediaType.video ? (_usingFallbackMp4 ? 'Full-Res MP4 Stream' : 'Streaming .LRV Proxy') : '12MP Photo'}',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                ),
              ],
            ),
            actions: [
              if (isSaved)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: c.green.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: c.green.withValues(alpha: 0.5)),
                      ),
                      child: Text(
                        '✓ Saved',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: c.green,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          body: Column(
            children: [
              Expanded(
                child: Center(
                  child: file.type == MediaType.photo
                      ? _buildPhotoViewer(file)
                      : _buildVideoViewer(c, file),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            widget.controller.enqueueFilesForDownload([file]);
                            Navigator.of(context).pop();
                          },
                          icon: const Icon(Icons.download_rounded),
                          label: Text(
                            isSaved
                                ? 'Save Again (${file.formattedSize})'
                                : 'Save Full-Res (${file.formattedSize}) to Gallery',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: c.cyan,
                            foregroundColor: const Color(0xFF04131C),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton.filledTonal(
                        onPressed: () async {
                          final ok = await showDeleteConfirmDialog(context, 1);
                          if (ok && context.mounted) {
                            await widget.controller.deleteFiles([file]);
                            if (context.mounted) Navigator.of(context).pop();
                          }
                        },
                        icon: Icon(Icons.delete_outline_rounded, color: c.red),
                        style: IconButton.styleFrom(
                          backgroundColor: c.red.withValues(alpha: 0.16),
                          padding: const EdgeInsets.all(14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPhotoViewer(MediaFile file) {
    return InteractiveViewer(
      minScale: 1.0,
      maxScale: 4.5,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: file.isDemo
                ? MediaThumbnail(file: file)
                : Image.network(
                    file.fullResUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => MediaThumbnail(file: file, fit: BoxFit.contain),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildVideoViewer(AppColors c, MediaFile file) {
    if (file.isDemo) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MediaThumbnail(file: file),
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: c.cyanBorder),
                        ),
                        child: Text(
                          'LRV Fast Proxy (Demo)',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: c.cyan),
                        ),
                      ),
                    ),
                    Center(
                      child: IconButton.filled(
                        onPressed: () => setState(() => _demoPlaying = !_demoPlaying),
                        icon: Icon(_demoPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 34),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black54,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.all(14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                IconButton(
                  onPressed: () => setState(() => _demoPlaying = !_demoPlaying),
                  icon: Icon(
                    _demoPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                  ),
                ),
                Expanded(
                  child: Slider(
                    value: _demoPosition,
                    activeColor: c.cyan,
                    onChanged: (v) => setState(() => _demoPosition = v),
                  ),
                ),
                Text(
                  file.formattedDuration ?? '01:00',
                  style: const TextStyle(fontFamily: 'monospace', color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (_videoInitializing) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: c.cyan),
          const SizedBox(height: 12),
          const Text(
            'Buffering .LRV proxy stream…',
            style: TextStyle(color: Colors.white70),
          ),
        ],
      );
    }

    if (_videoError != null || _videoController == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.white54, size: 42),
            const SizedBox(height: 10),
            Text(
              _videoError ?? 'Unable to play video preview.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () => _initVideoPlayer(useFallbackMp4: !_usingFallbackMp4),
              child: const Text('Retry Stream'),
            ),
          ],
        ),
      );
    }

    final vc = _videoController!;
    final durMs = vc.value.duration.inMilliseconds.clamp(1, 1 << 30);
    final posMs = vc.value.position.inMilliseconds.clamp(0, durMs);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          aspectRatio: vc.value.aspectRatio > 0 ? vc.value.aspectRatio : 16 / 9,
          child: VideoPlayer(vc),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              IconButton(
                onPressed: () {
                  if (vc.value.isPlaying) {
                    vc.pause();
                  } else {
                    vc.play();
                  }
                },
                icon: Icon(
                  vc.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                ),
              ),
              Expanded(
                child: Slider(
                  value: posMs / durMs,
                  activeColor: c.cyan,
                  onChanged: (v) => vc.seekTo(Duration(milliseconds: (v * durMs).round())),
                ),
              ),
              Text(
                _fmtDuration(vc.value.duration),
                style: const TextStyle(fontFamily: 'monospace', color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _fmtDuration(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
