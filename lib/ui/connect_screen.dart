import 'package:flutter/material.dart';
import '../controllers/hero5_controller.dart';
import '../models/remembered_camera.dart';
import '../theme/app_theme.dart';

class ConnectScreen extends StatelessWidget {
  const ConnectScreen({super.key, required this.controller});

  final Hero5Controller controller;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final remembered = controller.rememberedCamera;
    final busy = controller.isConnecting;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            children: [
              // Top brand + theme toggle
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: c.cyan,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Hero5 Remote',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.3,
                          color: c.text,
                        ),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      controller.setThemeMode(
                        controller.themeMode == ThemeMode.dark
                            ? ThemeMode.light
                            : ThemeMode.dark,
                      );
                    },
                    icon: Icon(
                      controller.themeMode == ThemeMode.dark
                          ? Icons.light_mode_rounded
                          : Icons.dark_mode_rounded,
                      size: 16,
                    ),
                    label: Text(controller.themeMode == ThemeMode.dark ? 'Light' : 'Dark'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.text,
                      side: BorderSide(color: c.borderStrong),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),

              const Spacer(),

              // Stylized GoPro Hero 5 Black Icon Card
              Container(
                width: 108,
                height: 78,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: c.surface2,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.borderStrong, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: c.surface3,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: c.border),
                      ),
                    ),
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFF06090F),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFF3C485C), width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: c.cyan.withValues(alpha: 0.28),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              Text(
                remembered?.name ?? 'GoPro HERO5 Black',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: c.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                busy
                    ? controller.connectionStepMessage
                    : remembered != null
                        ? 'Remembered camera · Ready for BLE wake & Wi-Fi handoff'
                        : 'Pair over Bluetooth to wake Wi-Fi automatically, or join GoPro Wi-Fi manually',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: c.text2, height: 1.4),
              ),

              if (controller.lastErrorMessage != null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.red.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.red.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    controller.lastErrorMessage!,
                    style: TextStyle(fontSize: 12.5, color: c.red, fontWeight: FontWeight.w600),
                  ),
                ),
              ],

              const SizedBox(height: 22),

              // Primary Connect CTA
              if (remembered != null) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: busy ? null : () => controller.connectViaBle(remembered),
                    icon: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFF04131C)),
                          )
                        : const Icon(Icons.bolt_rounded),
                    label: Text(busy ? 'Connecting…' : 'Wake & Connect ${remembered.name}'),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.cyan,
                      foregroundColor: const Color(0xFF04131C),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : () => _openBleScanSheet(context),
                        icon: const Icon(Icons.bluetooth_searching_rounded, size: 18),
                        label: const Text('Pair Another'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: c.text,
                          side: BorderSide(color: c.borderStrong),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: busy ? null : () => controller.forgetRememberedCamera(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.red,
                        side: BorderSide(color: c.red.withValues(alpha: 0.4)),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Forget'),
                    ),
                  ],
                ),
              ] else ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: busy ? null : () => _openBleScanSheet(context),
                    icon: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFF04131C)),
                          )
                        : const Icon(Icons.bluetooth_searching_rounded),
                    label: Text(busy ? 'Connecting…' : 'Scan & Pair HERO5 Black (BLE)'),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.cyan,
                      foregroundColor: const Color(0xFF04131C),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 10),

              // Manual Wi-Fi Fallback
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: busy ? null : () => controller.connectManualWifiFallback(),
                  icon: const Icon(Icons.wifi_rounded, size: 18),
                  label: const Text('Already on GoPro Wi-Fi (Manual Fallback)'),
                  style: FilledButton.styleFrom(
                    backgroundColor: c.surface2,
                    foregroundColor: c.text,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: c.border),
                    ),
                  ),
                ),
              ),

              const Spacer(),

              // Built-in Demo Camera button
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: busy ? null : () => controller.connectDemoCamera(),
                  icon: Icon(Icons.science_rounded, size: 18, color: c.cyan),
                  label: Text(
                    'Try Demo Camera (Simulated HERO5)',
                    style: TextStyle(color: c.cyan, fontWeight: FontWeight.w800),
                  ),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: c.cyanDim,
                    side: BorderSide(color: c.cyanBorder),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Saved photos & videos are stored in your phone\'s Gallery (GoPro album).',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: c.text3),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openBleScanSheet(BuildContext context) async {
    controller.startBleScan();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => ListenableBuilder(
        listenable: controller,
        builder: (ctx, _) {
          final c = ctx.colors;
          final devices = controller.discoveredCameras;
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
                              'Nearby GoPro Cameras',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text),
                            ),
                            Text(
                              'On HERO5 Black: Connections → Connect New → Capture App',
                              style: TextStyle(fontSize: 11.5, color: c.text2),
                            ),
                          ],
                        ),
                      ),
                      if (controller.isScanningBle)
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: c.cyan),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (devices.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 22),
                      child: Center(
                        child: Text(
                          controller.isScanningBle
                              ? 'Scanning over Bluetooth Low Energy…'
                              : 'No GoPro found yet. Tap Rescan to try again.',
                          style: TextStyle(color: c.text2, fontSize: 13),
                        ),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 260),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: devices.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final cam = devices[i];
                          return Material(
                            color: c.surface2,
                            borderRadius: BorderRadius.circular(13),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(13),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                controller.connectViaBle(
                                  RememberedCamera(
                                    bleAddress: cam.address,
                                    name: cam.name,
                                  ),
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(13),
                                child: Row(
                                  children: [
                                    Icon(Icons.videocam_rounded, color: c.cyan),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            cam.name,
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w800,
                                              color: c.text,
                                            ),
                                          ),
                                          Text(
                                            '${cam.address} · ${cam.rssi} dBm',
                                            style: TextStyle(fontSize: 11, color: c.text2),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(Icons.chevron_right_rounded, color: c.text2),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => controller.startBleScan(),
                        child: Text('Rescan', style: TextStyle(color: c.cyan)),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: Text('Close', style: TextStyle(color: c.text2)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    await controller.stopBleScan();
  }
}
