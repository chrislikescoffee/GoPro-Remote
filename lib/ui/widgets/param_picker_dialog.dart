import 'package:flutter/material.dart';
import '../../models/camera_settings.dart';
import '../../theme/app_theme.dart';

/// Focused selection box dialog for Resolution, FPS, FOV, and Time Lapse Interval.
Future<int?> showSettingSelectionDialog({
  required BuildContext context,
  required String title,
  required String subtitle,
  required List<SettingOption> options,
  required int selectedId,
}) {
  return showDialog<int>(
    context: context,
    builder: (ctx) {
      final c = ctx.colors;
      final useTwoColumns = options.length > 5;
      return Dialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: c.borderStrong),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: c.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(fontSize: 12, color: c.text2),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: Icon(Icons.close, color: c.text2, size: 20),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (useTwoColumns)
                GridView.count(
                  shrinkWrap: true,
                  crossAxisCount: 2,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.7,
                  physics: const NeverScrollableScrollPhysics(),
                  children: options
                      .map(
                        (opt) => _OptionRowButton(
                          label: opt.label,
                          selected: opt.id == selectedId,
                          onTap: () => Navigator.of(ctx).pop(opt.id),
                        ),
                      )
                      .toList(),
                )
              else
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < options.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _OptionRowButton(
                        label: options[i].label,
                        selected: options[i].id == selectedId,
                        onTap: () => Navigator.of(ctx).pop(options[i].id),
                      ),
                    ],
                  ],
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _OptionRowButton extends StatelessWidget {
  const _OptionRowButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: selected ? c.cyanDim : c.surface2,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? c.cyan : c.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: selected ? c.cyan : c.text,
                ),
              ),
              if (selected) Icon(Icons.check_rounded, color: c.cyan, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class DelayPickerResult {
  const DelayPickerResult({
    required this.delaySeconds,
    required this.muteCues,
    required this.cameraWarningBeep,
  });

  final int delaySeconds;
  final bool muteCues;
  final bool cameraWarningBeep;
}

/// Focused selection box for Delayed Start:
/// - Quick presets (Off, 3s, 5s, 10s, 30s)
/// - Custom minutes & seconds stepper
/// - 3-2-1 Phone Beep & Vibration toggle
/// - Optional HERO5 Camera Warning Beeps toggle (Locate pulse T-2s -> T-1s)
Future<DelayPickerResult?> showDelaySelectionDialog({
  required BuildContext context,
  required int currentDelaySeconds,
  required bool muteCues,
  required bool cameraWarningBeep,
}) {
  return showDialog<DelayPickerResult>(
    context: context,
    builder: (ctx) => _DelayPickerDialog(
      initialDelaySeconds: currentDelaySeconds,
      initialMuteCues: muteCues,
      initialCameraWarningBeep: cameraWarningBeep,
    ),
  );
}

class _DelayPickerDialog extends StatefulWidget {
  const _DelayPickerDialog({
    required this.initialDelaySeconds,
    required this.initialMuteCues,
    required this.initialCameraWarningBeep,
  });

  final int initialDelaySeconds;
  final bool initialMuteCues;
  final bool initialCameraWarningBeep;

  @override
  State<_DelayPickerDialog> createState() => _DelayPickerDialogState();
}

class _DelayPickerDialogState extends State<_DelayPickerDialog> {
  late int _customMinutes;
  late int _customSeconds;
  late bool _muteCues;
  late bool _cameraWarningBeep;

  @override
  void initState() {
    super.initState();
    _muteCues = widget.initialMuteCues;
    _cameraWarningBeep = widget.initialCameraWarningBeep;
    if (widget.initialDelaySeconds > 30) {
      _customMinutes = widget.initialDelaySeconds ~/ 60;
      _customSeconds = widget.initialDelaySeconds % 60;
    } else {
      _customMinutes = 1;
      _customSeconds = 0;
    }
  }

  int get _customTotalSeconds => (_customMinutes * 60) + _customSeconds;

  void _applyAndClose(int seconds) {
    Navigator.of(context).pop(
      DelayPickerResult(
        delaySeconds: seconds,
        muteCues: _muteCues,
        cameraWarningBeep: _cameraWarningBeep,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.borderStrong),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Delayed Start',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: c.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Auto-resets to Off after capture triggers',
                        style: TextStyle(fontSize: 12, color: c.text2),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(
                    DelayPickerResult(
                      delaySeconds: widget.initialDelaySeconds,
                      muteCues: _muteCues,
                      cameraWarningBeep: _cameraWarningBeep,
                    ),
                  ),
                  icon: Icon(Icons.close, color: c.text2, size: 20),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Quick presets
            Text(
              'QUICK PRESETS',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: c.text3,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: DelayPresets.quickSeconds.map((sec) {
                final selected = widget.initialDelaySeconds == sec;
                return InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: () => _applyAndClose(sec),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                    decoration: BoxDecoration(
                      color: selected ? c.cyanDim : c.surface2,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: selected ? c.cyan : c.border,
                        width: selected ? 1.5 : 1,
                      ),
                    ),
                    child: Text(
                      DelayPresets.formatShort(sec),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: selected ? c.cyan : c.text,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 16),

            // Custom minutes / seconds section
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surface2,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CUSTOM DURATION',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: c.text3,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _TimeStepper(
                          label: 'Minutes',
                          value: _customMinutes,
                          onDecrement: () => setState(() {
                            _customMinutes = (_customMinutes - 1).clamp(0, 59);
                          }),
                          onIncrement: () => setState(() {
                            _customMinutes = (_customMinutes + 1).clamp(0, 59);
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _TimeStepper(
                          label: 'Seconds',
                          value: _customSeconds,
                          onDecrement: () => setState(() {
                            _customSeconds = (_customSeconds - 5).clamp(0, 55);
                          }),
                          onIncrement: () => setState(() {
                            _customSeconds = (_customSeconds + 5).clamp(0, 55);
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _customTotalSeconds > 0
                          ? () => _applyAndClose(_customTotalSeconds)
                          : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: c.cyan,
                        foregroundColor: const Color(0xFF04131C),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                      ),
                      child: Text(
                        _customTotalSeconds > 0
                            ? 'Set Custom (${DelayPresets.formatShort(_customTotalSeconds)})'
                            : 'Choose at least 5s',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Countdown cues mute toggle
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: !_muteCues,
              onChanged: (enabled) => setState(() => _muteCues = !enabled),
              activeTrackColor: c.cyan,
              title: Text(
                '3-2-1 Phone Beep & Vibration',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                ),
              ),
              subtitle: Text(
                'Subtle phone audio & haptic cues on the final 3 seconds',
                style: TextStyle(fontSize: 11, color: c.text2),
              ),
            ),

            // Optional HERO5 camera warning beep toggle
            SwitchListTile.adaptive(
              key: const Key('camera_warning_beep_switch'),
              contentPadding: EdgeInsets.zero,
              value: _cameraWarningBeep,
              onChanged: (enabled) => setState(() => _cameraWarningBeep = enabled),
              activeTrackColor: c.cyan,
              title: Text(
                'Camera Warning Beeps',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                ),
              ),
              subtitle: Text(
                'Pulses HERO5 Locate beeps at T-2s → T-1s (1s silent gap before recording; ≥3s delays)',
                style: TextStyle(fontSize: 11, color: c.text2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeStepper extends StatelessWidget {
  const _TimeStepper({
    required this.label,
    required this.value,
    required this.onDecrement,
    required this.onIncrement,
  });

  final String label;
  final int value;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: c.text3),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              InkWell(
                onTap: onDecrement,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.surface2,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.remove, size: 16, color: c.text),
                ),
              ),
              Text(
                value.toString().padLeft(2, '0'),
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: c.text,
                ),
              ),
              InkWell(
                onTap: onIncrement,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.surface2,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.add, size: 16, color: c.text),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
