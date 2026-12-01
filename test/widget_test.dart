import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hero5_remote/controllers/hero5_controller.dart';
import 'package:hero5_remote/main.dart';
import 'package:hero5_remote/models/camera_mode.dart';
import 'package:hero5_remote/models/camera_status.dart';
import 'package:hero5_remote/models/media_item.dart';
import 'package:hero5_remote/services/platform_bridge.dart';

class _FakePlatformBridge implements PlatformBridge {
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  bool countdownStarted = false;
  bool countdownCancelled = false;
  bool lastCameraWarningBeep = false;
  bool livePreviewStarted = false;
  bool livePreviewStopped = false;
  bool failForegroundService = false;

  @override
  Stream<Map<String, dynamic>> get events => _events.stream;

  @override
  Future<bool> requestPermissions() async => true;

  @override
  Future<bool> startBleScan() async => true;

  @override
  Future<void> stopBleScan() async {}

  @override
  Future<BleWifiCredentials> wakeAndReadWifiCredentials(String bleAddress) async =>
      const BleWifiCredentials(ssid: 'GP2491', password: 'demo');

  @override
  Future<void> connectToWifiAp(String ssid, String password) async {}

  @override
  Future<bool> bindExistingWifi() async => true;

  @override
  Future<void> unbindWifi() async {}

  @override
  Future<void> enqueueDownload({
    required String id,
    required String url,
    required String filename,
    required bool isVideo,
    required bool isDemo,
  }) async {
    throw MissingPluginException();
  }

  @override
  Future<void> cancelDownloads() async {}

  @override
  Future<void> startCountdown({
    required int delaySeconds,
    required bool muteCues,
    required bool cameraWarningBeep,
    required bool isDemo,
    required String modeLabel,
  }) async {
    if (failForegroundService) {
      throw PlatformException(code: 'FGS_ERROR', message: 'Battery restricted');
    }
    countdownStarted = true;
    lastCameraWarningBeep = cameraWarningBeep;
    _events.add({'type': 'countdown_tick', 'remainingSeconds': delaySeconds});
  }

  @override
  Future<void> cancelCountdown() async {
    countdownCancelled = true;
    _events.add({'type': 'countdown_cancelled'});
  }

  @override
  Future<int?> startLivePreview() async {
    livePreviewStarted = true;
    _events.add({'type': 'preview_state', 'state': 'streaming'});
    return 42;
  }

  @override
  Future<void> stopLivePreview({bool sendCameraStop = true}) async {
    livePreviewStopped = true;
    _events.add({'type': 'preview_state', 'state': 'stopped'});
  }

  @override
  Future<Map<String, dynamic>> getPreviewDiagnostics() async => {
        'socketBound': true,
        'packetsReceived': 120,
      };

  void fireCountdown() {
    _events.add({'type': 'countdown_fired', 'demo': true});
  }

  void dispose() => _events.close();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Hero5 Black Protocol Parsers', () {
    test('parses gpControl/status JSON accurately', () {
      final status = CameraStatus.fromGpControlJson({
        'status': {
          '8': 1, // recording
          '13': 65, // 00:01:05
          '33': 0, // SD ok
          '34': 1200, // remaining photos
          '35': 3660, // 1h 1m remaining video
          '43': 0, // Video mode
          '44': 1, // Time Lapse Video
          '54': 20971520, // 20 GB in KB
          '70': 84, // 84% battery
        },
        'settings': {
          '2': 9, // 1080p
          '3': 5, // 60 fps
          '4': 3, // SuperView
          '5': 3, // 5s TL video interval
        },
      });

      expect(status.isRecording, isTrue);
      expect(status.formattedRecordingTimer, '00:01:05');
      expect(status.batteryPercent, 84);
      expect(status.subMode, Hero5SubMode.timeLapseVideo);
      expect(status.settings.resolution.shortLabel, '1080p');
      expect(status.settings.fps.shortLabel, '60p');
      expect(status.settings.fovFor(Hero5SubMode.video).shortLabel, 'SuperView');
      expect(status.settings.intervalFor(Hero5SubMode.timeLapseVideo).shortLabel, '5s');
    });

