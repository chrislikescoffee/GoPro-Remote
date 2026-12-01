import 'package:flutter/material.dart';
import '../../controllers/hero5_controller.dart';
import '../../theme/app_theme.dart';
import 'diagnostics_sheet.dart';

Future<void> showCameraSheet(BuildContext context, Hero5Controller controller) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => ListenableBuilder(
      listenable: controller,
      builder: (ctx, _) {
        final c = ctx.colors;
        final s = controller.status;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: c.surface3,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.cameraName,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: c.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            controller.isDemoMode
                                ? 'Simulated HERO5 Black (Demo Mode)'
                                : 'Connected via Wi-Fi 10.5.5.9',
                            style: TextStyle(fontSize: 12, color: c.text2),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: Icon(Icons.close, color: c.text2),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        label: 'BATTERY',
                        value: '${s.batteryPercent}%',
                        icon: Icons.battery_charging_full_rounded,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        label: 'SD CARD FREE',
                        value: '${s.sdFreeGB.toStringAsFixed(1)} GB',
                        icon: Icons.sd_storage_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SheetAction(
                  icon: Icons.notifications_active_rounded,
                  label: controller.locateActive ? 'Stop Camera Beep' : 'Locate Camera (Beep)',
                  onTap: () {
                    controller.triggerLocateBeep();
                  },
                ),
                const SizedBox(height: 8),
                _SheetAction(
                  icon: controller.themeMode == ThemeMode.dark
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded,
                  label: 'Theme: ${_themeLabel(controller.themeMode)} (Tap to cycle)',
                  onTap: () {
                    final next = switch (controller.themeMode) {
                      ThemeMode.dark => ThemeMode.light,
                      ThemeMode.light => ThemeMode.system,
                      ThemeMode.system => ThemeMode.dark,
                    };
                    controller.setThemeMode(next);
                  },
                ),
                const SizedBox(height: 8),
                _SheetAction(
                  icon: Icons.bug_report_outlined,
                  label: 'Camera Diagnostics (HTTP & UDP)',
                  onTap: () {
                    Navigator.of(ctx).pop();
                    showDiagnosticsSheet(context, controller);
                  },
                ),
                const SizedBox(height: 8),
                _SheetAction(
                  icon: Icons.link_off_rounded,
                  label: 'Disconnect (Keep Camera On)',
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await controller.disconnect(putCameraToSleep: false);
                  },
                ),
                const SizedBox(height: 8),
                _SheetAction(
                  icon: Icons.power_settings_new_rounded,
                  label: 'Sleep / Power Off Camera',
                  danger: true,
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await controller.disconnect(putCameraToSleep: true);
                  },
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

String _themeLabel(ThemeMode mode) => switch (mode) {
      ThemeMode.dark => 'Dark-First',
      ThemeMode.light => 'Light',
      ThemeMode.system => 'System',
    };

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Icon(icon, color: c.cyan, size: 22),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: c.text3),
              ),
              Text(
                value,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: c.text,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: danger ? c.red.withValues(alpha: 0.14) : c.surface2,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(icon, size: 20, color: danger ? c.red : c.text),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: danger ? c.red : c.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
