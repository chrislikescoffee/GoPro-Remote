import 'package:flutter/material.dart';
import '../controllers/hero5_controller.dart';
import '../models/camera_settings.dart';
import '../theme/app_theme.dart';
import 'widgets/param_picker_dialog.dart';
import 'widgets/slidable_mode_dial.dart';
import 'widgets/viewfinder_stage.dart';

/// Refined Variant B — One-Handed Action Cockpit:
/// - Edge-to-edge telemetry viewfinder with Live View placeholder & giant countdown overlay
/// - 2×2 Bento Parameter Tile Grid (Resolution, FPS/Interval, FOV, Delay) opening selection boxes
/// - Scrollbar-free slidable Mode Dial with dynamic left/right edge fades
/// - Unmissable full-width split shutter action bar + Beep/HiLight side button
class CameraScreen extends StatelessWidget {
  const CameraScreen({super.key, required this.controller});

  final Hero5Controller controller;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final status = controller.status;
    final subMode = status.subMode;
    final settings = status.settings;
    final locked = controller.controlsLocked;

    final resEditable = subMode.isVideoMode && !locked;
    final showInterval = subMode.hasInterval;
    final midEditable = (showInterval || subMode.isVideoMode) && !locked;
    final fovEditable = !locked;
    final delayEditable = !locked;

    final delayArmed = controller.armedDelaySeconds > 0;
    final countingDown = controller.isCountingDown;
    final recording = status.isRecording;

    final primaryLabel = countingDown
        ? 'CANCEL (${DelayPresets.formatShort(controller.countdownRemainingSeconds)})'
        : recording
            ? 'STOP RECORDING'
            : delayArmed
                ? '${subMode.isContinuous ? 'START' : 'CAPTURE'} IN ${DelayPresets.formatShort(controller.armedDelaySeconds)}'
                : subMode.isContinuous
                    ? 'START RECORDING'
                    : 'CAPTURE ${subMode.label.toUpperCase()}';