    test('groups chaptered videos and burst photo sequences from gpMediaList', () {
      final groups = MediaGroup.parseGpMediaList({
        'media': [
          {
            'd': '100GOPRO',
            'fs': [
              {'n': 'GOPR0100.MP4', 's': '4000000000', 'mod': '1700000100'},
              {'n': 'GP010100.MP4', 's': '2000000000', 'mod': '1700000100'},
              {'n': 'G0010001.JPG', 'g': '1', 'b': '1', 'l': '10', 's': '45000000', 'mod': '1700000200'},
            ],
          },
        ],
      });

      expect(groups.length, 2);

      final burst = groups.firstWhere((g) => g.stackType == MediaStackType.burst);
      expect(burst.files.length, 10);
      expect(burst.countBadge, '10 photos');

      final chaptered = groups.firstWhere((g) => g.stackType == MediaStackType.chapters);
      expect(chaptered.files.length, 2);
      expect(chaptered.coverFile.filename, 'GOPR0100.MP4');
      expect(
        chaptered.coverFile.fullResUrl,
        'http://10.5.5.9/videos/DCIM/100GOPRO/GOPR0100.MP4',
      );
      expect(
        chaptered.coverFile.playbackUrl,
        'http://10.5.5.9/videos/DCIM/100GOPRO/GOPR0100.LRV',
      );
    });
  });

  group('Hero5 Remote UI (Refined Variant B + Delayed Start)', () {
    testWidgets('connects to Demo Camera, opens selection boxes, and runs Delayed Start countdown',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      final bridge = _FakePlatformBridge();
      final controller = Hero5Controller(bridge: bridge);
      addTearDown(() {
        controller.dispose();
        bridge.dispose();
        tester.binding.setSurfaceSize(null);
      });

      await tester.pumpWidget(Hero5RemoteApp(controller: controller));
      await tester.pumpAndSettle();

      // Connect screen shows Try Demo Camera
      expect(find.text('Try Demo Camera (Simulated HERO5)'), findsOneWidget);
      await tester.tap(find.text('Try Demo Camera (Simulated HERO5)'));
      await tester.pumpAndSettle();

      // Variant B topbar has CAMERA and MEDIA tabs
      expect(find.text('CAMERA'), findsOneWidget);
      expect(find.textContaining('MEDIA ('), findsOneWidget);

      // Tap Resolution tile -> opens Selection Box dialog -> select 1080p
      await tester.tap(find.byKey(const Key('tile_resolution')));
      await tester.pumpAndSettle();
      expect(find.text('Video Resolution'), findsOneWidget);
      await tester.tap(find.text('1080p'));
      await tester.pumpAndSettle();
      expect(find.text('1080p'), findsOneWidget);

      // Tap Delay tile -> opens Delayed Start selection box -> enable Camera Warning Beeps & pick 3s
      await tester.tap(find.byKey(const Key('tile_delay')));
      await tester.pumpAndSettle();
      expect(find.text('Delayed Start'), findsOneWidget);
      await tester.tap(find.byKey(const Key('camera_warning_beep_switch')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3s'));
      await tester.pumpAndSettle();

      // Shutter button reflects armed delay
      expect(find.text('START IN 3s'), findsOneWidget);

      // Tap shutter -> foreground countdown service starts with cameraWarningBeep=true
      await tester.tap(find.byKey(const Key('primary_shutter_button')));
      await tester.pump();
      expect(bridge.countdownStarted, isTrue);
      expect(bridge.lastCameraWarningBeep, isTrue);
      expect(find.textContaining('CANCEL'), findsOneWidget);

      // Switch to MEDIA tab while counting down -> persistent Cancel banner visible
      await tester.tap(find.byKey(const Key('tab_media')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Starting Video in'), findsOneWidget);

      // Cancel countdown from Media banner
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(bridge.countdownCancelled, isTrue);
      expect(find.textContaining('Starting Video in'), findsNothing);

      // Arm 3s again, let countdown fire -> recording starts & Delay auto-resets to Off!
      await tester.tap(find.byKey(const Key('tab_camera')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('primary_shutter_button')));
      await tester.pump();
      bridge.fireCountdown();
      await tester.pumpAndSettle();
      expect(controller.status.isRecording, isTrue);
      expect(controller.armedDelaySeconds, 0);

      // Toggle Live Preview OFF and back ON
      expect(find.text('LIVE'), findsOneWidget);
      await tester.tap(find.byKey(const Key('toggle_preview_button')));
      await tester.pumpAndSettle();
      expect(find.text('OFF'), findsOneWidget);
      await tester.tap(find.byKey(const Key('toggle_preview_button')));
      await tester.pumpAndSettle();
      expect(find.text('LIVE'), findsOneWidget);

      // Cleanly disconnect so polling & toast timers stop before test invariants check
      await controller.disconnect();
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Try Demo Camera (Simulated HERO5)'), findsOneWidget);
    });

    test('falls back cleanly to in-app countdown if Android Foreground Service throws FGS_ERROR',
        () async {
      final bridge = _FakePlatformBridge()..failForegroundService = true;
      final controller = Hero5Controller(bridge: bridge);
      addTearDown(() {
        controller.dispose();
        bridge.dispose();
      });

      await controller.initialize();
      await controller.connectDemoCamera();
      controller.setArmedDelaySeconds(2);

      // Should NOT throw; falls back to in-app countdown
      await controller.triggerPrimaryShutter();
      expect(controller.isCountingDown, isTrue);
      expect(controller.countdownRemainingSeconds, 2);

      await controller.cancelCountdown();
      expect(controller.isCountingDown, isFalse);
      await controller.disconnect();
    });
  });
}
