import 'package:flutter/material.dart';
import '../../models/camera_settings.dart';
import '../../models/camera_status.dart';
import '../../services/preview_stream_service.dart';
import '../../theme/app_theme.dart';

class ViewfinderStage extends StatelessWidget {
  const ViewfinderStage({
    super.key,
    required this.status,
    required this.previewStream,
    required this.previewEnabled,
    required this.isDemoMode,
    required this.isCountingDown,
    required this.countdownRemainingSeconds,
    required this.armedDelaySeconds,
    required this.onTogglePreview,
    required this.onRetryPreview,
  });

  final CameraStatus status;
  final PreviewStreamService previewStream;
  final bool previewEnabled;
  final bool isDemoMode;
  final bool isCountingDown;
  final int countdownRemainingSeconds;
  final int armedDelaySeconds;
  final VoidCallback onTogglePreview;
  final VoidCallback onRetryPreview;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final recording = status.isRecording;
    final pState = previewStream.currentState;
    final textureId = previewStream.textureId;
    final hasLiveVideo =
        previewEnabled && pState == PreviewStreamState.streaming && (textureId != null || isDemoMode);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF06090E),
        border: Border(
          top: BorderSide(color: recording ? c.red : c.border, width: recording ? 2 : 1),
          bottom: BorderSide(
            color: recording
                ? c.red
                : isCountingDown
                    ? c.amber
                    : c.borderStrong,
            width: recording || isCountingDown ? 2 : 1,
          ),
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Live Video Texture Layer — mounted as soon as textureId is allocated so SurfaceTexture consumer is ready before frame #1!
          if (previewEnabled && textureId != null && (pState == PreviewStreamState.starting || pState == PreviewStreamState.streaming))
            Center(
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                  width: 640,
                  height: 640 / (previewStream.aspectRatio > 0 ? previewStream.aspectRatio : (16 / 9)),
                  child: Texture(textureId: textureId),
                ),
              ),
            )
          else if (previewEnabled && isDemoMode && pState == PreviewStreamState.streaming)
            const _DemoLiveFeedBackdrop()
          else
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF0E141E), Color(0xFF070A0F)],
                ),
              ),
            ),

          // 2. Subtle rule-of-thirds viewfinder grid
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _ViewfinderGridPainter()),
            ),
          ),

          // 3. Top & bottom vignette scrims so HUD text stays legible over bright outdoor video
          if (hasLiveVideo)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.58),
                        Colors.transparent,
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.65),
                      ],
                      stops: const [0.0, 0.25, 0.72, 1.0],
                    ),
                  ),
                ),
              ),
            ),

          // 4. Countdown dark scrim over live video so giant countdown numbers pop
          if (isCountingDown && hasLiveVideo)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.45)),
              ),
            ),

          // 5. Telemetry HUD & Center Stage
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Top HUD row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: _HudBadge(
                        label: recording
                            ? 'REC ${status.formattedRecordingTimer}'
                            : isCountingDown
                                ? 'STARTING SOON'
                                : status.subMode.label.toUpperCase(),
                        dotColor: recording
                            ? c.red
                            : isCountingDown
                                ? c.amber
                                : c.cyan,
                        accentColor: recording
                            ? c.red
                            : isCountingDown
                                ? c.amber
                                : c.cyan,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        status.sdCardInserted
                            ? 'SD ${status.sdFreeGB.toStringAsFixed(1)}GB · '
                                '${status.subMode.isVideoMode ? status.formattedVideoRemaining : '${status.remainingPhotos} left'}'
                            : 'NO SD CARD',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: status.sdCardInserted
                              ? const Color(0xFFE2E8F0)
                              : c.red,
                        ),
                      ),
                    ),
                  ],
                ),

                // Center Stage: Countdown / Starting / Paused / Error / Off (clear when live video is streaming!)
                _buildCenterOverlay(c, recording, pState, hasLiveVideo),

                // Bottom HUD row + Live Preview Toggle
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        isDemoMode
                            ? 'HERO5 · Demo'
                            : hasLiveVideo
                                ? 'LIVE · UDP 8554'
                                : 'HERO5 · 10.5.5.9',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFCBD5E1),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (status.hilightsCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          '★ ${status.hilightsCount}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: c.cyan,
                          ),
                        ),
                      )
                    else if (armedDelaySeconds > 0 && !isCountingDown)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          '⏱ ${DelayPresets.formatShort(armedDelaySeconds)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: c.cyan,
                          ),
                        ),
                      ),
                    Material(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        key: const Key('toggle_preview_button'),
                        borderRadius: BorderRadius.circular(999),
                        onTap: onTogglePreview,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: previewEnabled
                                  ? c.cyan.withValues(alpha: 0.55)
                                  : Colors.white24,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                previewEnabled
                                    ? Icons.videocam_rounded
                                    : Icons.videocam_off_rounded,
                                size: 13,
                                color: previewEnabled ? c.cyan : const Color(0xFF94A3B8),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                previewEnabled ? 'LIVE' : 'OFF',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: previewEnabled ? c.cyan : const Color(0xFF94A3B8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCenterOverlay(
    AppColors c,
    bool recording,
    PreviewStreamState pState,
    bool hasLiveVideo,
  ) {
    if (isCountingDown) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'STARTING ${status.subMode.label.toUpperCase()} IN',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: c.amber,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            DelayPresets.formatCountdownClock(countdownRemainingSeconds),
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 54,
              fontWeight: FontWeight.w900,
              height: 1.0,
              color: countdownRemainingSeconds <= 3 ? c.red : const Color(0xFFF8FAFC),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Foreground timer active · Safe to lock phone',
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.72),
            ),
          ),
        ],
      );
    }

    if (hasLiveVideo) {
      // Keep the center unobstructed for framing when live video is actively streaming!
      return const SizedBox.shrink();
    }

    if (!previewEnabled) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            status.formattedRecordingTimer,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 40,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
              color: recording ? c.red : const Color(0xFFF8FAFC),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Live Preview Off · Tap LIVE to resume',
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.white.withValues(alpha: 0.65),
            ),
          ),
        ],
      );
    }

    if (pState == PreviewStreamState.starting) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: c.cyan),
          ),
          const SizedBox(height: 10),
          const Text(
            'Connecting to HERO5 Live Preview…',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFFCBD5E1),
            ),
          ),
        ],
      );
    }

    if (pState == PreviewStreamState.pausedByHighResRecording) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            status.formattedRecordingTimer,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 40,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
              color: c.red,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white24),
            ),
            child: const Text(
              'Preview paused during 4K / high-FPS recording',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFE2E8F0)),
            ),
          ),
        ],
      );
    }

    if (pState == PreviewStreamState.error) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            status.formattedRecordingTimer,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 34,
              fontWeight: FontWeight.w900,
              color: recording ? c.red : const Color(0xFFF8FAFC),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            previewStream.errorMessage ?? 'Live preview interrupted',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: onRetryPreview,
            icon: const Icon(Icons.refresh_rounded, size: 15),
            label: const Text('Retry Preview'),
            style: FilledButton.styleFrom(
              backgroundColor: c.cyanDim,
              foregroundColor: c.cyan,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            ),
          ),
        ],
      );
    }

    return Text(
      status.formattedRecordingTimer,
      style: TextStyle(
        fontFamily: 'monospace',
        fontSize: 40,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.5,
        color: recording ? c.red : const Color(0xFFF8FAFC),
      ),
    );
  }
}

class _DemoLiveFeedBackdrop extends StatelessWidget {
  const _DemoLiveFeedBackdrop();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0C2A42),
            Color(0xFF144A6E),
            Color(0xFF0E2233),
            Color(0xFF09121B),
          ],
          stops: [0.0, 0.38, 0.72, 1.0],
        ),
      ),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white24),
          ),
          child: const Text(
            'DEMO LIVE VIEWFINDER',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
              color: Color(0xFFE2E8F0),
            ),
          ),
        ),
      ),
    );
  }
}

class _HudBadge extends StatelessWidget {
  const _HudBadge({
    required this.label,
    required this.dotColor,
    required this.accentColor,
  });

  final String label;
  final Color dotColor;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accentColor.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: accentColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ViewfinderGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..strokeWidth = 1;

    for (var i = 1; i <= 2; i++) {
      final x = size.width * i / 3;
      final y = size.height * i / 3;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
