import 'dart:async';
import 'package:flutter/material.dart';
import '../controllers/hero5_controller.dart';
import '../models/camera_settings.dart';
import '../theme/app_theme.dart';
import 'camera_screen.dart';
import 'media_screen.dart';
import 'widgets/camera_sheet.dart';

/// Refined Variant B Top Shell:
/// - Top segmented pill switcher (`CAMERA` | `MEDIA (N)`) + Battery/Camera status pill
/// - Non-blocking top toast overlay (never covers the bottom shutter button!)
/// - Persistent Countdown + Cancel banner when browsing Media during an active countdown
/// - Persistent Foreground Download Queue progress banner
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});

  final Hero5Controller controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  String? _visibleToast;
  Timer? _toastTimer;
  String? _lastShownAlert;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleTransientFeedback);
    _handleTransientFeedback();
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    widget.controller.removeListener(_handleTransientFeedback);
    super.dispose();
  }

  void _handleTransientFeedback() {
    if (!mounted) return;
    final notice = widget.controller.bannerNotice;
    if (notice != null) {
      _toastTimer?.cancel();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _visibleToast = notice);
        widget.controller.clearBannerNotice();
        _toastTimer = Timer(const Duration(milliseconds: 2400), () {
          if (mounted) setState(() => _visibleToast = null);
        });
      });
    }

    final alertTitle = widget.controller.alertDialogTitle;
    final alertMsg = widget.controller.alertDialogMessage;
    if (alertTitle != null && alertMsg != null && alertMsg != _lastShownAlert) {
      _lastShownAlert = alertMsg;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final c = context.colors;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: c.surface,
            title: Text(alertTitle, style: TextStyle(color: c.text, fontWeight: FontWeight.w800)),
            content: Text(alertMsg, style: TextStyle(color: c.text2)),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
        widget.controller.clearAlertDialog();
        _lastShownAlert = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ctrl = widget.controller;
    final status = ctrl.status;
    final activeTab = ctrl.activeTabIndex;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // Variant B Topbar: CAMERA | MEDIA segmented pill + Battery/Camera pill
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: c.surface2,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: c.border),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _SegmentButton(
                                  key: const Key('tab_camera'),
                                  label: 'CAMERA',
                                  active: activeTab == 0,
                                  onTap: () => ctrl.setActiveTab(0),
                                ),
                              ),
                              Expanded(
                                child: _SegmentButton(
                                  key: const Key('tab_media'),
                                  label: 'MEDIA (${ctrl.mediaGroups.length})',
                                  active: activeTab == 1,
                                  onTap: () => ctrl.setActiveTab(1),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: c.surface2,
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          key: const Key('camera_status_pill'),
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => showCameraSheet(context, ctrl),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: c.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: status.isRecording
                                        ? c.red
                                        : ctrl.isCountingDown
                                            ? c.amber
                                            : c.green,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${status.batteryPercent}%',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: c.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Persistent Countdown + Cancel Banner while browsing MEDIA tab
                if (ctrl.isCountingDown && activeTab == 1)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: c.amber.withValues(alpha: 0.14),
                      border: Border(
                        top: BorderSide(color: c.amber.withValues(alpha: 0.5)),
                        bottom: BorderSide(color: c.amber.withValues(alpha: 0.5)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.timer_rounded, size: 18, color: c.amber),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Starting ${status.subMode.label} in ${DelayPresets.formatShort(ctrl.countdownRemainingSeconds)}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: c.amber,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => ctrl.cancelCountdown(),
                          style: TextButton.styleFrom(
                            foregroundColor: c.red,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            visualDensity: VisualDensity.compact,
                          ),
                          child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                  ),

                // Persistent Foreground Download Queue Banner
                if (ctrl.downloadQueue.isNotEmpty) _DownloadBanner(controller: ctrl),

                // Active Tab Body
                Expanded(
                  child: activeTab == 0
                      ? CameraScreen(controller: ctrl)
                      : MediaScreen(controller: ctrl),
                ),
              ],
            ),

            // Non-blocking top toast pill (never blocks the bottom shutter bar!)
            if (_visibleToast != null)
              Positioned(
                top: 56,
                left: 16,
                right: 16,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xEE101620),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.cyanBorder),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Text(
                      _visibleToast!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFF3F7FC),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: active ? c.cyan : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
            color: active ? const Color(0xFF04131C) : c.text2,
          ),
        ),
      ),
    );
  }
}

class _DownloadBanner extends StatelessWidget {
  const _DownloadBanner({required this.controller});

  final Hero5Controller controller;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final active = controller.downloadQueue.first;
    final extra = controller.downloadQueue.length - 1;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border(bottom: BorderSide(color: c.cyanBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        'Saving ${active.filename}${extra > 0 ? ' (+$extra queued)' : ''}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: c.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${active.progress}%',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: c.cyan,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: (active.progress / 100.0).clamp(0.0, 1.0),
                    minHeight: 4,
                    backgroundColor: c.surface3,
                    color: c.cyan,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => controller.cancelAllDownloads(),
            icon: Icon(Icons.close_rounded, size: 18, color: c.text2),
            visualDensity: VisualDensity.compact,
            tooltip: 'Cancel Downloads',
          ),
        ],
      ),
    );
  }
}
