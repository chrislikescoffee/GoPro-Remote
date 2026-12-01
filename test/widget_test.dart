import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hero5_remote/controllers/hero5_controller.dart';
import 'package:hero5_remote/main.dart';
import 'package:hero5_remote/models/camera_mode.dart';
import 'package:hero5_remote/models/camera_settings.dart';
import 'package:hero5_remote/models/camera_status.dart';
import 'package:hero5_remote/models/media_item.dart';
import 'package:hero5_remote/services/camera_client.dart';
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
      const BleWifiCredentials(ssid: 'GP0583', password: 'test');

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
    _events.add({'type': 'countdown_fired'});
  }

  void dispose() => _events.close();
}

class _FakeCameraClient implements CameraClient {
  CameraStatus _status = const CameraStatus(
    cameraName: 'HERO5 Black',
    batteryPercent: 80,
    sdRemainingKB: 30000000,
    remainingVideoSeconds: 3600,
    remainingPhotos: 2000,
    subMode: Hero5SubMode.video,
    settings: Hero5Settings(),
  );

  @override
  String get cameraName => _status.cameraName;

  @override
  Future<CameraStatus> fetchStatus() async => _status;

  @override
  Future<void> setSubMode(Hero5SubMode subMode) async {
    _status = _status.copyWith(subMode: subMode);
  }

  @override
  Future<void> setSetting(int settingId, int optionId) async {
    final s = _status.settings;
    final updated = switch (settingId) {
      Hero5SettingCatalog.settingVideoResolution => s.copyWith(resolutionId: optionId),
      Hero5SettingCatalog.settingVideoFps => s.copyWith(fpsId: optionId),
      Hero5SettingCatalog.settingVideoFov => s.copyWith(videoFovId: optionId),
      _ => s,
    };
    _status = _status.copyWith(settings: updated);
  }

  @override
  Future<void> startShutter() async {
    _status = _status.copyWith(isRecording: true);
  }

  @override
  Future<void> stopShutter() async {
    _status = _status.copyWith(isRecording: false);
  }

  @override
  Future<void> addHiLightTag() async {
    _status = _status.copyWith(hilightsCount: _status.hilightsCount + 1);
  }

  @override
  Future<void> setLocate(bool enabled) async {}

  @override
  Future<void> sleep() async {}

  @override
  Future<List<MediaGroup>> fetchMediaList() async => const [];

  @override
  Future<void> deleteFile(MediaFile file) async {}

  @override
  Future<List<DiagnosticProbeResult>> runDiagnostics() async => const [];

  @override
  void dispose() {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Hero5 Black Protocol Parsers', () {
    test('parses gpControl/status JSON accurately', () {
      final status = CameraStatus.fromGpControlJson({
        'status': {
          '8': 1,
          '13': 65,
          '33': 0,
          '34': 1200,
          '35': 3660,
          '43': 0,
          '44': 1,
          '54': 20971520,
          '70': 84,
        },
        'settings': {
          '2': 9,
          '3': 5,
          '4': 3,
          '5': 3,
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
    testWidgets('Connect screen has no Demo option; connected cockpit supports selection boxes, delay, and preview toggle',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      final bridge = _FakePlatformBridge();
      final controller = Hero5Controller(bridge: bridge);
      final fakeClient = _FakeCameraClient();
      addTearDown(() {
        controller.dispose();
        bridge.dispose();
        tester.binding.setSurfaceSize(null);
      });

      await tester.pumpWidget(Hero5RemoteApp(controller: controller));
      await tester.pumpAndSettle();

      // Connect screen should NOT show any Demo Camera button
      expect(find.textContaining('Demo'), findsNothing);
      expect(find.text('Scan & Pair HERO5 Black (BLE)'), findsOneWidget);

      // Attach fake camera client for UI testing
      await controller.attachClientForTesting(fakeClient);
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

      // Tap Delay tile -> enable Camera Warning Beeps & pick 3s
      await tester.tap(find.byKey(const Key('tile_delay')));
      await tester.pumpAndSettle();
      expect(find.text('Delayed Start'), findsOneWidget);
      await tester.tap(find.byKey(const Key('camera_warning_beep_switch')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3s'));
      await tester.pumpAndSettle();

      expect(find.text('START IN 3s'), findsOneWidget);

      // Tap shutter -> foreground countdown service starts with cameraWarningBeep=true
      await tester.tap(find.byKey(const Key('primary_shutter_button')));
      await tester.pump();
      expect(bridge.countdownStarted, isTrue);
      expect(bridge.lastCameraWarningBeep, isTrue);
      expect(find.textContaining('CANCEL'), findsOneWidget);

      // Switch to MEDIA tab while counting down -> persistent Cancel banner visible
      await tester.tap(find.byKey(const Key('tab_media')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('Starting Video in'), findsOneWidget);

      // Cancel countdown from Media banner
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(bridge.countdownCancelled, isTrue);
      expect(find.textContaining('Starting Video in'), findsNothing);

      // Return to CAMERA and toggle Live Preview OFF and back ON
      await tester.tap(find.byKey(const Key('tab_camera')));
      await tester.pumpAndSettle();
      expect(find.text('LIVE'), findsOneWidget);
      await tester.tap(find.byKey(const Key('toggle_preview_button')));
      await tester.pumpAndSettle();
      expect(find.text('OFF'), findsOneWidget);
      await tester.tap(find.byKey(const Key('toggle_preview_button')));
      await tester.pumpAndSettle();
      expect(find.text('LIVE'), findsOneWidget);

      // Arm 3s again & simulate foreground service firing shutter -> Delay auto-resets to Off
      await tester.tap(find.byKey(const Key('primary_shutter_button')));
      await tester.pump();
      await fakeClient.startShutter();
      bridge.fireCountdown();
      await tester.pumpAndSettle();
      expect(controller.status.isRecording, isTrue);
      expect(controller.armedDelaySeconds, 0);

      // Clean disconnect
      await controller.disconnect();
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Scan & Pair HERO5 Black (BLE)'), findsOneWidget);
    });

    test('falls back cleanly to in-app countdown if Android Foreground Service throws FGS_ERROR',
        () async {
      final bridge = _FakePlatformBridge()..failForegroundService = true;
      final controller = Hero5Controller(bridge: bridge);
      final fakeClient = _FakeCameraClient();
      addTearDown(() {
        controller.dispose();
        bridge.dispose();
      });

      await controller.initialize();
      await controller.attachClientForTesting(fakeClient);
      controller.setArmedDelaySeconds(2);

      await controller.triggerPrimaryShutter();
      expect(controller.isCountingDown, isTrue);
      expect(controller.countdownRemainingSeconds, 2);

      await controller.cancelCountdown();
      expect(controller.isCountingDown, isFalse);
      await controller.disconnect();
    });
  });
}