    return Column(
      children: [
        // Top Telemetry Viewfinder Stage (~42% height)
        Expanded(
          flex: 42,
          child: ViewfinderStage(
            status: status,
            previewStream: controller.previewStream,
            previewEnabled: controller.previewEnabled,
            isDemoMode: controller.isDemoMode,
            isCountingDown: countingDown,
            countdownRemainingSeconds: controller.countdownRemainingSeconds,
            armedDelaySeconds: controller.armedDelaySeconds,
            onTogglePreview: () => controller.toggleLivePreview(),
            onRetryPreview: () => controller.retryLivePreview(),
          ),
        ),

        // Lower Thumb Cockpit (~58% height)
        Expanded(
          flex: 58,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // 2x2 Bento Parameter Tiles
                Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _ParamTile(
                            key: const Key('tile_resolution'),
                            label: 'Resolution',
                            value: subMode.isVideoMode ? settings.resolution.shortLabel : '12MP',
                            editable: resEditable,
                            highlighted: false,
                            onTap: () => _openResolutionPicker(context, resEditable),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ParamTile(
                            key: const Key('tile_fps_interval'),
                            label: showInterval ? 'Interval' : 'FPS',
                            value: showInterval
                                ? settings.intervalFor(subMode).shortLabel
                                : subMode.isVideoMode
                                    ? settings.fps.shortLabel
                                    : 'Auto',
                            editable: midEditable,
                            highlighted: false,
                            onTap: () => _openMidPicker(context, showInterval, midEditable),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _ParamTile(
                            key: const Key('tile_fov'),
                            label: 'FOV',
                            value: settings.fovFor(subMode).shortLabel,
                            editable: fovEditable,
                            highlighted: false,
                            onTap: () => _openFovPicker(context, fovEditable),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ParamTile(
                            key: const Key('tile_delay'),
                            label: 'Delay',
                            value: countingDown
                                ? DelayPresets.formatShort(controller.countdownRemainingSeconds)
                                : DelayPresets.formatShort(controller.armedDelaySeconds),
                            editable: delayEditable,
                            highlighted: delayArmed || countingDown,
                            onTap: () => _openDelayPicker(context, delayEditable),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                // Scrollbar-free Slidable Mode Dial with dynamic edge fades
                SlidableModeDial(
                  selectedSubMode: subMode,
                  locked: locked,
                  onSelect: (m) => controller.selectSubMode(m),
                ),

                // Unmissable Full-Width Split Action Bar
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 64,
                        child: Material(
                          color: countingDown
                              ? c.amber.withValues(alpha: 0.16)
                              : recording
                                  ? const Color(0xFF221015)
                                  : c.red,
                          borderRadius: BorderRadius.circular(18),
                          child: InkWell(
                            key: const Key('primary_shutter_button'),
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => controller.triggerPrimaryShutter(),
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: countingDown ? c.amber : c.red,
                                  width: 2,
                                ),
                                boxShadow: recording || countingDown
                                    ? null
                                    : [
                                        BoxShadow(
                                          color: c.redGlow,
                                          blurRadius: 22,
                                          offset: const Offset(0, 8),
                                        ),
                                      ],
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (countingDown)
                                    Icon(Icons.close_rounded, color: c.amber, size: 22)
                                  else
                                    Container(
                                      width: 14,
                                      height: 14,
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(recording ? 3 : 99),
                                      ),
                                    ),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      primaryLabel,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.5,
                                        color: countingDown ? c.amber : Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 78,
                      height: 64,
                      child: Material(
                        color: recording ? c.cyanDim : c.surface2,
                        borderRadius: BorderRadius.circular(18),
                        child: InkWell(
                          key: const Key('side_utility_button'),
                          borderRadius: BorderRadius.circular(18),
                          onTap: () {
                            if (recording) {
                              controller.addHiLightTag();
                            } else {
                              controller.triggerLocateBeep();
                            }
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: recording || controller.locateActive
                                    ? c.cyan
                                    : c.borderStrong,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  recording
                                      ? Icons.star_rounded
                                      : Icons.notifications_active_rounded,
                                  size: 20,
                                  color: recording || controller.locateActive ? c.cyan : c.text,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  recording ? 'TAG' : 'BEEP',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: recording || controller.locateActive ? c.cyan : c.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openResolutionPicker(BuildContext context, bool editable) async {
    if (!editable) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            controller.controlsLocked
                ? 'Stop active capture before changing resolution'
                : 'Photo resolution is fixed at 12MP on HERO5 Black',
          ),
        ),
      );
      return;
    }
    final picked = await showSettingSelectionDialog(
      context: context,
      title: 'Video Resolution',
      subtitle: 'Select capture resolution for HERO5 Black',
      options: Hero5SettingCatalog.resolutions,
      selectedId: controller.status.settings.resolutionId,
    );
    if (picked != null) {
      await controller.updateSetting(Hero5SettingCatalog.settingVideoResolution, picked);
    }
  }

  Future<void> _openMidPicker(BuildContext context, bool showInterval, bool editable) async {
    if (!editable) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            controller.controlsLocked
                ? 'Stop active capture before changing settings'
                : 'Single shutter photo mode uses automatic exposure',
          ),
        ),
      );
      return;
    }
    final subMode = controller.status.subMode;
    if (showInterval) {
      final settingId = Hero5SettingCatalog.intervalSettingIdFor(subMode);
      final opts = Hero5SettingCatalog.intervalOptionsFor(subMode);
      final current = controller.status.settings.intervalFor(subMode).id;
      final picked = await showSettingSelectionDialog(
        context: context,
        title: 'Time Lapse Interval',
        subtitle: 'Time between each captured frame',
        options: opts,
        selectedId: current,
      );
      if (picked != null) {
        await controller.updateSetting(settingId, picked);
      }
    } else {
      final picked = await showSettingSelectionDialog(
        context: context,
        title: 'Frame Rate (FPS)',
        subtitle: 'Higher FPS enables smoother slow motion',
        options: Hero5SettingCatalog.fpsOptions,
        selectedId: controller.status.settings.fpsId,
      );
      if (picked != null) {
        await controller.updateSetting(Hero5SettingCatalog.settingVideoFps, picked);
      }
    }
  }

  Future<void> _openFovPicker(BuildContext context, bool editable) async {
    if (!editable) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Stop active capture before changing FOV')),
      );
      return;
    }
    final subMode = controller.status.subMode;
    final settingId = Hero5SettingCatalog.fovSettingIdFor(subMode);
    final opts = Hero5SettingCatalog.fovOptionsFor(subMode);
    final current = controller.status.settings.fovFor(subMode).id;
    final picked = await showSettingSelectionDialog(
      context: context,
      title: 'Field of View (FOV)',
      subtitle: 'Adjust lens angle and distortion profile',
      options: opts,
      selectedId: current,
    );
    if (picked != null) {
      await controller.updateSetting(settingId, picked);
    }
  }

  Future<void> _openDelayPicker(BuildContext context, bool editable) async {
    if (!editable) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cancel countdown or stop recording to change delay')),
      );
      return;
    }
    final res = await showDelaySelectionDialog(
      context: context,
      currentDelaySeconds: controller.armedDelaySeconds,
      muteCues: controller.muteCountdownCues,
      cameraWarningBeep: controller.cameraWarningBeep,
    );
    if (res != null) {
      await controller.setMuteCountdownCues(res.muteCues);
      await controller.setCameraWarningBeep(res.cameraWarningBeep);
      controller.setArmedDelaySeconds(res.delaySeconds);
    }
  }
}

class _ParamTile extends StatelessWidget {
  const _ParamTile({
    super.key,
    required this.label,
    required this.value,
    required this.editable,
    required this.highlighted,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool editable;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Opacity(
      opacity: editable || highlighted ? 1.0 : 0.62,
      child: Material(
        color: highlighted ? c.cyanDim : c.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: highlighted ? c.cyan : c.border,
                width: highlighted ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      label.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: highlighted ? c.cyan : c.text3,
                      ),
                    ),
                    if (editable)
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: c.cyan,
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: highlighted ? c.cyan : c.text,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
