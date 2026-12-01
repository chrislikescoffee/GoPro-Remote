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
    required this.isDemoMode,
    required this.isCountingDown,
    required this.countdownRemainingSeconds,
    required this.armedDelaySeconds,
  });

  final CameraStatus status;
  final PreviewStreamService previewStream;
  final bool isDemoMode;
  final bool isCountingDown;
  final int countdownRemainingSeconds;
  final int armedDelaySeconds;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final recording = status.isRecording;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0E141E), Color(0xFF070A0F)],
        ),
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
        children: [
          // Subtle rule-of-thirds viewfinder grid
          Positioned.fill(
            child: CustomPaint(painter: _ViewfinderGridPainter()),
          ),

          // Future Live Preview video layer plugs in right here once PreviewStreamService is implemented
          if (previewStream.isSupported)
            const SizedBox.shrink(),

          // Telemetry HUD & center status / countdown
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                            ? 'REC'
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
                              ? const Color(0xFFCBD5E1)
                              : c.red,
                        ),
                      ),
                    ),
                  ],
                ),

                // Center Stage: Giant Countdown OR Telemetry Timer + Live View Placeholder Slot
                if (isCountingDown)
                  Column(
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
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  )
                else
                  Column(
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
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: c.cyan.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: c.cyan.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          'LIVE VIEW PLACEHOLDER · READY FOR UDP STREAM',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: c.cyan,
                          ),
                        ),
                      ),
                    ],
                  ),

                // Bottom HUD row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        isDemoMode ? 'HERO5 · Demo' : 'HERO5 · 10.5.5.9',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: status.hilightsCount > 0
                          ? Text(
                              '★ ${status.hilightsCount} HiLight',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: c.cyan,
                              ),
                            )
                          : armedDelaySeconds > 0 && !isCountingDown
                              ? Text(
                                  '⏱ Delay: ${DelayPresets.formatShort(armedDelaySeconds)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: c.cyan,
                                  ),
                                )
                              : const Text(
                                  'Tap tiles to select',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF94A3B8),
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
        color: accentColor.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accentColor.withValues(alpha: 0.45)),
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
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: accentColor,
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
      ..color = Colors.white.withValues(alpha: 0.045)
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
